import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

Future<String?> readFileString(String path) async {
  final f = File(path);
  if (!await f.exists()) return null;
  final content = await f.readAsString();
  return content.isEmpty ? null : content;
}

/// The raw bytes of [path], or null when it is missing or empty.
Future<Uint8List?> readFileBytes(String path) async {
  final f = File(path);
  if (!await f.exists()) return null;
  final bytes = await f.readAsBytes();
  return bytes.isEmpty ? null : bytes;
}

/// The size of [path] in bytes, 0 when it is missing or can't be examined.
int fileSize(String path) {
  final stat = FileStat.statSync(path);
  return stat.type == FileSystemEntityType.file ? stat.size : 0;
}

/// How much [readFileLines] and [writeFileChunks] read or write at once. Each
/// time is a trip through the event loop, which on a phone costs more than
/// moving the data does.
const int _blockSize = 1 << 20;

/// The lines of [path] after its first characters [after], without their line
/// breaks. Nothing when the file is missing or starts differently.
Stream<Uint8List> readFileLines(String path, String after) async* {
  final f = File(path);
  if (!await f.exists()) return;
  final prefix = utf8.encode(after);
  final input = await f.open();
  try {
    if (!listEquals(await input.read(prefix.length), prefix)) return;
    final line = BytesBuilder(copy: false);
    while (true) {
      final block = await input.read(_blockSize);
      if (block.isEmpty) break;
      var start = 0;
      for (var i = 0; i < block.length; i++) {
        if (block[i] != 0x0A) continue;
        line.add(Uint8List.sublistView(block, start, i));
        yield line.takeBytes();
        start = i + 1;
      }
      if (start < block.length) line.add(Uint8List.sublistView(block, start));
    }
    if (line.isNotEmpty) yield line.takeBytes();
  } finally {
    await input.close();
  }
}

/// The running copy per path, so two loads of the same bad file at once do not
/// both write one.
final Map<String, Future<void>> _copyQueue = {};

/// Keeps [bytes] in a `<path>.corrupt-<timestamp>` sibling, unless one already
/// holds exactly these bytes.
Future<void> keepCorruptCopy(String path, Uint8List bytes) {
  final previous = _copyQueue[path] ?? Future<void>.value();
  final result = previous.then((_) => _keepCorruptCopyNow(path, bytes));
  final settled = result.then((_) {}, onError: (_) {});
  _copyQueue[path] = settled;
  settled.then((_) {
    if (identical(_copyQueue[path], settled)) _copyQueue.remove(path);
  });
  return result;
}

Future<void> _keepCorruptCopyNow(String path, Uint8List bytes) async {
  final pattern =
      RegExp('^${RegExp.escape(p.basename(path))}' r'\.corrupt-\d+$');
  await for (final entity in File(path).parent.list(followLinks: false)) {
    if (entity is! File || !pattern.hasMatch(p.basename(entity.path))) continue;
    try {
      if (await entity.length() == bytes.length &&
          listEquals(await entity.readAsBytes(), bytes)) {
        return;
      }
    } catch (_) {
      // An unreadable copy proves nothing; make another.
    }
  }
  var stamp = DateTime.now().millisecondsSinceEpoch;
  while (await File('$path.corrupt-$stamp').exists()) {
    stamp++;
  }
  await writeFileBytes('$path.corrupt-$stamp', bytes);
}

Future<void> writeFileString(String path, String value) =>
    writeFileAtomic(path, (f) => f.writeAsString(value, flush: true));

/// Writes [bytes] to [path] atomically (see [writeFileAtomic]).
Future<void> writeFileBytes(String path, List<int> bytes) =>
    writeFileAtomic(path, (f) => f.writeAsBytes(bytes, flush: true));

/// Writes [chunks] one after another to [path], atomically (see
/// [writeFileAtomic]).
Future<void> writeFileChunks(String path, Iterable<List<int>> chunks) =>
    writeFileAtomic(path, (f) async {
      final out = await f.open(mode: FileMode.writeOnly);
      try {
        final block = BytesBuilder(copy: false);
        for (final chunk in chunks) {
          block.add(chunk);
          if (block.length >= _blockSize) await out.writeFrom(block.takeBytes());
        }
        await out.writeFrom(block.takeBytes());
        await out.flush();
      } finally {
        await out.close();
      }
    });

int _tmpCounter = 0;

/// Waits before each retry of a rename or delete that Windows refused. Six
/// attempts over about a second.
const List<Duration> fileRetryDelays = [
  Duration(milliseconds: 50),
  Duration(milliseconds: 100),
  Duration(milliseconds: 150),
  Duration(milliseconds: 250),
  Duration(milliseconds: 450),
];

/// Whether Windows refused with [error] because the file is open, in this app
/// or another one, which is usually over in a moment. Elsewhere an open file
/// can be deleted, and a refusal is final.
bool isFileInUse(Object error) =>
    error is PathAccessException && !kIsWeb && Platform.isWindows;

/// Temp files older than this are leftovers from a crashed write (no write
/// takes this long), so the next write to the same target removes them.
const Duration staleTempAge = Duration(hours: 1);

/// The last queued write per target path, so writes to one file run one at a
/// time, in call order, and the last call wins.
final Map<String, Future<void>> _writeQueue = {};

/// The files being written right now.
@visibleForTesting
Iterable<String> get pendingWrites => _writeQueue.keys;

/// Targets whose stale temp siblings were already swept this session.
final Set<String> _swept = {};

/// Writes [path] through a sibling temp file that is renamed over the target
/// once fully flushed, so a crash or a failed write mid-way leaves the
/// previous file intact instead of a truncated one. `File.rename` replaces an
/// existing target on every platform Dart supports (MoveFileEx with
/// REPLACE_EXISTING on Windows, rename(2) elsewhere).
///
/// On Windows that replace fails ("Access is denied") while any other
/// process has the target open, even read-only: OneDrive, Defender or a
/// backup tool scanning it. Such a failure is usually momentary, so the
/// rename is retried after each of [retryDelays]; if it still fails the temp
/// file is removed and the error rethrown.
///
/// Writes to the same [path] are queued so they never overlap; the temp name
/// is still unique per call (pid + counter) so another app instance never
/// shares one.
///
/// [rename] replaces `File.rename` in tests.
Future<void> writeFileAtomic(
  String path,
  Future<void> Function(File tmp) write, {
  @visibleForTesting Future<void> Function(File tmp, String path)? rename,
  List<Duration> retryDelays = fileRetryDelays,
}) {
  final previous = _writeQueue[path] ?? Future<void>.value();
  final result = previous.then((_) => _writeAtomicNow(
      path, write, rename ?? (tmp, path) => tmp.rename(path), retryDelays));
  final settled = result.then((_) {}, onError: (_) {});
  _writeQueue[path] = settled;
  // Drop the entry once nothing newer is queued behind it.
  settled.then((_) {
    if (identical(_writeQueue[path], settled)) _writeQueue.remove(path);
  });
  return result;
}

Future<void> _writeAtomicNow(
  String path,
  Future<void> Function(File tmp) write,
  Future<void> Function(File tmp, String path) rename,
  List<Duration> retryDelays,
) async {
  final target = File(path);
  await target.parent.create(recursive: true);
  if (_swept.add(path)) await _sweepStaleTemps(path);
  final tmp = File('$path.${pid}_${_tmpCounter++}.tmp');
  try {
    await write(tmp);
    for (var attempt = 0;; attempt++) {
      try {
        await rename(tmp, path);
        break;
      } on FileSystemException {
        if (attempt >= retryDelays.length) rethrow;
        await Future<void>.delayed(retryDelays[attempt]);
      }
    }
  } catch (_) {
    try {
      if (await tmp.exists()) await tmp.delete();
    } catch (_) {}
    rethrow;
  }
}

/// Deletes `<name>.<pid>_<n>.tmp` siblings of [path] (this file's own temp
/// naming, nothing else) that are older than [staleTempAge].
Future<void> _sweepStaleTemps(String path) async {
  try {
    final target = File(path);
    final name = p.basename(path);
    final pattern = RegExp('^${RegExp.escape(name)}' r'\.\d+_\d+\.tmp$');
    final cutoff = DateTime.now().subtract(staleTempAge);
    await for (final entity in target.parent.list(followLinks: false)) {
      if (entity is! File) continue;
      if (!pattern.hasMatch(p.basename(entity.path))) continue;
      try {
        if ((await entity.lastModified()).isBefore(cutoff)) {
          await entity.delete();
        }
      } catch (_) {}
    }
  } catch (_) {
    // Best effort: a sweep failure must never fail the write.
  }
}

Future<void> deleteFile(String path) async {
  final f = File(path);
  if (await f.exists()) {
    await f.delete();
  }
}

Future<bool> fileExists(String path) => File(path).exists();
