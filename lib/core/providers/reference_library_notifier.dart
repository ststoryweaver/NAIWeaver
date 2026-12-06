import 'package:flutter/foundation.dart';

import '../services/reference_library_service.dart';

/// The one in-memory copy of the saved reference library, shared by the
/// Precise Reference / Vibe Transfer managers, the saved-reference pickers and
/// the pack manager.
///
/// Before this every widget loaded the whole library (every original image as
/// base64) on open and rewrote all of it on each change, so two screens could
/// overwrite each other's edits and a failed read looked like an empty library
/// that the next save then made permanent. Now:
/// - the library is read once ([ensureLoaded]) and every change edits memory;
/// - writes are queued and coalesced: one runs at a time, and changes made
///   while it runs are written together right after;
/// - if the stored library cannot be parsed, [loadError] is set, a `.corrupt`
///   backup is kept, and every change is refused (returns false) so the
///   original is never overwritten.
class ReferenceLibraryNotifier extends ChangeNotifier {
  final ReferenceLibraryStorage _storage;

  ReferenceLibraryNotifier(this._storage);

  ReferenceLibrary _library = ReferenceLibrary();
  Future<void>? _loading;
  bool _loaded = false;
  ReferenceLibraryCorruptException? _loadError;
  Object? _saveError;

  Future<void>? _writing;
  bool _writePending = false;

  bool get isLoaded => _loaded;

  /// Set when the stored library exists but could not be parsed. The library
  /// is then read-only for this session.
  ReferenceLibraryCorruptException? get loadError => _loadError;

  /// The last write failure, cleared by the next successful write.
  Object? get saveError => _saveError;

  bool get isReadOnly => _loadError != null;

  List<SavedDirectorRef> get directorRefs =>
      List.unmodifiable(_library.directorRefs);
  List<SavedVibeTransfer> get vibeTransfers =>
      List.unmodifiable(_library.vibeTransfers);

  /// A snapshot (for pack export).
  ReferenceLibrary get snapshot => _library.copy();

  /// Loads the library on first call; later calls return the same future.
  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      _library = await _storage.load();
    } on ReferenceLibraryCorruptException catch (e) {
      debugPrint('ReferenceLibraryNotifier: $e');
      _loadError = e;
    } catch (e) {
      // An I/O error (permissions, locked file) is not proof the data is bad,
      // but saving over it would still lose it. Same treatment.
      debugPrint('ReferenceLibraryNotifier: load failed: $e');
      _loadError = ReferenceLibraryCorruptException('', e);
    }
    _loaded = true;
    notifyListeners();
  }

  Future<bool> _mutate(void Function(ReferenceLibrary lib) change) async {
    await ensureLoaded();
    if (isReadOnly) return false;
    change(_library);
    notifyListeners();
    _schedulePersist();
    return true;
  }

  void _schedulePersist() {
    _writePending = true;
    _writing ??= _drainWrites();
  }

  Future<void> _drainWrites() async {
    try {
      while (_writePending) {
        _writePending = false;
        try {
          await _storage.save(_library.copy());
          if (_saveError != null) {
            _saveError = null;
            notifyListeners();
          }
        } catch (e) {
          debugPrint('ReferenceLibraryNotifier: save failed: $e');
          _saveError = e;
          notifyListeners();
        }
      }
    } finally {
      _writing = null;
    }
  }

  /// Completes once every queued write has finished (used on app close and in
  /// tests).
  Future<void> flush() async {
    while (_writing != null) {
      await _writing;
    }
  }

  // ── Precise Reference ────────────────────────────────────────────────

  Future<bool> addDirectorRef(SavedDirectorRef ref) => _mutate((lib) {
        lib.directorRefs = [...lib.directorRefs, _withUniqueId(lib, ref)];
      });

  Future<bool> updateDirectorRef(SavedDirectorRef ref) => _mutate((lib) {
        lib.directorRefs = [
          for (final r in lib.directorRefs) r.id == ref.id ? ref : r
        ];
      });

  Future<bool> removeDirectorRef(String id) => _mutate((lib) {
        lib.directorRefs = lib.directorRefs.where((r) => r.id != id).toList();
      });

  /// Moves the entry [id] to sit just before [beforeId] (or to the end when
  /// [beforeId] is null). Ids rather than indices, so a reorder made in a
  /// filtered view lands where the user dropped it.
  Future<bool> moveDirectorRef(String id, {String? beforeId}) =>
      _mutate((lib) => lib.directorRefs = _move(lib.directorRefs, id,
          beforeId, (r) => r.id));

  // ── Vibe Transfer ────────────────────────────────────────────────────

  Future<bool> addVibe(SavedVibeTransfer vibe) => _mutate((lib) {
        lib.vibeTransfers = [...lib.vibeTransfers, _withUniqueVibeId(lib, vibe)];
      });

  Future<bool> updateVibe(SavedVibeTransfer vibe) => _mutate((lib) {
        lib.vibeTransfers = [
          for (final v in lib.vibeTransfers) v.id == vibe.id ? vibe : v
        ];
      });

  Future<bool> removeVibe(String id) => _mutate((lib) {
        lib.vibeTransfers =
            lib.vibeTransfers.where((v) => v.id != id).toList();
      });

  Future<bool> moveVibe(String id, {String? beforeId}) => _mutate((lib) =>
      lib.vibeTransfers =
          _move(lib.vibeTransfers, id, beforeId, (v) => v.id));

  // ── Pack import ──────────────────────────────────────────────────────

  /// Merges imported entries, replacing an existing entry with the same name
  /// (the behaviour pack import always had). Imported entries always get a
  /// fresh id so they can never collide with, or overwrite the image file of,
  /// an unrelated entry.
  Future<bool> importEntries({
    List<SavedDirectorRef> refs = const [],
    List<SavedVibeTransfer> vibes = const [],
  }) =>
      _mutate((lib) {
        final newRefs = List.of(lib.directorRefs);
        for (final ref in refs) {
          final fresh = ref.copyWith(id: newLibraryEntryId());
          final i = newRefs.indexWhere((r) => r.name == ref.name);
          if (i >= 0) {
            newRefs[i] = fresh;
          } else {
            newRefs.add(fresh);
          }
        }
        final newVibes = List.of(lib.vibeTransfers);
        for (final vibe in vibes) {
          final fresh = vibe.copyWith(id: newLibraryEntryId());
          final i = newVibes.indexWhere((v) => v.name == vibe.name);
          if (i >= 0) {
            newVibes[i] = fresh;
          } else {
            newVibes.add(fresh);
          }
        }
        lib.directorRefs = newRefs;
        lib.vibeTransfers = newVibes;
      });

  static SavedDirectorRef _withUniqueId(
          ReferenceLibrary lib, SavedDirectorRef ref) =>
      _idTaken(lib, ref.id) ? ref.copyWith(id: newLibraryEntryId()) : ref;

  static SavedVibeTransfer _withUniqueVibeId(
          ReferenceLibrary lib, SavedVibeTransfer vibe) =>
      _idTaken(lib, vibe.id) ? vibe.copyWith(id: newLibraryEntryId()) : vibe;

  static bool _idTaken(ReferenceLibrary lib, String id) =>
      lib.directorRefs.any((r) => r.id == id) ||
      lib.vibeTransfers.any((v) => v.id == id);

  static List<T> _move<T>(
      List<T> list, String id, String? beforeId, String Function(T) idOf) {
    final from = list.indexWhere((e) => idOf(e) == id);
    if (from < 0 || id == beforeId) return list;
    final out = List.of(list);
    final item = out.removeAt(from);
    final to = beforeId == null
        ? out.length
        : out.indexWhere((e) => idOf(e) == beforeId);
    out.insert(to < 0 ? out.length : to, item);
    return out;
  }
}
