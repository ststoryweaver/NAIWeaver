import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;

import '../utils/image_utils.dart';
import '../utils/unique_file_path.dart';
import 'saf_export_service.dart';

/// Shared by every image export (main screen, auto-export, gallery): applies
/// "Strip Metadata on Export" and writes without replacing another file.

/// The bytes to export for [bytes]: unchanged when [strip] is off, otherwise a
/// metadata-free PNG made off the UI isolate. Throws
/// [MetadataStripException] rather than ever returning unstripped bytes.
Future<Uint8List> prepareExportBytes(Uint8List bytes,
        {required bool strip}) async =>
    strip ? await compute(stripMetadataStrict, bytes) : bytes;

/// Extension (no dot) for an export of [sourcePath]. Stripped exports are
/// always PNG, whatever the source was.
String exportExtension(String sourcePath, {required bool strip}) {
  final ext = p.extension(sourcePath).replaceFirst('.', '');
  return strip && ext.toLowerCase() != 'png' ? 'png' : ext;
}

/// Writes [bytes] as `<baseName>.<extension>` in [dir], or under the next free
/// `_(2)`, `_(3)`, … name when that is taken by a different image. A file that
/// already holds exactly these bytes is kept and no duplicate is written.
/// Returns the path that holds the image.
Future<String> writeExportFile(
    String dir, String baseName, String extension, Uint8List bytes) async {
  await Directory(dir).create(recursive: true);
  for (var attempt = 0;; attempt++) {
    var reused = false;
    final path = await uniqueFilePath(dir, baseName, extension,
        reuse: (file) async => reused = await _hasBytes(file, bytes));
    if (reused) return path;
    final file = File(path);
    try {
      // Claims the name, so an export running at the same time can't take it.
      await file.create(exclusive: true);
    } on PathExistsException {
      if (attempt >= 3) rethrow;
      continue;
    }
    try {
      await file.writeAsBytes(bytes);
    } catch (_) {
      try {
        await file.delete();
      } catch (_) {}
      rethrow;
    }
    return path;
  }
}

/// [writeExportFile] for a PNG going to a plain folder or a SAF tree.
Future<void> writePngExport(
    String dir, String baseName, Uint8List bytes) async {
  if (SafExportService.isSafUri(dir)) {
    await SafExportService.instance.writePng(dir, baseName, bytes);
  } else {
    await writeExportFile(dir, baseName, 'png', bytes);
  }
}

/// Exports the library file [source] into [dir] (plain or SAF), keeping its
/// name. [source] itself is only read, even when [dir] is its own folder.
Future<void> exportLibraryFile(File source, String dir,
    {required bool strip}) async {
  final bytes =
      await prepareExportBytes(await source.readAsBytes(), strip: strip);
  final base = p.basenameWithoutExtension(source.path);
  if (SafExportService.isSafUri(dir)) {
    await SafExportService.instance.writePng(dir, base, bytes);
  } else {
    await writeExportFile(
        dir, base, exportExtension(source.path, strip: strip), bytes);
  }
}

/// Writes [bytes] to [pickedPath], which the user chose (and confirmed
/// replacing) in a save dialog. When that is the library original being
/// exported ([isOriginal]), the export goes next to it under a free name.
/// Returns the path that holds the image.
Future<String> writePickedExport(String pickedPath, Uint8List bytes,
    {required bool isOriginal}) async {
  if (isOriginal) {
    return writeExportFile(
        p.dirname(pickedPath),
        p.basenameWithoutExtension(pickedPath),
        p.extension(pickedPath),
        bytes);
  }
  await File(pickedPath).writeAsBytes(bytes);
  return pickedPath;
}

/// Thrown by [requireGalleryAccess] when the user refused it.
class GalleryAccessException implements Exception {
  const GalleryAccessException();
  @override
  String toString() => 'no permission to add to the device gallery';
}

/// Asks for access to the device gallery if needed. Throws
/// [GalleryAccessException] when it is refused.
Future<void> requireGalleryAccess() async {
  if (await Gal.hasAccess()) return;
  if (!await Gal.requestAccess()) throw const GalleryAccessException();
}

/// Whether two paths are the same existing file or folder, seen through
/// symlinks and letter case.
Future<bool> isSamePath(String a, String b) async {
  if (p.equals(a, b)) return true;
  try {
    return await FileSystemEntity.identical(
        await Directory(a).resolveSymbolicLinks(),
        await Directory(b).resolveSymbolicLinks());
  } on FileSystemException {
    return false; // one of them doesn't exist
  }
}

Future<bool> _hasBytes(File file, Uint8List bytes) async {
  try {
    if (await file.length() != bytes.length) return false;
    return listEquals(await file.readAsBytes(), bytes);
  } on FileSystemException {
    return false;
  }
}
