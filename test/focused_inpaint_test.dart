import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/features/generation/models/nai_character.dart';
import 'package:naiweaver/features/tools/img2img/models/img2img_session.dart';
import 'package:naiweaver/features/tools/img2img/services/focused_inpaint_service.dart';
import 'package:naiweaver/features/tools/img2img/services/img2img_request_builder.dart';

/// A one-byte-per-pixel mask with [rect] set.
Uint8List rectMask(int w, int h, FocusRect rect) {
  final m = Uint8List(w * h);
  for (var y = rect.y; y < rect.bottom; y++) {
    m.fillRange(y * w + rect.x, y * w + rect.right, 1);
  }
  return m;
}

/// Deterministic noisy RGB image, so "unchanged" can't pass by accident.
img.Image noiseImage(int w, int h, {int seed = 1}) {
  final rnd = math.Random(seed);
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    p.setRgb(rnd.nextInt(256), rnd.nextInt(256), rnd.nextInt(256));
  }
  return im;
}

void main() {
  group('context', () {
    test('snaps to 8 px steps within the slider range', () {
      expect(FocusedInpaint.normalizeContext(64), 64);
      expect(FocusedInpaint.normalizeContext(67), 64);
      expect(FocusedInpaint.normalizeContext(69), 72);
      expect(FocusedInpaint.normalizeContext(0), FocusedInpaint.contextMin);
      expect(FocusedInpaint.normalizeContext(9999), FocusedInpaint.contextMax);
    });
  });

  group('mask bounds', () {
    test('empty mask has no bounds', () {
      expect(FocusedInpaint.maskBounds(Uint8List(100), 10, 10), isNull);
    });

    test('bounds are tight', () {
      const r = FocusRect(13, 7, 20, 5);
      expect(FocusedInpaint.maskBounds(rectMask(64, 32, r), 64, 32), r);
    });
  });

  group('expandAndClamp', () {
    test('adds the margin on every side', () {
      expect(
        FocusedInpaint.expandAndClamp(
            const FocusRect(200, 200, 50, 40), 64, 1000, 1000),
        const FocusRect(136, 136, 178, 168),
      );
    });

    test('is clipped to the image', () {
      expect(
        FocusedInpaint.expandAndClamp(
            const FocusRect(10, 980, 50, 20), 64, 1000, 1000),
        const FocusRect(0, 916, 124, 84),
      );
    });
  });

  group('generationSize', () {
    void expectValid((int, int) s) {
      final (w, h) = s;
      expect(w % 64, 0);
      expect(h % 64, 0);
      expect(w, inInclusiveRange(64, 2048));
      expect(h, inInclusiveRange(64, 2048));
      expect(w * h, lessThanOrEqualTo(1024 * 1024));
    }

    test('square crop goes to 1024x1024', () {
      expect(FocusedInpaint.generationSize(256, 256), (1024, 1024));
      expect(FocusedInpaint.generationSize(2048, 2048), (1024, 1024));
    });

    test('keeps the aspect ratio within 64 px rounding', () {
      final s = FocusedInpaint.generationSize(300, 200);
      expectValid(s);
      expect(s, (1216, 832));
    });

    test('extreme aspect ratios stay within the side limits', () {
      expectValid(FocusedInpaint.generationSize(2000, 40));
      expectValid(FocusedInpaint.generationSize(40, 2000));
      expectValid(FocusedInpaint.generationSize(1, 1));
    });

    test('many sizes are all valid', () {
      for (var w = 16; w <= 3000; w += 97) {
        for (var h = 16; h <= 3000; h += 131) {
          expectValid(FocusedInpaint.generationSize(w, h));
        }
      }
    });
  });

  group('growToAspect', () {
    test('grows the short axis, centred', () {
      final r = FocusedInpaint.growToAspect(
          const FocusRect(400, 400, 100, 200), 1, 1, 1000, 1000);
      expect(r, const FocusRect(350, 400, 200, 200));
    });

    test('shifts inside the image instead of crossing the edge', () {
      final r = FocusedInpaint.growToAspect(
          const FocusRect(0, 100, 100, 200), 1, 1, 1000, 1000);
      expect(r, const FocusRect(0, 100, 200, 200));
    });

    test('never shrinks, and stops at the image size', () {
      final r = FocusedInpaint.growToAspect(
          const FocusRect(0, 0, 300, 100), 1, 1, 1000, 150);
      expect(r, const FocusRect(0, 0, 300, 150));
    });
  });

  group('plan', () {
    test('empty mask has no plan', () {
      expect(FocusedInpaint.plan(Uint8List(64 * 64), 64, 64, 64), isNull);
    });

    test('crop holds the mask and margin, matches the gen aspect, fits', () {
      const w = 1216, h = 832;
      const bbox = FocusRect(600, 300, 48, 120);
      final plan = FocusedInpaint.plan(rectMask(w, h, bbox), w, h, 64)!;
      final c = plan.crop;
      expect(c.x, lessThanOrEqualTo(bbox.x - 64));
      expect(c.y, lessThanOrEqualTo(bbox.y - 64));
      expect(c.right, greaterThanOrEqualTo(bbox.right + 64));
      expect(c.bottom, greaterThanOrEqualTo(bbox.bottom + 64));
      expect(c.x, greaterThanOrEqualTo(0));
      expect(c.y, greaterThanOrEqualTo(0));
      expect(c.right, lessThanOrEqualTo(w));
      expect(c.bottom, lessThanOrEqualTo(h));
      expect(plan.genWidth % 64, 0);
      expect(plan.genHeight % 64, 0);
      expect(plan.genWidth * plan.genHeight, lessThanOrEqualTo(1024 * 1024));
      // Scaled up, not stretched: both axes scale by about the same factor.
      final sx = plan.genWidth / c.width, sy = plan.genHeight / c.height;
      expect(sx, greaterThan(1));
      expect((sx - sy).abs() / sx, lessThan(0.05));
    });

    test('mask in a corner keeps the crop inside the image', () {
      const w = 832, h = 1216;
      final plan = FocusedInpaint.plan(
          rectMask(w, h, const FocusRect(0, 1180, 30, 36)), w, h, 128)!;
      final c = plan.crop;
      expect(c.x, 0);
      expect(c.bottom, h);
      expect(c.right, lessThanOrEqualTo(w));
      expect(c.y, greaterThanOrEqualTo(0));
    });
  });

  group('quantizeToGrid', () {
    test('any painted pixel claims its whole 8x8 cell', () {
      final m = Uint8List(16 * 16);
      m[9 * 16 + 10] = 1; // cell (1,1)
      final q = FocusedInpaint.quantizeToGrid(m, 16, 16);
      for (var y = 0; y < 16; y++) {
        for (var x = 0; x < 16; x++) {
          expect(q[y * 16 + x], x >= 8 && y >= 8 ? 1 : 0, reason: '($x,$y)');
        }
      }
    });
  });

  group('cropMaskForGeneration', () {
    test('a thin stroke survives a downscale', () {
      const w = 2000, h = 2000;
      final m = Uint8List(w * h);
      for (var y = 0; y < h; y++) {
        m[y * w + 1000] = 1;
      }
      const crop = FocusRect(0, 0, w, h);
      final g = FocusedInpaint.cropMaskForGeneration(m, w, crop, 1024, 1024);
      final rows = <int>{};
      for (var y = 0; y < 1024; y++) {
        for (var x = 0; x < 1024; x++) {
          if (g[y * 1024 + x] != 0) rows.add(y);
        }
      }
      expect(rows.length, 1024);
    });

    test('output is whole 8x8 cells', () {
      const w = 300, h = 200;
      final m = rectMask(w, h, const FocusRect(100, 50, 37, 23));
      final g = FocusedInpaint.cropMaskForGeneration(
          m, w, const FocusRect(0, 0, w, h), 1216, 832);
      for (var cy = 0; cy < 832; cy += 8) {
        for (var cx = 0; cx < 1216; cx += 8) {
          final v = g[cy * 1216 + cx];
          for (var y = cy; y < cy + 8; y++) {
            for (var x = cx; x < cx + 8; x++) {
              expect(g[y * 1216 + x], v);
            }
          }
        }
      }
      expect(g.contains(1), isTrue);
    });
  });

  group('composite', () {
    test('feather is 0 outside, ramps inside, full deep inside', () {
      const w = 64, h = 64;
      final m = rectMask(w, h, const FocusRect(16, 16, 32, 32));
      const crop = FocusRect(8, 8, 48, 48);
      final a = FocusedInpaint.featherAlpha(m, w, crop);
      int at(int x, int y) => a[(y - crop.y) * crop.width + (x - crop.x)];
      expect(at(15, 30), 0);
      expect(at(16, 30), greaterThan(0));
      expect(at(16, 30), lessThan(255));
      expect(at(17, 30), greaterThan(at(16, 30)));
      expect(at(32, 32), 255);
    });

    test('mask touching the image edge is not faded there', () {
      const w = 32, h = 32;
      // A 6 px strip on the left edge: only its right side meets source.
      final m = rectMask(w, h, const FocusRect(0, 0, 6, 32));
      const crop = FocusRect(0, 0, 32, 32);
      final a = FocusedInpaint.featherAlpha(m, w, crop);
      expect(a[16 * 32 + 5], (255 * 1 / 8).round());
      expect(a[16 * 32 + 0], (255 * 6 / 8).round());
    });

    test('unmasked pixels are byte-identical; deep mask is the result', () {
      const w = 96, h = 80;
      final source = noiseImage(w, h, seed: 3)
          .getBytes(order: img.ChannelOrder.rgb);
      final mask = rectMask(w, h, const FocusRect(24, 16, 40, 40));
      const crop = FocusRect(8, 0, 72, 72);
      final result = noiseImage(crop.width, crop.height, seed: 9)
          .getBytes(order: img.ChannelOrder.rgb);
      final out = FocusedInpaint.compositeRgb(
        sourceRgb: Uint8List.fromList(source),
        width: w,
        mask: mask,
        crop: crop,
        resultRgb: Uint8List.fromList(result),
      );
      for (var i = 0; i < w * h; i++) {
        if (mask[i] == 0) {
          for (var c = 0; c < 3; c++) {
            expect(out[i * 3 + c], source[i * 3 + c], reason: 'pixel $i');
          }
        }
      }
      // (44, 36) is 20 px inside the mask.
      final o = (36 * w + 44) * 3;
      final r = ((36 - crop.y) * crop.width + (44 - crop.x)) * 3;
      expect(out.sublist(o, o + 3), result.sublist(r, r + 3));
    });
  });

  test('remapCenter maps into the crop and clamps', () {
    const crop = FocusRect(100, 200, 400, 200);
    final inside = FocusedInpaint.remapCenter(
        NaiCoordinate(x: 0.3, y: 0.3), crop, 1000, 1000);
    expect(inside.x, closeTo(0.5, 1e-9));
    expect(inside.y, closeTo(0.5, 1e-9));
    final outside = FocusedInpaint.remapCenter(
        NaiCoordinate(x: 0.9, y: 0.05), crop, 1000, 1000);
    expect(outside.x, 1.0);
    expect(outside.y, 0.0);
  });

  group('pipeline', () {
    test('prepare + composite returns the full image, unmasked untouched',
        () async {
      const w = 640, h = 448;
      final source = noiseImage(w, h, seed: 5);
      final sourcePng = Uint8List.fromList(img.encodePng(source));
      final maskImage = img.Image(width: w, height: h, numChannels: 4);
      img.fillRect(maskImage,
          x1: 300, y1: 200, x2: 339, y2: 259,
          color: img.ColorRgba8(255, 255, 255, 255));
      final maskPng = Uint8List.fromList(img.encodePng(maskImage));

      final crop = (await FocusedInpaint.prepare(
        sourceBytes: sourcePng,
        maskPngBytes: maskPng,
        width: w,
        height: h,
        context: 64,
      ))!;
      expect(crop.genWidth % 64, 0);
      expect(crop.genHeight % 64, 0);
      expect(crop.genWidth * crop.genHeight, lessThanOrEqualTo(1024 * 1024));
      final sentSource = img.decodePng(base64Decode(crop.sourceBase64))!;
      final sentMask = img.decodePng(base64Decode(crop.maskBase64))!;
      expect([sentSource.width, sentSource.height],
          [crop.genWidth, crop.genHeight]);
      expect([sentMask.width, sentMask.height],
          [crop.genWidth, crop.genHeight]);

      // A fake NovelAI result: flat red, carrying a Comment chunk.
      final fake = img.Image(width: crop.genWidth, height: crop.genHeight);
      img.fill(fake, color: img.ColorRgb8(255, 0, 0));
      fake.textData = {'Comment': '{"prompt":"x"}'};
      final out = img.decodePng(await FocusedInpaint.composite(
          crop.job, Uint8List.fromList(img.encodePng(fake))))!;

      expect([out.width, out.height], [w, h]);
      expect(out.textData?['Comment'], '{"prompt":"x"}');
      final srcBytes = source.getBytes(order: img.ChannelOrder.rgb);
      final outBytes = out.getBytes(order: img.ChannelOrder.rgb);
      var changed = 0;
      for (var i = 0; i < w * h; i++) {
        final same = outBytes[i * 3] == srcBytes[i * 3] &&
            outBytes[i * 3 + 1] == srcBytes[i * 3 + 1] &&
            outBytes[i * 3 + 2] == srcBytes[i * 3 + 2];
        if (crop.job.mask[i] == 0) {
          expect(same, isTrue, reason: 'unmasked pixel $i changed');
        } else if (!same) {
          changed++;
        }
      }
      expect(changed, greaterThan(0));
      // Centre of the mask is fully the result.
      final p = out.getPixel(320, 230);
      expect([p.r, p.g, p.b], [255, 0, 0]);
    });

    test('request builder sends the crop when focused', () async {
      const w = 512, h = 512;
      final session = Img2ImgSession(
        sourceImageBytes:
            Uint8List.fromList(img.encodePng(noiseImage(w, h, seed: 2))),
        sourceWidth: w,
        sourceHeight: h,
        maskStrokes: const [
          MaskStroke(points: [Offset(0.5, 0.5)], radius: 0.03),
        ],
      );
      final focused = await Img2ImgRequestBuilder.build(
        session: session,
        targetWidth: w,
        targetHeight: h,
        focusedInpaint: true,
      );
      expect(focused.focusedInpaint, isNotNull);
      expect(focused.width * focused.height, greaterThan(w * h));
      expect(focused.maskBase64, isNotNull);

      final plain = await Img2ImgRequestBuilder.build(
        session: session,
        targetWidth: w,
        targetHeight: h,
      );
      expect(plain.focusedInpaint, isNull);
      expect([plain.width, plain.height], [w, h]);
    });

    test('metadata records the full size and moves the crop size aside',
        () async {
      const w = 512, h = 512;
      final session = Img2ImgSession(
        sourceImageBytes:
            Uint8List.fromList(img.encodePng(noiseImage(w, h, seed: 4))),
        sourceWidth: w,
        sourceHeight: h,
        maskStrokes: const [
          MaskStroke(points: [Offset(0.5, 0.5)], radius: 0.03),
        ],
      );
      final request = await Img2ImgRequestBuilder.build(
        session: session,
        targetWidth: w,
        targetHeight: h,
        focusedInpaint: true,
      );
      final job = request.focusedInpaint!;
      // What NovelAIService returns: the request's (crop) size.
      final sent = <String, dynamic>{
        'prompt': 'x',
        'width': request.width,
        'height': request.height,
        'seed': 1,
      };
      final meta = job.applyToMetadata(sent);
      expect(meta['width'], w);
      expect(meta['height'], h);
      expect(meta['prompt'], 'x');
      expect(meta['seed'], 1);
      final fi = meta['focused_inpaint'] as Map<String, dynamic>;
      expect(fi['gen_width'], request.width);
      expect(fi['gen_height'], request.height);
      expect(fi['crop'], job.crop.toJson());
      expect(fi.keys, unorderedEquals(['crop', 'gen_width', 'gen_height']));
      // The input map (NovelAI's view) is not mutated.
      expect(sent['width'], request.width);
    });

    test('the crop request keeps the Color Correct and strength settings',
        () async {
      const w = 512, h = 512;
      for (final cc in [true, false]) {
        final session = Img2ImgSession(
          sourceImageBytes:
              Uint8List.fromList(img.encodePng(noiseImage(w, h, seed: 3))),
          sourceWidth: w,
          sourceHeight: h,
          settings: Img2ImgSettings(strength: 0.5, colorCorrect: cc),
          maskStrokes: const [
            MaskStroke(points: [Offset(0.5, 0.5)], radius: 0.03),
          ],
        );
        final focused = await Img2ImgRequestBuilder.build(
          session: session,
          targetWidth: w,
          targetHeight: h,
          focusedInpaint: true,
        );
        expect(focused.focusedInpaint, isNotNull);
        expect(focused.colorCorrect, cc);
        expect(focused.strength, 0.5);
      }
    });
  });
}
