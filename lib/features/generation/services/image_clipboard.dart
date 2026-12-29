import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:super_clipboard/super_clipboard.dart';

/// The parts of the system clipboard that Flutter's own `Clipboard` can't
/// read. Behind an interface because the real one needs a native library.
abstract class ImageClipboard {
  /// Replaced in tests.
  static ImageClipboard instance = SystemImageClipboard();

  /// Paths of copied files, empty when there are none.
  Future<List<String>> filePaths();

  /// A copied picture (a browser's "Copy image", a screenshot), encoded.
  Future<Uint8List?> picture();
}

class SystemImageClipboard implements ImageClipboard {
  /// The app that owns the clipboard may never answer.
  static const _timeout = Duration(seconds: 10);

  /// PNG first: Windows and macOS offer their native bitmaps as PNG.
  static const _formats = [
    Formats.png,
    Formats.webp,
    Formats.jpeg,
    Formats.gif,
    Formats.bmp,
  ];

  @override
  Future<List<String>> filePaths() async {
    try {
      final reader = await SystemClipboard.instance?.read();
      if (reader == null) return const [];
      final paths = <String>[];
      for (final item in reader.items) {
        if (!item.canProvide(Formats.fileUri)) continue;
        final uri = await item.readValue(Formats.fileUri).timeout(_timeout);
        if (uri != null && uri.isScheme('file')) paths.add(uri.toFilePath());
      }
      return paths;
    } catch (e) {
      debugPrint('ImageClipboard: could not read copied files: $e');
      return const [];
    }
  }

  @override
  Future<Uint8List?> picture() async {
    try {
      final reader = await SystemClipboard.instance?.read();
      if (reader == null) return null;
      for (final format in _formats) {
        if (!reader.canProvide(format)) continue;
        final bytes = await _read(reader, format).timeout(_timeout);
        if (bytes != null && bytes.isNotEmpty) return bytes;
      }
    } catch (e) {
      debugPrint('ImageClipboard: could not read a picture: $e');
    }
    return null;
  }

  Future<Uint8List?> _read(ClipboardReader reader, FileFormat format) {
    final done = Completer<Uint8List?>();
    void finish(Uint8List? bytes) {
      if (!done.isCompleted) done.complete(bytes);
    }

    final progress = reader.getFile(format, (file) async {
      try {
        finish(await file.readAll());
      } catch (_) {
        finish(null);
      }
    }, onError: (_) => finish(null));
    if (progress == null) finish(null);
    return done.future;
  }
}
