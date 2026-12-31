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
///
/// Entries are encoded one at a time and stored one per line, and a big file is
/// read that way too: presets hold their reference images, and a few hundred MB
/// of them as a single string is more memory than a phone gives an app.
class JsonListStore<T> {
  final String prefsKey;
  final T Function(Map<String, dynamic> json) decode;

  /// Files of at least this many bytes are read one entry at a time. Smaller
  /// ones are read in one go.
  final int streamFrom;

  const JsonListStore({
    required this.prefsKey,
    required this.decode,
    this.streamFrom = 16 << 20,
  });

  /// Per stored record, for the life of the app. No entry = not loaded yet.
  static final Map<String, _Guard> _guards = {};

  String _key(String path) => kIsWeb ? prefsKey : path;

  /// The last load or save per stored record.
  static final Map<String, Future<void>> _queue = {};

  /// Runs loads and saves of one record in turn: Windows can't replace a file
  /// that is still being read.
  Future<R> _inTurn<R>(String path, Future<R> Function() run) {
    final key = _key(path);
    final result = (_queue[key] ?? Future<void>.value()).then((_) => run());
    final settled = result.then<void>((_) {}, onError: (_) {});
    _queue[key] = settled;
    settled.then((_) {
      if (identical(_queue[key], settled)) _queue.remove(key);
    });
    return result;
  }

  /// The readable entries, or null when nothing is stored. Throws when the
  /// data cannot be read, or when no entry of it can be parsed.
  Future<List<T>?> load(String path) => _inTurn(path, () => _load(path));

  Future<List<T>?> _load(String path) async {
    final key = _key(path);
    // After a failed read a copy of the whole file is needed (see below).
    if (!kIsWeb &&
        _guards[key] != _Guard.unread &&
        KvStore.fileSize(path) >= streamFrom) {
      try {
        final items = await _loadLines(path);
        if (items != null) {
          _guards[key] = _Guard.ok;
          return items;
        }
      } on OutOfMemoryError {
        // Says nothing about the data, so nothing may replace it.
        _guards[key] = _Guard.unread;
        rethrow;
      } catch (_) {
        // Reading the whole file finds out what is wrong with it.
      }
    }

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
    void add(Object? entry) {
      try {
        items.add(decode(entry as Map<String, dynamic>));
      } on OutOfMemoryError {
        rethrow;
      } catch (e) {
        debugPrint('Skipping unreadable entry in $key: $e');
        skipped = true;
        failure = e;
      }
    }

    try {
      (jsonDecode(utf8.decode(bytes)) as List<dynamic>).forEach(add);
      if (items.isNotEmpty) failure = null;
    } on OutOfMemoryError {
      _guards[key] = _Guard.unread;
      rethrow;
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
    if (failure != null) throw failure!;
    return items;
  }

  /// Reads a list written by [_write] straight from disk, holding one entry at
  /// a time as text. Null when the file is missing, is laid out differently
  /// (older or edited files) or has a bad entry: [_load] deals with those.
  Future<List<T>?> _loadLines(String path) async {
    const comma = 0x2C;
    final decoder = utf8.decoder.fuse(json.decoder);
    final items = <T>[];
    // Whether a comma promises another entry. The opening bracket does too: an
    // empty list is not written over several lines.
    var more = true;
    var closed = false;
    await for (final line in KvStore.readLines(path: path, after: '[\n')) {
      if (closed) return null;
      if (line.length == 1 && line[0] == 0x5D) {
        closed = true;
        continue;
      }
      if (!more || line.isEmpty) return null;
      more = line.last == comma;
      final entry = decoder.convert(
          more ? Uint8List.sublistView(line, 0, line.length - 1) : line);
      items.add(decode(entry as Map<String, dynamic>));
    }
    return closed && !more ? items : null;
  }

  /// Replaces the stored list with [entries], which are encoded one by one as
  /// they are written. Throws, leaving the stored data alone, when that would
  /// lose data that has no copy.
  Future<void> save(String path, Iterable<Object?> entries) =>
      _inTurn(path, () => _save(path, entries));

  Future<void> _save(String path, Iterable<Object?> entries) async {
    final key = _key(path);
    if (_guards[key] == null) await _inspect(path);
    if (_guards[key] == _Guard.unread) {
      throw StateError('$key could not be read; not overwriting it');
    }
    if (_guards[key] == _Guard.needsCopy) await _copyStored(path);
    await _write(path, entries);
  }

  /// Like [save], but for when the user asked to discard the stored data: a
  /// copy of damaged data is still attempted, but is not required.
  Future<void> replace(String path, Iterable<Object?> entries) =>
      _inTurn(path, () => _replace(path, entries));

  Future<void> _replace(String path, Iterable<Object?> entries) async {
    final key = _key(path);
    if (_guards[key] == null) await _inspect(path);
    if (_guards[key] != _Guard.ok) {
      try {
        await _copyStored(path);
      } catch (e) {
        debugPrint('Replacing $key without a copy: $e');
      }
    }
    await _write(path, entries);
  }

  /// Sets the guard for data that was never loaded.
  Future<void> _inspect(String path) async {
    try {
      await _load(path);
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

  Future<void> _write(String path, Iterable<Object?> entries) async {
    await KvStore.writeChunks(
        path: path, prefsKey: prefsKey, chunks: _lines(entries));
    _guards[_key(path)] = _Guard.ok;
  }

  /// A JSON array with one entry per line. JSON escapes line breaks inside
  /// strings, so a line break always separates two entries.
  static Iterable<List<int>> _lines(Iterable<Object?> entries) sync* {
    var first = true;
    for (final entry in entries) {
      yield utf8.encode(first ? '[\n' : ',\n');
      yield utf8.encode(jsonEncode(entry));
      first = false;
    }
    yield utf8.encode(first ? '[]' : '\n]');
  }
}
