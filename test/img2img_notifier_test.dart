import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/features/tools/img2img/models/img2img_preset.dart';
import 'package:naiweaver/features/tools/img2img/providers/img2img_notifier.dart';

Future<Img2ImgNotifier> _session() async {
  final n = Img2ImgNotifier();
  await n.loadSourceImage(
    Uint8List.fromList(img.encodePng(img.Image(width: 16, height: 16))),
  );
  return n;
}

void _stroke(Img2ImgNotifier n, double x) {
  n.beginStroke(Offset(x, x));
  n.addStrokePoint(Offset(x + 0.1, x));
  n.endStroke();
}

void main() {
  test('presets round-trip the Color Correct flag', () {
    const legacy =
        '[{"name":"old","strength":0.6,"noise":0.1,"colorCorrect":false,'
        '"maskBlur":4}]';
    final presets = Img2ImgPreset.listFromJson(legacy);
    expect(presets, hasLength(1));
    expect(presets.single.name, 'old');
    expect(presets.single.strength, 0.6);
    expect(presets.single.noise, 0.1);
    expect(presets.single.colorCorrect, isFalse);
    expect(presets.single.maskBlur, 4);
    final again = Img2ImgPreset.listFromJson(Img2ImgPreset.listToJson(presets));
    expect(again.single.colorCorrect, isFalse);
    // Presets written before the field existed default to on.
    expect(
      Img2ImgPreset.listFromJson('[{"name":"x"}]').single.colorCorrect,
      isTrue,
    );
  });

  test('setColorCorrect updates the session settings', () async {
    final n = await _session();
    addTearDown(n.dispose);
    expect(n.session!.settings.colorCorrect, isTrue);
    n.setColorCorrect(false);
    expect(n.session!.settings.colorCorrect, isFalse);
  });

  group('mask undo history', () {
    test('Undo restores a cleared mask, then keeps undoing strokes', () async {
      final n = await _session();
      addTearDown(n.dispose);
      _stroke(n, 0.1);
      _stroke(n, 0.2);
      final before = n.session!.maskStrokes;

      n.clearMask();
      expect(n.hasMask, isFalse);
      expect(n.canUndoMask, isTrue);

      n.undoLastStroke();
      expect(n.session!.maskStrokes, same(before));
      expect(n.session!.maskStrokes, hasLength(2));

      n.undoLastStroke();
      expect(n.session!.maskStrokes, hasLength(1));
      n.undoLastStroke();
      expect(n.hasMask, isFalse);
      expect(n.canUndoMask, isFalse);
    });

    test('Clear mask also drops a loaded mask, and Undo brings both back',
        () async {
      final n = await _session();
      addTearDown(n.dispose);
      _stroke(n, 0.1);
      final png = Uint8List.fromList([1, 2, 3]);
      n.loadMask(png);
      expect(n.session!.maskStrokes, isEmpty);
      _stroke(n, 0.3);

      n.clearMask();
      expect(n.session!.prebakedMaskBytes, isNull);
      expect(n.hasMask, isFalse);

      n.undoLastStroke(); // un-clear
      expect(n.session!.prebakedMaskBytes, same(png));
      expect(n.session!.maskStrokes, hasLength(1));
      n.undoLastStroke(); // un-stroke on top of the loaded mask
      expect(n.session!.prebakedMaskBytes, same(png));
      expect(n.session!.maskStrokes, isEmpty);
      n.undoLastStroke(); // un-load: the original stroke returns
      expect(n.session!.prebakedMaskBytes, isNull);
      expect(n.session!.maskStrokes, hasLength(1));
    });

    test('clearing an empty mask records nothing', () async {
      final n = await _session();
      addTearDown(n.dispose);
      n.clearMask();
      expect(n.canUndoMask, isFalse);
    });

    test('a new source image starts a fresh history', () async {
      final n = await _session();
      addTearDown(n.dispose);
      _stroke(n, 0.1);
      n.clearMask();
      await n.replaceSourceImage(
        Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 8))),
      );
      expect(n.canUndoMask, isFalse);
      n.undoLastStroke();
      expect(n.hasMask, isFalse);
    });

    test('history is capped and falls back to popping strokes', () async {
      final n = await _session();
      addTearDown(n.dispose);
      final total = Img2ImgNotifier.maxMaskHistory + 5;
      for (var i = 0; i < total; i++) {
        _stroke(n, 0.001 * i);
      }
      for (var i = 0; i < total; i++) {
        n.undoLastStroke();
      }
      expect(n.hasMask, isFalse);
      expect(n.canUndoMask, isFalse);
    });
  });
}
