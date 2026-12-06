import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

class ReferenceImageProcessor {
  /// Target dimensions for director reference images.
  static const List<(int, int)> _targets = [
    (1024, 1536), // portrait
    (1536, 1024), // landscape
    (1472, 1472), // square
  ];

  /// Process a source image for use as a director reference.
  /// Picks the best target dimension, resizes maintaining aspect ratio,
  /// pads with black to exact target, encodes PNG, returns (processedBytes, base64).
  static Future<(Uint8List, String)> processImage(Uint8List sourceBytes) {
    return compute(_processInIsolate, sourceBytes);
  }

  /// Process a source image for both Precise Reference formats in one
  /// isolate hop: (V4.5 padded base64, V5 bucketed base64).
  static Future<(String, String)> processBoth(Uint8List sourceBytes) {
    return compute(_processBothInIsolate, sourceBytes);
  }

  /// NovelAI's 97 V5 Precise Reference buckets: for every height from 4096
  /// down to 1024 in steps of 64, the widest multiple of 64 within one
  /// megapixel — then the same buckets on their side. Mirrors the web
  /// client (via novelai-python's `_director_buckets`).
  static final List<(int, int)> v5Buckets = _buildV5Buckets();

  static List<(int, int)> _buildV5Buckets() {
    final portrait = <(int, int)>[
      for (var h = 4096; h >= 1024; h -= 64) ((1048576 ~/ (h * 64)) * 64, h),
    ];
    return [
      ...portrait,
      for (final (w, h) in portrait.sublist(0, portrait.length - 1).reversed)
        (h, w),
    ];
  }

  /// The V5 bucket closest to [width]×[height] by log aspect ratio.
  static (int, int) nearestV5Bucket(int width, int height) {
    final logAspect =
        math.log(math.max(width, 1) / math.max(height, 1));
    var best = v5Buckets.first;
    var bestDist = double.infinity;
    for (final b in v5Buckets) {
      final d = (logAspect - math.log(b.$1 / b.$2)).abs();
      if (d < bestDist) {
        bestDist = d;
        best = b;
      }
    }
    return best;
  }

  /// Process a source image for vibe transfer — resized to standard reference dims.
  static Future<(Uint8List, String)> processVibeImage(Uint8List sourceBytes) {
    return compute(_processInIsolate, sourceBytes);
  }
}

(String, String) _processBothInIsolate(Uint8List sourceBytes) {
  final decoded = img.decodeImage(sourceBytes);
  if (decoded == null) throw Exception('Failed to decode reference image');
  return (_padToCanvas(decoded).$2, base64Encode(bucketV5(decoded)));
}

/// V5: scale [decoded] to cover the nearest bucket, centre-crop to it, and
/// flatten onto black (RGB) so no alpha-channel metadata rides along.
@visibleForTesting
Uint8List bucketV5(img.Image decoded) {
  final (bw, bh) =
      ReferenceImageProcessor.nearestV5Bucket(decoded.width, decoded.height);
  final scale = math.max(bw / decoded.width, bh / decoded.height);
  final rw = math.max((decoded.width * scale).round(), bw);
  final rh = math.max((decoded.height * scale).round(), bh);
  final resized = img.copyResize(decoded,
      width: rw, height: rh, interpolation: img.Interpolation.cubic);
  final cropped = img.copyCrop(resized,
      x: (rw - bw) ~/ 2, y: (rh - bh) ~/ 2, width: bw, height: bh);
  final canvas = img.Image(width: bw, height: bh);
  img.fill(canvas, color: img.ColorRgb8(0, 0, 0));
  img.compositeImage(canvas, cropped);
  return Uint8List.fromList(img.encodePng(canvas));
}

(Uint8List, String) _processInIsolate(Uint8List sourceBytes) {
  final decoded = img.decodeImage(sourceBytes);
  if (decoded == null) throw Exception('Failed to decode reference image');
  return _padToCanvas(decoded);
}

(Uint8List, String) _padToCanvas(img.Image decoded) {
  final srcAspect = decoded.width / decoded.height;

  // Find best matching target by aspect ratio distance
  double bestDist = double.infinity;
  (int, int) bestTarget = ReferenceImageProcessor._targets[0];
  for (final t in ReferenceImageProcessor._targets) {
    final targetAspect = t.$1 / t.$2;
    final dist = (srcAspect - targetAspect).abs();
    if (dist < bestDist) {
      bestDist = dist;
      bestTarget = t;
    }
  }

  final targetW = bestTarget.$1;
  final targetH = bestTarget.$2;

  // Resize maintaining aspect ratio to fit within target
  final scaleW = targetW / decoded.width;
  final scaleH = targetH / decoded.height;
  final scale = scaleW < scaleH ? scaleW : scaleH;

  final resizedW = (decoded.width * scale).round();
  final resizedH = (decoded.height * scale).round();

  final resized = img.copyResize(decoded, width: resizedW, height: resizedH);

  // Create black canvas at exact target size and composite
  final canvas = img.Image(width: targetW, height: targetH);
  img.fill(canvas, color: img.ColorRgb8(0, 0, 0));

  final offsetX = (targetW - resizedW) ~/ 2;
  final offsetY = (targetH - resizedH) ~/ 2;
  img.compositeImage(canvas, resized, dstX: offsetX, dstY: offsetY);

  final pngBytes = Uint8List.fromList(img.encodePng(canvas));
  final b64 = base64Encode(pngBytes);
  return (pngBytes, b64);
}

