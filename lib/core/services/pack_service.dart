import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import '../../features/gallery/models/gallery_album.dart';
import '../../features/gallery/providers/gallery_notifier.dart';
import '../../features/generation/models/character_preset.dart';
import '../theme/app_theme_config.dart';
import '../utils/image_format.dart';
import '../utils/image_utils.dart';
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

  /// Parses a .vpack ZIP archive and returns its contents.
  static PackContents importPack(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);

    // Read manifest
    PackManifest manifest = PackManifest(name: 'Unnamed Pack');
    final manifestFile = archive.findFile('pack.json');
    if (manifestFile != null) {
      final json = jsonDecode(utf8.decode(manifestFile.content as List<int>));
      manifest = PackManifest.fromJson(json as Map<String, dynamic>);
    }

    // Collect reference images
    final refImages = <String, Uint8List>{};
    for (final file in archive) {
      if (file.name.startsWith('references/') && !file.isFile) continue;
      if (file.name.startsWith('references/') && file.isFile) {
        final filename = file.name.replaceFirst('references/', '');
        if (filename.contains('..') || filename.contains('\\') || filename.contains(':') || filename.startsWith('/')) continue;
        refImages[filename] = Uint8List.fromList(file.content as List<int>);
      }
    }

    // Load presets
    final presets = <GenerationPreset>[];
    for (final file in archive) {
      if (file.name.startsWith('presets/') && file.name.endsWith('.json') && file.isFile) {
        final presetFilename = file.name.replaceFirst('presets/', '');
        if (presetFilename.contains('..') || presetFilename.contains('\\') || presetFilename.contains(':') || presetFilename.startsWith('/')) continue;
        try {
          final json = jsonDecode(utf8.decode(file.content as List<int>)) as Map<String, dynamic>;

          // Restore director reference images from file pointers
          if (json['directorReferences'] != null) {
            final refs = json['directorReferences'] as List<dynamic>;
            for (final ref in refs) {
              if (ref is Map<String, dynamic> && ref['originalImageBytes'] is String) {
                final pointer = ref['originalImageBytes'] as String;
                if (pointer.startsWith('@ref:')) {
                  final filename = pointer.substring(5);
                  if (refImages.containsKey(filename)) {
                    ref['originalImageBytes'] = base64Encode(refImages[filename]!);
                  }
                }
              }
            }
          }

          presets.add(GenerationPreset.fromJson(json));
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
        if (styleFilename.contains('..') || styleFilename.contains('\\') || styleFilename.contains(':') || styleFilename.startsWith('/')) continue;
        try {
          final json = jsonDecode(utf8.decode(file.content as List<int>)) as Map<String, dynamic>;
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
        if (filename.contains('..') || filename.contains('\\') || filename.contains(':') || filename.startsWith('/')) continue;
        wildcards[filename] = utf8.decode(file.content as List<int>);
      }
    }

    // Load saved references
    final savedRefs = <SavedDirectorRef>[];
    for (final file in archive) {
      if (file.name.startsWith('saved_refs/') && file.name.endsWith('.json') && file.isFile) {
        final filename = file.name.replaceFirst('saved_refs/', '');
        if (filename.contains('..') || filename.contains('\\') || filename.contains(':') || filename.startsWith('/')) continue;
        try {
          final json = jsonDecode(utf8.decode(file.content as List<int>)) as Map<String, dynamic>;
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
        if (filename.contains('..') || filename.contains('\\') || filename.contains(':') || filename.startsWith('/')) continue;
        try {
          final json = jsonDecode(utf8.decode(file.content as List<int>)) as Map<String, dynamic>;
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
        if (filename.contains('..') || filename.contains('\\') || filename.contains(':') || filename.startsWith('/')) continue;
        try {
          final json = jsonDecode(utf8.decode(file.content as List<int>)) as Map<String, dynamic>;
          characterPresets.add(CharacterPreset.fromJson(json));
        } catch (_) {}
      }
    }

    // Load user themes
    final userThemes = <AppThemeConfig>[];
    for (final file in archive) {
      if (file.name.startsWith('themes/') && file.name.endsWith('.json') && file.isFile) {
        final filename = file.name.replaceFirst('themes/', '');
        if (filename.contains('..') || filename.contains('\\') || filename.contains(':') || filename.startsWith('/')) continue;
        try {
          final json = jsonDecode(utf8.decode(file.content as List<int>)) as Map<String, dynamic>;
          userThemes.add(AppThemeConfig.fromJson(json));
        } catch (_) {}
      }
    }

    // Load gallery albums
    final galleryAlbums = <GalleryAlbum>[];
    for (final file in archive) {
      if (file.name.startsWith('gallery_albums/') && file.name.endsWith('.json') && file.isFile) {
        final filename = file.name.replaceFirst('gallery_albums/', '');
        if (filename.contains('..') || filename.contains('\\') || filename.contains(':') || filename.startsWith('/')) continue;
        try {
          final json = jsonDecode(utf8.decode(file.content as List<int>)) as Map<String, dynamic>;
          galleryAlbums.add(GalleryAlbum.fromJson(json));
        } catch (_) {}
      }
    }

    // Load imported tag lists
    final tagSources = <TagSourceBundle>[];
    for (final file in archive) {
      if (file.name.startsWith('tag_sources/') && file.name.endsWith('.json') && file.isFile) {
        final filename = file.name.replaceFirst('tag_sources/', '');
        if (filename.contains('..') || filename.contains('\\') || filename.contains(':') || filename.startsWith('/')) continue;
        try {
          final json = jsonDecode(utf8.decode(file.content as List<int>)) as Map<String, dynamic>;
          tagSources.add(TagSourceBundle.fromJson(json));
        } catch (_) {}
      }
    }

    // Load allowlisted settings blob
    var settings = <String, Object>{};
    final settingsFile = archive.findFile('settings.json');
    if (settingsFile != null) {
      try {
        final json = jsonDecode(utf8.decode(settingsFile.content as List<int>)) as Map<String, dynamic>;
        for (final entry in json.entries) {
          final v = entry.value;
          if (v != null) settings[entry.key] = v as Object;
        }
      } catch (_) {}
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
  static Future<Uint8List> exportGalleryZip({
    required List<GalleryAlbum> albums,
    required List<GalleryItem> allItems,
    required Set<String> selectedAlbumIds,
    required bool includeUnsorted,
    required bool stripMeta,
    required bool favoritesOnly,
  }) async {
    final archive = Archive();

    // Build set of basenames that belong to any selected album
    final albumBasenames = <String>{};
    for (final album in albums) {
      if (!selectedAlbumIds.contains(album.id)) continue;
      albumBasenames.addAll(album.imageBasenames);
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
        if (!item.file.existsSync()) continue;
        var bytes = await item.file.readAsBytes();
        if (stripMeta) {
          bytes = stripMetadata(bytes);
        }
        archive.addFile(ArchiveFile('$folderName/${item.basename}', bytes.length, bytes));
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
        if (!item.file.existsSync()) continue;
        var bytes = await item.file.readAsBytes();
        if (stripMeta) {
          bytes = stripMetadata(bytes);
        }
        archive.addFile(ArchiveFile('Unsorted/${item.basename}', bytes.length, bytes));
      }
    }

    return Uint8List.fromList(ZipEncoder().encode(archive));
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
