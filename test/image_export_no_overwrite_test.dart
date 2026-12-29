import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/image_exporter.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/saf_export_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/core/utils/image_export.dart';
import 'package:naiweaver/core/utils/image_utils.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:saf_stream/saf_stream_platform_interface.dart';
import 'package:saf_util/saf_util_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Main-screen Export, auto-export and SAF writes: no file is ever replaced,
/// and "Strip Metadata on Export" is honored.
Uint8List _png(int red) {
  final i = img.Image(width: 8, height: 8, numChannels: 4);
  img.fill(i, color: img.ColorRgba8(red, 0, 0, 255));
  return injectMetadata({
    'bytes': Uint8List.fromList(img.encodePng(i)),
    'metadata': {'prompt': 'cat', 'seed': 5},
  });
}

/// Every render has the same prompt and seed, so the same file name.
class _FakeService implements NovelAIService {
  final renders = <Uint8List>[];
  Uint8List Function(int n) image = (n) => _png(n * 40);

  @override
  Future<NaiSubscription?> getSubscription() async => null;

  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName == #generateImage) {
      renders.add(image(renders.length + 1));
      return Future.value(GenerationResult(
          imageBytes: renders.last, metadata: {'prompt': 'cat', 'seed': 5}));
    }
    return super.noSuchMethod(i);
  }
}

class _FakePicker extends FilePicker {
  String? saveTo;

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

/// SAF folder in memory. Without overwrite it renames like Android does.
class _FakeSaf extends SafUtilPlatform {
  final files = <String, Uint8List>{};

  @override
  Future<List<SafDocumentFile>> list(String uri) async => [
        for (final e in files.entries)
          SafDocumentFile(
              uri: '$uri/${e.key}',
              name: e.key,
              isDir: false,
              length: e.value.length,
              lastModified: 0),
      ];
}

class _FakeSafStream extends SafStreamPlatform {
  _FakeSafStream(this.saf);
  final _FakeSaf saf;

  @override
  Future<Uint8List> readFileBytes(String uri, {int? start, int? count}) async =>
      saf.files[uri.split('/').last]!;

  @override
  Future<SafNewFile> writeFileBytes(
      String treeUri, String fileName, String mime, Uint8List data,
      {bool? overwrite, bool? append}) async {
    var name = fileName;
    if (overwrite != true && saf.files.containsKey(name)) {
      name = '${p.basenameWithoutExtension(name)} (1).png';
    }
    saf.files[name] = data;
    return SafNewFile(Uri.parse('$treeUri/x'), name);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late PreferencesService prefs;
  late _FakeService service;

  String at(String rel) => p.join(tmp.path, rel);
  Map<String, Uint8List> filesIn(String rel) {
    final dir = Directory(at(rel));
    return {
      if (dir.existsSync())
        for (final f in dir.listSync(recursive: true).whereType<File>())
          p.relative(f.path, from: dir.path): f.readAsBytesSync(),
    };
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('export_test_');
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = PreferencesService(
        await SharedPreferences.getInstance(), const FlutterSecureStorage());
    service = _FakeService();
    // flutter_test claims Android, where a plain export folder is unreachable.
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
  });
  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    tmp.deleteSync(recursive: true);
  });

  Future<GenerationNotifier> notifier() async {
    final n = GenerationNotifier(
      preferences: prefs,
      tagService: TagService(filePath: at('tags.json')),
      wildcardService: WildcardService(wildcardDir: at('wc')),
      outputDir: at('library'),
      presetsFilePath: at('presets.json'),
      stylesFilePath: at('styles.json'),
      serviceFactory: (_) => service,
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    n.promptController.text = 'cat';
    return n;
  }

  group('auto-export', () {
    /// Renders [count] images with auto-save and auto-export on.
    Future<GenerationNotifier> render(int count) async {
      await prefs.setAutoExportToDevice(true);
      final n = await notifier();
      for (var i = 0; i < count; i++) {
        await n.generate();
      }
      return n;
    }

    void expectLibraryIntact(int count) {
      final library = filesIn('library');
      expect(library.length, count);
      for (final bytes in library.values) {
        // The saved copy carries the app's own record; an exported raw render
        // written over it would not.
        expect(extractMetadata(bytes)?.containsKey('NAIWeaver'), isTrue);
      }
      expect(library.values.map((b) => img.decodePng(b)!.getPixel(0, 0).r),
          unorderedEquals([for (var i = 1; i <= count; i++) i * 40]));
    }

    test('without a folder leaves the library alone on desktop', () async {
      await render(2);
      expectLibraryIntact(2);
    });

    test('into the library folder itself does nothing', () async {
      await prefs.setExportFolderPath(at('library'));
      await render(2);
      expectLibraryIntact(2);
    });

    test('into the library through a symlink does nothing', () async {
      Directory(at('library')).createSync();
      Link(at('alias')).createSync(at('library'));
      await prefs.setExportFolderPath(at('alias'));
      await render(2);
      expectLibraryIntact(2);
    }, skip: Platform.isWindows);

    test('keeps both of two renders with the same name', () async {
      await prefs.setExportFolderPath(at('exports'));
      await render(2);
      expect(filesIn('exports').values, unorderedEquals(service.renders));
      expectLibraryIntact(2);
    });

    test('strips metadata when the setting is on', () async {
      await prefs.gallery.setStripMetadataOnExport(true);
      await prefs.setExportFolderPath(at('exports'));
      await render(2);
      final exported = filesIn('exports').values;
      expect(exported, hasLength(2));
      expect(exported.map(extractMetadata), everyElement(isNull));
      expectLibraryIntact(2);
    });

    test('reports an error instead of exporting unstripped', () async {
      service.image = (_) => Uint8List.sublistView(_png(40), 0, 60);
      await prefs.gallery.setStripMetadataOnExport(true);
      await prefs.setExportFolderPath(at('exports'));
      final n = await render(1);
      expect(filesIn('exports'), isEmpty);
      expect(n.state.errorMessage, contains('AUTO-EXPORT FAILED'));
    });
  });

  group('main-screen Export', () {
    late BuildContext context;

    Future<void> pumpHost(WidgetTester tester) =>
        tester.pumpWidget(ChangeNotifierProvider(
          create: (_) => ThemeNotifier(prefs),
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: Builder(builder: (c) {
              context = c;
              return const SizedBox();
            })),
          ),
        ));

    Future<void> check(WidgetTester tester, Future<void> Function() body) async {
      await pumpHost(tester);
      await tester.runAsync(body);
      debugDefaultTargetPlatformOverride = null;
    }

    testWidgets('keeps both same-named exports, without duplicates',
        (tester) async {
      await check(tester, () async {
        await prefs.setExportFolderPath(at('exports'));
        final n = await notifier();
        await n.generate();
        await n.exportToDevice(context);
        await n.exportToDevice(context);
        expect(filesIn('exports').values, [service.renders.first]);
        await n.generate();
        await n.exportToDevice(context);
        await n.exportToDevice(context);
        expect(filesIn('exports').values, unorderedEquals(service.renders));
      });
    });

    testWidgets('strips metadata in a folder export', (tester) async {
      await check(tester, () async {
        await prefs.gallery.setStripMetadataOnExport(true);
        await prefs.setExportFolderPath(at('exports'));
        final n = await notifier();
        await n.generate();
        await n.exportToDevice(context);
        expect(extractMetadata(filesIn('exports').values.single), isNull);
      });
    });

    for (final strip in [false, true]) {
      testWidgets('save dialog, strip $strip: replaces a picked file but never '
          'the saved original', (tester) async {
        await check(tester, () async {
          final picker = _FakePicker();
          FilePicker.platform = picker;
          await prefs.gallery.setStripMetadataOnExport(strip);
          final n = await notifier();
          await n.generate();

          final picked = File(at('picked.png'))..writeAsBytesSync([1, 2, 3]);
          picker.saveTo = picked.path;
          await n.exportToDevice(context);
          if (strip) {
            expect(extractMetadata(picked.readAsBytesSync()), isNull);
          } else {
            expect(picked.readAsBytesSync(), service.renders.single);
          }

          final original = File(at('library/${n.lastSavedBasename}'));
          final before = original.readAsBytesSync();
          picker.saveTo = original.path;
          await n.exportToDevice(context);
          expect(original.readAsBytesSync(), before);
          expect(filesIn('library'), hasLength(2));
        });
      });
    }
  });

  group('SAF writePng', () {
    late _FakeSaf saf;
    setUp(() {
      SafUtilPlatform.instance = saf = _FakeSaf();
      SafStreamPlatform.instance = _FakeSafStream(saf);
    });
    Future<void> write(String name, List<int> bytes) => SafExportService.instance
        .writePng('content://tree/x', name, Uint8List.fromList(bytes));

    test('gives a different image a free name', () async {
      await write('cat', [1, 1]);
      await write('CAT.png', [2, 2]);
      await write('cat', [3, 3, 3]);
      expect(saf.files, {
        'cat.png': [1, 1],
        'CAT_(2).png': [2, 2],
        'cat_(3).png': [3, 3, 3],
      });
    });

    test('keeps one copy of an identical image', () async {
      await write('cat', [1, 1]);
      await write('cat', [2, 2]);
      await write('cat', [2, 2]);
      expect(saf.files.keys, ['cat.png', 'cat_(2).png']);
    });

    test('writeFile does the same for other formats', () async {
      final names = [
        for (final b in [1, 2, 2])
          await SafExportService.instance.writeFile('content://tree/x',
              'a.webp', 'image/webp', Uint8List.fromList([b])),
      ];
      expect(names, ['a.webp', 'a_(2).webp', 'a_(2).webp']);
      expect(saf.files, {
        'a.webp': [1],
        'a_(2).webp': [2],
      });
    });

    test('a saved reference keeps the file of the same name', () async {
      Future<String> save(int red) =>
          saveOriginalToFolder('content://tree/x', _png(red), 'Mika v1.5');
      expect(await save(1), 'Mika v1.5.png');
      expect(await save(2), 'Mika v1.5_(2).png');
      expect(saf.files, {
        'Mika v1.5.png': _png(1),
        'Mika v1.5_(2).png': _png(2),
      });
    });
  });

  test('a saved reference never replaces a file in a plain folder', () async {
    Future<String> save(int red) =>
        saveOriginalToFolder(at('refs'), _png(red), 'Mika v1.5');
    expect(await save(1), 'Mika v1.5.png');
    expect(await save(2), 'Mika v1.5_(2).png');
    expect(await save(2), 'Mika v1.5_(2).png');
    expect(filesIn('refs'), {
      'Mika v1.5.png': _png(1),
      'Mika v1.5_(2).png': _png(2),
    });
  });

  for (final (had, granted) in [(true, true), (false, true), (false, false)]) {
    test('device gallery: access $had, then granted $granted', () async {
      const channel = MethodChannel('gal');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'hasAccess' ? had : granted;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      if (granted) {
        await requireGalleryAccess();
      } else {
        await expectLater(
            requireGalleryAccess(), throwsA(isA<GalleryAccessException>()));
      }
      expect(calls, ['hasAccess', if (!had) 'requestAccess']);
    });
  }
}
