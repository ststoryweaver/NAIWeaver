import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'kv_store.dart';

/// What a save has to do before it may replace the stored data.
enum _Guard {
  /// Nothing would be lost.
  ok,

  /// The stored data was damaged and has no copy yet.
  needsCopy,

  /// The stored data exists but could not be read, so callers hold a list
  /// that does not reflect it.
  unread,
}

/// A JSON list stored through [KvStore] (presets, styles) that never loses
/// data it could not parse: damaged data is copied next to the original
/// (`<file>.corrupt-<timestamp>`) before anything may overwrite it, and one bad
/// entry does not take the good ones with it.
class JsonListStore<T> {
  final String prefsKey;
  final T Function(Map<String, dynamic> json) decode;

  const JsonListStore({required this.prefsKey, required this.decode});

  /// Per stored record, for the life of the app. No entry = not loaded yet.
  static final Map<String, _Guard> _guards = {};

  String _key(String path) => kIsWeb ? prefsKey : path;

  /// The readable entries, or null when nothing is stored. Throws when the
  /// data cannot be read, or when no entry of it can be parsed.
  Future<List<T>?> load(String path) async {
    final key = _key(path);
    final Uint8List? bytes;
    try {
      bytes = await KvStore.readBytes(path: path, prefsKey: prefsKey);
    } catch (_) {
      _guards[key] = _Guard.unread;
      rethrow;
    }
    if (bytes == null) {
      _guards[key] = _Guard.ok;
      return null;
    }

    final items = <T>[];
    Object? failure;
    var skipped = false;
    try {
      for (final entry in jsonDecode(utf8.decode(bytes)) as List<dynamic>) {
        try {
          items.add(decode(entry as Map<String, dynamic>));
        } catch (e) {
          debugPrint('Skipping unreadable entry in $key: $e');
          skipped = true;
          failure = e;
        }
      }
      if (items.isNotEmpty) failure = null;
    } catch (e) {
      failure = e;
    }

    // After a failed read someone may still hold (and later save) the empty
    // list it produced, so good data is copied in that case too.
    if (failure != null || skipped || _guards[key] == _Guard.unread) {
      _guards[key] = _Guard.needsCopy;
      try {
        await _copy(path, bytes);
      } catch (e) {
        debugPrint('Could not copy unreadable data in $key: $e');
      }
    } else {
      _guards[key] = _Guard.ok;
    }
    if (failure != null) throw failure;
    return items;
  }

  /// Replaces the stored list with [value] (encoded JSON). Throws, leaving the
  /// stored data alone, when that would lose data that has no copy.
  Future<void> save(String path, String value) async {
    final key = _key(path);
    if (_guards[key] == null) await _inspect(path);
    if (_guards[key] == _Guard.unread) {
      throw StateError('$key could not be read; not overwriting it');
    }
    if (_guards[key] == _Guard.needsCopy) await _copyStored(path);
    await _write(path, value);
  }

  /// Like [save], but for when the user asked to discard the stored data: a
  /// copy of damaged data is still attempted, but is not required.
  Future<void> replace(String path, String value) async {
    final key = _key(path);
    if (_guards[key] == null) await _inspect(path);
    if (_guards[key] != _Guard.ok) {
      try {
        await _copyStored(path);
      } catch (e) {
        debugPrint('Replacing $key without a copy: $e');
      }
    }
    await _write(path, value);
  }

  /// Sets the guard for data that was never loaded.
  Future<void> _inspect(String path) async {
    try {
      await load(path);
    } catch (_) {}
  }

  Future<void> _copyStored(String path) async {
    final bytes = await KvStore.readBytes(path: path, prefsKey: prefsKey);
    if (bytes != null) await _copy(path, bytes);
  }

  Future<void> _copy(String path, Uint8List bytes) async {
    await KvStore.keepCorruptCopy(path: path, prefsKey: prefsKey, bytes: bytes);
    _guards[_key(path)] = _Guard.ok;
  }

  Future<void> _write(String path, String value) async {
    await KvStore.writeString(path: path, prefsKey: prefsKey, value: value);
    _guards[_key(path)] = _Guard.ok;
  }
}
