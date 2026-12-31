import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../features/director_ref/models/director_reference.dart';
import '../../features/vibe_transfer/models/vibe_transfer.dart';
import '../utils/image_format.dart';
import 'kv_store.dart';
import 'kv_store_io.dart' as kv_io;

final Random _idRandom = Random();

/// A short, file-name-safe id for a library entry. Used for the on-disk image
/// file name, so it must never contain a path separator.
String newLibraryEntryId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
    '${_idRandom.nextInt(1 << 30).toRadixString(36).padLeft(6, '0')}';

// Lower-case only: ids name files, and Windows/macOS file names are
// case-insensitive.
final RegExp _safeId = RegExp(r'^[a-z0-9_-]{1,64}$');

String _validIdOrNew(Object? raw) =>
    raw is String && _safeId.hasMatch(raw) ? raw : newLibraryEntryId();

/// Cleans user-entered tags: trimmed, inner whitespace collapsed, empties
/// dropped, and duplicates (ignoring case) removed keeping the first spelling.
List<String> normalizeTags(Iterable<String> tags) {
  final seen = <String>{};
  final out = <String>[];
  for (final raw in tags) {
    final tag = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (tag.isEmpty || !seen.add(tag.toLowerCase())) continue;
    out.add(tag);
  }
  return out;
}

List<String> _tagsFromJson(Object? raw) =>
    raw is List ? normalizeTags(raw.whereType<String>()) : const [];

/// Whether an entry called [name] with [tags] passes the saved-library
/// search: every whitespace-separated term of [query] must appear
/// (case-insensitive substring, like the gallery prompt search) in the name
/// or in one of the tags, and the entry must carry every tag in
/// [requiredTags] (compared ignoring case).
bool libraryEntryMatches({
  required String name,
  required List<String> tags,
  String query = '',
  Set<String> requiredTags = const {},
}) {
  final lowerTags = [for (final t in tags) t.toLowerCase()];
  for (final req in requiredTags) {
    if (!lowerTags.contains(req.toLowerCase())) return false;
  }
  final lowerName = name.toLowerCase();
  for (final term in query.toLowerCase().split(RegExp(r'\s+'))) {
    if (term.isEmpty) continue;
    if (lowerName.contains(term)) continue;
    if (lowerTags.any((t) => t.contains(term))) continue;
    return false;
  }
  return true;
}

/// Every tag used by [tagLists], one spelling per tag ignoring case, with
/// how many entries carry it; most used first, then alphabetical.
List<MapEntry<String, int>> tagsInUse(Iterable<List<String>> tagLists) {
  final counts = <String, int>{};
  final spelling = <String, String>{};
  for (final tags in tagLists) {
    for (final tag in tags) {
      final key = tag.toLowerCase();
      spelling.putIfAbsent(key, () => tag);
      counts[key] = (counts[key] ?? 0) + 1;
    }
  }
  final out = [
    for (final e in counts.entries) MapEntry(spelling[e.key]!, e.value)
  ];
  out.sort((a, b) {
    final byCount = b.value.compareTo(a.value);
    return byCount != 0
        ? byCount
        : a.key.toLowerCase().compareTo(b.key.toLowerCase());
  });
  return out;
}

class SavedDirectorRef {
  /// Stable identity within the library. Older libraries and packs had none;
  /// one is assigned when they are read.
  final String id;
  final String name;
  final DirectorReference reference;
  final DateTime savedAt;

  /// User labels for search/filter (e.g. "anime", a show's title).
  final List<String> tags;

  SavedDirectorRef({
    String? id,
    required this.name,
    required this.reference,
    required this.savedAt,
    List<String> tags = const [],
  })  : id = id ?? newLibraryEntryId(),
        tags = List.unmodifiable(normalizeTags(tags));

  SavedDirectorRef copyWith({
    String? id,
    String? name,
    DirectorReference? reference,
    List<String>? tags,
  }) =>
      SavedDirectorRef(
        id: id ?? this.id,
        name: name ?? this.name,
        reference: reference ?? this.reference,
        savedAt: savedAt,
        tags: tags ?? this.tags,
      );

  bool matches(String query, Set<String> requiredTags) => libraryEntryMatches(
      name: name, tags: tags, query: query, requiredTags: requiredTags);

  Map<String, dynamic> toJson({bool includeImage = true}) => {
        'id': id,
        'name': name,
        'reference': reference.toJson(includeImage: includeImage),
        'savedAt': savedAt.toIso8601String(),
        'tags': tags,
      };

  factory SavedDirectorRef.fromJson(Map<String, dynamic> json,
          {Uint8List? imageBytes}) =>
      SavedDirectorRef(
        id: _validIdOrNew(json['id']),
        name: json['name'] as String,
        reference: DirectorReference.fromJson(
            json['reference'] as Map<String, dynamic>,
            imageBytes: imageBytes),
        savedAt: DateTime.parse(json['savedAt'] as String),
        tags: _tagsFromJson(json['tags']),
      );
}

class SavedVibeTransfer {
  /// Stable identity within the library; see [SavedDirectorRef.id].
  final String id;
  final String name;
  final VibeTransfer vibe;
  final DateTime savedAt;

  /// User labels for search/filter; see [SavedDirectorRef.tags].
  final List<String> tags;

  SavedVibeTransfer({
    String? id,
    required this.name,
    required this.vibe,
    required this.savedAt,
    List<String> tags = const [],
  })  : id = id ?? newLibraryEntryId(),
        tags = List.unmodifiable(normalizeTags(tags));

  SavedVibeTransfer copyWith({String? id, String? name, List<String>? tags}) =>
      SavedVibeTransfer(
        id: id ?? this.id,
        name: name ?? this.name,
        vibe: vibe,
        savedAt: savedAt,
        tags: tags ?? this.tags,
      );

  bool matches(String query, Set<String> requiredTags) => libraryEntryMatches(
      name: name, tags: tags, query: query, requiredTags: requiredTags);

  Map<String, dynamic> toJson({bool includeImage = true}) => {
        'id': id,
        'name': name,
        'vibe': vibe.toJson(includeImage: includeImage),
        'savedAt': savedAt.toIso8601String(),
        'tags': tags,
      };

  factory SavedVibeTransfer.fromJson(Map<String, dynamic> json,
          {Uint8List? imageBytes}) =>
      SavedVibeTransfer(
        id: _validIdOrNew(json['id']),
        name: json['name'] as String,
        vibe: VibeTransfer.fromJson(json['vibe'] as Map<String, dynamic>,
            imageBytes: imageBytes),
        savedAt: DateTime.parse(json['savedAt'] as String),
        tags: _tagsFromJson(json['tags']),
      );
}

class ReferenceLibrary {
  List<SavedDirectorRef> directorRefs;
  List<SavedVibeTransfer> vibeTransfers;

  /// Raw entries that could not be decoded (bad JSON shape, missing image
  /// file). They are carried through every save untouched, so one damaged
  /// entry never costs the user the entry, let alone the library.
  List<Map<String, dynamic>> unreadableDirectorRefs;
  List<Map<String, dynamic>> unreadableVibeTransfers;

  ReferenceLibrary({
    List<SavedDirectorRef>? directorRefs,
    List<SavedVibeTransfer>? vibeTransfers,
    List<Map<String, dynamic>>? unreadableDirectorRefs,
    List<Map<String, dynamic>>? unreadableVibeTransfers,
  })  : directorRefs = directorRefs ?? [],
        vibeTransfers = vibeTransfers ?? [],
        unreadableDirectorRefs = unreadableDirectorRefs ?? [],
        unreadableVibeTransfers = unreadableVibeTransfers ?? [];

  /// Shallow copy: entries are immutable, only the lists are new.
  ReferenceLibrary copy() => ReferenceLibrary(
        directorRefs: List.of(directorRefs),
        vibeTransfers: List.of(vibeTransfers),
        unreadableDirectorRefs: List.of(unreadableDirectorRefs),
        unreadableVibeTransfers: List.of(unreadableVibeTransfers),
      );

  /// The single-blob form: every image inlined as base64. Used on web and by
  /// the pre-split native file.
  Map<String, dynamic> toJson() => {
        'directorRefs': [
          ...directorRefs.map((r) => r.toJson()),
          ...unreadableDirectorRefs,
        ],
        'vibeTransfers': [
          ...vibeTransfers.map((v) => v.toJson()),
          ...unreadableVibeTransfers,
        ],
      };

  /// Decodes the single-blob form. A malformed entry is kept raw in the
  /// `unreadable*` lists instead of failing the whole library.
  factory ReferenceLibrary.fromJson(Map<String, dynamic> json) {
    final lib = ReferenceLibrary();
    _decodeEntries(json['directorRefs'], SavedDirectorRef.fromJson,
        lib.directorRefs, lib.unreadableDirectorRefs);
    _decodeEntries(json['vibeTransfers'], SavedVibeTransfer.fromJson,
        lib.vibeTransfers, lib.unreadableVibeTransfers);
    _dedupeIds(lib);
    return lib;
  }
}

void _decodeEntries<T>(
  Object? raw,
  T Function(Map<String, dynamic>) decode,
  List<T> out,
  List<Map<String, dynamic>> unreadable,
) {
  if (raw is! List) return;
  for (final entry in raw) {
    if (entry is! Map<String, dynamic>) continue;
    try {
      out.add(decode(entry));
    } catch (e) {
      debugPrint('ReferenceLibrary: keeping unreadable entry raw: $e');
      unreadable.add(entry);
    }
  }
}

/// Ids must be unique (they name image files). Hand-edited or merged data can
/// repeat one; give later duplicates a fresh id.
void _dedupeIds(ReferenceLibrary lib) {
  final seen = <String>{};
  for (var i = 0; i < lib.directorRefs.length; i++) {
    final r = lib.directorRefs[i];
    if (!seen.add(r.id)) {
      lib.directorRefs[i] = r.copyWith(id: newLibraryEntryId());
      seen.add(lib.directorRefs[i].id);
    }
  }
  for (var i = 0; i < lib.vibeTransfers.length; i++) {
    final v = lib.vibeTransfers[i];
    if (!seen.add(v.id)) {
      lib.vibeTransfers[i] = v.copyWith(id: newLibraryEntryId());
      seen.add(lib.vibeTransfers[i].id);
    }
  }
}

/// The stored library could not be parsed. A copy was kept at [backupPath]
/// (or, on web, under [backupPath] as a preferences key) and saving is
/// refused so the original is never overwritten with an empty library.
class ReferenceLibraryCorruptException implements Exception {
  final String backupPath;
  final Object cause;
  ReferenceLibraryCorruptException(this.backupPath, this.cause);

  @override
  String toString() =>
      'Reference library unreadable ($cause); backup at $backupPath';
}

/// The library's `index.json` is missing although its `images/` folder holds
/// files. Without the index there is no telling which images are still
/// wanted, so the library is read-only (nothing is deleted or overwritten)
/// until the index is restored or the folder is moved away. [imagesDir] is
/// the folder that was left untouched.
class ReferenceLibraryIndexMissingException
    extends ReferenceLibraryCorruptException {
  final String imagesDir;
  ReferenceLibraryIndexMissingException(this.imagesDir, int fileCount)
      : super('', StateError('index.json is missing but $imagesDir holds '
            '$fileCount file(s)'));
}

/// Where the saved reference library lives.
abstract class ReferenceLibraryStorage {
  /// Throws [ReferenceLibraryCorruptException] when the stored data exists but
  /// cannot be parsed.
  Future<ReferenceLibrary> load();

  Future<void> save(ReferenceLibrary library);

  /// File-per-image storage under [baseDir] on native platforms, a single
  /// preferences blob on web.
  factory ReferenceLibraryStorage.forBaseDir(String baseDir) => kIsWeb
      ? KvReferenceLibraryStorage(
          legacyPath: p.join(baseDir, 'reference_library.json'))
      : FileReferenceLibraryStorage(baseDir: baseDir);
}

/// Single-blob storage through [KvStore]: SharedPreferences on web. Every
/// image is inlined as base64, as the library always was.
class KvReferenceLibraryStorage implements ReferenceLibraryStorage {
  static const String prefsKey = 'saved_reference_library';
  static const String corruptPrefsKey = 'saved_reference_library.corrupt';

  final String legacyPath;
  KvReferenceLibraryStorage({required this.legacyPath});

  @override
  Future<ReferenceLibrary> load() async {
    final raw = await KvStore.readString(path: legacyPath, prefsKey: prefsKey);
    if (raw == null) return ReferenceLibrary();
    try {
      return ReferenceLibrary.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (e) {
      await KvStore.writeString(
          path: '$legacyPath.corrupt', prefsKey: corruptPrefsKey, value: raw);
      throw ReferenceLibraryCorruptException(corruptPrefsKey, e);
    }
  }

  @override
  Future<void> save(ReferenceLibrary library) => KvStore.writeString(
        path: legacyPath,
        prefsKey: prefsKey,
        value: jsonEncode(library.toJson()),
      );
}

/// Native storage: `reference_library/index.json` holds every entry's
/// metadata, and each original image is its own file under
/// `reference_library/images/<id>.<ext>`, with the real format's extension.
///
/// Saving a rename, a tag or a reorder now rewrites only the small index
/// instead of re-encoding every image as base64. Images are written once,
/// before the index that points at them, and every write goes through a temp
/// file + rename, so a crash leaves either the old or the new index, never a
/// truncated one.
///
/// The first load migrates the old single-blob `reference_library.json`: the
/// new files are written, then the old file is renamed to
/// `reference_library.json.migrated` (kept as a backup, never read again).
class FileReferenceLibraryStorage implements ReferenceLibraryStorage {
  static const int formatVersion = 2;

  final String baseDir;
  FileReferenceLibraryStorage({required this.baseDir});

  String get legacyPath => p.join(baseDir, 'reference_library.json');
  String get migratedLegacyPath => '$legacyPath.migrated';
  String get libraryDir => p.join(baseDir, 'reference_library');
  String get indexPath => p.join(libraryDir, 'index.json');
  String get imagesDir => p.join(libraryDir, 'images');

  /// Entry id → image path relative to [libraryDir], for images known to be
  /// on disk. Lets a save skip images that were already written.
  final Map<String, String> _imageFiles = {};

  /// Whether this session's load read a valid index (or migrated a readable
  /// legacy file, or found a genuinely empty library). Orphan images are only
  /// deleted when it is set: an index that was absent, from a newer version
  /// or of an unexpected shape says nothing about which images are wanted.
  bool _loadedCleanly = false;

  /// Set when the last load threw. Saving is then refused here as well as in
  /// [ReferenceLibraryNotifier]: writing an index next to images it does not
  /// list would let the next clean load delete them as orphans.
  bool _loadFailed = false;

  Future<void> _chain = Future.value();

  /// Serialises loads and saves so two saves never interleave their file
  /// writes and a load never sees half of a save.
  Future<T> _serial<T>(Future<T> Function() op) {
    final result = _chain.then((_) => op());
    _chain = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<ReferenceLibrary> load() => _serial(() async {
        try {
          final lib = await _load();
          _loadFailed = false;
          return lib;
        } catch (_) {
          _loadFailed = true;
          rethrow;
        }
      });

  @override
  Future<void> save(ReferenceLibrary library) => _serial(() async {
        if (_loadFailed) {
          throw StateError('reference library is read-only: it could not be '
              'loaded this session');
        }
        await _save(library);
      });

  Future<ReferenceLibrary> _load() async {
    _imageFiles.clear();
    _loadedCleanly = false;
    final index = File(indexPath);
    if (await index.exists()) {
      final raw = await index.readAsString();
      final Map<String, dynamic> json;
      try {
        json = jsonDecode(raw) as Map<String, dynamic>;
        _checkIndexShape(json);
      } catch (e) {
        throw ReferenceLibraryCorruptException(
            await _backupCorrupt(indexPath), e);
      }
      final lib = await _decodeIndex(json);
      _loadedCleanly = true;
      await _deleteOrphanImages(extraKeep: [
        ...lib.unreadableDirectorRefs,
        ...lib.unreadableVibeTransfers,
      ]);
      return lib;
    }

    final legacy = File(legacyPath);
    if (await legacy.exists()) {
      final raw = await legacy.readAsString();
      if (raw.trim().isNotEmpty) {
        final ReferenceLibrary lib;
        try {
          lib = ReferenceLibrary.fromJson(
              jsonDecode(raw) as Map<String, dynamic>);
        } catch (e) {
          throw ReferenceLibraryCorruptException(
              await _backupCorrupt(legacyPath), e);
        }
        // The legacy file is the whole library, so anything else in images/
        // is a leftover from an interrupted earlier migration.
        _loadedCleanly = true;
        // Migrate. If writing the new layout fails, the legacy file is left
        // where it is and the next launch tries again.
        await _save(lib);
        await legacy.rename(migratedLegacyPath);
        debugPrint('ReferenceLibrary: migrated ${lib.directorRefs.length} '
            'refs + ${lib.vibeTransfers.length} vibes to $libraryDir');
        return lib;
      }
    }

    // No index and nothing to migrate. With an empty (or absent) images/
    // folder that is a fresh library; with files in it the index was lost,
    // and saving an empty index would make every image an orphan.
    final images = Directory(imagesDir);
    if (await images.exists()) {
      final files = await images.list().where((e) => e is File).length;
      if (files > 0) {
        throw ReferenceLibraryIndexMissingException(imagesDir, files);
      }
    }
    _loadedCleanly = true;
    return ReferenceLibrary();
  }

  /// Rejects an index this version must not rewrite: one from a newer format
  /// (its fields may mean something else) or whose entry lists are not lists.
  /// Either would otherwise load as an empty library whose next save deletes
  /// every image.
  static void _checkIndexShape(Map<String, dynamic> json) {
    final version = json['version'];
    if (version is! int || version < 1) {
      throw FormatException('index has no valid version: $version');
    }
    if (version > formatVersion) {
      throw FormatException('index version $version is newer than '
          'this app understands ($formatVersion)');
    }
    for (final key in const ['directorRefs', 'vibeTransfers']) {
      if (!json.containsKey(key)) {
        throw FormatException('index has no "$key" list');
      }
      if (json[key] is! List) {
        throw FormatException('index "$key" is not a list');
      }
    }
  }

  /// Copies [path] to a `.corrupt` sibling (never replacing an earlier
  /// backup) and returns the copy's path.
  Future<String> _backupCorrupt(String path) async {
    var backup = '$path.corrupt';
    if (await File(backup).exists()) {
      backup = '$path.${DateTime.now().millisecondsSinceEpoch}.corrupt';
    }
    await File(path).copy(backup);
    return backup;
  }

  Future<ReferenceLibrary> _decodeIndex(Map<String, dynamic> json) async {
    final lib = ReferenceLibrary();
    final seenIds = <String>{};
    Future<void> decodeList<T>(
      Object? raw,
      T Function(Map<String, dynamic>, Uint8List) decode,
      String Function(T) idOf,
      T Function(T) withFreshId,
      List<T> out,
      List<Map<String, dynamic>> unreadable,
    ) async {
      if (raw is! List) return;
      for (final entry in raw) {
        if (entry is! Map<String, dynamic>) continue;
        try {
          final rel = _safeRelativeImagePath(entry['image']);
          if (rel == null) {
            throw const FormatException('entry has no valid image path');
          }
          final bytes = await File(p.join(libraryDir, rel)).readAsBytes();
          var item = decode(entry, bytes);
          // Ids name image files, so they must be unique; a repeated one
          // (hand edit, bad merge) gets a fresh id but keeps its own file.
          if (!seenIds.add(idOf(item))) {
            item = withFreshId(item);
            seenIds.add(idOf(item));
          }
          out.add(item);
          _imageFiles[idOf(item)] = rel;
        } catch (e) {
          debugPrint('ReferenceLibrary: keeping unreadable entry raw: $e');
          unreadable.add(entry);
        }
      }
    }

    await decodeList<SavedDirectorRef>(
        json['directorRefs'],
        (j, b) => SavedDirectorRef.fromJson(j, imageBytes: b),
        (r) => r.id,
        (r) => r.copyWith(id: newLibraryEntryId()),
        lib.directorRefs,
        lib.unreadableDirectorRefs);
    await decodeList<SavedVibeTransfer>(
        json['vibeTransfers'],
        (j, b) => SavedVibeTransfer.fromJson(j, imageBytes: b),
        (v) => v.id,
        (v) => v.copyWith(id: newLibraryEntryId()),
        lib.vibeTransfers,
        lib.unreadableVibeTransfers);
    return lib;
  }

  /// Only `images/<file>` is accepted, so a hand-edited index can never make
  /// the app read or later delete a file outside the library folder.
  static String? _safeRelativeImagePath(Object? raw) {
    if (raw is! String) return null;
    final parts = raw.split('/');
    if (parts.length != 2 || parts[0] != 'images') return null;
    final name = parts[1];
    if (name.isEmpty ||
        name.startsWith('.') ||
        name.contains('\\') ||
        name.contains(':') ||
        name.contains('..')) {
      return null;
    }
    return raw;
  }

  Future<void> _save(ReferenceLibrary library) async {
    // 1. Images first, so the index never points at a file that isn't there.
    Future<String> ensureImage(String id, Uint8List bytes) async {
      final known = _imageFiles[id];
      if (known != null) return known;
      final rel = 'images/${ImageFormat.detect(bytes).fileName(id)}';
      await kv_io.writeFileBytes(p.join(libraryDir, rel), bytes);
      _imageFiles[id] = rel;
      return rel;
    }

    final refs = <Map<String, dynamic>>[];
    for (final r in library.directorRefs) {
      final rel = await ensureImage(r.id, r.reference.originalImageBytes);
      refs.add(r.toJson(includeImage: false)..['image'] = rel);
    }
    final vibes = <Map<String, dynamic>>[];
    for (final v in library.vibeTransfers) {
      final rel = await ensureImage(v.id, v.vibe.originalImageBytes);
      vibes.add(v.toJson(includeImage: false)..['image'] = rel);
    }

    // 2. The index, atomically.
    await kv_io.writeFileString(
      indexPath,
      jsonEncode({
        'version': formatVersion,
        'directorRefs': [...refs, ...library.unreadableDirectorRefs],
        'vibeTransfers': [...vibes, ...library.unreadableVibeTransfers],
      }),
    );

    // 3. Only now drop images no entry points at any more.
    final live = {
      for (final r in library.directorRefs) r.id,
      for (final v in library.vibeTransfers) v.id,
    };
    _imageFiles.removeWhere((id, _) => !live.contains(id));
    if (!_loadedCleanly) return;
    await _deleteOrphanImages(extraKeep: [
      ...library.unreadableDirectorRefs,
      ...library.unreadableVibeTransfers,
    ]);
  }

  /// Deletes files in [imagesDir] that no entry references: leftovers from a
  /// delete, or from a crash between writing an image and the index.
  Future<void> _deleteOrphanImages(
      {List<Map<String, dynamic>> extraKeep = const []}) async {
    final dir = Directory(imagesDir);
    if (!await dir.exists()) return;
    final keep = <String>{
      for (final rel in _imageFiles.values) p.basename(rel),
      for (final raw in extraKeep)
        if (_safeRelativeImagePath(raw['image']) case final rel?)
          p.basename(rel),
    };
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (keep.contains(name)) continue;
      try {
        await entity.delete();
      } catch (e) {
        debugPrint('ReferenceLibrary: could not delete orphan $name: $e');
      }
    }
  }
}
