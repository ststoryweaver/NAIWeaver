import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';
import 'package:naiweaver/features/director_ref/providers/director_ref_notifier.dart';
import 'package:naiweaver/features/director_ref/services/reference_image_processor.dart';

DirectorReference _ref(
  String id,
  DirectorReferenceType type, {
  double strength = 1.0,
  double fidelity = 0.8,
  bool? prefer,
  bool enabled = true,
}) =>
    DirectorReference(
      id: id,
      originalImageBytes: Uint8List(0),
      processedBase64: 'V45_$id',
      processedV5Base64: 'V5_$id',
      type: type,
      strength: strength,
      fidelity: fidelity,
      preferSameOutfit: prefer,
      enabled: enabled,
    );

Future<DirectorRefNotifier> _notifier(List<DirectorReference> refs) async {
  final n = DirectorRefNotifier();
  await n.setReferences(refs); // all pre-processed: no isolate work
  return n;
}

String _caption(Map<String, dynamic> d) =>
    (d['caption'] as Map)['base_caption'] as String;

void main() {
  group('captions', () {
    test('V4.5 keeps the plain types', () {
      for (final (type, want) in [
        (DirectorReferenceType.character, 'character'),
        (DirectorReferenceType.style, 'style'),
        (DirectorReferenceType.characterAndStyle, 'character&style'),
      ]) {
        expect(_ref('a', type, prefer: true).captionFor(v5: false), want);
        expect(_ref('a', type, prefer: false).captionFor(v5: false), want);
      }
    });

    test('V5 encodes "Prefer same outfit" in the caption', () {
      const c = DirectorReferenceType.character;
      const cs = DirectorReferenceType.characterAndStyle;
      // Defaults: Character → any outfit, Char & Style → same outfit.
      expect(_ref('a', c).captionFor(v5: true), 'character');
      expect(_ref('a', cs).captionFor(v5: true), 'character&style');
      expect(_ref('a', c, prefer: true).captionFor(v5: true),
          'character_mainoutfit');
      expect(_ref('a', cs, prefer: false).captionFor(v5: true),
          'character&style_anyoutfit');
      expect(_ref('a', DirectorReferenceType.outfit).captionFor(v5: true),
          'costume');
      expect(_ref('a', DirectorReferenceType.style, prefer: true)
          .captionFor(v5: true), 'style');
    });
  });

  group('buildPayload', () {
    test('V4.5: padded image, fidelity inversion, strength ≤ 1, no outfit',
        () async {
      final n = await _notifier([
        _ref('a', DirectorReferenceType.character, strength: 3, fidelity: 0.8),
        _ref('b', DirectorReferenceType.outfit),
      ]);
      final p = n.buildPayload(NaiCaps.v45)!;
      expect(p.images, ['V45_a']);
      expect(p.strengths, [1.0]);
      expect(p.secondaryStrengths.single, closeTo(0.2, 1e-9));
      expect(_caption(p.descriptions.single), 'character');
    });

    test('V5: bucketed image, secondary 0, strength up to 5, outfit sent',
        () async {
      final n = await _notifier([
        _ref('a', DirectorReferenceType.character, strength: 3, prefer: true),
        _ref('b', DirectorReferenceType.outfit, strength: 9),
        _ref('c', DirectorReferenceType.style, enabled: false),
      ]);
      final p = n.buildPayload(NaiCaps.v5)!;
      expect(p.images, ['V5_a', 'V5_b']);
      expect(p.strengths, [3.0, 5.0]);
      expect(p.secondaryStrengths, [0.0, 0.0]);
      expect(p.descriptions.map(_caption), ['character_mainoutfit', 'costume']);
      expect(p.descriptions.first['legacy_uc'], false);
    });

    test('only outfit refs → nothing to send on V4.5', () async {
      final n = await _notifier([_ref('b', DirectorReferenceType.outfit)]);
      expect(n.buildPayload(NaiCaps.v45), isNull);
      expect(n.hasActiveFor(NaiCaps.v45), isFalse);
      expect(n.hasActiveFor(NaiCaps.v5), isTrue);
    });

    test('changing type resets the outfit preference to the new default',
        () async {
      final n = await _notifier([
        _ref('a', DirectorReferenceType.character, prefer: true),
      ]);
      n.updateType('a', DirectorReferenceType.characterAndStyle);
      expect(n.references.single.preferSameOutfit, isNull);
      expect(_caption(n.buildPayload(NaiCaps.v5)!.descriptions.single),
          'character&style');
    });
  });

  test('preferSameOutfit round-trips through JSON; absent stays null', () {
    final r = _ref('a', DirectorReferenceType.character, prefer: true);
    final back = DirectorReference.fromJson(
        jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>);
    expect(back.preferSameOutfit, isTrue);
    final legacy = DirectorReference.fromJson({
      'originalImageBytes': '',
      'type': 'characterAndStyle',
    });
    expect(legacy.preferSameOutfit, isNull);
    expect(legacy.effectivePreferSameOutfit, isTrue);
  });

  group('V5 buckets', () {
    final buckets = ReferenceImageProcessor.v5Buckets;

    test('97 buckets, each ≤ 1 MP, multiples of 64, symmetric', () {
      expect(buckets.length, 97);
      expect(buckets.first, (256, 4096));
      expect(buckets.last, (4096, 256));
      expect(buckets, contains((1024, 1024)));
      for (final (w, h) in buckets) {
        expect(w * h, lessThanOrEqualTo(1048576));
        expect(w % 64, 0);
        expect(h % 64, 0);
        expect(buckets, contains((h, w)));
      }
    });

    test('nearest bucket by log aspect ratio', () {
      expect(ReferenceImageProcessor.nearestV5Bucket(1000, 1000), (1024, 1024));
      expect(ReferenceImageProcessor.nearestV5Bucket(832, 1216).$1 /
          ReferenceImageProcessor.nearestV5Bucket(832, 1216).$2,
          closeTo(832 / 1216, 0.03));
      final wide = ReferenceImageProcessor.nearestV5Bucket(1920, 1080);
      expect(wide.$1, greaterThan(wide.$2));
    });

    test('bucketV5 covers and centre-crops to the exact bucket, RGB', () {
      final src = img.Image(width: 300, height: 200, numChannels: 4);
      final png = img.decodePng(bucketV5(src))!;
      final want = ReferenceImageProcessor.nearestV5Bucket(300, 200);
      expect((png.width, png.height), want);
      expect(png.numChannels, 3);
    });
  });
}
