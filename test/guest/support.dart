import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/guest/guest_workspace.dart';
import 'package:naiweaver/core/jukebox/providers/jukebox_notifier.dart';
import 'package:naiweaver/core/l10n/locale_notifier.dart';
import 'package:naiweaver/core/ml/ml_notifier.dart';
import 'package:naiweaver/core/providers/reference_library_notifier.dart';
import 'package:naiweaver/core/services/kv_store_io.dart' show pendingWrites;
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/path_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/reference_library_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/tag_source_service.dart';
import 'package:naiweaver/core/services/wiki_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/features/characters/gen/providers/character_gen_notifier.dart';
import 'package:naiweaver/features/characters/providers/character_library_notifier.dart';
import 'package:naiweaver/features/characters/services/character_library_service.dart';
import 'package:naiweaver/features/characters/services/closet_service.dart';
import 'package:naiweaver/features/director_ref/providers/director_ref_notifier.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/text_gen/providers/text_gen_notifier.dart';
import 'package:naiweaver/features/tools/canvas/providers/canvas_notifier.dart';
import 'package:naiweaver/features/tools/cascade/providers/cascade_notifier.dart';
import 'package:naiweaver/features/tools/director_tools/providers/director_tools_notifier.dart';
import 'package:naiweaver/features/tools/enhance/providers/enhance_notifier.dart';
import 'package:naiweaver/features/tools/img2img/providers/img2img_notifier.dart';
import 'package:naiweaver/features/tools/providers/tag_library_notifier.dart';
import 'package:naiweaver/features/tools/providers/wildcard_notifier.dart';
import 'package:naiweaver/features/tools/slideshow/providers/slideshow_notifier.dart';
import 'package:naiweaver/features/vibe_transfer/providers/vibe_transfer_notifier.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Answers image requests when the test says so; never uses the network.
class FakeService implements NovelAIService {
  final List<Completer<GenerationResult>> requests = [];

  /// Director Tools, upscale and background removal requests.
  final List<Completer<Uint8List>> toolRequests = [];

  @override
  Future<NaiSubscription?> getSubscription() async => subscription;

  /// What the account reports.
  NaiSubscription? subscription;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #augmentImage ||
        invocation.memberName == #upscaleImage) {
      toolRequests.add(Completer<Uint8List>());
      return toolRequests.last.future;
    }
    if (invocation.memberName != #generateImage) {
      return super.noSuchMethod(invocation);
    }
    requests.add(Completer<GenerationResult>());
    return requests.last.future;
  }

  void answer(Uint8List image) => requests.removeAt(0).complete(
      GenerationResult(imageBytes: image, metadata: {'prompt': 'x', 'seed': 1}));
}

Uint8List png(int red) {
  final image = img.Image(width: 64, height: 64);
  img.fill(image, color: img.ColorRgb8(red, 40, 40));
  return img.encodePng(image);
}

/// One run of the app: the real notifiers over [dir], with [home] below the
/// Guest Mode host. Starting another one over the same folder and preferences
/// is an app restart.
class GuestApp {
  final Directory dir;
  final PreferencesService prefs;
  final FakeService service = FakeService();
  late final PathService paths = PathService(dir.path);
  late final GalleryNotifier gallery;
  late final GenerationNotifier gen;
  final directorRef = DirectorRefNotifier();
  final vibes = VibeTransferNotifier();
  final img2img = Img2ImgNotifier();
  final canvas = CanvasNotifier();
  final enhance = EnhanceNotifier();
  final directorTools = DirectorToolsNotifier();
  final textGen = TextGenNotifier();
  final slideshow = SlideshowNotifier();
  late final CascadeNotifier cascade;
  late final ReferenceLibraryNotifier references;
  final routes = GuestRouteObserver();
  final _page = GlobalKey();

  GuestApp(this.dir, this.prefs);

  static Directory tempDir() {
    final dir = Directory.systemTemp.createTempSync('naiweaver_guest_');
    addTearDown(() => dir.deleteSync(recursive: true));
    return dir;
  }

  static Future<PreferencesService> newPrefs(
      [Map<String, Object> values = const {}]) async {
    SharedPreferences.setMockInitialValues({
      'last_update_check': DateTime.now().millisecondsSinceEpoch,
      ...values,
    });
    FlutterSecureStorage.setMockInitialValues({});
    return PreferencesService(
        await SharedPreferences.getInstance(), const FlutterSecureStorage());
  }

  /// The context of the page, for what a screen would find.
  BuildContext get page => _page.currentContext!;

  Future<void> start(WidgetTester tester,
      {Widget home = const SizedBox(),
      List<String> images = const [],
      MLNotifier? ml,
      bool waitForSettings = true,
      Size size = const Size(1000, 1400)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    PackageInfo.setMockInitialValues(
        appName: 'NAIWeaver',
        packageName: 'dev.naiweaver.app',
        version: '1.0.0',
        buildNumber: '1',
        buildSignature: '');
    Directory(paths.outputDir).createSync(recursive: true);
    for (final name in images) {
      File('${paths.outputDir}/$name').writeAsBytesSync(png(images.indexOf(name) * 20));
    }
    final sources = TagSourceService(sourcesDir: paths.tagSourcesDir);
    final tags =
        TagService(filePath: paths.tagFilePath, sourceService: sources);
    final wild = WildcardService(wildcardDir: paths.wildcardDir);
    final lib = CharacterLibraryNotifier(
        service: CharacterLibraryService(charactersDir: paths.charactersDir),
        closetService: ClosetService(charactersDir: paths.charactersDir));
    gallery = GalleryNotifier(outputDir: paths.outputDir, prefs: prefs);
    cascade = CascadeNotifier(prefs: prefs);
    references = ReferenceLibraryNotifier(
        ReferenceLibraryStorage.forBaseDir(paths.baseDir));
    // In real time, so that what it loads from disk arrives.
    gen = (await tester.runAsync(() async => GenerationNotifier(
      preferences: prefs,
      tagService: tags,
      wildcardService: wild,
      outputDir: paths.outputDir,
      presetsFilePath: paths.presetsFilePath,
      stylesFilePath: paths.stylesFilePath,
      serviceFactory: (_) => service,
      galleryNotifier: gallery,
      characterLibrary: lib,
    )))!
      ..updateDirectorRefNotifier(directorRef)
      ..updateVibeTransferNotifier(vibes)
      ..updateDirectorToolsNotifier(directorTools)
      ..updateEnhanceNotifier(enhance)
      ..updateTextGenNotifier(textGen);
    if (waitForSettings) await tester.runAsync(() => gen.ready);
    await tester.runAsync(gallery.refresh);
    expect(gallery.items.length, greaterThanOrEqualTo(images.length));

    await tester.pumpWidget(MultiProvider(
      key: UniqueKey(),
      providers: [
        Provider<PathService>.value(value: paths),
        Provider<PreferencesService>.value(value: prefs),
        ChangeNotifierProvider(create: (_) => ThemeNotifier(prefs)),
        ChangeNotifierProvider(create: (_) => LocaleNotifier(prefs)),
        ChangeNotifierProvider.value(value: gallery),
        ChangeNotifierProvider.value(value: directorRef),
        ChangeNotifierProvider.value(value: vibes),
        ChangeNotifierProvider.value(value: references),
        ChangeNotifierProvider.value(value: directorTools),
        ChangeNotifierProvider.value(value: enhance),
        ChangeNotifierProvider.value(value: textGen),
        ChangeNotifierProvider.value(value: lib),
        ChangeNotifierProvider(
            create: (_) =>
                CharacterGenNotifier(library: lib, textGen: textGen)),
        Provider<TagService>.value(value: tags),
        Provider<TagSourceService>.value(value: sources),
        Provider<WildcardService>.value(value: wild),
        Provider<WikiService>.value(value: WikiService()),
        ChangeNotifierProvider.value(value: gen),
        ChangeNotifierProvider(
            create: (_) => WildcardNotifier(
                wildcardDir: paths.wildcardDir,
                tagService: tags,
                wildcardService: wild)),
        ChangeNotifierProvider(
            create: (_) => TagLibraryNotifier(
                tagService: tags, examplesDir: paths.examplesDir)),
        ChangeNotifierProvider(
            create: (_) =>
                ml ?? MLNotifier(mlModelsDir: paths.mlModelsDir, prefs: prefs)),
        ChangeNotifierProvider.value(value: cascade),
        ChangeNotifierProvider.value(value: img2img),
        ChangeNotifierProvider.value(value: canvas),
        ChangeNotifierProvider.value(value: slideshow),
        ChangeNotifierProvider(
            create: (_) => JukeboxNotifier(
                soundfontsDir: paths.soundfontsDir,
                customSongsDir: paths.customSongsDir,
                customSongsJsonPath: paths.customSongsJsonPath,
                prefs: prefs)),
      ],
      child: GuestWorkspaceHost(
        routes: routes,
        child: MaterialApp(
          navigatorObservers: [routes],
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(key: _page, body: home),
        ),
      ),
    ));
    await tester.pump();
  }

  Future<void> guestMode(WidgetTester tester, bool on) async {
    gallery.demoMode = on;
    await settle(tester);
  }

  Future<void> settle(WidgetTester tester, {int rounds = 4}) async {
    for (var i = 0; i < rounds; i++) {
      await tester
          .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  /// Closes the app and lets every timer end.
  Future<void> close(WidgetTester tester) async {
    // It reports what the device can do some time after the start.
    final ml = page.read<MLNotifier>();
    for (var i = 0; i < 50 && ml.deviceCapabilities == null; i++) {
      await settle(tester, rounds: 1);
    }
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(seconds: 30));
      await settle(tester);
    }
    await tester.pump(const Duration(seconds: 30));
    // A save started by one of those timers goes on only while the test pumps,
    // one step each time. Left halfway it would keep its file open, and Windows
    // does not delete the folder of an open file.
    bool saving() => pendingWrites.any((path) => p.isWithin(dir.path, path));
    for (var i = 0; i < 250 && saving(); i++) {
      await settle(tester, rounds: 1);
    }
    expect(saving(), isFalse, reason: 'a save never finished');
  }
}
