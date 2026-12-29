import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

/// Image extensions the app can read, for desktop dialogs and for manual
/// filtering when using FileType.any.
const _imageExtensions = ['png', 'jpg', 'jpeg', 'webp', 'bmp', 'gif'];

/// Stands in for [Platform.operatingSystem] in tests.
@visibleForTesting
String? debugPickerOs;

String get _os => debugPickerOs ?? Platform.operatingSystem;

bool _isAndroid() => !kIsWeb && _os == 'android';

bool _isDesktop() => !kIsWeb && const {'windows', 'linux', 'macos'}.contains(_os);

bool _hasExtension(PlatformFile file, List<String> extensions) {
  final path = file.path?.toLowerCase();
  return path != null &&
      extensions.any((e) => path.endsWith('.${e.toLowerCase()}'));
}

/// Picks image files using the platform media picker.
///
/// By default uses [FileType.image] so Android shows the gallery picker.
/// Set [useFileBrowser] to true to use [FileType.any] instead, which opens
/// the document browser showing all apps (ZArchiver, FStop, etc.) but with
/// a less image-friendly UI. Results are filtered by image extension.
Future<FilePickerResult?> pickImageFiles({
  bool allowMultiple = false,
  bool withData = false,
  bool useFileBrowser = false,
}) async {
  // Web has no file paths: the picked bytes are only available when the
  // picker is asked to load them, so force it there.
  final effectiveWithData = kIsWeb || withData;
  if (useFileBrowser && _isAndroid()) {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: allowMultiple,
      withData: effectiveWithData,
      compressionQuality: 0,
    );
    if (result == null) return null;
    final filtered =
        result.files.where((f) => _hasExtension(f, _imageExtensions)).toList();
    return filtered.isEmpty ? null : FilePickerResult(filtered);
  }
  // file_picker's own desktop image filter (Windows, Linux and macOS alike)
  // is bmp/gif/jpeg/jpg/png, which hides .webp files: pass our list instead.
  final desktop = _isDesktop();
  return FilePicker.platform.pickFiles(
    type: desktop ? FileType.custom : FileType.image,
    allowedExtensions: desktop ? _imageExtensions : null,
    allowMultiple: allowMultiple,
    withData: effectiveWithData,
    // file_picker 8.x defaults compressionQuality to 30, which forces a
    // JPEG re-encode on Android for image/* MIME and destroys PNG metadata
    // chunks (NovelAI Comment, etc.). Disable to preserve original bytes.
    compressionQuality: 0,
  );
}

/// Reads the bytes of a picked file, whichever way the platform delivered
/// them: in-memory `bytes` (web, or `withData: true`) or a filesystem path.
/// Returns null when neither is available.
Future<Uint8List?> readPickedFileBytes(PlatformFile file) async {
  if (file.bytes != null) return file.bytes;
  final path = file.path;
  if (path == null) return null;
  return File(path).readAsBytes();
}

/// Picks files with custom extensions, using [FileType.any] on Android
/// (where [FileType.custom] can fail) with manual extension filtering.
///
/// Null means nothing usable was picked. When that is because every picked
/// file had the wrong extension, [onRejected] is told which files they were,
/// so the caller can say so instead of doing nothing.
///
/// Leave [withData] off for files that can be large: Android reads the whole
/// file onto the Java heap for it, and running out there kills the app.
/// [onFileLoading] reports when Android starts and stops copying the picked
/// file into the app's cache.
Future<FilePickerResult?> pickCustomFiles({
  required List<String> allowedExtensions,
  bool allowMultiple = false,
  bool withData = false,
  void Function(List<PlatformFile> files)? onRejected,
  void Function(FilePickerStatus status)? onFileLoading,
}) async {
  final android = _isAndroid();
  final result = await FilePicker.platform.pickFiles(
    type: android ? FileType.any : FileType.custom,
    allowedExtensions: android ? null : allowedExtensions,
    allowMultiple: allowMultiple,
    withData: kIsWeb || withData,
    onFileLoading: onFileLoading,
  );
  if (result == null || !android) return result;

  final filtered =
      result.files.where((f) => _hasExtension(f, allowedExtensions)).toList();
  if (filtered.isEmpty) {
    if (result.files.isNotEmpty) onRejected?.call(result.files);
    return null;
  }
  return FilePickerResult(filtered);
}
