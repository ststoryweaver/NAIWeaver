import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import '../../features/gallery/models/gallery_album.dart';
import '../../features/gallery/providers/gallery_notifier.dart';
import '../../features/generation/models/character_preset.dart';
import '../theme/app_theme_config.dart';
import '../utils/image_format.dart';
import '../utils/image_utils.dart';
import 'image_exporter.dart';
import 'presets.dart';
import 'reference_library_service.dart';
import 'styles.dart';
import 'tag_source_service.dart';

class PackManifest {
  final String name;
  final String description;
  final String version;
  final int presetCount;
  final int styleCount;
  final int wildcardCount;
  final int savedRefCount;
  final int savedVibeCount;
  final int characterPresetCount;
  final int userThemeCount;
  final int galleryAlbumCount;
  final int tagSourceCount;
  final bool hasSettings;

  PackManifest({
    required this.name,
    this.description = '',
    this.version = '1.0',
    this.presetCount = 0,
    this.styleCount = 0,
    this.wildcardCount = 0,
    this.savedRefCount = 0,
    this.savedVibeCount = 0,
    this.characterPresetCount = 0,
    this.userThemeCount = 0,
    this.galleryAlbumCount = 0,
    this.tagSourceCount = 0,
    this.hasSettings = false,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'description': description,
        'version': version,
        'presetCount': presetCount,
        'styleCount': styleCount,
        'wildcardCount': wildcardCount,
        'savedRefCount': savedRefCount,
        'savedVibeCount': savedVibeCount,
        'characterPresetCount': characterPresetCount,
        'userThemeCount': userThemeCount,
        'galleryAlbumCount': galleryAlbumCount,
        'tagSourceCount': tagSourceCount,
        'hasSettings': hasSettings,
      };

  factory PackManifest.fromJson(Map<String, dynamic> json) => PackManifest(
        name: json['name'] as String? ?? 'Unnamed Pack',
        description: json['description'] as String? ?? '',
        version: json['version'] as String? ?? '1.0',
        presetCount: json['presetCount'] as int? ?? 0,
        styleCount: json['styleCount'] as int? ?? 0,
        wildcardCount: json['wildcardCount'] as int? ?? 0,
        savedRefCount: json['savedRefCount'] as int? ?? 0,
        savedVibeCount: json['savedVibeCount'] as int? ?? 0,
        characterPresetCount: json['characterPresetCount'] as int? ?? 0,
        userThemeCount: json['userThemeCount'] as int? ?? 0,
        galleryAlbumCount: json['galleryAlbumCount'] as int? ?? 0,
        tagSourceCount: json['tagSourceCount'] as int? ?? 0,
        hasSettings: json['hasSettings'] as bool? ?? false,
      );
}

class PackContents {
  final PackManifest manifest;
  final List<GenerationPreset> presets;
  final List<PromptStyle> styles;
  final Map<String, String> wildcards; // filename → content
  final List<SavedDirectorRef> savedRefs;
  final List<SavedVibeTransfer> savedVibes;
  final List<CharacterPreset> characterPresets;
  final List<AppThemeConfig> userThemes;
  final List<GalleryAlbum> galleryAlbums;
  final List<TagSourceBundle> tagSources; // imported tag lists
  final Map<String, Object> settings; // allowlisted SharedPreferences blob

  PackContents({
    required this.manifest,
    this.presets = const [],
    this.styles = const [],
    this.wildcards = const {},
    this.savedRefs = const [],
    this.savedVibes = const [],
    this.characterPresets = const [],
    this.userThemes = const [],
    this.galleryAlbums = const [],
    this.tagSources = const [],
    this.settings = const {},
  });
}

/// The file is not a pack, or is damaged or cut short.
class PackFormatException implements Exception {
  final String message;
  const PackFormatException(this.message);

  @override
  String toString() => 'PackFormatException: $message';
}

class PackService {
  /// Creates a .vpack ZIP archive with selected presets, styles, and wildcards.
  static Uint8List exportPack({
    required String name,
    String description = '',
    List<GenerationPreset> presets = const [],
    List<PromptStyle> styles = const [],
    Map<String, String> wildcards = const {},
    List<SavedDirectorRef> savedRefs = const [],
    List<SavedVibeTransfer> savedVibes = const [],
    List<CharacterPreset> characterPresets = const [],
    List<AppThemeConfig> userThemes = const [],
    List<GalleryAlbum> galleryAlbums = const [],
    List<TagSourceBundle> tagSources = const [],
    Map<String, Object> settings = const {},
  }) {
    final archive = Archive();
    int refIndex = 0;

    // Process presets — extract base64 director reference images to separate files
    final processedPresets = <Map<String, dynamic>>[];
    for (final preset in presets) {
      final presetJson = preset.toJson();

      // Extract director reference images
      if (presetJson['directorReferences'] != null) {
        final refs = presetJson['directorReferences'] as List<dynamic>;
        for (int i = 0; i < refs.length; i++) {
          final ref = refs[i] as Map<String, dynamic>;
          if (ref.containsKey('originalImageBytes')) {
            final base64Str = ref['originalImageBytes'] as String;
            try {
              final bytes = base64Decode(base64Str);
              // Name the file after what the bytes actually are; every
              // reference used to be written as .png, JPEG/WebP included.
              final filename =
                  ImageFormat.detect(bytes).fileName('ref_${refIndex}_$i');
              archive.addFile(ArchiveFile('references/$filename', bytes.length, bytes));
              ref['originalImageBytes'] = '@ref:$filename';
            } catch (_) {
              // If decode fails, leave as-is
            }
          }
        }
      }

      processedPresets.add(presetJson);
      refIndex++;
    }

    // Add presets
    for (int i = 0; i < processedPresets.length; i++) {
      final content = utf8.encode(const JsonEncoder.withIndent('  ').convert(processedPresets[i]));
      archive.addFile(ArchiveFile('presets/${_sanitize(presets[i].name)}.json', content.length, content));
    }

    // Add styles
    for (final style in styles) {
      final content = utf8.encode(const JsonEncoder.withIndent('  ').convert(style.toJson()));
      archive.addFile(ArchiveFile('styles/${_sanitize(style.name)}.json', content.length, content));
    }

    // Add wildcards
    for (final entry in wildcards.entries) {
      final content = utf8.encode(entry.value);
      archive.addFile(ArchiveFile('wildcards/${entry.key}', content.length, content));
    }

    // Add saved references and vibes. The original image goes in as a real
    // file (references/saved_refs/<name>_<i>.<ext>) with an @ref: pointer in
    // the JSON, so unzipping a pack gives back the images in their own format
    // and the pack doesn't carry them as 33%-larger base64.
    String addSavedImage(String folder, String base, Uint8List bytes) {
      final rel = '$folder/${ImageFormat.detect(bytes).fileName(base)}';
      archive.addFile(ArchiveFile('references/$rel', bytes.length, bytes));
      return '@ref:$rel';
    }

    for (int i = 0; i < savedRefs.length; i++) {
      final base = '${_entryBase(savedRefs[i].name)}_$i';
      final json = savedRefs[i].toJson(includeImage: false);
      (json['reference'] as Map<String, dynamic>)['originalImageBytes'] =
          addSavedImage('saved_refs', base, savedRefs[i].reference.originalImageBytes);
      final content = utf8.encode(const JsonEncoder.withIndent('  ').convert(json));
      archive.addFile(ArchiveFile('saved_refs/$base.json', content.length, content));
    }

    for (int i = 0; i < savedVibes.length; i++) {
      final base = '${_entryBase(savedVibes[i].name)}_$i';
      final json = savedVibes[i].toJson(includeImage: false);
      (json['vibe'] as Map<String, dynamic>)['originalImageBytes'] =
          addSavedImage('saved_vibes', base, savedVibes[i].vibe.originalImageBytes);
      final content = utf8.encode(const JsonEncoder.withIndent('  ').convert(json));
      archive.addFile(ArchiveFile('saved_vibes/$base.json', content.length, content));
    }

    // Add character presets
    for (int i = 0; i < characterPresets.length; i++) {
      final content = utf8.encode(const JsonEncoder.withIndent('  ').convert(characterPresets[i].toJson()));
      archive.addFile(ArchiveFile('character_presets/${_sanitize(characterPresets[i].name)}_$i.json', content.length, content));
    }

    // Add user themes
    for (int i = 0; i < userThemes.length; i++) {
      final content = utf8.encode(const JsonEncoder.withIndent('  ').convert(userThemes[i].toJson()));
      archive.addFile(ArchiveFile('themes/${_sanitize(userThemes[i].name)}_$i.json', content.length, content));
    }

    // Add gallery albums
    for (int i = 0; i < galleryAlbums.length; i++) {
      final content = utf8.encode(const JsonEncoder.withIndent('  ').convert(galleryAlbums[i].toJson()));
      archive.addFile(ArchiveFile('gallery_albums/${_sanitize(galleryAlbums[i].name)}_$i.json', content.length, content));
    }

    // Add imported tag lists (one self-describing bundle per source; compact —
    // a big list is tens of thousands of rows)
    for (final bundle in tagSources) {
      final content = utf8.encode(jsonEncode(bundle.toJson()));
      archive.addFile(ArchiveFile('tag_sources/${_sanitize(bundle.source.id)}.json', content.length, content));
    }

    // Add allowlisted settings blob (single flat key→value map)
    if (settings.isNotEmpty) {
      final content = utf8.encode(const JsonEncoder.withIndent('  ').convert(settings));
      archive.addFile(ArchiveFile('settings.json', content.length, content));
    }

    // Generate manifest
    final manifest = PackManifest(
      name: name,
      description: description,
      presetCount: presets.length,
      styleCount: styles.length,
      wildcardCount: wildcards.length,
      savedRefCount: savedRefs.length,
      savedVibeCount: savedVibes.length,
      characterPresetCount: characterPresets.length,
      userThemeCount: userThemes.length,
      galleryAlbumCount: galleryAlbums.length,
      tagSourceCount: tagSources.length,
      hasSettings: settings.isNotEmpty,
    );
    final manifestContent = utf8.encode(const JsonEncoder.withIndent('  ').convert(manifest.toJson()));
    archive.addFile(ArchiveFile('pack.json', manifestContent.length, manifestContent));

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Parses a .vpack ZIP archive and returns its contents. Throws
  /// [PackFormatException] when [bytes] is not a readable pack.
  static PackContents importPack(Uint8List bytes) =>
      _importStream(InputMemoryStream(bytes));

  /// [importPack] for a file on disk (not on web). Runs off the UI isolate and
  /// reads one entry at a time, so a pack of several hundred MB is never held
  /// in memory as a whole on top of its contents. [onProgress] gets 0-1.
  static Future<PackContents> importPackFile(
    String path, {
    void Function(double progress)? onProgress,
  }) async {
    final port = ReceivePort();
    final sub = port.listen((message) => onProgress?.call(message as double));
    try {
      return await _importInIsolate(path, port.sendPort);
    } finally {
      await sub.cancel();
      port.close();
    }
  }

  // Its own function so the isolate's closure captures only these two values.
  static Future<PackContents> _importInIsolate(String path, SendPort port) =>
      Isolate.run(() {
        // Opened here, so a missing file fails as a file error, not a bad pack.
        final input = InputFileStream(path);
        try {
          return _importStream(input, onProgress: port.send);
        } finally {
          input.closeSync();
        }
      });

  static PackContents _importStream(
    InputStream input, {
    void Function(double progress)? onProgress,
  }) {
    try {
      if (!_hasZipEnd(input)) {
        throw const PackFormatException('not a ZIP archive, or cut short');
      }
      return _importArchive(ZipDecoder().decodeStream(input), onProgress);
    } on PackFormatException {
      rethrow;
    } on FileSystemException {
      rethrow;
    } catch (e) {
      // Bad deflate data, wrong JSON shapes, ranges past the end...
      throw PackFormatException(e.toString());
    }
  }

  /// Whether the ZIP end record is where it has to be: in the last 22 bytes
  /// plus a comment of up to 64 KB. The decoder searches the entire file for
  /// it and treats "not found" as an empty archive.
  static bool _hasZipEnd(InputStream input) {
    final size = input.length;
    final tailSize = min(size, 22 + 0xFFFF);
    final tail = input
        .subset(position: size - tailSize, length: tailSize)
        .toUint8List();
    for (var i = tail.length - 22; i >= 0; i--) {
      if (tail[i] == 0x50 &&
          tail[i + 1] == 0x4B &&
          tail[i + 2] == 0x05 &&
          tail[i + 3] == 0x06) {
        return true;
      }
    }
    return false;
  }

  /// Unsafe archive names (path traversal, drive letters, absolute paths).
  static bool _isUnsafeName(String name) =>
      name.contains('..') ||
      name.contains('\\') ||
      name.contains(':') ||
      name.startsWith('/');

  static PackContents _importArchive(
      Archive archive, void Function(double progress)? onProgress) {
    final totalSize = archive.fold<int>(0, (n, f) => n + max(f.size, 0));
    var readSize = 0;
    var reported = 0.0;
    // An entry whose own header is unreadable comes back without a name.
    var damaged = archive.any((f) => f.name.isEmpty);

    // Decompresses one entry and drops the archive's own copy of it. The
    // loops below skip entries they can't parse, so damage is also noted for
    // the check at the end: half a pack must not look like a whole one.
    Uint8List read(ArchiveFile file) {
      Uint8List bytes;
      try {
        bytes = file.content;
      } catch (_) {
        damaged = true;
        rethrow;
      }
      if (file.crc32 != getCrc32(bytes)) {
        damaged = true;
        throw PackFormatException('checksum mismatch in ${file.name}');
      }
      file.clear();
      // A view into a bigger buffer (stored entries of an in-memory pack)
      // would keep the whole pack alive for as long as the image is.
      if (bytes.buffer.lengthInBytes != bytes.length) {
        bytes = Uint8List.fromList(bytes);
      }
      readSize += max(file.size, 0);
      final progress =
          totalSize == 0 ? 1.0 : (readSize / totalSize).clamp(0.0, 1.0);
      if (progress - reported >= 0.01) {
        reported = progress;
        onProgress?.call(progress);
      }
      return bytes;
    }

    // Read manifest
    PackManifest manifest = PackManifest(name: 'Unnamed Pack');
    final manifestFile = archive.findFile('pack.json');
    if (manifestFile != null) {
      final json = jsonDecode(utf8.decode(read(manifestFile)));
      manifest = PackManifest.fromJson(json as Map<String, dynamic>);
    }

    // Collect reference images
    final refImages = <String, Uint8List>{};
    for (final file in archive) {
      if (file.name.startsWith('references/') && file.isFile) {
        final filename = file.name.replaceFirst('references/', '');
        if (_isUnsafeName(filename)) continue;
        refImages[filename] = read(file);
      }
    }

    // Load presets
    final presets = <GenerationPreset>[];
    for (final file in archive) {
      if (file.name.startsWith('presets/') && file.name.endsWith('.json') && file.isFile) {
        final presetFilename = file.name.replaceFirst('presets/', '');
        if (_isUnsafeName(presetFilename)) continue;
        try {
          final json = jsonDecode(utf8.decode(read(file))) as Map<String, dynamic>;

          presets.add(GenerationPreset.fromJson(json,
              refImage: (ref) => _resolveRefPointer(ref, refImages)));
        } catch (_) {
          // Skip malformed preset files
        }
      }
    }

    // Load styles
    final styles = <PromptStyle>[];
    for (final file in archive) {
      if (file.name.startsWith('styles/') && file.name.endsWith('.json') && file.isFile) {
        final styleFilename = file.name.replaceFirst('styles/', '');
        if (_isUnsafeName(styleFilename)) continue;
        try {
          final json = jsonDecode(utf8.decode(read(file))) as Map<String, dynamic>;
          styles.add(PromptStyle.fromJson(json));
        } catch (_) {
          // Skip malformed style files
        }
      }
    }

    // Load wildcards
    final wildcards = <String, String>{};
    for (final file in archive) {
      if (file.name.startsWith('wildcards/') && file.isFile) {
        final filename = file.name.replaceFirst('wildcards/', '');
        if (_isUnsafeName(filename)) continue;
        wildcards[filename] = utf8.decode(read(file));
      }
    }

    // Load saved references
    final savedRefs = <SavedDirectorRef>[];
    for (final file in archive) {
      if (file.name.startsWith('saved_refs/') && file.name.endsWith('.json') && file.isFile) {
        final filename = file.name.replaceFirst('saved_refs/', '');
        if (_isUnsafeName(filename)) continue;
        try {
          final json = jsonDecode(utf8.decode(read(file))) as Map<String, dynamic>;
          savedRefs.add(SavedDirectorRef.fromJson(json,
              imageBytes: _resolveRefPointer(json['reference'], refImages)));
        } catch (_) {}
      }
    }

    // Load saved vibes
    final savedVibes = <SavedVibeTransfer>[];
    for (final file in archive) {
      if (file.name.startsWith('saved_vibes/') && file.name.endsWith('.json') && file.isFile) {
        final filename = file.name.replaceFirst('saved_vibes/', '');
        if (_isUnsafeName(filename)) continue;
        try {
          final json = jsonDecode(utf8.decode(read(file))) as Map<String, dynamic>;
          savedVibes.add(SavedVibeTransfer.fromJson(json,
              imageBytes: _resolveRefPointer(json['vibe'], refImages)));
        } catch (_) {}
      }
    }

    // Load character presets
    final characterPresets = <CharacterPreset>[];
    for (final file in archive) {
      if (file.name.startsWith('character_presets/') && file.name.endsWith('.json') && file.isFile) {
        final filename = file.name.replaceFirst('character_presets/', '');
        if (_isUnsafeName(filename)) continue;
        try {
          final json = jsonDecode(utf8.decode(read(file))) as Map<String, dynamic>;
          characterPresets.add(CharacterPreset.fromJson(json));
        } catch (_) {}
      }
    }

    // Load user themes
    final userThemes = <AppThemeConfig>[];
    for (final file in archive) {
      if (file.name.startsWith('themes/') && file.name.endsWith('.json') && file.isFile) {
        final filename = file.name.replaceFirst('themes/', '');
        if (_isUnsafeName(filename)) continue;
        try {
          final json = jsonDecode(utf8.decode(read(file))) as Map<String, dynamic>;
          userThemes.add(AppThemeConfig.fromJson(json));
        } catch (_) {}
      }
    }

    // Load gallery albums
    final galleryAlbums = <GalleryAlbum>[];
    for (final file in archive) {
      if (file.name.startsWith('gallery_albums/') && file.name.endsWith('.json') && file.isFile) {
        final filename = file.name.replaceFirst('gallery_albums/', '');
        if (_isUnsafeName(filename)) continue;
        try {
          final json = jsonDecode(utf8.decode(read(file))) as Map<String, dynamic>;
          galleryAlbums.add(GalleryAlbum.fromJson(json));
        } catch (_) {}
      }
    }

    // Load imported tag lists
    final tagSources = <TagSourceBundle>[];
    for (final file in archive) {
      if (file.name.startsWith('tag_sources/') && file.name.endsWith('.json') && file.isFile) {
        final filename = file.name.replaceFirst('tag_sources/', '');
        if (_isUnsafeName(filename)) continue;
        try {
          final json = jsonDecode(utf8.decode(read(file))) as Map<String, dynamic>;
          tagSources.add(TagSourceBundle.fromJson(json));
        } catch (_) {}
      }
    }

    // Load allowlisted settings blob
    var settings = <String, Object>{};
    final settingsFile = archive.findFile('settings.json');
    if (settingsFile != null) {
      try {
        final json = jsonDecode(utf8.decode(read(settingsFile))) as Map<String, dynamic>;
        for (final entry in json.entries) {
          final v = entry.value;
          if (v != null) settings[entry.key] = v as Object;
        }
      } catch (_) {}
    }

    if (damaged) throw const PackFormatException('damaged entries');

    final empty = presets.isEmpty &&
        styles.isEmpty &&
        wildcards.isEmpty &&
        savedRefs.isEmpty &&
        savedVibes.isEmpty &&
        characterPresets.isEmpty &&
        userThemes.isEmpty &&
        galleryAlbums.isEmpty &&
        tagSources.isEmpty &&
        settings.isEmpty;
    if (manifestFile == null && empty) {
      throw const PackFormatException('a ZIP file, but not a pack');
    }

    return PackContents(
      manifest: manifest,
      presets: presets,
      styles: styles,
      wildcards: wildcards,
      savedRefs: savedRefs,
      savedVibes: savedVibes,
      characterPresets: characterPresets,
      userThemes: userThemes,
      galleryAlbums: galleryAlbums,
      tagSources: tagSources,
      settings: settings,
    );
  }

  /// Exports gallery images as a ZIP archive with album folder hierarchy.
  ///
  /// `imageCount` is the number of images in the ZIP (one in two albums counts
  /// once). With [stripMeta] an image whose metadata can't be removed is left
  /// out and named in `notStripped`.
  static Future<({Uint8List bytes, int imageCount, List<String> notStripped})>
      exportGalleryZip({
    required List<GalleryAlbum> albums,
    required List<GalleryItem> allItems,
    required Set<String> selectedAlbumIds,
    required bool includeUnsorted,
    required bool stripMeta,
    required bool favoritesOnly,
  }) async {
    final archive = Archive();
    final written = <String>{};
    final notStripped = <String>{};
    // Lower case: most file systems the ZIP is extracted to ignore case.
    final takenNames = <String>{};
    final added = <String>{};

    Future<void> add(String folder, GalleryItem item) async {
      final path = item.file.path;
      if (notStripped.contains(path) || !item.file.existsSync()) return;
      // Two albums can end up as one folder.
      if (!added.add('${folder.toLowerCase()}/$path')) return;
      final Uint8List bytes;
      try {
        bytes = await prepareExportBytes(await item.file.readAsBytes(),
            strip: stripMeta);
      } on MetadataStripException {
        notStripped.add(path);
        return;
      }
      var name = item.basename;
      final ext = exportExtension(name, strip: stripMeta);
      final base = p.basenameWithoutExtension(name);
      if (stripMeta) name = '$base.$ext';
      for (var i = 2; !takenNames.add('$folder/$name'.toLowerCase()); i++) {
        name = '${base}_($i).$ext';
      }
      archive.addFile(ArchiveFile('$folder/$name', bytes.length, bytes));
      written.add(path);
    }

    // Filter items
    var items = allItems;
    if (favoritesOnly) {
      items = items.where((i) => i.isFavorite).toList();
    }

    // Add album images
    for (final album in albums) {
      if (!selectedAlbumIds.contains(album.id)) continue;
      final folderName = _sanitize(album.name);
      for (final item in items) {
        if (!album.imageBasenames.contains(item.basename)) continue;
        await add(folderName, item);
      }
    }

    // Add unsorted images (not in any album at all)
    if (includeUnsorted) {
      final allAlbumBasenames = <String>{};
      for (final album in albums) {
        allAlbumBasenames.addAll(album.imageBasenames);
      }
      for (final item in items) {
        if (allAlbumBasenames.contains(item.basename)) continue;
        await add('Unsorted', item);
      }
    }

    return (
      bytes: Uint8List.fromList(ZipEncoder().encode(archive)),
      imageCount: written.length,
      notStripped: [for (final path in notStripped) p.basename(path)],
    );
  }

  /// The image an `@ref:` pointer in [inner]`['originalImageBytes']` names.
  /// Null when the field is inline base64 (packs from older versions), so
  /// the normal decode runs; throws when a pointer names a missing file so
  /// the entry is skipped rather than imported without an image.
  static Uint8List? _resolveRefPointer(
      Object? inner, Map<String, Uint8List> refImages) {
    if (inner is! Map<String, dynamic>) return null;
    final value = inner['originalImageBytes'];
    if (value is! String || !value.startsWith('@ref:')) return null;
    final bytes = refImages[value.substring(5)];
    if (bytes == null) throw FormatException('missing pack image $value');
    return bytes;
  }

  /// [_sanitize] plus no `..` runs: import skips any archive path containing
  /// `..` (path-traversal guard), which used to silently drop saved entries
  /// named e.g. "wait...".
  static String _entryBase(String name) =>
      _sanitize(name).replaceAll(RegExp(r'\.{2,}'), '_');

  static String _sanitize(String name) {
    return name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_').trim();
  }
}
