import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/ml/ml_notifier.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/core/utils/image_utils.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';
import 'package:naiweaver/features/director_ref/providers/director_ref_notifier.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/generation/services/image_clipboard.dart';
import 'package:naiweaver/features/generation/services/incoming_image_service.dart';
import 'package:naiweaver/features/generation/widgets/image_paste_region.dart';
import 'package:naiweaver/features/generation/widgets/incoming_image_handler.dart';
import 'package:naiweaver/features/generation/widgets/incoming_image_menu.dart';
import 'package:naiweaver/features/tools/director_tools/providers/director_tools_notifier.dart';
import 'package:naiweaver/features/tools/img2img/providers/img2img_notifier.dart';
import 'package:naiweaver/features/tools/tools_hub_screen.dart';
import 'package:naiweaver/features/vibe_transfer/providers/vibe_transfer_notifier.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'finish_saves.dart';

Uint8List _png([int w = 40, int h = 24]) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(200, 100, 50));
  return img.encodePng(image);
}

Uint8List _pngWithSettings() => injectMetadata({
  'bytes': _png(),
  'metadata': {
    'prompt': 'red fox',
    'uc': 'blurry',
    'seed': 77,
    'steps': 19,
    'scale': 6.5,
  },
});

/// 24x16 lossless WebP files with a NovelAI-style record in the EXIF comment,
/// bare, and as the standard has it (type
/// "undefined" with a character-set name in front).
const _webps = [
  'UklGRqIAAABXRUJQVlA4WAoAAAAIAAAAFwAADwAAVlA4TBEAAAAvF8ADAAdQsiJXpv+BiOh/AABFWElGagAAAE1NACoAAAAIAAGHaQAEAAAAAQAAABoAAAAAAAGShgABAAAAPQAAACwAAAAAeyJwcm9tcHQiOiAicmVkIGZveCIsICJzZWVkIjogNywgInN0ZXBzIjogMjgsICJ1YyI6ICJibHVycnkifQA=',
  'UklGRqoAAABXRUJQVlA4WAoAAAAIAAAAFwAADwAAVlA4TBEAAAAvF8ADAAdQsiJXpv+BiOh/AABFWElGcgAAAE1NACoAAAAIAAGHaQAEAAAAAQAAABoAAAAAAAGShgAHAAAARQAAACwAAAAAQVNDSUkAAAB7InByb21wdCI6ICJyZWQgZm94IiwgInNlZWQiOiA3LCAic3RlcHMiOiAyOCwgInVjIjogImJsdXJyeSJ9AA==',
];

/// Never touches the network.
class _Service implements NovelAIService {
  int encoded = 0;
  Object? encodeError;

  /// What Director Tools gets back.
  Uint8List? augmented;

  @override
  Future<NaiSubscription?> getSubscription() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #encodeVibeImage) {
      if (encodeError != null) return Future<Uint8List>.error(encodeError!);
      encoded++;
      return Future<Uint8List>.value(Uint8List.fromList([1, 2, 3]));
    }
    if (invocation.memberName == #augmentImage && augmented != null) {
      return Future<Uint8List>.value(augmented!);
    }
    return super.noSuchMethod(invocation);
  }
}

class _Gallery extends ChangeNotifier implements GalleryNotifier {
  @override
  bool get demoMode => false;
  @override
  List<GalleryItem> get items => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ML extends ChangeNotifier implements MLNotifier {
  @override
  bool get hasBgRemovalModel => false;
  @override
  bool get hasUpscaleModel => false;
  @override
  String? get selectedSegmentationModelId => null;
  @override
  bool get isProcessing => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeClipboard implements ImageClipboard {
  List<String> paths = [];
  Uint8List? image;
  int asked = 0;

  @override
  Future<List<String>> filePaths() async {
    asked++;
    return paths;
  }

  @override
  Future<Uint8List?> picture() async => image;
}

/// The real service, which also says whether a file is being read.
class _Reads extends IncomingImageService {
  int open = 0;

  @override
  Future<IncomingResult> read(IncomingFile file) async {
    open++;
    try {
      return await super.read(file);
    } finally {
      open--;
    }
  }
}

class _App {
  final WidgetTester tester;
  final Directory dir;
  final GenerationNotifier gen;
  final PreferencesService prefs;
  final _Service service;
  final refs = DirectorRefNotifier();
  final vibes = VibeTransferNotifier();
  final img2img = Img2ImgNotifier();
  final tools = DirectorToolsNotifier();
  final clipboard = _FakeClipboard();
  final reads = _Reads();
  String? clipboardText;

  _App(this.tester, this.dir, this.gen, this.prefs, this.service) {
    vibes.updateService(service);
  }

  static Future<_App> start(
    WidgetTester tester, {
    NaiModel model = NaiModel.v5Full,
    Size size = const Size(1280, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final dir = Directory.systemTemp.createTempSync('naiweaver_incoming_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final service = _Service();
    late PreferencesService prefs;
    late GenerationNotifier gen;
    await tester.runAsync(() async {
      prefs = PreferencesService(
        await SharedPreferences.getInstance(),
        const FlutterSecureStorage(),
      );
      gen = GenerationNotifier(
        preferences: prefs,
        tagService: TagService(filePath: '${dir.path}/tags.json'),
        wildcardService: WildcardService(wildcardDir: '${dir.path}/wildcards'),
        outputDir: '${dir.path}/output',
        presetsFilePath: '${dir.path}/presets.json',
        stylesFilePath: '${dir.path}/styles.json',
        serviceFactory: (_) => service,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    addTearDown(gen.dispose);
    gen.updateSettings(model: model);
    gen.promptController.text = 'my prompt';
    gen.negativePromptController.text = 'my negative';

    final app = _App(tester, dir, gen, prefs, service);
    final old = ImageClipboard.instance;
    ImageClipboard.instance = app.clipboard;
    addTearDown(() => ImageClipboard.instance = old);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.hasStrings' => {'value': app.clipboardText != null},
        'Clipboard.getData' =>
          app.clipboardText == null ? null : {'text': app.clipboardText},
        _ => null,
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final handler = IncomingImageHandler(service: app.reads);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<PreferencesService>.value(value: prefs),
          ChangeNotifierProvider(create: (_) => ThemeNotifier(prefs)),
          ChangeNotifierProvider.value(value: gen),
          ChangeNotifierProvider.value(value: app.refs),
          ChangeNotifierProvider.value(value: app.vibes),
          ChangeNotifierProvider.value(value: app.img2img),
          ChangeNotifierProvider.value(value: app.tools),
          ChangeNotifierProvider<GalleryNotifier>(create: (_) => _Gallery()),
          ChangeNotifierProvider<MLNotifier>(create: (_) => _ML()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: IncomingImageDropTarget(
            handler: handler,
            child: Scaffold(
              body: Builder(
                builder: (context) => ImagePasteRegion(
                  onImages: (files) => handler.open(context, files),
                  builder: (menu) => TextField(
                    controller: gen.promptController,
                    contextMenuBuilder: menu,
                    maxLines: 4,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return app;
  }

  Future<void> _event(String method, [Object? args]) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'desktop_drop',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );

  Future<void> hover() => _event('entered', [200.0, 200.0]);

  /// Files as the plugin reports them on the platform running the test.
  Future<void> drop(Map<String, List<int>> files) async {
    final paths = [
      for (final e in files.entries)
        (File('${dir.path}/${e.key}')..writeAsBytesSync(e.value)).path,
    ];
    await dropPaths(paths);
  }

  Future<void> dropPaths(List<String> paths) async {
    await hover();
    await _event('performOperation', paths);
    await settle(12 + 8 * paths.length);
  }

  /// Lets isolates and file reads finish, then the animations. A read takes as
  /// long as the machine needs, so the [rounds] count from the end of it.
  Future<void> settle([int rounds = 12]) async {
    var left = rounds;
    for (var i = 0; left > 0; i++) {
      expect(i, lessThan(1000), reason: 'a file is still being read');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      left = reads.open > 0 ? rounds : left - 1;
    }
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 500 && !done(); i++) {
      await settle(1);
    }
    expect(done(), isTrue);
    await settle(6);
  }

  Future<void> tap(String text) async {
    await tester.tap(find.text(text).last);
    await settle(6);
  }

  void expectUntouched() {
    expect(gen.promptController.text, 'my prompt');
    expect(gen.negativePromptController.text, 'my negative');
    expect(gen.state.generatedImage, isNull);
    expect(refs.references, isEmpty);
    expect(vibes.vibes, isEmpty);
    expect(service.encoded, 0);
    expect(img2img.session, isNull);
    expect(tools.hasSource, isFalse);
  }
}

/// [testWidgets] that also runs out the timers of snack bars and savers.
void _testApp(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await finishSaves(tester);
  });
}

final _menu = find.byType(IncomingImageMenu);

const _import = 'Import settings from this image';
const _i2i = 'Image to image';
const _vibe = 'Vibe Transfer';
const _tools = 'Director Tools';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('reading files', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('naiweaver_read_'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<IncomingResult> read(String name, List<int> bytes) {
      final file = File('${dir.path}/$name')..writeAsBytesSync(bytes);
      return const IncomingImageService().read(IncomingFile.file(file.path));
    }

    test('goes by content, not by extension', () async {
      final jpg = await read('a.txt', img.encodeJpg(img.decodePng(_png())!));
      expect(jpg.image!.format.name, 'jpeg');
      expect((jpg.image!.width, jpg.image!.height), (40, 24));
      expect(
        (await read('b.png', utf8.encode('hello'))).problem,
        IncomingProblem.notImage,
      );
      expect((await read('empty.png', [])).problem, IncomingProblem.notImage);
    });

    test('keeps the file as it was and finds its settings', () async {
      final bytes = _pngWithSettings();
      final image = (await read('a.png', bytes)).image!;
      expect(image.bytes, bytes);
      expect(image.recordedPrompt, (prompt: 'red fox', negative: 'blurry'));
      expect(extractMetadata(image.thumbnail), isNull);
    });

    for (final (i, webp) in _webps.indexed) {
      test('WebP with a NovelAI record, variant $i', () async {
        final image = (await read('a.webp', base64Decode(webp))).image!;
        expect(image.format.name, 'webp');
        expect(image.recordedPrompt.prompt, 'red fox');
      });
    }

    test("a camera's EXIF description is not a prompt", () async {
      final photo = img.decodePng(_png())!;
      photo.exif.imageIfd[0x010E] = img.IfdValueAscii('HOLIDAY CAMERA');
      final image = (await read('a.jpg', img.encodeJpg(photo))).image!;
      expect(image.metadata, isNull);
    });

    test('damaged, oversized, missing and folder', () async {
      final whole = _png(200, 200);
      expect(
        (await read('cut.png', whole.sublist(0, 60))).problem,
        IncomingProblem.damaged,
      );
      expect(
        (await read('junk.png', [...whole.sublist(0, 8), 1, 2, 3])).problem,
        IncomingProblem.damaged,
      );
      // 30000 x 30000 in the header: refused before any pixel memory.
      final huge = Uint8List.fromList(whole);
      ByteData.sublistView(huge)
        ..setUint32(16, 30000)
        ..setUint32(20, 30000);
      expect((await read('huge.png', huge)).problem, isNotNull);
      const service = IncomingImageService();
      expect(
        (await service.read(IncomingFile.file('${dir.path}/gone.png'))).problem,
        IncomingProblem.unreadable,
      );
      expect(
        (await service.read(IncomingFile.file(dir.path))).problem,
        IncomingProblem.notImage,
      );
    });

    test('a huge but valid header is too large, not damaged', () async {
      // BMP has no checksum, so the size alone can be faked.
      final bmp = img.encodeBmp(img.Image(width: 4, height: 4));
      ByteData.sublistView(bmp)
        ..setInt32(18, 30000, Endian.little)
        ..setInt32(22, 30000, Endian.little);
      expect((await read('huge.bmp', bmp)).problem, IncomingProblem.tooLarge);
    });

    test('a file over the size limit is not loaded', () async {
      final file = File('${dir.path}/big.png')..writeAsBytesSync(_png());
      final raf = file.openSync(mode: FileMode.append)
        ..truncateSync((IncomingImageService.maxMegabytes + 1) * 1024 * 1024);
      raf.closeSync();
      expect(
        (await const IncomingImageService().read(
          IncomingFile.file(file.path),
        )).problem,
        IncomingProblem.tooLarge,
      );
    });
  });

  group('drop', () {
    _testApp('with settings: import is first and nothing has changed yet', (
      tester,
    ) async {
      final app = await _App.start(tester);
      await app.drop({'fox.png': _pngWithSettings()});
      expect(_menu, findsOneWidget);
      expect(
        tester.getTopLeft(find.text(_import)).dy,
        lessThan(tester.getTopLeft(find.text(_i2i)).dy),
      );
      app.expectUntouched();

      await app.tap('CANCEL');
      expect(_menu, findsNothing);
      app.expectUntouched();
    });

    _testApp('import applies only the ticked parts; cancel goes back', (
      tester,
    ) async {
      final app = await _App.start(tester);
      await app.drop({'fox.png': _pngWithSettings()});
      await app.tap(_import);
      expect(find.text('IMPORT METADATA'), findsOneWidget);
      await app.tap('Cancel');
      expect(_menu, findsOneWidget);
      app.expectUntouched();

      await app.tap(_import);
      await app.tap('Negative Prompt');
      await app.tap('IMPORT');
      expect(app.gen.promptController.text, 'red fox');
      expect(app.gen.negativePromptController.text, 'my negative');
      expect(app.gen.state.steps, 19);
      expect(find.text('Settings imported'), findsOneWidget);
    });

    _testApp('without settings there is no import', (tester) async {
      final app = await _App.start(tester);
      await app.drop({'plain.png': _png()});
      expect(_menu, findsOneWidget);
      expect(find.text(_import), findsNothing);
      expect(find.text(_i2i), findsOneWidget);
    });

    _testApp('img2img gets the image and its recorded prompt', (tester) async {
      final app = await _App.start(tester);
      await app.prefs.setImg2ImgImportPrompt(true);
      final bytes = _pngWithSettings();
      await app.drop({'fox.png': bytes});
      await app.tap(_i2i);
      await app.until(() => app.img2img.session != null);
      expect(app.img2img.session!.sourceImageBytes, bytes);
      expect(app.img2img.session!.prompt, 'red fox');
      expect(find.byType(ToolsHubScreen), findsOneWidget);
      expect(app.gen.promptController.text, 'my prompt');
    });

    _testApp('img2img work is only replaced after asking', (tester) async {
      final app = await _App.start(tester);
      final old = _png(8, 8);
      await tester.runAsync(() => app.img2img.loadSourceImage(old));
      app.img2img.loadMask(old);
      await app.drop({'plain.png': _png()});
      await app.tap(_i2i);
      expect(find.text('REPLACE THE IMAGE IN IMG2IMG?'), findsOneWidget);
      await app.tap('CANCEL');
      expect(_menu, findsOneWidget);
      expect(app.img2img.session!.sourceImageBytes, old);
      expect(app.img2img.hasMask, isTrue);

      await app.tap(_i2i);
      await app.tap('REPLACE');
      await app.until(() => !app.img2img.hasMask);
      expect(app.img2img.session!.sourceWidth, 40);
    });

    _testApp('Director Tools gets the image', (tester) async {
      final app = await _App.start(tester);
      final bytes = _png();
      await app.drop({'plain.png': bytes});
      await app.tap(_tools);
      await app.until(() => app.tools.hasSource);
      expect(app.tools.sourceImageBytes, bytes);
      expect(find.byType(ToolsHubScreen), findsOneWidget);
    });

    _testApp('a Director Tools result is only replaced after asking', (
      tester,
    ) async {
      final app = await _App.start(tester);
      final old = _png(8, 8);
      app.service.augmented = _png(8, 8);
      app.tools.updateService(app.service);
      await tester.runAsync(() async {
        await app.tools.setSourceImage(old);
        await app.tools.process();
      });
      expect(app.tools.hasResult, isTrue);
      await app.drop({'plain.png': _png()});
      await app.tap(_tools);
      expect(find.text('REPLACE THE IMAGE IN DIRECTOR TOOLS?'), findsOneWidget);
      await app.tap('CANCEL');
      expect(_menu, findsOneWidget);
      expect(app.tools.sourceImageBytes, old);
      expect(app.tools.hasResult, isTrue);

      await app.tap(_tools);
      await app.tap('REPLACE');
      await app.until(() => app.tools.sourceWidth == 40);
      expect(app.tools.hasResult, isFalse);
      expect(find.byType(ToolsHubScreen), findsOneWidget);
    });

    _testApp('a Director Tools image without a result is just replaced', (
      tester,
    ) async {
      final app = await _App.start(tester);
      await tester.runAsync(() => app.tools.setSourceImage(_png(8, 8)));
      await app.drop({'plain.png': _png()});
      await app.tap(_tools);
      await app.until(() => app.tools.sourceWidth == 40);
      expect(find.byType(ToolsHubScreen), findsOneWidget);
    });

    for (final (label, type) in [
      ('CHAR & STYLE', DirectorReferenceType.characterAndStyle),
      ('OUTFIT', DirectorReferenceType.outfit),
    ]) {
      _testApp('$label reference on V5', (tester) async {
        final app = await _App.start(tester);
        await app.drop({'plain.png': _png()});
        await app.tap(label);
        await app.until(() => app.refs.references.isNotEmpty);
        expect(app.refs.references.single.type, type);
        expect(find.text('Added as Precise Reference: $label'), findsOneWidget);
      });
    }

    _testApp('a vibe is encoded once on V4.5', (tester) async {
      final app = await _App.start(tester, model: NaiModel.v45Full);
      await app.drop({'plain.png': _png()});
      expect(find.text('OUTFIT'), findsNothing);
      expect(app.service.encoded, 0);
      await app.tap(_vibe);
      await app.until(() => app.vibes.vibes.isNotEmpty);
      expect(app.service.encoded, 1);
      expect(find.text('Added as vibe transfer'), findsOneWidget);
    });

    _testApp('a missing API key is reported', (tester) async {
      final app = await _App.start(tester, model: NaiModel.v45Full);
      app.service.encodeError = UnauthorizedException();
      await app.drop({'plain.png': _png()});
      await app.tap(_vibe);
      await app.until(
        () => find.text('API key missing or invalid').evaluate().isNotEmpty,
      );
      expect(app.vibes.vibes, isEmpty);
    });

    _testApp('vibes are off on V5, with the reason', (tester) async {
      final app = await _App.start(tester);
      await app.drop({'plain.png': _png()});
      expect(
        find.text('Not available on V5 Full yet. Switch to V4.5 to use it.'),
        findsOneWidget,
      );
      await app.tap(_vibe);
      expect(_menu, findsOneWidget);
      app.expectUntouched();
    });

    _testApp('references are off on Medium, with the reason', (tester) async {
      final app = await _App.start(tester, model: NaiModel.v5FullMedium);
      await app.drop({'plain.png': _png()});
      expect(find.text('CHARACTER'), findsNothing);
      expect(
        find.textContaining('Set Effort to High to use them'),
        findsOneWidget,
      );
      await app.tap('Precise Reference');
      expect(_menu, findsOneWidget);
      app.expectUntouched();
    });

    _testApp('vibes are off while a reference is active', (tester) async {
      final app = await _App.start(tester, model: NaiModel.v45Full);
      await tester.runAsync(() => app.refs.addReference(_png()));
      await app.drop({'plain.png': _png()});
      expect(
        find.textContaining("NovelAI doesn't accept both"),
        findsOneWidget,
      );
      await app.tap(_vibe);
      expect(app.service.encoded, 0);
    });

    _testApp('several images: references or vibes only', (tester) async {
      final app = await _App.start(tester, model: NaiModel.v45Full);
      await app.drop({
        'a.png': _pngWithSettings(),
        'b.png': _png(),
        'notes.txt': utf8.encode('hi'),
      });
      expect(
        find.text('What do you want to do with these 2 images?'),
        findsOneWidget,
      );
      for (final action in [_import, _i2i, _tools]) {
        expect(find.text(action), findsNothing);
      }
      expect(find.textContaining('notes.txt'), findsOneWidget);
      await app.tap('STYLE');
      await app.until(() => app.refs.references.length == 2);
      expect(
        app.refs.references.map((r) => r.type),
        everyElement(DirectorReferenceType.style),
      );
      expect(find.text('Added 2 Precise References: STYLE'), findsOneWidget);
    });

    _testApp('several vibes stop at the first failure', (tester) async {
      final app = await _App.start(tester, model: NaiModel.v45Full);
      app.service.encodeError = Exception('busy');
      await app.drop({'a.png': _png(), 'b.png': _png()});
      await app.tap(_vibe);
      await app.until(
        () => find.textContaining('Added 0 of 2 vibes').evaluate().isNotEmpty,
      );
    });

    _testApp('files that are no use give a message, not a menu', (
      tester,
    ) async {
      final app = await _App.start(tester);
      await app.drop({'notes.txt': utf8.encode('hi')});
      expect(find.textContaining('notes.txt is not an image'), findsOneWidget);
      expect(_menu, findsNothing);

      ScaffoldMessenger.of(
        tester.element(find.byType(TextField)),
      ).clearSnackBars();
      await app.drop({'cut.png': _png(200, 200).sublist(0, 60)});
      expect(find.textContaining('cut.png is damaged'), findsOneWidget);
      expect(_menu, findsNothing);

      await app.dropPaths(List.filled(17, '${app.dir.path}/cut.png'));
      app.expectUntouched();
      expect(app.gen.state.isDragging, isFalse);
    });

    _testApp('a covered screen ignores drops', (tester) async {
      final app = await _App.start(tester);
      Navigator.of(
        tester.element(find.byType(TextField)),
      ).push(MaterialPageRoute<void>(builder: (_) => const Text('gallery')));
      await app.settle(6);
      await app.hover();
      expect(app.gen.state.isDragging, isFalse);
      await app._event('exited');
      await app.drop({'fox.png': _pngWithSettings()});
      expect(_menu, findsNothing);
      app.expectUntouched();

      // Back on the main screen it works.
      Navigator.of(tester.element(find.text('gallery'))).pop();
      await app.settle(6);
      await app.drop({'fox.png': _pngWithSettings()});
      expect(_menu, findsOneWidget);
    });

    _testApp('a second drop does not stack menus', (tester) async {
      final app = await _App.start(tester);
      final path = (File(
        '${app.dir.path}/a.png',
      )..writeAsBytesSync(_png())).path;
      // Once while the first is still being read, once with its menu open.
      await app.hover();
      await app._event('performOperation', [path]);
      await app.dropPaths([path]);
      expect(_menu, findsOneWidget);
      await app.dropPaths([path]);
      expect(_menu, findsOneWidget);
      await app.tap('CANCEL');
      expect(_menu, findsNothing);
    });

    _testApp('leaving while a file is read drops it', (tester) async {
      final app = await _App.start(tester);
      final path = (File(
        '${app.dir.path}/a.png',
      )..writeAsBytesSync(_png())).path;
      await app.hover();
      await app._event('performOperation', [path]);
      Navigator.of(
        tester.element(find.byType(TextField)),
      ).push(MaterialPageRoute<void>(builder: (_) => const Text('gallery')));
      await app.settle();
      expect(_menu, findsNothing);
    });

    _testApp('dragging state follows the pointer', (tester) async {
      final app = await _App.start(tester);
      await app.hover();
      expect(app.gen.state.isDragging, isTrue);
      await app._event('exited');
      expect(app.gen.state.isDragging, isFalse);
      await app.drop({'a.png': _png()});
      expect(app.gen.state.isDragging, isFalse);
    });

    _testApp('fits a narrow window, with comfortable targets', (tester) async {
      final app = await _App.start(tester, size: const Size(360, 640));
      await app.drop({'${'long name ' * 12}.png': _pngWithSettings()});
      expect(_menu, findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final label in ['CHARACTER', 'OUTFIT', _i2i]) {
        final target = find.ancestor(
          of: find.text(label),
          matching: find.byType(InkWell),
        );
        expect(tester.getSize(target.first).height, greaterThanOrEqualTo(40));
      }
    });

    for (final lang in ['en', 'ja', 'zh']) {
      for (final width in [320.0, 360.0]) {
        _testApp('$lang fits $width with large text', (tester) async {
          tester.platformDispatcher
            ..textScaleFactorTestValue = 1.3
            ..localesTestValue = [Locale(lang)];
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          final app = await _App.start(tester, size: Size(width, 640));
          final l = AppLocalizations.of(tester.element(find.byType(TextField)));
          expect(l.localeName, lang);
          app.service.augmented = _png(8, 8);
          app.tools.updateService(app.service);
          await tester.runAsync(() async {
            await app.tools.setSourceImage(_png(8, 8));
            await app.tools.process();
          });
          await app.drop({'fox.png': _pngWithSettings()});
          expect(_menu, findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.text(l.dropDirectorTools));
          await app.tap(l.dropDirectorTools);
          expect(
            find.text(l.dropReplaceToolsTitle.toUpperCase()),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          await app.tap(l.commonCancel.toUpperCase());
          await tester.ensureVisible(find.text(l.commonCancel.toUpperCase()));
          await app.tap(l.commonCancel.toUpperCase());
          expect(_menu, findsNothing);

          await app.drop({
            for (var i = 0; i < 9; i++) 'picture $i.png': _png(),
            'notes.txt': utf8.encode('hi'),
          });
          // Ten files take a while to read.
          await app.until(() => _menu.evaluate().isNotEmpty);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }, skip: !(Platform.isLinux || Platform.isMacOS || Platform.isWindows));

  group('paste', () {
    Future<void> shortcut(_App app) async {
      await app.tester.tap(find.byType(TextField));
      // The field records its undo steps with a delay.
      await app.tester.pump(const Duration(seconds: 1));
      app.gen.promptController.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 2,
      );
      await app.tester.pump();
      await app.tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await app.tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await app.tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await app.settle();
    }

    _testApp('text replaces the selection and can be undone', (tester) async {
      final app = await _App.start(tester);
      app.clipboardText = 'her';
      app.clipboard.image = _png();
      await shortcut(app);
      expect(app.gen.promptController.text, 'her prompt');
      expect(
        app.gen.promptController.selection,
        const TextSelection.collapsed(offset: 3),
      );
      // Ordinary text never reaches the native clipboard.
      expect(app.clipboard.asked, 0);
      expect(_menu, findsNothing);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await app.settle(4);
      expect(app.gen.promptController.text, 'my prompt');
    });

    _testApp('a picture opens the menu and leaves the prompt alone', (
      tester,
    ) async {
      final app = await _App.start(tester);
      app.clipboard.image = _png();
      await shortcut(app);
      expect(_menu, findsOneWidget);
      expect(find.textContaining('carries no settings'), findsOneWidget);
      app.expectUntouched();
    });

    _testApp('a copied file is read as a file, settings included', (
      tester,
    ) async {
      final app = await _App.start(tester);
      final file = File('${app.dir.path}/fox.png')
        ..writeAsBytesSync(_pngWithSettings());
      app.clipboard
        ..paths = [file.path]
        // Some file managers offer a picture (the icon) as well.
        ..image = _png(8, 8);
      // Finder also puts the name there as text.
      app.clipboardText = 'fox.png';
      await shortcut(app);
      expect(find.text(_import), findsOneWidget);
      expect(find.textContaining('40×24'), findsOneWidget);
    });

    _testApp('text that only looks like a file name is still text', (
      tester,
    ) async {
      final app = await _App.start(tester);
      app.clipboardText = 'fox.png';
      await shortcut(app);
      expect(app.gen.promptController.text, 'fox.png prompt');
      expect(_menu, findsNothing);
    });

    _testApp('an empty clipboard does nothing', (tester) async {
      final app = await _App.start(tester);
      await shortcut(app);
      expect(_menu, findsNothing);
      app.expectUntouched();
    });

    Future<void> openContextMenu(_App app) async {
      await app.tester.tap(find.byType(TextField), buttons: kSecondaryButton);
      await app.settle(4);
    }

    _testApp('right-click Paste is there for a picture', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final app = await _App.start(tester);
      app.clipboard.image = _png();
      await openContextMenu(app);
      await app.tap('Paste');
      expect(_menu, findsOneWidget);
      expect(find.text('Paste'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    _testApp('right-click Paste still pastes text', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final app = await _App.start(tester);
      app.clipboardText = ' at noon';
      await openContextMenu(app);
      expect(find.text('Paste'), findsOneWidget);
      app.gen.promptController.selection = const TextSelection.collapsed(
        offset: 9,
      );
      await app.tap('Paste');
      expect(app.gen.promptController.text, 'my prompt at noon');
      expect(find.text('Paste'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    _testApp('right-click Paste says so when there is nothing', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final app = await _App.start(tester);
      await openContextMenu(app);
      await app.tap('Paste');
      expect(find.text('The clipboard has no text or image'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  }, skip: !(Platform.isLinux || Platform.isMacOS || Platform.isWindows));
}
