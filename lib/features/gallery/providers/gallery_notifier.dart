import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import '../../../core/services/kv_store_io.dart'
    show fileRetryDelays, isFileInUse;
import '../../../core/services/preferences_service.dart';
import '../../../core/utils/image_utils.dart';
import '../../../core/utils/unique_file_path.dart';
import '../../../core/utils/web_download.dart';
import '../../tools/canvas/services/canvas_gallery_service.dart';
import '../models/gallery_album.dart';
import '../services/album_service.dart';
import '../services/gallery_import_service.dart';
import '../services/guest_list.dart';

class ImportResult {
  final int total;
  final int succeeded;
  final int withMetadata;
  final int converted;
  final List<String> errors;
  final List<File> filesWithMetadata;

  ImportResult({
    required this.total,
    required this.succeeded,
    required this.withMetadata,
    required this.converted,
    required this.errors,
    this.filesWithMetadata = const [],
  });
}

enum GallerySortMode { dateDesc, dateAsc, nameAsc, nameDesc, sizeDesc, sizeAsc, dateAddedDesc, dateAddedAsc }

class GalleryItem {
  final File file;
  DateTime date;
  DateTime? dateAdded;
  final int fileSize;
  Map<String, String>? metadata;
  String? prompt;
  bool isFavorite;
  bool isDemoSafe;
  bool hasCanvasState;

  /// The file as last seen; null if that is not known.
  FileStamp? stamp;

  /// Path the Guest List checks go by.
  late final String path = p.normalize(file.path);

  GalleryItem({
    required this.file,
    required this.date,
    this.dateAdded,
    this.fileSize = 0,
    this.metadata,
    this.prompt,
    this.isFavorite = false,
    this.isDemoSafe = false,
    this.hasCanvasState = false,
    this.stamp,
  });

  String get basename => p.basename(file.path);
}

class GalleryNotifier extends ChangeNotifier {
  String outputDir;
  final PreferencesService _prefs;
  late final AlbumService _albumService;
  final GalleryImportService _importService = GalleryImportService();
  List<GalleryItem> _items = [];
  bool _isLoading = false;
  String _searchQuery = "";
  Set<String> _favorites = {};
  bool _showFavoritesOnly = false;
  late final GuestList _guestList;

  /// Fingerprints taken since the app started, by path. A null hash means the
  /// file could not be read. Recent: written so shortly before that another
  /// change might not show in the stamp.
  final Map<String, ({FileStamp? stamp, String? hash, bool recent})> _prints =
      {};
  final Map<String, FileStamp> _stamps = {};
  Future<void>? _checking;

  /// Goes up when files were scanned or replaced: fingerprints being taken at
  /// that moment may be of the files before, and are taken again.
  int _filesSeen = 0;
  bool _disposed = false;
  bool _demoMode = false;
  GallerySortMode _sortMode = GallerySortMode.dateDesc;
  String? _activeAlbumId;
  List<String> _clipboard = [];

  /// Number of the latest scan; an older one must not replace its result.
  int _scanId = 0;

  List<GalleryItem> get items => _items;
  bool get isLoading => _isLoading;
  String get searchQuery => _searchQuery;
  bool get showFavoritesOnly => _showFavoritesOnly;
  bool get demoMode => _demoMode;
  GallerySortMode get sortMode => _sortMode;
  List<GalleryAlbum> get albums => _albumService.albums;
  String? get activeAlbumId => _activeAlbumId;
  List<String> get clipboard => _clipboard;
  bool get hasClipboard => _clipboard.isNotEmpty;

  set showFavoritesOnly(bool value) {
    _showFavoritesOnly = value;
    notifyListeners();
  }

  /// How often Guest Mode was switched. A job compares it before and after to
  /// tell whether its screen went away because of that.
  static int get guestSwitches => _guestSwitches;
  static int _guestSwitches = 0;

  /// Search, album, favorites filter and copied images from before Guest Mode
  /// was turned on. A search text or an album can be private too, and what a
  /// guest leaves behind must not reach the user.
  ({String search, String? album, bool favorites, List<String> clipboard})?
      _viewBeforeGuest;

  /// Albums made while Guest Mode is on: they show although still empty.
  final Set<String> _guestAlbums = {};

  set demoMode(bool value) {
    if (value != _demoMode) {
      _guestSwitches++;
      final before = _viewBeforeGuest;
      _viewBeforeGuest = value
          ? (
              search: _searchQuery,
              album: _activeAlbumId,
              favorites: _showFavoritesOnly,
              clipboard: _clipboard,
            )
          : null;
      _searchQuery = value ? '' : before?.search ?? '';
      _activeAlbumId = value ? null : before?.album;
      _showFavoritesOnly = value ? false : before?.favorites ?? false;
      _clipboard = value ? [] : before?.clipboard ?? [];
      _guestAlbums.clear();
    }
    _demoMode = value;
    _prefs.setDemoMode(value);
    notifyListeners();
  }

  /// What may be shown: every image, or only the Guest List while Guest Mode
  /// is on. Everything that shows, counts or exports images uses this (or
  /// [activeItems]); [items] and [allItems] ignore Guest Mode.
  List<GalleryItem> get visibleItems => _demoMode
      ? _items.where((item) => item.isDemoSafe).toList()
      : _items;

  /// Albums that may be shown. While Guest Mode is on an album without a
  /// Guest List image is left out, name and all: the name alone can say what
  /// is being hidden.
  List<GalleryAlbum> get visibleAlbums {
    if (!_demoMode) return _albumService.albums;
    final names = {for (final item in visibleItems) item.basename};
    return _albumService.albums
        .where((a) =>
            _guestAlbums.contains(a.id) || a.imageBasenames.any(names.contains))
        .toList();
  }

  List<GalleryItem> get filteredItems {
    if (_searchQuery.isEmpty) return _items;
    final query = _searchQuery.toLowerCase();
    return _items.where((item) {
      final prompt = item.prompt?.toLowerCase() ?? "";
      return prompt.contains(query);
    }).toList();
  }

  List<GalleryItem> get activeItems {
    var list = _searchQuery.isEmpty ? _items : filteredItems;
    if (_demoMode) {
      list = list.where((item) => item.isDemoSafe).toList();
    }
    if (_showFavoritesOnly) {
      list = list.where((item) => item.isFavorite).toList();
    }
    if (_activeAlbumId != null) {
      final album = _albumService.albums.where((a) => a.id == _activeAlbumId).firstOrNull;
      if (album != null) {
        list = list.where((item) => album.imageBasenames.contains(item.basename)).toList();
      }
    }
    return _applySortMode(list);
  }

  List<GalleryItem> _applySortMode(List<GalleryItem> list) {
    final sorted = List<GalleryItem>.from(list);
    switch (_sortMode) {
      case GallerySortMode.dateDesc:
        sorted.sort((a, b) => b.date.compareTo(a.date));
      case GallerySortMode.dateAsc:
        sorted.sort((a, b) => a.date.compareTo(b.date));
      case GallerySortMode.nameAsc:
        sorted.sort((a, b) => a.basename.compareTo(b.basename));
      case GallerySortMode.nameDesc:
        sorted.sort((a, b) => b.basename.compareTo(a.basename));
      case GallerySortMode.sizeDesc:
        sorted.sort((a, b) => b.fileSize.compareTo(a.fileSize));
      case GallerySortMode.sizeAsc:
        sorted.sort((a, b) => a.fileSize.compareTo(b.fileSize));
      case GallerySortMode.dateAddedDesc:
        sorted.sort((a, b) => (b.dateAdded ?? b.date).compareTo(a.dateAdded ?? a.date));
      case GallerySortMode.dateAddedAsc:
        sorted.sort((a, b) => (a.dateAdded ?? a.date).compareTo(b.dateAdded ?? b.date));
    }
    return sorted;
  }

  void setSortMode(GallerySortMode mode) {
    _sortMode = mode;
    notifyListeners();
  }

  /// All items ignoring Guest Mode (for the Guest List editor).
  List<GalleryItem> get allItems => _items;

  GalleryNotifier({required this.outputDir, required PreferencesService prefs})
      : _prefs = prefs {
    _albumService = AlbumService(prefs: _prefs);
    _favorites = _prefs.favorites;
    _guestList = GuestList.load(_prefs.gallery);
    _demoMode = _prefs.demoMode;
    refresh();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void setOutputDir(String dir) {
    if (!p.equals(dir, outputDir) && _guestList.pending.isNotEmpty) {
      // Names of the old folder say nothing about files in the new one. Those
      // whose file was found already are fine.
      final found = {for (final path in _guestList.approving.keys) p.basename(path)};
      _guestList.giveUp(
          _guestList.pending.where((name) => !found.contains(name)),
          tell: true);
      _saveGuestList();
    }
    outputDir = dir;
    refresh();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  Future<void> refresh() async {
    final scanId = ++_scanId;
    _isLoading = true;
    notifyListeners();

    if (kIsWeb) {
      // No filesystem on web — gallery starts empty. Generated images
      // are returned as bytes for browser download instead of being
      // written to disk.
      _items = [];
      _isLoading = false;
      notifyListeners();
      return;
    }

    try {
      final dir = Directory(outputDir);
      if (await dir.exists()) {
        final newItems = await _scan(dir);
        final waiting = await _waitingForSdMove();

        if (scanId != _scanId) return;

        // Sort by date descending (newest first)
        newItems.sort((a, b) => b.date.compareTo(a.date));
        _items = newItems;
        _applyFavorites();
        _filesSeen++;
        for (final item in _items) {
          _restamp(item.path, item.stamp);
        }
        _prints.removeWhere((_, print) => print.recent || print.hash == null);
        _bindOldNames(waiting);
        _applyGuestList();
        _applyCanvasState();

        // Start indexing metadata and recovering original dates in background
        _indexMetadata();
        _recoverOriginalDates();

        // Images appearing one by one would move under a guest's finger.
        if (_demoMode) await _checkGuestList();
      }
    } catch (e) {
      debugPrint("Gallery refresh error: $e");
    } finally {
      if (scanId == _scanId) {
        _isLoading = false;
        if (!_disposed) notifyListeners();
      }
    }
    await _checkGuestList();
  }

  Future<List<GalleryItem>> _scan(Directory dir) async {
    // Recursive: custom save-path patterns (issue #27) file images into
    // auto-created subfolders like 2026/06/11, and those must survive an
    // app restart in the gallery just like flat saves.
    final List<FileSystemEntity> entities =
        await dir.list(recursive: true, followLinks: false).toList();
    final List<GalleryItem> newItems = [];

    for (var entity in entities) {
      final ext = entity is File ? p.extension(entity.path).toLowerCase() : '';
      if (entity is File && (ext == '.png' || ext == '.webp')) {
        if (CanvasGalleryService.isLayerSidecar(entity.path)) continue;
        final stat = await entity.stat();
        // An interrupted write can leave a 0-byte file behind; indexing
        // it produces a tile that can never render (issue #24).
        if (stat.size <= 0) continue;
        newItems.add(GalleryItem(
          file: entity,
          date: stat.modified,
          dateAdded: stat.modified,
          fileSize: stat.size,
          stamp: stampOf(stat),
        ));
      }
    }
    return newItems;
  }

  /// Files an unfinished SD move left in the old folder, for
  /// [_bindOldNames]. Null if that folder can't be read.
  Future<Map<String, FileStamp>?> _waitingForSdMove() async {
    final source = _prefs.sdMigrationSource;
    if (_guestList.pending.isEmpty || source.isEmpty) return const {};
    try {
      return {
        for (final item in await _scan(Directory(source)))
          if (item.stamp case final stamp?) item.path: stamp,
      };
    } catch (e) {
      debugPrint('Files waiting for the SD move are not readable: $e');
      return null;
    }
  }

  /// Drops entries whose backing file no longer exists — e.g. deleted with a
  /// file manager while the app was running (issue #24), and hides replaced
  /// files from guests until they were checked. Unlike [refresh],
  /// this keeps existing items (and their indexed metadata) untouched, so
  /// it's cheap enough to run every time the gallery opens.
  Future<void> reconcileWithDisk() async {
    if (kIsWeb) return;
    final missing = <GalleryItem>{};
    var replaced = false;
    final items = List.of(_items);
    const batch = 128;
    for (var i = 0; i < items.length; i += batch) {
      await Future.wait(items.skip(i).take(batch).map((item) async {
        final before = item.stamp;
        final stat = await item.file.stat();
        if (stat.type == FileSystemEntityType.notFound) {
          missing.add(item);
        } else if (item.stamp == before && stampOf(stat) != before) {
          _setStamp(item, stampOf(stat));
          _filesSeen++;
          replaced = true;
        }
      }));
    }
    if (_disposed || (missing.isEmpty && !replaced)) return;
    if (missing.isNotEmpty) {
      _items = List.of(_items)..removeWhere(missing.contains);
    }
    _applyGuestList();
    _checkGuestList();
    notifyListeners();
  }

  Future<void> _indexMetadata() async {
    // A copy: images are added to the list while these are read.
    for (var item in List.of(_items)) {
      if (_disposed) return;
      if (item.prompt == null) {
        final metadata = await getMetadata(item);
        if (metadata != null && metadata.containsKey('Comment')) {
          final settings = parseCommentJson(metadata['Comment']!);
          item.prompt = settings?['prompt']?.toString() ?? "";
          if (_searchQuery.isNotEmpty) {
            notifyListeners();
          }
        } else {
          item.prompt = ""; // Mark as tried
        }
      }
    }
  }

  /// Recovers original creation dates from OriginalDate PNG text chunks.
  /// This corrects dates that were lost due to setLastModified failures
  /// (e.g., some Android versions) by reading the embedded chunk.
  Future<void> _recoverOriginalDates() async {
    bool changed = false;
    for (final item in List.of(_items)) {
      if (_disposed) return;
      try {
        final metadata = await getMetadata(item);
        if (metadata != null && metadata.containsKey('OriginalDate')) {
          final origDate = DateTime.tryParse(metadata['OriginalDate']!);
          if (origDate != null && origDate != item.date) {
            item.date = origDate;
            changed = true;
          }
        }
      } catch (_) {}
    }
    if (changed && !_disposed) notifyListeners();
  }

  Future<Map<String, String>?> getMetadata(GalleryItem item) async {
    if (item.metadata != null) return item.metadata;

    try {
      final bytes = await item.file.readAsBytes();
      final metadata = await compute(extractMetadata, bytes);
      item.metadata = metadata;
      return metadata;
    } catch (e) {
      debugPrint("Error extracting metadata for ${item.file.path}: $e");
      return null;
    }
  }

  /// [deleteItems] for one image. False when it could not be deleted.
  Future<bool> deleteItem(GalleryItem item) async =>
      (await deleteItems([item])).isEmpty;

  void addFile(File file, DateTime date, {String? albumId}) {
    // Evict any cached decode for this path. Flutter's FileImage caches by
    // path; if a previous file at this exact path was decoded earlier
    // (e.g. ML save with a stable filename, or a user-replaced file), the
    // cache would otherwise serve the stale bitmap.
    FileImage(file).evict();

    final newItem = GalleryItem(
      file: file,
      date: date,
      dateAdded: DateTime.now(),
      stamp: kIsWeb ? null : stampOf(file.statSync()),
    );
    // Whatever was known about this path was another file.
    _restamp(newItem.path, newItem.stamp);
    _prints.remove(newItem.path);
    _filesSeen++;
    final wasApproving = _guestList.approving.remove(newItem.path) != null;
    // A name waiting for its file was not given to this one.
    final wasPending = _guestList.pending.contains(newItem.basename);
    if (wasPending) _guestList.giveUp([newItem.basename], tell: true);
    if (wasApproving || wasPending) _saveGuestList();
    _items.insert(0, newItem);
    for (final item in _items) {
      if (item.path == newItem.path) _setStamp(item, newItem.stamp);
    }
    _applyGuestList();
    _checkGuestList();

    // Auto-add to album: explicit > default save album (no active album fallback)
    final targetAlbum = albumId ?? _prefs.defaultSaveAlbumId;
    if (targetAlbum != null) {
      _albumService.addToAlbum(targetAlbum, [newItem.basename]);
    }

    notifyListeners();

    // Trigger metadata indexing for this new item
    _indexMetadataForItem(newItem);
  }

  /// A path for [filename] in the output directory that does not overwrite
  /// an existing file (`name_(2).png`, …).
  Future<String> _freeOutputPath(String filename) {
    final ext = p.extension(filename);
    return uniqueFilePath(outputDir, p.basenameWithoutExtension(filename),
        ext.isEmpty ? 'png' : ext.substring(1));
  }

  /// Save an ML-processed result (BG removal, upscale) to the output directory,
  /// or download it in a browser, which has none. Throws when that fails.
  Future<void> saveMLResult(Uint8List bytes, String filename) async {
    if (kIsWeb) {
      if (!downloadBytes(bytes, filename)) {
        throw StateError('the download did not start');
      }
      return;
    }
    final destPath = await _freeOutputPath(filename);
    final file = File(destPath);
    await file.writeAsBytes(bytes);
    addFile(file, DateTime.now());
  }

  /// Save an ML result with metadata copied from the source image.
  Future<void> saveMLResultWithMetadata(Uint8List bytes, String filename, {Uint8List? sourceBytes}) async {
    Uint8List finalBytes = bytes;
    if (sourceBytes != null) {
      final result = await compute(convertToPngPreservingMetadata, {
        'bytes': bytes,
        'originalBytes': sourceBytes,
      });
      if (result != null) finalBytes = result;
    }
    await saveMLResult(finalBytes, filename);
  }

  Future<ImportResult> importFiles(
    List<String> filePaths, {
    void Function(int current, int total)? onProgress,
  }) {
    return _importService.importFiles(
      filePaths,
      outputDir: outputDir,
      onFileImported: (file, date) => addFile(file, date, albumId: _activeAlbumId),
      onProgress: onProgress,
    );
  }

  Future<void> _indexMetadataForItem(GalleryItem item) async {
    if (item.prompt == null) {
      final metadata = await getMetadata(item);
      if (metadata != null && metadata.containsKey('Comment')) {
        final settings = parseCommentJson(metadata['Comment']!);
        item.prompt = settings?['prompt']?.toString() ?? "";
        notifyListeners();
      } else {
        item.prompt = "";
      }
    }
  }

  void _applyCanvasState() {
    for (final item in _items) {
      item.hasCanvasState = CanvasGalleryService.hasCanvasState(item.file.path);
    }
  }

  // — Guest List —
  //
  // An approval belongs to an image: its file name and a fingerprint of its
  // content. A file with an approved name is hidden from guests until its
  // fingerprint was taken and matches.

  /// Whether files are being fingerprinted.
  bool get isCheckingGuestList => _checking != null;

  bool _isListed(GalleryItem item) {
    final stamp = item.stamp;
    if (stamp == null) return false;
    final mine = _guestList.approving[item.path];
    // The user picked this very file: no need to wait for the fingerprint.
    if (mine != null && mine.byUser && mine.stamp == stamp) return true;
    final hash = _hashOf(item);
    return hash != null &&
        (_guestList.approved[item.basename]?.contains(hash) ?? false);
  }

  /// The fingerprint of [item], if it was taken of the file as it is now.
  String? _hashOf(GalleryItem item) {
    final print = _prints[item.path];
    return print != null && print.stamp == item.stamp ? print.hash : null;
  }

  void _applyGuestList() {
    for (final item in _items) {
      item.isDemoSafe = _isListed(item);
    }
  }

  void _saveGuestList() => _guestList.save();

  /// Notes that the file at [path] is now as [stamp] says. The picture decoded
  /// from an earlier file there must not be shown for the new one.
  void _restamp(String path, FileStamp? stamp) {
    final before = _stamps[path];
    if (before != null && before != stamp) {
      // Thumbnails are cached under keys that cannot be evicted by path.
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
    }
    if (stamp != null) _stamps[path] = stamp;
  }

  /// [_restamp] for a listed [item]. What was read from the file before goes.
  void _setStamp(GalleryItem item, FileStamp? stamp) {
    _restamp(item.path, stamp);
    if (item.stamp == stamp) return;
    item
      ..stamp = stamp
      ..metadata = null
      ..prompt = null;
    _indexMetadataForItem(item);
  }

  /// Fingerprints what is being approved, and the files with a listed name.
  /// One run at a time; it takes up what is added meanwhile.
  Future<void> _checkGuestList() {
    if (kIsWeb || _nextToCheck().isEmpty) return _checking ?? Future.value();
    return _checking ??= _runGuestListCheck();
  }

  List<String> _nextToCheck() {
    const batch = 128;
    final paths = _guestList.approving.keys.take(batch).toSet();
    for (final item in _items) {
      if (paths.length >= batch) break;
      if (!_guestList.approved.containsKey(item.basename)) continue;
      final print = _prints[item.path];
      if (print == null || print.stamp != item.stamp) paths.add(item.path);
    }
    return paths.toList();
  }

  Future<void> _runGuestListCheck() async {
    final unsaved = Stopwatch()..start();
    var changed = false;
    try {
      while (!_disposed) {
        final paths = _nextToCheck();
        if (paths.isEmpty) break;
        final filesSeen = _filesSeen;
        List<Fingerprint?> prints;
        try {
          prints = await compute(fingerprintFiles, paths);
        } catch (e) {
          debugPrint('Guest List check failed: $e');
          prints = List.filled(paths.length, null);
        }
        if (_disposed) break;
        if (filesSeen != _filesSeen) continue;
        final now = DateTime.now().microsecondsSinceEpoch;
        final results = Map.fromIterables(paths, prints);
        for (final item in _items) {
          if (!results.containsKey(item.path)) continue;
          final stamp = results[item.path]?.stamp;
          if (stamp != null) _setStamp(item, stamp);
          _prints[item.path] = (stamp: item.stamp, hash: null, recent: true);
        }
        results.forEach((path, print) {
          if (print != null) {
            _prints[path] = (
              stamp: print.stamp,
              hash: print.hash,
              // Some file systems keep the time in steps of 2 seconds.
              recent: now - print.stamp.modified < 3000000,
            );
          }
          final approving = _guestList.approving.remove(path);
          if (approving == null) return;
          changed = true;
          final name = p.basename(path);
          if (print != null && print.stamp == approving.stamp) {
            (_guestList.approved[name] ??= {}).add(print.hash);
            _guestList.pending.remove(name);
          } else if (!approving.byUser) {
            _guestList.giveUp([name], tell: true);
          }
        });
        _applyGuestList();
        if (changed && unsaved.elapsedMilliseconds > 2000) {
          _saveGuestList();
          changed = false;
          unsaved.reset();
        }
        notifyListeners();
      }
    } finally {
      // In the same step as the last look for work, so nothing is missed.
      _checking = null;
      if (changed) _saveGuestList();
    }
    if (!_disposed) notifyListeners();
  }

  /// Finds the file of each name on a list from before fingerprints existed.
  /// Only after a complete scan of the user's library, and only if there is
  /// exactly one. [waiting] are the files an unfinished SD move has not moved
  /// yet, null if they can't be read.
  void _bindOldNames(Map<String, FileStamp>? waiting) {
    if (_guestList.pending.isEmpty || waiting == null) return;
    // The custom folder is missing, and this is the default one instead.
    final custom = _prefs.customOutputDir;
    if (custom.isNotEmpty && !p.equals(custom, outputDir)) return;
    final files = <String, Map<String, FileStamp?>>{};
    waiting.forEach((path, stamp) =>
        (files[p.basename(path)] ??= {})[path] = stamp);
    for (final item in _items) {
      (files[item.basename] ??= {})[item.path] = item.stamp;
    }
    for (final name in _guestList.pending.toList()) {
      final found = files[name];
      final stamp = found?.length == 1 ? found!.values.single : null;
      if (stamp != null) {
        _guestList.approving[found!.keys.single] = (stamp: stamp, byUser: false);
      } else {
        // Without a single image the folder may be the wrong one: say so.
        _guestList.giveUp([name], tell: found != null || files.isEmpty);
      }
    }
    _saveGuestList();
  }

  void toggleDemoSafe(GalleryItem item) =>
      item.isDemoSafe ? removeFromDemoSafe([item]) : addToDemoSafe([item]);

  void addToDemoSafe(List<GalleryItem> items) {
    if (kIsWeb) return;
    for (final item in items) {
      final stamp = item.stamp ??= stampOf(item.file.statSync());
      if (stamp == null) continue;
      _guestList.pending.remove(item.basename);
      _guestList.approving[item.path] = (stamp: stamp, byUser: true);
      item.isDemoSafe = true;
    }
    _applyGuestList();
    _saveGuestList();
    _checkGuestList();
    notifyListeners();
  }

  void removeFromDemoSafe(List<GalleryItem> items) {
    _withdraw(items);
    _applyGuestList();
    _saveGuestList();
    notifyListeners();
  }

  /// Takes the images of [items] off the list, wherever they are. Where the
  /// content is not known (yet), everything approved under the name goes.
  void _withdraw(List<GalleryItem> items) {
    final names = {for (final item in items) item.basename};
    final unfinished = <String>{};
    _guestList.approving.removeWhere((path, _) {
      final name = p.basename(path);
      if (!names.contains(name)) return false;
      unfinished.add(name);
      return true;
    });
    for (final item in items) {
      final name = item.basename;
      item.isDemoSafe = false;
      _guestList.pending.remove(name);
      final hash = unfinished.contains(name) ? null : _hashOf(item);
      final approved = _guestList.approved[name]?..remove(hash);
      if (hash == null || (approved?.isEmpty ?? false)) {
        _guestList.approved.remove(name);
      }
    }
  }

  /// An SD move had to rename a file: what is approved as [from] is approved
  /// as [to] too. The content still has to match.
  void approveRenamed(String from, String to) {
    final hashes = _guestList.approved[from];
    if (hashes == null) return;
    (_guestList.approved[to] ??= {}).addAll(hashes);
    _saveGuestList();
    _checkGuestList();
  }

  /// Empties the list, also of images in other folders.
  void clearDemoSafe() {
    _guestList.clear();
    _applyGuestList();
    _saveGuestList();
    notifyListeners();
  }

  /// Images in this library that are on the Guest List.
  int get demoSafeCount => _items.where((item) => item.isDemoSafe).length;

  /// How many images have to be approved again because the list of an older
  /// version did not say which file was meant.
  int get guestReapprovals => isCheckingGuestList ? 0 : _guestList.notice;

  /// [guestReapprovals], to be told now: it is 0 from then on.
  int takeGuestReapprovals() {
    final count = guestReapprovals;
    if (count > 0) {
      _guestList.notice = 0;
      _saveGuestList();
    }
    return count;
  }

  /// Names without a file are kept: the folder may be switched back.
  void _applyFavorites() {
    for (final item in _items) {
      item.isFavorite = _favorites.contains(item.basename);
    }
  }

  void toggleFavorite(GalleryItem item) {
    item.isFavorite = !item.isFavorite;
    if (item.isFavorite) {
      _favorites.add(item.basename);
    } else {
      _favorites.remove(item.basename);
    }
    _prefs.setFavorites(_favorites);
    notifyListeners();
  }

  void addToFavorites(List<GalleryItem> items) {
    for (final item in items) {
      item.isFavorite = true;
      _favorites.add(item.basename);
    }
    _prefs.setFavorites(_favorites);
    notifyListeners();
  }

  /// Deletes the files of [items] and returns the images that could not be
  /// deleted. Those keep their place, approval and favorite.
  ///
  /// Windows refuses to delete an open file, and the app itself has one open
  /// while it reads the metadata or takes the fingerprint, so files in use are
  /// tried again. All of them share the waits: a folder that refuses every
  /// delete takes a second, not a second per image.
  Future<List<GalleryItem>> deleteItems(List<GalleryItem> items) async {
    final failed = <GalleryItem>[];
    var left = items;
    for (var attempt = 0; left.isNotEmpty; attempt++) {
      if (attempt > 0) await Future<void>.delayed(fileRetryDelays[attempt - 1]);
      final inUse = <GalleryItem>[];
      for (final item in left) {
        try {
          if (await item.file.exists()) await item.file.delete();
        } catch (e) {
          if (attempt < fileRetryDelays.length && isFileInUse(e)) {
            inUse.add(item);
          } else {
            debugPrint("Error deleting file: $e");
            failed.add(item);
          }
          continue;
        }
        try {
          await CanvasGalleryService.deleteSidecars(item.file.path);
        } catch (e) {
          debugPrint("Error deleting canvas sidecars: $e");
        }
        _forgetDeleted(item);
      }
      left = inUse;
      // Before any wait, so that no deleted image is listed meanwhile.
      _prefs.setFavorites(_favorites);
      _applyGuestList();
      _saveGuestList();
      if (!_disposed) notifyListeners();
    }
    return failed;
  }

  /// Removes a deleted [item] with its approval and favorite. Another image with
  /// that name (in a different subfolder) keeps the favorite if it is one.
  void _forgetDeleted(GalleryItem item) {
    final name = item.basename;
    _items = _items.where((i) => i.file.path != item.file.path).toList();
    _withdraw([item]);
    _prints.remove(item.path);
    final keepFavorite =
        _items.any((i) => i.basename == name && i.isFavorite);
    if (!keepFavorite) _favorites.remove(name);
  }

  // — Clipboard —

  void copyToClipboard(List<GalleryItem> items) {
    _clipboard = items.map((i) => i.basename).toList();
    notifyListeners();
  }

  void pasteToAlbum(String albumId) {
    if (_clipboard.isNotEmpty) {
      _albumService.addToAlbum(albumId, _clipboard);
      _clipboard = [];
      notifyListeners();
    }
  }

  void clearClipboard() {
    _clipboard = [];
    notifyListeners();
  }

  // — Albums —

  void setActiveAlbum(String? albumId) {
    _activeAlbumId = albumId;
    notifyListeners();
  }

  void createAlbum(String name) {
    _albumService.createAlbum(name);
    if (_demoMode) _guestAlbums.add(_albumService.albums.last.id);
    notifyListeners();
  }

  /// Merges imported albums (from a backup pack) into the gallery, keyed by id.
  /// False when they could not be stored.
  Future<bool> importAlbums(List<GalleryAlbum> albums) async {
    final saved = await _albumService.addOrReplaceAlbums(albums);
    notifyListeners();
    return saved;
  }

  void reorderAlbum(int oldIndex, int newIndex) {
    // The positions belong to the full list, which is not what is shown.
    if (_demoMode) return;
    _albumService.reorderAlbum(oldIndex, newIndex);
    notifyListeners();
  }

  void deleteAlbum(String id) {
    _albumService.deleteAlbum(id);
    if (_activeAlbumId == id) _activeAlbumId = null;
    notifyListeners();
  }

  void renameAlbum(String id, String newName) {
    _albumService.renameAlbum(id, newName);
    notifyListeners();
  }

  void addToAlbum(String albumId, List<GalleryItem> items) {
    _albumService.addToAlbum(albumId, items.map((i) => i.basename).toList());
    notifyListeners();
  }

  void addToAlbumByBasename(String albumId, String basename) {
    _albumService.addToAlbum(albumId, [basename]);
    notifyListeners();
  }

  void removeFromAlbum(String albumId, List<GalleryItem> items) {
    _albumService.removeFromAlbum(albumId, items.map((i) => i.basename).toList());
    notifyListeners();
  }

  /// Images of the album that may be shown (see [visibleItems]).
  int albumItemCount(String albumId) {
    return _albumService.albumItemCount(
        albumId, visibleItems.map((i) => i.basename).toList());
  }
}
