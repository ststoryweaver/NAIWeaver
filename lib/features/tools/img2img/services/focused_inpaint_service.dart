import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../../generation/models/nai_character.dart';

/// Focused Inpaint (issue #22): inpaint a crop around the mask at ~1 MP, then
/// paste the masked area back into the full image.
///
/// NovelAI's site does this client-side with no special API field (see
/// docs/FOCUSED_INPAINT.md). The differences from the site are deliberate:
/// the region is derived from the mask instead of drawn, the crop is grown to
/// the generation aspect ratio instead of stretched, and the composite is
/// feathered inside the mask so nothing outside it changes.
///
/// Everything here is pure Dart; the image work runs in an isolate via
/// [compute], like the rest of the img2img pipeline.

/// An integer rectangle in image pixels.
@immutable
class FocusRect {
  final int x;
  final int y;
  final int width;
  final int height;

  const FocusRect(this.x, this.y, this.width, this.height);

  int get right => x + width;
  int get bottom => y + height;
  int get area => width * height;

  Map<String, int> toJson() =>
      {'x': x, 'y': y, 'width': width, 'height': height};

  @override
  bool operator ==(Object other) =>
      other is FocusRect &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(x, y, width, height);

  @override
  String toString() => 'FocusRect($x, $y, ${width}x$height)';
}

/// The crop to send and the size to generate it at.
@immutable
class FocusedInpaintPlan {
  final FocusRect crop;
  final int genWidth;
  final int genHeight;

  const FocusedInpaintPlan(this.crop, this.genWidth, this.genHeight);
}

/// What is needed after the request to rebuild the full image.
class FocusedInpaintJob {
  final int width;
  final int height;

  /// The full source at [width] x [height], RGB, 3 bytes per pixel.
  final Uint8List sourceRgb;

  /// The masked area at [width] x [height], 1 byte per pixel (0 or 1),
  /// quantized to the 8 px mask grid.
  final Uint8List mask;
  final FocusRect crop;

  const FocusedInpaintJob({
    required this.width,
    required this.height,
    required this.sourceRgb,
    required this.mask,
    required this.crop,
  });

  /// The saved image's app record for a focused inpaint.
  ///
  /// [metadata] describes the request that was sent, so its `width`/`height`
  /// are the crop's generation size. The saved image is the composited full
  /// picture, so the record's `width`/`height` become the full output size
  /// (what the gallery's Resolution chip, "Prompt" import and drag-and-drop
  /// read), and the generation size moves into `focused_inpaint` next to the
  /// crop rectangle. Only the app's own record is changed: NovelAI's Comment
  /// chunk, carried over by [FocusedInpaint.composite], stays as it was.
  Map<String, dynamic> applyToMetadata(Map<String, dynamic> metadata) => {
        ...metadata,
        'width': width,
        'height': height,
        'focused_inpaint': {
          'crop': crop.toJson(),
          if (metadata['width'] != null) 'gen_width': metadata['width'],
          if (metadata['height'] != null) 'gen_height': metadata['height'],
        },
      };
}

/// The request inputs for a focused inpaint, plus the job to finish it.
class FocusedInpaintCrop {
  final int genWidth;
  final int genHeight;
  final String sourceBase64;
  final String maskBase64;
  final FocusedInpaintJob job;

  const FocusedInpaintCrop({
    required this.genWidth,
    required this.genHeight,
    required this.sourceBase64,
    required this.maskBase64,
    required this.job,
  });
}

class FocusedInpaint {
  FocusedInpaint._();

  /// Context margin around the mask, in output pixels. NovelAI's slider is
  /// 32..96 inside a drawn rectangle; ours is measured outwards from the mask
  /// bounds, so it runs further.
  static const int contextMin = 32;
  static const int contextMax = 256;
  static const int contextStep = 8;
  static const int contextDefault = 64;

  /// NovelAI's mask grid (one latent cell).
  static const int maskCell = 8;

  /// Generation size rules: multiples of 64, sides 64..2048, about 1 MP.
  static const int sizeMultiple = 64;
  static const int maxSide = 2048;
  static const int generationPixels = 1024 * 1024;

  /// Width of the feather ramp inside the mask, in output pixels.
  static const int featherPx = 8;

  static int normalizeContext(num value) {
    final snapped = (value / contextStep).round() * contextStep;
    return snapped.clamp(contextMin, contextMax);
  }

  // ---------------------------------------------------------------- math --

  /// Quantizes [mask] (one byte per pixel, nonzero = masked) to [cell] x
  /// [cell] blocks: a block is masked if any pixel in it is. Returns 0/1.
  static Uint8List quantizeToGrid(Uint8List mask, int width, int height,
      {int cell = maskCell}) {
    final out = Uint8List(width * height);
    for (var by = 0; by < height; by += cell) {
      final y1 = math.min(height, by + cell);
      for (var bx = 0; bx < width; bx += cell) {
        final x1 = math.min(width, bx + cell);
        var any = false;
        for (var y = by; y < y1 && !any; y++) {
          final row = y * width;
          for (var x = bx; x < x1; x++) {
            if (mask[row + x] != 0) {
              any = true;
              break;
            }
          }
        }
        if (!any) continue;
        for (var y = by; y < y1; y++) {
          out.fillRange(y * width + bx, y * width + x1, 1);
        }
      }
    }
    return out;
  }

  /// Bounding box of the nonzero pixels of [mask], or null if it is empty.
  static FocusRect? maskBounds(Uint8List mask, int width, int height) {
    var minX = width, minY = height, maxX = -1, maxY = -1;
    for (var y = 0; y < height; y++) {
      final row = y * width;
      for (var x = 0; x < width; x++) {
        if (mask[row + x] == 0) continue;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
    if (maxX < 0) return null;
    return FocusRect(minX, minY, maxX - minX + 1, maxY - minY + 1);
  }

  /// [r] grown by [margin] on every side, clipped to the image.
  static FocusRect expandAndClamp(
      FocusRect r, int margin, int imageWidth, int imageHeight) {
    final left = math.max(0, r.x - margin);
    final top = math.max(0, r.y - margin);
    final right = math.min(imageWidth, r.right + margin);
    final bottom = math.min(imageHeight, r.bottom + margin);
    return FocusRect(left, top, right - left, bottom - top);
  }

  /// Generation size for a crop of [width] x [height]: scaled to about
  /// [generationPixels], each side floored to a multiple of 64 and kept in
  /// 64..2048 — NovelAI's rule (see docs/FOCUSED_INPAINT.md).
  static (int, int) generationSize(int width, int height) {
    final scale = math.sqrt(generationPixels / (width * height));
    int side(int value) {
      final snapped = (value * scale) ~/ sizeMultiple * sizeMultiple;
      return snapped.clamp(sizeMultiple, maxSide);
    }

    return (side(width), side(height));
  }

  /// Grows [r] along its short axis so its aspect ratio matches
  /// [aspectWidth] : [aspectHeight], keeping it centred and inside the
  /// image. It never shrinks; if the image is too small on that axis the crop
  /// takes the image's whole extent and keeps a slight mismatch.
  static FocusRect growToAspect(FocusRect r, int aspectWidth, int aspectHeight,
      int imageWidth, int imageHeight) {
    final target = aspectWidth / aspectHeight;
    var w = r.width;
    var h = r.height;
    if (w / h < target) {
      w = math.min(imageWidth, (h * target).round());
    } else {
      h = math.min(imageHeight, (w / target).round());
    }
    w = math.max(w, r.width);
    h = math.max(h, r.height);
    int place(int start, int size, int oldSize, int limit) {
      final centred = start - ((size - oldSize) / 2).round();
      return centred.clamp(0, limit - size);
    }

    return FocusRect(
      place(r.x, w, r.width, imageWidth),
      place(r.y, h, r.height, imageHeight),
      w,
      h,
    );
  }

  /// The crop and generation size for [mask] (one byte per pixel at
  /// [width] x [height]), or null if the mask is empty.
  static FocusedInpaintPlan? plan(
      Uint8List mask, int width, int height, int context) {
    final bounds = maskBounds(mask, width, height);
    if (bounds == null) return null;
    final margin = normalizeContext(context);
    var crop = expandAndClamp(bounds, margin, width, height);
    final (w0, h0) = generationSize(crop.width, crop.height);
    crop = growToAspect(crop, w0, h0, width, height);
    final (w1, h1) = generationSize(crop.width, crop.height);
    return FocusedInpaintPlan(crop, w1, h1);
  }

  /// A character centre (0..1 of the full image) as a centre in [crop],
  /// clamped to 0..1, as NovelAI's site does for focused inpaint.
  static NaiCoordinate remapCenter(
      NaiCoordinate center, FocusRect crop, int width, int height) {
    final x = (center.x * width - crop.x) / crop.width;
    final y = (center.y * height - crop.y) / crop.height;
    return NaiCoordinate(x: x.clamp(0.0, 1.0), y: y.clamp(0.0, 1.0));
  }

  /// The request mask at the generation size, one byte per pixel (0/1): a
  /// generation cell is masked if any crop pixel under it is, so a thin
  /// stroke is never lost when the crop is scaled down.
  static Uint8List cropMaskForGeneration(Uint8List mask, int width,
      FocusRect crop, int genWidth, int genHeight) {
    // Summed-area table of the crop's mask, for O(1) "any pixel in box".
    final cw = crop.width, ch = crop.height;
    final sat = Int32List((cw + 1) * (ch + 1));
    for (var y = 0; y < ch; y++) {
      var rowSum = 0;
      final src = (crop.y + y) * width + crop.x;
      for (var x = 0; x < cw; x++) {
        rowSum += mask[src + x] != 0 ? 1 : 0;
        sat[(y + 1) * (cw + 1) + x + 1] = sat[y * (cw + 1) + x + 1] + rowSum;
      }
    }
    bool anyIn(int x0, int y0, int x1, int y1) {
      final s = sat[y1 * (cw + 1) + x1] -
          sat[y0 * (cw + 1) + x1] -
          sat[y1 * (cw + 1) + x0] +
          sat[y0 * (cw + 1) + x0];
      return s > 0;
    }

    final out = Uint8List(genWidth * genHeight);
    for (var gy = 0; gy < genHeight; gy += maskCell) {
      final gy1 = math.min(genHeight, gy + maskCell);
      final y0 = (gy * ch / genHeight).floor();
      final y1 = math.max(y0 + 1, (gy1 * ch / genHeight).ceil()).clamp(0, ch);
      for (var gx = 0; gx < genWidth; gx += maskCell) {
        final gx1 = math.min(genWidth, gx + maskCell);
        final x0 = (gx * cw / genWidth).floor();
        final x1 =
            math.max(x0 + 1, (gx1 * cw / genWidth).ceil()).clamp(0, cw);
        if (!anyIn(x0, y0, x1, y1)) continue;
        for (var y = gy; y < gy1; y++) {
          out.fillRange(y * genWidth + gx, y * genWidth + gx1, 1);
        }
      }
    }
    return out;
  }

  /// How much of the result to keep (0..255) for each pixel of [crop]: 0
  /// outside the mask, ramping up over [feather] px inside it. Pixels beyond
  /// the crop count as masked, so a mask that reaches the image edge (the
  /// only way it can reach the crop edge) is not faded there.
  static Uint8List featherAlpha(Uint8List mask, int width, FocusRect crop,
      {int feather = featherPx}) {
    final cw = crop.width, ch = crop.height;
    const inf = 1 << 20;
    final d = Int32List(cw * ch);
    for (var y = 0; y < ch; y++) {
      final src = (crop.y + y) * width + crop.x;
      for (var x = 0; x < cw; x++) {
        d[y * cw + x] = mask[src + x] != 0 ? inf : 0;
      }
    }
    // Two-pass chessboard distance to the nearest unmasked pixel.
    for (var y = 0; y < ch; y++) {
      for (var x = 0; x < cw; x++) {
        final i = y * cw + x;
        var v = d[i];
        if (v == 0) continue;
        if (x > 0) v = math.min(v, d[i - 1] + 1);
        if (y > 0) {
          v = math.min(v, d[i - cw] + 1);
          if (x > 0) v = math.min(v, d[i - cw - 1] + 1);
          if (x < cw - 1) v = math.min(v, d[i - cw + 1] + 1);
        }
        d[i] = v;
      }
    }
    for (var y = ch - 1; y >= 0; y--) {
      for (var x = cw - 1; x >= 0; x--) {
        final i = y * cw + x;
        var v = d[i];
        if (v == 0) continue;
        if (x < cw - 1) v = math.min(v, d[i + 1] + 1);
        if (y < ch - 1) {
          v = math.min(v, d[i + cw] + 1);
          if (x < cw - 1) v = math.min(v, d[i + cw + 1] + 1);
          if (x > 0) v = math.min(v, d[i + cw - 1] + 1);
        }
        d[i] = v;
      }
    }
    final alpha = Uint8List(cw * ch);
    for (var i = 0; i < alpha.length; i++) {
      final v = d[i];
      alpha[i] = v >= feather ? 255 : (255 * v / feather).round();
    }
    return alpha;
  }

  /// Blends [resultRgb] (the crop's result, already at the crop's size) into
  /// a copy of [sourceRgb] through [featherAlpha]. Pixels outside the mask are
  /// copied from the source unchanged.
  static Uint8List compositeRgb({
    required Uint8List sourceRgb,
    required int width,
    required Uint8List mask,
    required FocusRect crop,
    required Uint8List resultRgb,
  }) {
    final out = Uint8List.fromList(sourceRgb);
    final alpha = featherAlpha(mask, width, crop);
    for (var y = 0; y < crop.height; y++) {
      for (var x = 0; x < crop.width; x++) {
        final a = alpha[y * crop.width + x];
        if (a == 0) continue;
        final o = ((crop.y + y) * width + crop.x + x) * 3;
        final r = (y * crop.width + x) * 3;
        for (var c = 0; c < 3; c++) {
          out[o + c] =
              (out[o + c] * (255 - a) + resultRgb[r + c] * a + 127) ~/ 255;
        }
      }
    }
    return out;
  }

  // ------------------------------------------------------- image pipeline --

  /// Decodes the source and mask, plans the crop and encodes the request
  /// images. Returns null when the mask is empty. Runs in an isolate.
  static Future<FocusedInpaintCrop?> prepare({
    required Uint8List sourceBytes,
    required Uint8List maskPngBytes,
    required int width,
    required int height,
    required int context,
  }) {
    return compute(
      _prepareInIsolate,
      _PrepareParams(sourceBytes, maskPngBytes, width, height, context),
    );
  }

  /// Rebuilds the full image from the crop's result. Keeps NovelAI's PNG
  /// text chunks from [resultBytes]. Runs in an isolate.
  static Future<Uint8List> composite(
      FocusedInpaintJob job, Uint8List resultBytes) {
    return compute(_compositeInIsolate, _CompositeParams(job, resultBytes));
  }

  /// The full source at [width] x [height] as RGB bytes — the exact pixels
  /// the composite starts from.
  static Uint8List sourceToRgb(Uint8List bytes, int width, int height) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw Exception('Failed to decode source image');
    final sized = decoded.width == width && decoded.height == height
        ? decoded
        : img.copyResize(decoded, width: width, height: height);
    return _rgbBytes(sized);
  }

  /// A mask PNG as one byte per pixel at [width] x [height], quantized to
  /// the 8 px grid. White (and opaque, if it has alpha) is masked.
  static Uint8List maskFromPng(Uint8List png, int width, int height) {
    final decoded = img.decodeImage(png);
    if (decoded == null) throw Exception('Failed to decode mask image');
    final sized = decoded.width == width && decoded.height == height
        ? decoded
        : img.copyResize(decoded,
            width: width,
            height: height,
            interpolation: img.Interpolation.nearest);
    final out = Uint8List(width * height);
    for (final p in sized) {
      if (p.rNormalized > 0.5 && p.aNormalized > 0.5) {
        out[p.y * width + p.x] = 1;
      }
    }
    return quantizeToGrid(out, width, height);
  }
}

Uint8List _rgbBytes(img.Image image) {
  final rgb = image.numChannels == 3 && image.format == img.Format.uint8
      ? image
      : image.convert(numChannels: 3, format: img.Format.uint8);
  return Uint8List.fromList(rgb.getBytes(order: img.ChannelOrder.rgb));
}

img.Image _rgbImage(Uint8List rgb, int width, int height) => img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgb.buffer,
      numChannels: 3,
      order: img.ChannelOrder.rgb,
    );

class _PrepareParams {
  final Uint8List sourceBytes;
  final Uint8List maskPngBytes;
  final int width;
  final int height;
  final int context;

  _PrepareParams(this.sourceBytes, this.maskPngBytes, this.width, this.height,
      this.context);
}

FocusedInpaintCrop? _prepareInIsolate(_PrepareParams p) {
  final mask = FocusedInpaint.maskFromPng(p.maskPngBytes, p.width, p.height);
  final plan = FocusedInpaint.plan(mask, p.width, p.height, p.context);
  if (plan == null) return null;
  final sourceRgb = FocusedInpaint.sourceToRgb(p.sourceBytes, p.width, p.height);
  final crop = plan.crop;

  final cropped = img.copyCrop(_rgbImage(sourceRgb, p.width, p.height),
      x: crop.x, y: crop.y, width: crop.width, height: crop.height);
  final scaled = img.copyResize(cropped,
      width: plan.genWidth,
      height: plan.genHeight,
      interpolation: img.Interpolation.cubic);

  final genMask = FocusedInpaint.cropMaskForGeneration(
      mask, p.width, crop, plan.genWidth, plan.genHeight);
  // Same encoding as MaskEncoder: opaque white on transparent black.
  final maskImage =
      img.Image(width: plan.genWidth, height: plan.genHeight, numChannels: 4);
  for (final px in maskImage) {
    if (genMask[px.y * plan.genWidth + px.x] != 0) {
      px.setRgba(255, 255, 255, 255);
    }
  }

  return FocusedInpaintCrop(
    genWidth: plan.genWidth,
    genHeight: plan.genHeight,
    sourceBase64: base64Encode(img.encodePng(scaled)),
    maskBase64: base64Encode(img.encodePng(maskImage)),
    job: FocusedInpaintJob(
      width: p.width,
      height: p.height,
      sourceRgb: sourceRgb,
      mask: mask,
      crop: crop,
    ),
  );
}

class _CompositeParams {
  final FocusedInpaintJob job;
  final Uint8List resultBytes;

  _CompositeParams(this.job, this.resultBytes);
}

Uint8List _compositeInIsolate(_CompositeParams p) {
  final job = p.job;
  final result = img.decodeImage(p.resultBytes);
  if (result == null) throw Exception('Failed to decode inpaint result');
  final crop = job.crop;
  final sized = result.width == crop.width && result.height == crop.height
      ? result
      : img.copyResize(result,
          width: crop.width,
          height: crop.height,
          interpolation: img.Interpolation.cubic);
  final out = FocusedInpaint.compositeRgb(
    sourceRgb: job.sourceRgb,
    width: job.width,
    mask: job.mask,
    crop: crop,
    resultRgb: _rgbBytes(sized),
  );
  final image = _rgbImage(out, job.width, job.height);
  // Carry NovelAI's own chunks (Comment etc.) over; the PNG encoder only
  // writes Latin-1 tEXt, and the save path re-adds the app's record anyway.
  final text = result.textData;
  if (text != null) {
    final latin = <String, String>{
      for (final e in text.entries)
        if (e.value.codeUnits.every((c) => c <= 0xFF)) e.key: e.value,
    };
    if (latin.isNotEmpty) image.textData = latin;
  }
  return Uint8List.fromList(img.encodePng(image));
}
