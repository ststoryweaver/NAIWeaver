import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../../../core/utils/fixed_settings_metadata.dart';
import '../../../core/utils/image_format.dart';
import '../../../core/utils/image_utils.dart';

/// Something dropped on the app or pasted into it, not read yet.
class IncomingFile {
  final String name;
  final String? path;
  final Uint8List? bytes;

  IncomingFile.file(String this.path) : name = p.basename(path), bytes = null;

  /// A picture that is not a file, e.g. a copied bitmap.
  const IncomingFile.memory(Uint8List this.bytes, {required this.name})
    : path = null;
}

/// Why an [IncomingFile] can't be used.
enum IncomingProblem { notImage, damaged, tooLarge, unreadable }

/// An image that is known to decode.
class IncomingImage {
  final String name;

  /// The file as it was, never re-encoded: its metadata is still in there.
  final Uint8List bytes;
  final ImageFormat format;
  final int width;
  final int height;

  /// Small PNG for the menu.
  final Uint8List thumbnail;

  /// What [extractMetadata] found, or null.
  final Map<String, String>? metadata;

  /// Not from a file, so any settings were probably lost on the way.
  final bool isPasted;

  const IncomingImage({
    required this.name,
    required this.bytes,
    required this.format,
    required this.width,
    required this.height,
    required this.thumbnail,
    this.metadata,
    this.isPasted = false,
  });

  /// Prompt and negative recorded in the image, for the img2img editor. The
  /// base prompt is preferred: img2img applies the active style again, so the
  /// styled one would get it twice.
  ({String? prompt, String? negative}) get recordedPrompt {
    final comment = metadata?['Comment'];
    final json = comment == null ? null : parseCommentJson(comment);
    if (json == null) return (prompt: null, negative: null);
    String? text(Object? v) => v is String ? v : null;
    return (
      prompt: text(json['original_prompt']) ?? text(json['prompt']),
      negative: text(importedNegative(json, source: metadata!['Source'])),
    );
  }
}

/// Exactly one of [image] and [problem] is set.
typedef IncomingResult = ({
  String name,
  IncomingImage? image,
  IncomingProblem? problem,
});

/// Reads and classifies dropped or pasted files. What a file is gets decided
/// by its content, never by its extension.
class IncomingImageService {
  static const int maxFiles = 16;
  static const int maxMegabytes = 100;

  /// Decoding takes four bytes per pixel, in here and again in every tool.
  static const int maxMegapixels = 64;

  const IncomingImageService();

  Future<IncomingResult> read(IncomingFile file) async {
    IncomingResult fail(IncomingProblem problem) =>
        (name: file.name, image: null, problem: problem);

    final Uint8List bytes;
    try {
      final path = file.path;
      if (path == null) {
        bytes = file.bytes!;
      } else {
        final type = await FileSystemEntity.type(path);
        if (type == FileSystemEntityType.directory) {
          return fail(IncomingProblem.notImage);
        }
        // Look before loading: a dropped video can be gigabytes.
        final source = File(path);
        final length = await source.length();
        final head = await source
            .openRead(0, math.min(length, 16))
            .fold(<int>[], (a, b) => a..addAll(b));
        if (ImageFormat.detect(head) == ImageFormat.unknown) {
          return fail(IncomingProblem.notImage);
        }
        if (length > maxMegabytes * 1024 * 1024) {
          return fail(IncomingProblem.tooLarge);
        }
        bytes = await source.readAsBytes();
      }
    } catch (e) {
      debugPrint('IncomingImageService: could not read ${file.name}: $e');
      return fail(IncomingProblem.unreadable);
    }
    if (bytes.length > maxMegabytes * 1024 * 1024) {
      return fail(IncomingProblem.tooLarge);
    }

    try {
      final found = await compute(_inspect, bytes);
      if (found.problem != null) return fail(found.problem!);
      return (
        name: file.name,
        problem: null,
        image: IncomingImage(
          name: file.name,
          bytes: bytes,
          format: found.format,
          width: found.width,
          height: found.height,
          thumbnail: found.thumbnail!,
          metadata: found.metadata,
          isPasted: file.path == null,
        ),
      );
    } catch (e) {
      debugPrint('IncomingImageService: could not decode ${file.name}: $e');
      return fail(IncomingProblem.damaged);
    }
  }
}

typedef _Inspection = ({
  IncomingProblem? problem,
  ImageFormat format,
  int width,
  int height,
  Uint8List? thumbnail,
  Map<String, String>? metadata,
});

/// Runs in an isolate. Decodes the whole picture once: the tools behind the
/// menu do nothing at all with one that does not decode.
_Inspection _inspect(Uint8List bytes) {
  final format = ImageFormat.detect(bytes);
  _Inspection fail(IncomingProblem problem) => (
    problem: problem,
    format: format,
    width: 0,
    height: 0,
    thumbnail: null,
    metadata: null,
  );
  if (format == ImageFormat.unknown) return fail(IncomingProblem.notImage);

  try {
    final decoder = img.findDecoderForData(bytes);
    final info = decoder?.startDecode(bytes);
    if (decoder == null || info == null || info.width < 1 || info.height < 1) {
      return fail(IncomingProblem.damaged);
    }
    // The size comes from the header, before any pixel memory is taken. The
    // tools decode every frame of an animation, so all of them count.
    final pixels = info.width * info.height * math.max(1, info.numFrames);
    if (pixels > IncomingImageService.maxMegapixels * 1000000) {
      return fail(IncomingProblem.tooLarge);
    }
    final decoded = decoder.decode(bytes, frame: 0);
    if (decoded == null) return fail(IncomingProblem.damaged);

    const side = 256;
    final upright = img.bakeOrientation(decoded);
    final longest = math.max(upright.width, upright.height);
    final thumbnail = longest <= side
        ? upright
        : img.copyResize(
            upright,
            width: math.max(1, upright.width * side ~/ longest),
            height: math.max(1, upright.height * side ~/ longest),
            interpolation: img.Interpolation.average,
          );
    thumbnail.textData = null;

    return (
      problem: null,
      format: format,
      width: decoded.width,
      height: decoded.height,
      thumbnail: img.encodePng(thumbnail),
      metadata: _usefulMetadata(bytes, format),
    );
  } catch (_) {
    // package:image throws all sorts of things on broken data.
    return fail(IncomingProblem.damaged);
  }
}

Map<String, String>? _usefulMetadata(Uint8List bytes, ImageFormat format) {
  final Map<String, String>? metadata;
  try {
    metadata = extractMetadata(bytes);
  } catch (_) {
    return null;
  }
  if (metadata == null || format == ImageFormat.png) return metadata;
  // Cameras fill in the EXIF description and comment as well, and that is not
  // a prompt. Only a NovelAI record counts here.
  final comment = metadata['Comment'];
  return comment != null && parseCommentJson(comment) != null ? metadata : null;
}
