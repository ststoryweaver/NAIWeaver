import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZLibEncoder, getCrc32;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/utils/image_utils.dart';
import 'package:naiweaver/features/tools/img2img/models/img2img_session.dart';
import 'package:naiweaver/features/tools/img2img/services/focused_inpaint_service.dart';
import 'package:naiweaver/features/tools/img2img/services/img2img_request_builder.dart';

/// package:image's PNG decoder only reads `tEXt`; NovelAI writes every chunk
/// as UTF-8 `iTXt` (seen in a Feb 2026 inpaint). Before the fix, a decode/
/// encode lost them: NovelAI's Comment (with its `signed_hash`) was replaced
/// on save and dropped entirely by the Focused Inpaint paste-back.

/// One complete PNG chunk (length, type, data, CRC).
Uint8List chunk(String type, List<int> data) {
  final typeBytes = ascii.encode(type);
  final crc = getCrc32([...typeBytes, ...data]);
  return Uint8List.fromList([
    ...[
      data.length >> 24,
      data.length >> 16,
      data.length >> 8,
      data.length,
    ].map((b) => b & 0xFF),
    ...typeBytes,
    ...data,
    ...[crc >> 24, crc >> 16, crc >> 8, crc].map((b) => b & 0xFF),
  ]);
}

Uint8List iTXt(String key, String value) => chunk('iTXt', [
  ...latin1.encode(key),
  0, 0, 0, 0, 0, // \0, flag, method, empty language \0, empty translated \0
  ...utf8.encode(value),
]);

Uint8List zTXt(String key, String value) => chunk('zTXt', [
  ...latin1.encode(key),
  0, 0, // \0, method 0 (zlib)
  ...const ZLibEncoder().encode(latin1.encode(value)),
]);

Uint8List tEXt(String key, String value) =>
    chunk('tEXt', [...latin1.encode(key), 0, ...latin1.encode(value)]);

/// [png] with [chunks] inserted right after IHDR, as NovelAI places them.
Uint8List withChunks(Uint8List png, List<Uint8List> chunks) {
  const ihdrEnd = 8 + 12 + 13;
  return Uint8List.fromList([
    ...png.sublist(0, ihdrEnd),
    for (final c in chunks) ...c,
    ...png.sublist(ihdrEnd),
  ]);
}

/// Every text chunk of [png] as (type, keyword, complete chunk bytes).
List<(String, String, Uint8List)> textChunks(Uint8List png) {
  final out = <(String, String, Uint8List)>[];
  var o = 8;
  while (o + 12 <= png.length) {
    final len =
        (png[o] << 24) | (png[o + 1] << 16) | (png[o + 2] << 8) | png[o + 3];
    final type = String.fromCharCodes(png, o + 4, o + 8);
    if (type == 'tEXt' || type == 'iTXt' || type == 'zTXt') {
      final data = png.sublist(o + 8, o + 8 + len);
      out.add((
        type,
        latin1.decode(data.sublist(0, data.indexOf(0))),
        png.sublist(o, o + 12 + len),
      ));
    }
    if (type == 'IEND') break;
    o += 12 + len;
  }
  return out;
}

void main() {
  final naiComment = jsonEncode({
    'prompt': '少女 🐱, smile',
    'steps': 23,
    'seed': 42,
    'signed_hash': 'mzXUpb1sQcBTTNKaSGa3721gDUYpeHRcEzjCSBhES0bm89Ev==',
  });

  /// A NovelAI-like render: every chunk iTXt, as the Feb 2026 sample.
  Uint8List naiItxtPng({int width = 8, int height = 8}) {
    final pixels = img.Image(width: width, height: height);
    img.fill(pixels, color: img.ColorRgb8(10, 20, 30));
    return withChunks(Uint8List.fromList(img.encodePng(pixels)), [
      iTXt('Title', 'NovelAI generated image'),
      iTXt('Description', '少女 🐱, smile'),
      iTXt('Software', 'NovelAI'),
      iTXt('Source', 'NovelAI Diffusion V4.5 1229B44F'),
      iTXt('Generation time', '3.39e-05'),
      iTXt('Comment', naiComment),
    ]);
  }

  Uint8List commentChunk(Uint8List png) =>
      textChunks(png).singleWhere((c) => c.$2 == 'Comment').$3;

  group('injectMetadata keeps NovelAI iTXt chunks', () {
    test(
      'Comment survives byte-for-byte with its signed_hash; ours overlays',
      () {
        final src = naiItxtPng();
        final out = injectMetadata({
          'bytes': src,
          'metadata': {
            'prompt': '少女 🐱, smile',
            'original_prompt': '__girl__ 🐱',
            'active_style_names': ['Light'],
            'image': 'BASE64',
          },
        });

        // The original chunk, type and all, is still there exactly once.
        expect(commentChunk(out), commentChunk(src));
        final kinds = textChunks(out);
        expect(kinds.where((c) => c.$2 == 'Comment'), hasLength(1));
        expect(kinds.where((c) => c.$2 == 'NAIWeaver'), hasLength(1));
        // NovelAI's other chunks are kept; our own keys are not doubled.
        for (final key in ['Title', 'Description', 'Software', 'Source']) {
          expect(kinds.where((c) => c.$2 == key), hasLength(1), reason: key);
        }
        expect(
          kinds.singleWhere((c) => c.$2 == 'Source').$3,
          textChunks(src).singleWhere((c) => c.$2 == 'Source').$3,
        );
        expect(kinds.where((c) => c.$2 == 'Generation time'), hasLength(1));

        final meta = extractMetadata(out)!;
        expect(meta['Source'], 'NovelAI Diffusion V4.5 1229B44F');
        final merged = jsonDecode(meta['Comment']!) as Map<String, dynamic>;
        expect(
          merged['signed_hash'],
          'mzXUpb1sQcBTTNKaSGa3721gDUYpeHRcEzjCSBhES0bm89Ev==',
        );
        expect(merged['steps'], 23);
        expect(merged['prompt'], '少女 🐱, smile');
        expect(merged['original_prompt'], '__girl__ 🐱');
        expect(merged['active_style_names'], ['Light']);
        expect(merged.containsKey('image'), isFalse);
        final app = jsonDecode(meta['NAIWeaver']!) as Map<String, dynamic>;
        expect(app['original_prompt'], '__girl__ 🐱');
        // Pixels are untouched.
        expect(img.decodePng(out)!.getPixel(3, 3).r, 10);
      },
    );

    test('a compressed zTXt Comment is read and kept too', () {
      final pixels = img.Image(width: 4, height: 4);
      final src = withChunks(Uint8List.fromList(img.encodePng(pixels)), [
        zTXt('Comment', '{"prompt":"z","signed_hash":"abc"}'),
      ]);
      final out = injectMetadata({
        'bytes': src,
        'metadata': {'prompt': 'ours'},
      });
      expect(commentChunk(out), commentChunk(src));
      final merged = jsonDecode(extractMetadata(out)!['Comment']!) as Map;
      expect(merged['signed_hash'], 'abc');
      expect(merged['prompt'], 'ours');
    });

    test(
      'an ASCII-escaped tEXt Comment still round-trips byte-identically',
      () {
        final pixels = img.Image(width: 4, height: 4);
        final escaped = asciiEscapeJson(naiComment);
        final src = withChunks(Uint8List.fromList(img.encodePng(pixels)), [
          tEXt('Comment', escaped),
        ]);
        final out = injectMetadata({
          'bytes': src,
          'metadata': {'prompt': 'ours'},
        });
        expect(commentChunk(out), commentChunk(src));
        expect(commentChunk(out).sublist(4, 8), ascii.encode('tEXt'));
        expect(extractMetadata(out)!['NAIWeaver'], '{"prompt":"ours"}');
      },
    );

    test(
      're-injecting replaces the NAIWeaver record instead of adding one',
      () {
        final once = injectMetadata({
          'bytes': naiItxtPng(),
          'metadata': {'prompt': 'first'},
        });
        final twice = injectMetadata({
          'bytes': once,
          'metadata': {'prompt': 'second'},
        });
        final kinds = textChunks(twice);
        expect(kinds.where((c) => c.$2 == 'NAIWeaver'), hasLength(1));
        expect(kinds.where((c) => c.$2 == 'Comment'), hasLength(1));
        expect(
          jsonDecode(extractMetadata(twice)!['NAIWeaver']!)['prompt'],
          'second',
        );
      },
    );
  });

  test('copyPngTextChunks copies raw chunks and honours skipKeywords', () {
    final src = naiItxtPng();
    final target = Uint8List.fromList(
      img.encodePng(img.Image(width: 2, height: 2)),
    );
    final all = copyPngTextChunks(src, target);
    expect(
      textChunks(all).map((c) => c.$3).toList(),
      textChunks(src).map((c) => c.$3).toList(),
    );
    final some = copyPngTextChunks(src, target, skipKeywords: {'Comment'});
    expect(textChunks(some).map((c) => c.$2), isNot(contains('Comment')));
    expect(img.decodePng(all)!.width, 2);
    // Not a PNG on either side: the target comes back untouched.
    expect(copyPngTextChunks(Uint8List(4), target), same(target));
  });

  test(
    'convertToPngPreservingMetadata keeps iTXt source chunks as written',
    () {
      final src = naiItxtPng();
      final out = convertToPngPreservingMetadata({
        'bytes': Uint8List.fromList(
          img.encodePng(img.decodePng(src)!..textData = null),
        ),
        'originalBytes': src,
      })!;
      expect(commentChunk(out), commentChunk(src));
      expect(textChunks(out).where((c) => c.$2 == 'Comment'), hasLength(1));
    },
  );

  test(
    'Focused Inpaint paste-back keeps the iTXt Comment through the save',
    () async {
      const w = 512, h = 512;
      final source = img.Image(width: w, height: h);
      img.fill(source, color: img.ColorRgb8(0, 0, 255));
      final request = await Img2ImgRequestBuilder.build(
        session: Img2ImgSession(
          sourceImageBytes: Uint8List.fromList(img.encodePng(source)),
          sourceWidth: w,
          sourceHeight: h,
          maskStrokes: const [
            MaskStroke(points: [Offset(0.5, 0.5)], radius: 0.03),
          ],
        ),
        targetWidth: w,
        targetHeight: h,
        focusedInpaint: true,
      );
      final job = request.focusedInpaint!;

      // NovelAI's answer for the crop, chunks as iTXt.
      final result = naiItxtPng(width: request.width, height: request.height);
      final composite = await FocusedInpaint.composite(job, result);
      expect(commentChunk(composite), commentChunk(result));

      final saved = injectMetadata({
        'bytes': composite,
        'metadata': job.applyToMetadata({
          'prompt': '少女 🐱, smile',
          'width': request.width,
          'height': request.height,
          'seed': 42,
        }),
      });
      expect(commentChunk(saved), commentChunk(result));
      final decoded = img.decodePng(saved)!;
      expect([decoded.width, decoded.height], [w, h]);
      final merged = jsonDecode(extractMetadata(saved)!['Comment']!) as Map;
      expect(
        merged['signed_hash'],
        'mzXUpb1sQcBTTNKaSGa3721gDUYpeHRcEzjCSBhES0bm89Ev==',
      );
      expect(merged['width'], w);
      expect(merged['height'], h);
      expect((merged['focused_inpaint'] as Map)['gen_width'], request.width);
    },
  );
}
