import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'kv_store_web.dart' if (dart.library.io) 'kv_store_io.dart' as backend;

/// Platform-agnostic small-JSON key/value store.
///
/// On native: backed by a file at the given path (preserves existing on-disk
/// JSON files like presets.json so users keep their data).
/// On web: backed by SharedPreferences keyed by `prefsKey`.
///
/// Typical use: one logical record per filesystem path. Callers pass the same
/// `path` they used to use with `File(...)`, plus a stable `prefsKey` for web.
class KvStore {
  static Future<String?> readString({
    required String path,
    required String prefsKey,
  }) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString(prefsKey);
      return (v == null || v.isEmpty) ? null : v;
    }
    return backend.readFileString(path);
  }

  /// The stored value as raw UTF-8 bytes, so text that does not decode can
  /// still be copied. Null when missing or empty, like [readString].
  static Future<Uint8List?> readBytes({
    required String path,
    required String prefsKey,
  }) async {
    if (kIsWeb) {
      final v = await readString(path: path, prefsKey: prefsKey);
      return v == null ? null : utf8.encode(v);
    }
    return backend.readFileBytes(path);
  }

  /// The size in bytes of the file at [path]; 0 when there is none, or on web.
  static int fileSize(String path) => backend.fileSize(path);

  /// The lines of the file at [path] that follow [after], read from disk as
  /// they are asked for. Nothing when the file is missing or does not start
  /// with [after], or on web, where values are not read in pieces.
  static Stream<Uint8List> readLines(
          {required String path, required String after}) =>
      backend.readFileLines(path, after);

  /// Keeps [bytes] (data that could not be parsed) next to the original: a
  /// `<path>.corrupt-<timestamp>` file, or on web a key named the same way.
  /// Does nothing when an identical copy exists; throws when it cannot.
  static Future<void> keepCorruptCopy({
    required String path,
    required String prefsKey,
    required Uint8List bytes,
  }) async {
    if (kIsWeb) {
      await keepCorruptPref(await SharedPreferences.getInstance(), prefsKey,
          utf8.decode(bytes, allowMalformed: true));
      return;
    }
    await backend.keepCorruptCopy(path, bytes);
  }

  /// The web half of [keepCorruptCopy].
  @visibleForTesting
  static Future<void> keepCorruptPref(
      SharedPreferences prefs, String prefsKey, String value) async {
    final prefix = '$prefsKey.corrupt-';
    final copies = prefs.getKeys().where((k) => k.startsWith(prefix));
    if (copies.any((k) => prefs.get(k) == value)) return;
    var stamp = DateTime.now().millisecondsSinceEpoch;
    while (prefs.containsKey('$prefix$stamp')) {
      stamp++;
    }
    // The preferences cache is updated even when the browser refuses the
    // write (storage full), so take a failed copy back out of it.
    var stored = false;
    try {
      stored = await prefs.setString('$prefix$stamp', value);
    } finally {
      if (!stored) await prefs.remove('$prefix$stamp');
    }
    if (!stored) throw StateError('Could not store $prefix$stamp');
  }

  static Future<void> writeString({
    required String path,
    required String prefsKey,
    required String value,
  }) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, value);
      return;
    }
    await backend.writeFileString(path, value);
  }

  /// Stores UTF-8 text given in pieces. On native each piece is asked for and
  /// written before the next, so the whole text is never in memory.
  static Future<void> writeChunks({
    required String path,
    required String prefsKey,
    required Iterable<List<int>> chunks,
  }) async {
    if (kIsWeb) {
      final all = BytesBuilder(copy: false);
      chunks.forEach(all.add);
      await writeString(
          path: path, prefsKey: prefsKey, value: utf8.decode(all.takeBytes()));
      return;
    }
    await backend.writeFileChunks(path, chunks);
  }

  static Future<void> remove({
    required String path,
    required String prefsKey,
  }) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(prefsKey);
      return;
    }
    await backend.deleteFile(path);
  }

  static Future<bool> exists({
    required String path,
    required String prefsKey,
  }) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.containsKey(prefsKey);
    }
    return backend.fileExists(path);
  }
}
