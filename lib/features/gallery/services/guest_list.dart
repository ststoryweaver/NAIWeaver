import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../../core/services/preferences/gallery_preferences.dart';

/// Size and modified time (microseconds) of a file, to notice a replaced one.
typedef FileStamp = ({int size, int modified});

FileStamp? stampOf(FileStat stat) =>
    stat.type != FileSystemEntityType.file || stat.size <= 0
        ? null
        : (size: stat.size, modified: stat.modified.microsecondsSinceEpoch);

/// A file's fingerprint and the state it was taken in.
typedef Fingerprint = ({FileStamp stamp, String hash});

/// Fingerprints of the files at [paths]; null where a file could not be read
/// or changed meanwhile. For an isolate: it blocks.
List<Fingerprint?> fingerprintFiles(List<String> paths) =>
    [for (final path in paths) _fingerprint(File(path))];

Fingerprint? _fingerprint(File file) {
  RandomAccessFile? raf;
  try {
    final stamp = stampOf(file.statSync());
    if (stamp == null) return null;
    raf = file.openSync();
    final hash = _pngHash(raf, stamp.size) ?? _wholeHash(raf);
    return stampOf(file.statSync()) == stamp ? (stamp: stamp, hash: hash) : null;
  } catch (_) {
    return null;
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

String _hash(void Function(ByteConversionSink sink) write) {
  late Digest digest;
  final sink = sha256.startChunkedConversion(
      ChunkedConversionSink.withCallback((d) => digest = d.single));
  write(sink);
  sink.close();
  return digest.toString().substring(0, 32);
}

String _wholeHash(RandomAccessFile raf) => _hash((sink) {
      raf.setPositionSync(0);
      for (var b = raf.readSync(65536); b.isNotEmpty; b = raf.readSync(65536)) {
        sink.add(b);
      }
    });

/// A PNG holds a checksum of each of its chunks, so those (with the start of
/// each chunk) tell images apart without reading all of the file. Null when
/// the file is not a PNG from start to end.
String? _pngHash(RandomAccessFile raf, int size) {
  const signature = [137, 80, 78, 71, 13, 10, 26, 10];
  raf.setPositionSync(0);
  final start = raf.readSync(8);
  if (start.length != 8) return null;
  for (var i = 0; i < 8; i++) {
    if (start[i] != signature[i]) return null;
  }
  var complete = false;
  final hash = _hash((sink) {
    var pos = 8;
    while (pos + 12 <= size) {
      raf.setPositionSync(pos);
      final head = raf.readSync(math.min(8 + 1024, size - pos));
      if (head.length < 8) return;
      final length =
          head[0] << 24 | head[1] << 16 | head[2] << 8 | head[3];
      final end = pos + 12 + length;
      if (end > size) return;
      raf.setPositionSync(end - 4);
      final crc = raf.readSync(4);
      if (crc.length != 4) return;
      sink.add(head.sublist(0, math.min(head.length, 8 + length)));
      sink.add(crc);
      if (String.fromCharCodes(head, 4, 8) == 'IEND') {
        complete = end == size;
        return;
      }
      pos = end;
    }
  });
  return complete ? hash : null;
}

/// The stored Guest List. An approval is a file name with the fingerprints of
/// the images approved under it.
class GuestList {
  static const _version = 1;

  final Map<String, Set<String>> approved = {};

  /// Names from versions that stored nothing else, until a complete scan of
  /// the library shows which file each belongs to. They approve nothing.
  final Set<String> pending = {};

  /// Names no single file could be found for. They never approve anything.
  final Set<String> unbound = {};

  /// Files (by path) being put on the list until their fingerprint is taken,
  /// as they were when they were picked by the user, or found for a name on an
  /// old list. Only [byUser] says that the user picked this very file since
  /// the app started. Saved too, in case the app is closed before.
  final Map<String, ({FileStamp stamp, bool byUser})> approving = {};

  /// Images the user has to approve again and was not told about yet.
  int notice = 0;

  final GalleryPreferences _prefs;

  GuestList.load(this._prefs) {
    // Always written along, so a name missing here was taken off by an older
    // version of the app.
    final names = _prefs.demoSafe;
    try {
      final raw = _prefs.guestList;
      if (raw == null) {
        pending.addAll(names);
        return;
      }
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['v'] != _version) throw const FormatException('version');
      (data['approved'] as Map<String, dynamic>).forEach((name, hashes) {
        final set = (hashes as List).cast<String>().toSet();
        if (names.contains(name)) approved[name] = set;
      });
      pending.addAll(
          (data['pending'] as List).cast<String>().where(names.contains));
      unbound.addAll((data['unbound'] as List).cast<String>());
      for (final [path as String, size as int, modified as int]
          in data['approving'] as List) {
        if (names.contains(p.basename(path))) {
          approving[path] =
              (stamp: (size: size, modified: modified), byUser: false);
        }
      }
      notice = data['notice'] as int;
    } catch (_) {
      approved.clear();
      pending.clear();
      unbound.clear();
      approving.clear();
      notice = names.length;
    }
  }

  void save() {
    _prefs.setGuestList(jsonEncode({
      'v': _version,
      'approved': {
        for (final e in approved.entries) e.key: e.value.toList(),
      },
      'pending': pending.toList(),
      'unbound': unbound.toList(),
      'approving': [
        for (final e in approving.entries)
          [e.key, e.value.stamp.size, e.value.stamp.modified],
      ],
      'notice': notice,
    }));
    _prefs.setDemoSafe({
      ...approved.keys,
      ...pending,
      ...approving.keys.map(p.basename),
    });
  }

  /// Gives up on the pending [names]: they have to be approved again.
  void giveUp(Iterable<String> names, {required bool tell}) {
    for (final name in names.toList()) {
      if (!pending.remove(name)) continue;
      unbound.add(name);
      if (tell) notice++;
    }
  }

  void clear() {
    approved.clear();
    pending.clear();
    unbound.clear();
    approving.clear();
    notice = 0;
  }
}
