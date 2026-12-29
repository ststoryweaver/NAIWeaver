import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/services/pack_service.dart';
import 'package:naiweaver/core/services/presets.dart';
import 'package:naiweaver/core/services/reference_library_service.dart';
import 'package:naiweaver/core/services/styles.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/tag_source_service.dart';
import 'package:naiweaver/core/models/tag_source.dart';
import 'package:naiweaver/core/theme/built_in_themes.dart';
import 'package:naiweaver/core/utils/image_utils.dart';
import 'package:naiweaver/features/gallery/models/gallery_album.dart';
import 'package:naiweaver/features/generation/models/character_preset.dart';
import 'package:naiweaver/features/tools/widgets/pack_manager.dart';
import 'package:naiweaver/features/vibe_transfer/models/vibe_transfer.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'guest/support.dart';

/// The pack screen, driven through its dialogs: what it says must match what
/// was really written.
class _FakePicker extends FilePicker {
  String? open;
  String? saveTo;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult([
        PlatformFile(
            name: 'x.vpack', path: open, size: File(open!).lengthSync())
      ]);

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async =>
      saveTo;
}

/// Preferences on a full disk: these keys are refused, as on Windows and Linux
/// (false, no exception).
class _FullStore extends InMemorySharedPreferencesStore {
  _FullStore(this.refused) : super.empty();
  final Set<String> refused;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      refused.any(key.endsWith) ? false : super.setValue(valueType, key, value);
}

GenerationPreset _preset(String name) => GenerationPreset(
      name: name,
      prompt: 'a wizard',
      negativePrompt: '',
      width: 832,
      height: 1216,
      scale: 5,
      steps: 28,
      sampler: 'k_euler',
      smea: false,
      smeaDyn: false,
      decrisper: false,
    );

/// The library lists .png and .webp files only, so a JPEG is one of those by
/// name.
Uint8List _jpeg(int red) {
  final i = img.Image(width: 16, height: 16);
  img.fill(i, color: img.ColorRgb8(red, 40, 40));
  i.exif.imageIfd[0x010E] = img.IfdValueAscii('secret prompt');
  return img.encodeJpg(i);
}

Uint8List _taggedPng(int red) => injectMetadata({
      'bytes': png(red),
      'metadata': {'prompt': 'secret prompt', 'seed': 5},
    });

/// A lossless 1x1 WebP with the prompt in an XMP chunk.
Uint8List _webp() {
  final plain = base64Decode(
      'UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA==');
  final xmp = utf8.encode('secret prompt!');
  List<int> u32(int v) =>
      (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();
  final body = [
    ...ascii.encode('WEBP'),
    ...ascii.encode('VP8X'), ...u32(10), 0x04, 0, 0, 0, 0, 0, 0, 0, 0, 0, //
    ...plain.sublist(12),
    ...ascii.encode('XMP '), ...u32(xmp.length), ...xmp,
  ];
  return Uint8List.fromList(
      [...ascii.encode('RIFF'), ...u32(body.length), ...body]);
}

void main() {
  late _FakePicker picker;
  setUp(() => FilePicker.platform = picker = _FakePicker());

  const home = SingleChildScrollView(child: PackManager());

  String messages(WidgetTester tester) => tester
      .widgetList<Text>(find.descendant(
          of: find.byType(SnackBar, skipOffstage: false),
          matching: find.byType(Text, skipOffstage: false),
          skipOffstage: false))
      .map((t) => t.data)
      .join('\n');

  /// Waits for the work to end, then returns every message shown, including
  /// those still queued behind the first.
  Future<String> allMessages(GuestApp app, WidgetTester tester) async {
    for (var i = 0; i < 100 && messages(tester).isEmpty; i++) {
      await app.settle(tester, rounds: 1);
    }
    final seen = <String>{};
    for (var i = 0; i < 4; i++) {
      seen.add(messages(tester));
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 1));
    }
    return seen.join('\n');
  }

  group('gallery ZIP', () {
    /// Writes [files] (path below the library -> bytes) and exports it all.
    Future<(Map<String, Uint8List>?, String)> export(
      WidgetTester tester,
      Map<String, Uint8List> files, {
      required bool strip,
      Map<String, List<String>> albums = const {},
      Set<String>? guestList,
      String button = 'EXPORT (',
    }) async {
      final dir = GuestApp.tempDir();
      final app = GuestApp(
          dir, await GuestApp.newPrefs({'strip_metadata_on_export': strip}));
      for (final e in files.entries) {
        File('${app.paths.outputDir}/${e.key}')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(e.value);
      }
      await app.start(tester, home: home);
      for (final e in albums.entries) {
        app.gallery.createAlbum(e.key);
        // Album ids are the time in milliseconds.
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
        for (final name in e.value) {
          app.gallery.addToAlbumByBasename(app.gallery.albums.last.id, name);
        }
      }
      if (guestList != null) {
        app.gallery.addToDemoSafe([
          for (final i in app.gallery.items)
            if (guestList.contains(i.basename)) i
        ]);
        await app.guestMode(tester, true);
      }
      picker.saveTo = '${dir.path}/out.zip';
      await tester.tap(find.text('EXPORT GALLERY AS ZIP'));
      await app.settle(tester);
      await tester.tap(find.textContaining(button));
      final said = await allMessages(app, tester);
      final zip = File(picker.saveTo!);
      final entries = zip.existsSync()
          ? {
              for (final f in ZipDecoder().decodeBytes(zip.readAsBytesSync()))
                f.name: f.readBytes()!
            }
          : null;
      await app.close(tester);
      return (entries, said);
    }

    testWidgets('strip on: WebP and JPEG lose their metadata, an image that '
        'cannot be stripped is left out and named', (tester) async {
      final (zip, said) = await export(
        tester,
        {
          'a.png': _taggedPng(10),
          'b.webp': _jpeg(20),
          'c.webp': _webp(),
          'broken.webp': Uint8List.sublistView(_webp(), 0, 34),
        },
        strip: true,
      );
      expect(zip!.keys,
          unorderedEquals(['Unsorted/a.png', 'Unsorted/b.png', 'Unsorted/c.png']));
      for (final bytes in zip.values) {
        expect(isPng(bytes), isTrue);
        expect(latin1.decode(bytes), isNot(contains('secret')));
        expect(extractMetadata(bytes), isNull);
      }
      expect(said, contains('Exported 3 images to ZIP'));
      expect(said, contains('broken.webp'));
    });

    testWidgets('strip on: with nothing left there is no ZIP and no success',
        (tester) async {
      final (zip, said) = await export(
          tester, {'broken.webp': Uint8List.sublistView(_webp(), 0, 34)},
          strip: true);
      expect(zip, isNull);
      expect(said, isNot(contains('Exported')));
      expect(said, contains('broken.webp'));
    });

    testWidgets('strip off: bytes and names as they are', (tester) async {
      final files = {
        'a.png': _taggedPng(10),
        'b.webp': _jpeg(20),
        'c.webp': _webp(),
        'broken.webp': Uint8List.sublistView(_webp(), 0, 34),
      };
      final (zip, said) = await export(tester, files,
          strip: false,
          albums: {
            'Cats': ['b.webp']
          });
      expect(zip, {
        'Unsorted/a.png': files['a.png'],
        'Cats/b.webp': files['b.webp'],
        'Unsorted/c.webp': files['c.webp'],
        'Unsorted/broken.webp': files['broken.webp'],
      });
      expect(said, contains('Exported 4 images to ZIP'));
    });

    testWidgets('same-named images in subfolders both survive', (tester) async {
      final files = {
        'x/1.png': _taggedPng(10),
        'y/1.png': _taggedPng(20),
        'z/1.PNG': _taggedPng(30),
      };
      final (zip, said) = await export(tester, files, strip: false);
      expect(zip, hasLength(3));
      expect(zip!.keys.map((k) => k.toLowerCase()).toSet(), {
        'unsorted/1.png',
        'unsorted/1_(2).png',
        'unsorted/1_(3).png',
      });
      expect(zip.values, unorderedEquals(files.values));
      expect(said, contains('Exported 3 images to ZIP'));
    });

    testWidgets('renaming to .png does not hit another image', (tester) async {
      final (zip, _) = await export(
          tester, {'1.png': _taggedPng(10), '1.webp': _jpeg(200)},
          strip: true);
      expect(zip!.keys, unorderedEquals(['Unsorted/1.png', 'Unsorted/1_(2).png']));
    });

    testWidgets('two albums with the same folder name', (tester) async {
      final files = {
        'x/1.png': _taggedPng(10),
        '2.png': _taggedPng(20),
        '3.png': _taggedPng(30),
      };
      final (zip, said) = await export(tester, files, strip: false, albums: {
        'a/b': ['1.png', '2.png'],
        'a:b': ['2.png', '3.png'],
      });
      // 2.png is one image in both, so one copy will do.
      expect(zip!.keys, unorderedEquals(['a_b/1.png', 'a_b/2.png', 'a_b/3.png']));
      expect(said, contains('Exported 3 images to ZIP'));
    });

    testWidgets('Guest Mode: only Guest List images, and no other name',
        (tester) async {
      final (zip, said) = await export(
        tester,
        {
          'ok.webp': _jpeg(10),
          'private.webp': _jpeg(20),
          'private_broken.webp': Uint8List.sublistView(_webp(), 0, 34),
        },
        strip: true,
        albums: {
          'Private diary': ['private.webp']
        },
        guestList: {'ok.webp'},
      );
      expect(zip!.keys, ['Unsorted/ok.png']);
      expect(said, contains('Exported 1 images to ZIP'));
      expect(said, isNot(contains('private')));
    });
  });

  group('pack import', () {
    final bundle = TagSourceBundle(
      source: TagSource(
          id: 'mine',
          name: 'My tags',
          originFileName: 'my.csv',
          profile: 'e621',
          tagCount: 1,
          importedAt: DateTime(2026)),
      tags: [DanbooruTag(tag: 'canine', count: 1, typeName: 'general')],
    );
    Uint8List pack() => PackService.exportPack(
          name: 'test',
          presets: [_preset('New preset')],
          styles: [PromptStyle(name: 'New style')],
          savedVibes: [
            SavedVibeTransfer(
                name: 'New vibe',
                savedAt: DateTime(2026),
                vibe: VibeTransfer(
                    id: 'v',
                    originalImageBytes: png(5),
                    processedPreview: png(5),
                    vibeVectorBase64: 'AAAA',
                    strength: 0.5,
                    infoExtracted: 0.5)),
          ],
          characterPresets: [
            CharacterPreset(id: 'c', name: 'New character', prompt: 'p', uc: '')
          ],
          userThemes: [
            BuiltInThemes.defaultTheme
                .copyWith(id: 'th', name: 'New theme', isBuiltIn: false)
          ],
          galleryAlbums: [GalleryAlbum(id: 'al', name: 'New album')],
          tagSources: [bundle],
          settings: {'smart_style_import': false},
        );

    /// Imports [pack] with [damage] done first; returns what was said.
    Future<(GuestApp, String)> import(WidgetTester tester,
        {void Function(GuestApp app)? damage}) async {
      final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
      final file = File('${app.dir.path}/x.vpack')
        ..writeAsBytesSync(_withWildcards(pack()));
      picker.open = file.path;
      await app.start(tester, home: home);
      await app.settle(tester);
      damage?.call(app);
      await tester.tap(find.text('IMPORT PACK'));
      for (var i = 0;
          i < 100 && find.textContaining('IMPORT (').evaluate().isEmpty;
          i++) {
        await app.settle(tester, rounds: 1);
      }
      await tester.tap(find.textContaining('IMPORT ('));
      return (app, await allMessages(app, tester));
    }

    testWidgets('all parts stored: success', (tester) async {
      final (app, said) = await import(tester);
      expect(said, contains('Imported. Restart the app'));
      expect(said, isNot(contains('Not imported')));
      expect(find.byType(AlertDialog), findsNothing);
      await app.settle(tester, rounds: 15);
      expect(app.gen.state.presets.map((p) => p.name), ['New preset']);
      await app.close(tester);
    });

    void chmod(String mode, String path) =>
        expect(Process.runSync('chmod', [mode, path]).exitCode, 0);

    testWidgets('names presets, styles and the wildcards that were not stored '
        'and still imports the rest', (tester) async {
      final (app, said) = await import(tester, damage: (app) {
        for (final path in [
          app.paths.presetsFilePath,
          app.paths.stylesFilePath
        ]) {
          File(path).writeAsStringSync('[]');
          chmod('000', path);
          addTearDown(() => chmod('644', path));
        }
        Directory('${app.paths.wildcardDir}/bad.txt')
            .createSync(recursive: true);
      });
      expect(said, isNot(contains('imported successfully')));
      expect(said, contains('PRESETS (0/1)'));
      expect(said, contains('STYLES (0/1)'));
      expect(said, contains('WILDCARDS (1/2): bad'));
      for (final fine in ['SAVED VIBES', 'CHARACTER', 'THEMES', 'ALBUMS', 'TAG LISTS']) {
        expect(said, isNot(contains(fine)));
      }
      expect(File('${app.paths.wildcardDir}/good.txt').readAsStringSync(), 'x');
      expect(app.references.vibeTransfers.single.name, 'New vibe');
      expect(app.gen.state.characterPresets.single.name, 'New character');
      expect(app.gallery.albums.single.name, 'New album');
      expect(app.prefs.exportableSettings()['smart_style_import'], isFalse);
      await app.close(tester);
    }, skip: Platform.isWindows);

    testWidgets('names the parts preferences refused', (tester) async {
      final (app, said) = await import(tester, damage: (_) {
        SharedPreferencesStorePlatform.instance = _FullStore({
          'character_presets',
          'user_themes',
          'gallery_albums',
          'smart_style_import',
        });
      });
      expect(said, contains('CHARACTER PRESETS (0/1)'));
      expect(said, contains('THEMES (0/1)'));
      expect(said, contains('ALBUMS (0/1)'));
      expect(said, contains('App & jukebox settings'));
      expect(said, isNot(contains('STYLES')));
      expect(said, isNot(contains('Restart the app')));
      await app.close(tester);
    });

    testWidgets('names saved vibes and tag lists that were not stored',
        (tester) async {
      final (app, said) = await import(tester, damage: (app) {
        // A file where each folder has to be.
        final library = Directory('${app.paths.baseDir}/reference_library');
        if (library.existsSync()) library.deleteSync(recursive: true);
        File(library.path).writeAsStringSync('');
        final tags = Directory(app.paths.tagSourcesDir);
        if (tags.existsSync()) tags.deleteSync(recursive: true);
        File(tags.path)
          ..parent.createSync(recursive: true)
          ..writeAsStringSync('');
      });
      expect(said, contains('SAVED VIBES (0/1)'));
      expect(said, contains('TAG LISTS (0/1)'));
      expect(said, isNot(contains('PRESETS')));
      await app.close(tester);
    });
  });
}

/// [pack] plus the wildcards `good` and `bad`.
Uint8List _withWildcards(Uint8List pack) {
  final archive = ZipDecoder().decodeBytes(pack);
  for (final name in ['bad', 'good']) {
    archive.addFile(ArchiveFile('wildcards/$name.txt', 1, utf8.encode('x')));
  }
  return ZipEncoder().encodeBytes(archive);
}
