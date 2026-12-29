import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../utils/migration_planner.dart';

/// Outcome of executing a [MigrationPlan].
class OutputMigrationResult {
  /// Files whose move fully completed (copied + size-verified + source
  /// deleted, or a previously verified copy whose source was deleted).
  final int moved;

  /// How many of [moved] landed under a new `_(2)` style name because the
  /// destination already had a different file with the original name.
  final int renamed;

  /// Files that errored (copy failure or post-copy size mismatch). Their
  /// sources are left in place, so a retry can pick them up.
  final int failed;

  /// True when [OutputMigrationService.run] stopped early via `shouldCancel`.
  final bool cancelled;

  /// First few error messages, for logs/snackbars.
  final List<String> errors;

  const OutputMigrationResult({
    required this.moved,
    this.renamed = 0,
    required this.failed,
    required this.cancelled,
    required this.errors,
  });
}

/// Files that must keep one common name: a single file, or a canvas PNG with
/// its `.canvas.*` sidecars, which are found by the PNG's basename.
class _MoveUnit {
  final String dir; // forward-slash relative path, '' for the root
  final String base;
  final List<String> suffixes = [];
  _MoveUnit(this.dir, this.base);

  bool get mayHaveSidecars => suffixes.any((s) =>
      s.toLowerCase() == '.png' || s.startsWith('.canvas.'));

  /// Relative path of the member with [suffix] under the [n]th name
  /// (1 is the original one).
  String rel(String suffix, [int n = 1]) =>
      p.posix.join(dir, '$base${n == 1 ? '' : '_($n)'}$suffix');
}

/// What the destination holds where a source file wants to go.
enum _Dest {
  free,

  /// Same contents: already copied.
  same,

  /// A strict prefix of the source: cut-off copy left by an earlier version,
  /// which copied straight to the final name.
  partial,

  /// An unrelated file, which must be kept.
  other,
}

/// The destination changed while a copy was being made; decide again.
class _DestinationChanged implements Exception {}

/// Executes output-library moves planned by [planMigration].
///
/// What to do with a file is decided right before moving it, because new
/// images may land in the destination while the move runs. Per-file contract:
/// copy to a temp file → size-verify → rename into place → delete original.
/// An unrelated file at the destination is never replaced: the moved file
/// gets a free `_(2)` style name instead. A canvas is copied completely
/// before any of its originals is deleted, so an interrupted run can always
/// be resumed without splitting it.
class OutputMigrationService {
  OutputMigrationService._();

  /// Where a copy is written before it is renamed into place: one fixed name
  /// in the destination root, so a leftover is easy to find and never looks
  /// like an image.
  static const _tempName = '.naiweaver_move.tmp';

  static final _sidecar =
      RegExp(r'^(.+)(\.canvas\.(?:json|src|layer_.+\.png))$');

  /// Recursively lists regular files under [root] as root-relative
  /// forward-slash paths with sizes, skipping this service's own temp file.
  /// A missing directory yields `[]`.
  static Future<List<MigrationFile>> scanDir(String root) async {
    final dir = Directory(root);
    if (!await dir.exists()) return const [];
    final files = <MigrationFile>[];
    await for (final entity
        in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      if (p.basename(entity.path) == _tempName) continue;
      final rel =
          p.relative(entity.path, from: root).replaceAll('\\', '/');
      files.add(MigrationFile(rel, await entity.length()));
    }
    return files;
  }

  static String _abs(String root, String relPath) =>
      p.joinAll([root, ...relPath.split('/')]);

  /// Groups the planned files in plan order, joining each canvas.
  static List<_MoveUnit> _unitsOf(MigrationPlan plan) {
    final units = <String, _MoveUnit>{};
    for (final action in plan.actions) {
      final dir = p.posix.dirname(action.relPath);
      final name = p.posix.basename(action.relPath);
      final sidecar = _sidecar.firstMatch(name);
      final base = sidecar?[1] ?? p.posix.basenameWithoutExtension(name);
      final suffix = sidecar?[2] ?? p.posix.extension(name);
      // A PNG shares its key with possible sidecars; anything else is alone.
      final key = sidecar != null || suffix == '.png'
          ? p.posix.join(dir, base)
          : '${action.relPath}/';
      units
          .putIfAbsent(key, () => _MoveUnit(dir == '.' ? '' : dir, base))
          .suffixes
          .add(suffix);
    }
    return units.values.toList();
  }

  /// Whether both exist and are one file or folder, also through links.
  static Future<bool> _isSameEntity(
      FileSystemEntity a, FileSystemEntity b) async {
    if (!await a.exists() || !await b.exists()) return false;
    return FileSystemEntity.identical(
        await a.resolveSymbolicLinks(), await b.resolveSymbolicLinks());
  }

  static bool _sameStat(FileStat a, FileStat b) =>
      a.type == b.type && a.size == b.size && a.modified == b.modified;

  /// Whether [longer] starts with all bytes of [shorter].
  static Future<bool> _startsWith(File longer, File shorter) async {
    const chunk = 256 * 1024;
    final a = await shorter.open();
    try {
      final b = await longer.open();
      try {
        while (true) {
          final want = await a.read(chunk);
          if (want.isEmpty) return true;
          if (!listEquals(want, await b.read(want.length))) return false;
        }
      } finally {
        await b.close();
      }
    } finally {
      await a.close();
    }
  }

  static Future<_Dest> _inspect(File src, File dst) async {
    switch (await FileSystemEntity.type(dst.path)) {
      case FileSystemEntityType.notFound:
        return _Dest.free;
      case FileSystemEntityType.directory:
        throw FileSystemException('a folder has this name', dst.path);
      default:
    }
    if (await _isSameEntity(src, dst)) {
      // Deleting the "original" would delete the only copy.
      throw FileSystemException('source and destination are one file', dst.path);
    }
    final srcSize = await src.length();
    final dstSize = await dst.length();
    if (dstSize > srcSize || !await _startsWith(src, dst)) return _Dest.other;
    return dstSize == srcSize ? _Dest.same : _Dest.partial;
  }

  /// Whether canvas files outside [unit] use its [n]th name in [root].
  static Future<bool> _hasForeignCanvas(
      String root, _MoveUnit unit, int n) async {
    if (!unit.mayHaveSidecars) return false;
    for (final suffix in const ['.canvas.json', '.canvas.src', '.png']) {
      if (unit.suffixes.contains(suffix)) continue;
      if (await File(_abs(root, unit.rel(suffix, n))).exists()) return true;
    }
    return false;
  }

  /// Picks the number of the name [unit] gets at the destination.
  static Future<int> _chooseName(
      String sourceDir, String destDir, _MoveUnit unit) async {
    int? firstUsable;
    for (var n = 1; n <= 9999; n++) {
      final states = [
        for (final s in unit.suffixes)
          await _inspect(File(_abs(sourceDir, unit.rel(s))),
              File(_abs(destDir, unit.rel(s, n)))),
      ];
      // Fully copied by an interrupted run; only the originals are left.
      if (states.every((s) => s == _Dest.same)) return n;

      final foreign = await _hasForeignCanvas(destDir, unit, n);
      var taken = false;
      if (n > 1) {
        // Leave names alone that other source files are about to use.
        taken = await _hasForeignCanvas(sourceDir, unit, n);
        for (final s in unit.suffixes) {
          taken = taken || await File(_abs(sourceDir, unit.rel(s, n))).exists();
        }
      }
      // Under the original name, sidecars that are only at the destination
      // are the part an earlier version had already moved: join them.
      final usable = n == 1
          ? !states.contains(_Dest.other)
          : !taken &&
              !foreign &&
              states.every((s) => s == _Dest.free || s == _Dest.same);
      if (usable) firstUsable ??= n;
      if (!taken && !foreign && states.every((s) => s == _Dest.free)) break;
    }
    if (firstUsable == null) {
      throw FileSystemException('no free name', unit.base);
    }
    return firstUsable;
  }

  /// Copies [src] to [dst] through [temp]. Returns false if an identical file
  /// was already there.
  static Future<bool> _place(
      File src, File dst, File temp, {required bool mayReplacePartial}) async {
    final before = await dst.stat();
    final state = await _inspect(src, dst);
    if (state == _Dest.same) return false;
    if (state == _Dest.other ||
        (state == _Dest.partial && !mayReplacePartial)) {
      throw _DestinationChanged();
    }
    await dst.parent.create(recursive: true);
    await src.copy(temp.path);
    final copied = await temp.length();
    final expected = await src.length();
    if (copied != expected) {
      throw FileSystemException(
          'size mismatch after copy ($copied != $expected)', dst.path);
    }
    // Synchronous, so nothing else in the app can start a save in between.
    if (!_sameStat(before, dst.statSync())) throw _DestinationChanged();
    temp.renameSync(dst.path);
    return true;
  }

  /// Gets a complete copy of [unit] to the destination and returns the number
  /// of the name it has there. On failure, removes the copies it made.
  static Future<int> _copyUnit(
      String sourceDir, String destDir, _MoveUnit unit, File temp) async {
    for (var attempt = 1;; attempt++) {
      final placed = <(File, File)>[];
      try {
        final n = await _chooseName(sourceDir, destDir, unit);
        for (final s in unit.suffixes) {
          final src = File(_abs(sourceDir, unit.rel(s)));
          final dst = File(_abs(destDir, unit.rel(s, n)));
          if (await _place(src, dst, temp, mayReplacePartial: n == 1)) {
            placed.add((src, dst));
          }
        }
        return n;
      } catch (e) {
        for (final (src, dst) in placed) {
          try {
            if (await _inspect(src, dst) == _Dest.same) await dst.delete();
          } catch (_) {}
        }
        if (e is! _DestinationChanged || attempt >= 5) rethrow;
      }
    }
  }

  static Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  /// Runs [plan], moving files from [sourceDir] to [destDir].
  ///
  /// [onProgress] fires after every file with (done, total). [shouldCancel]
  /// is checked between files, but not inside a canvas; cancelling never
  /// leaves a file half-moved on the source side. [onSourceFileRemoved] fires with the absolute source
  /// path of each deleted original so callers can evict image caches.
  /// [onRenamed] fires with the old and new filename once a copy exists under
  /// a new name because a different file holds the old one; it fires again if
  /// an interrupted run is resumed at that file.
  static Future<OutputMigrationResult> run({
    required String sourceDir,
    required String destDir,
    required MigrationPlan plan,
    void Function(int done, int total)? onProgress,
    bool Function()? shouldCancel,
    void Function(String absoluteSourcePath)? onSourceFileRemoved,
    void Function(String originalName, String newName)? onRenamed,
  }) async {
    if (p.canonicalize(sourceDir) == p.canonicalize(destDir) ||
        await _isSameEntity(Directory(sourceDir), Directory(destDir))) {
      // A same-dir "move" would see every file as already copied and erase
      // the library in place.
      throw ArgumentError(
          'sourceDir and destDir are the same directory: $sourceDir');
    }
    var done = 0;
    var moved = 0;
    var renamed = 0;
    var failed = 0;
    var cancelled = false;
    final errors = <String>[];
    final temp = File(p.join(destDir, _tempName));

    // Leftovers of a run that was killed mid-copy.
    await _deleteIfExists(temp);
    await _deleteIfExists(File(p.join(sourceDir, _tempName)));

    void fail(String relPath, Object error) {
      failed++;
      if (errors.length < 10) errors.add('$relPath: $error');
      onProgress?.call(++done, plan.totalFiles);
    }

    for (final unit in _unitsOf(plan)) {
      if (shouldCancel?.call() ?? false) {
        cancelled = true;
        break;
      }
      final int n;
      try {
        n = await _copyUnit(sourceDir, destDir, unit, temp);
      } catch (e) {
        for (final s in unit.suffixes) {
          fail(unit.rel(s), e);
        }
        continue;
      }
      if (n > 1) {
        for (final s in unit.suffixes) {
          onRenamed?.call(p.posix.basename(unit.rel(s)),
              p.posix.basename(unit.rel(s, n)));
        }
      }
      for (final s in unit.suffixes) {
        final src = File(_abs(sourceDir, unit.rel(s)));
        try {
          if (await src.length() !=
              await File(_abs(destDir, unit.rel(s, n))).length()) {
            throw FileSystemException('changed while moving', src.path);
          }
          await src.delete();
        } catch (e) {
          fail(unit.rel(s), e);
          continue;
        }
        onSourceFileRemoved?.call(src.path);
        moved++;
        if (n > 1) renamed++;
        onProgress?.call(++done, plan.totalFiles);
      }
    }
    await _deleteIfExists(temp);

    return OutputMigrationResult(
      moved: moved,
      renamed: renamed,
      failed: failed,
      cancelled: cancelled,
      errors: errors,
    );
  }
}
