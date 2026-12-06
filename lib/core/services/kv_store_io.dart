import 'dart:io';

Future<String?> readFileString(String path) async {
  final f = File(path);
  if (!await f.exists()) return null;
  final content = await f.readAsString();
  return content.isEmpty ? null : content;
}

Future<void> writeFileString(String path, String value) =>
    writeFileAtomic(path, (f) => f.writeAsString(value, flush: true));

/// Writes [bytes] to [path] atomically (see [writeFileAtomic]).
Future<void> writeFileBytes(String path, List<int> bytes) =>
    writeFileAtomic(path, (f) => f.writeAsBytes(bytes, flush: true));

int _tmpCounter = 0;

/// Writes [path] through a sibling temp file that is renamed over the target
/// once fully flushed, so a crash or a failed write mid-way leaves the
/// previous file intact instead of a truncated one. `File.rename` replaces an
/// existing target on every platform Dart supports (MoveFileEx with
/// REPLACE_EXISTING on Windows, rename(2) elsewhere).
///
/// The temp name is unique per call so two overlapping writes to the same
/// path never share (and corrupt) one temp file; the last rename wins.
Future<void> writeFileAtomic(
    String path, Future<void> Function(File tmp) write) async {
  final target = File(path);
  await target.parent.create(recursive: true);
  final tmp = File('$path.${pid}_${_tmpCounter++}.tmp');
  try {
    await write(tmp);
    await tmp.rename(path);
  } catch (_) {
    try {
      if (await tmp.exists()) await tmp.delete();
    } catch (_) {}
    rethrow;
  }
}

Future<void> deleteFile(String path) async {
  final f = File(path);
  if (await f.exists()) {
    await f.delete();
  }
}

Future<bool> fileExists(String path) => File(path).exists();
