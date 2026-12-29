import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/ml/ml_notifier.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/core/widgets/syntax_highlight_controller.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/tools/director_tools/models/augment_tool.dart';
import 'package:naiweaver/features/tools/director_tools/providers/director_tools_notifier.dart';
import 'package:naiweaver/features/tools/director_tools/widgets/director_tools_editor.dart';
import 'package:naiweaver/features/tools/enhance/providers/enhance_notifier.dart';
import 'package:naiweaver/features/tools/enhance/widgets/enhance_editor.dart';
import 'package:naiweaver/features/tools/img2img/providers/img2img_notifier.dart';
import 'package:naiweaver/features/tools/img2img/widgets/img2img_editor.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// A finished job must never attach to an image it was not made from. The fakes
// below answer only when the test says so.

Uint8List _png(int size) => Uint8List.fromList(
  img.encodePng(img.Image(width: size, height: size)),
);

class _Service implements NovelAIService {
  /// One per request, in the order they were sent.
  final augments = <Completer<Uint8List>>[];
  final renders = <Completer<GenerationResult>>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    switch (invocation.memberName) {
      case #augmentImage:
        augments.add(Completer());
        return augments.last.future;
      case #generateImage:
        renders.add(Completer());
        return renders.last.future;
    }
    return super.noSuchMethod(invocation);
  }
}

class _Generation extends ChangeNotifier implements GenerationNotifier {
  _Generation({this.autoSave = true});
  final bool autoSave;
  final img2img = <Completer<Uint8List?>>[];

  @override
  final tagService = TagService(filePath: 'unused');
  @override
  final promptController = SyntaxHighlightController();
  @override
  final negativePromptController = SyntaxHighlightController();
  @override
  GenerationState get state => GenerationState(autoSaveImages: autoSave);
  @override
  void setLoading(bool value) {}

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #generateImg2Img) {
      img2img.add(Completer());
      return img2img.last.future;
    }
    return super.noSuchMethod(invocation);
  }
}

typedef _Saved = ({Uint8List bytes, String name, Uint8List? source});

class _Gallery extends ChangeNotifier implements GalleryNotifier {
  final saved = <_Saved>[];

  @override
  bool get demoMode => false;
  @override
  List<GalleryItem> get items => const [];
  @override
  Future<void> saveMLResultWithMetadata(
    Uint8List bytes,
    String filename, {
    Uint8List? sourceBytes,
  }) async {
    saved.add((bytes: bytes, name: filename, source: sourceBytes));
  }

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

/// Waits for real async work (decoding runs in an isolate).
Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue);
}

class _App {
  final service = _Service();
  final gallery = _Gallery();
  final tools = DirectorToolsNotifier();
  final enhance = EnhanceNotifier();
  final img2img = Img2ImgNotifier();
  final _Generation gen;
  final WidgetTester tester;

  _App._(this.tester, bool autoSave) : gen = _Generation(autoSave: autoSave);

  static Future<_App> start(
    WidgetTester tester,
    Widget editor, {
    required Uint8List source,
    bool autoSave = true,
  }) async {
    final app = _App._(tester, autoSave);
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = PreferencesService(
      await SharedPreferences.getInstance(),
      const FlutterSecureStorage(),
    );
    app.tools.updateService(app.service);
    app.enhance.updateService(app.service);
    await tester.runAsync(() async {
      await app.tools.setSourceImage(source);
      await app.enhance.setSourceImage(source);
      await app.img2img.loadSourceImage(source);
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<PreferencesService>.value(value: prefs),
          ChangeNotifierProvider(create: (_) => ThemeNotifier(prefs)),
          ChangeNotifierProvider<DirectorToolsNotifier>.value(value: app.tools),
          ChangeNotifierProvider<EnhanceNotifier>.value(value: app.enhance),
          ChangeNotifierProvider<Img2ImgNotifier>.value(value: app.img2img),
          ChangeNotifierProvider<GenerationNotifier>.value(value: app.gen),
          ChangeNotifierProvider<GalleryNotifier>.value(value: app.gallery),
          ChangeNotifierProvider<MLNotifier>(create: (_) => _ML()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: editor),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    return app;
  }

  /// Presses the header's run button and waits until the request is out.
  Future<void> run(IconData icon, List<Object> requests) async {
    await tester.tap(find.byIcon(icon));
    // Isolate work needs real time, and its answer a pump to be delivered.
    for (var i = 0; i < 500 && requests.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(requests, isNotEmpty);
  }

  Future<void> settle() async {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final a = _png(8);
  final b = _png(16);
  final madeFromA = _png(9);
  final madeFromB = _png(17);

  group('Director Tools', () {
    late _Service service;
    late DirectorToolsNotifier tools;

    setUp(() async {
      service = _Service();
      tools = DirectorToolsNotifier()..updateService(service);
      await tools.setSourceImage(a);
    });

    test('a result lands on the image it was made from', () async {
      final job = tools.process();
      expect(tools.isProcessing, isTrue);
      service.augments.single.complete(madeFromA);
      await job;
      expect(tools.resultBytes, madeFromA);
      expect(tools.isProcessing, isFalse);
    });

    test('replacing the image drops the old result', () async {
      final job = tools.process();
      await tools.setSourceImage(b);
      expect(tools.isProcessing, isFalse, reason: 'nothing runs for B');
      service.augments.single.complete(madeFromA);
      await job;
      expect(tools.sourceImageBytes, b);
      expect(tools.hasResult, isFalse);
    });

    test('clearing drops the old result', () async {
      final job = tools.process();
      tools.clear();
      service.augments.single.complete(madeFromA);
      await job;
      expect(tools.hasResult, isFalse);
    });

    test('an error from the old job is not shown on the new image', () async {
      final job = tools.process();
      await tools.setSourceImage(b);
      service.augments.single.completeError(Exception('old'));
      await job;
      expect(tools.error, isNull);
    });

    test('the old job does not end the new one', () async {
      final old = tools.process();
      await tools.setSourceImage(b);
      final current = tools.process();
      service.augments[0].complete(madeFromA);
      await old;
      expect(tools.isProcessing, isTrue);
      expect(tools.hasResult, isFalse);
      service.augments[1].complete(madeFromB);
      await current;
      expect(tools.isProcessing, isFalse);
      expect(tools.resultBytes, madeFromB);
    });

    test('an old job finishing last does not replace the new result', () async {
      final old = tools.process();
      await tools.setSourceImage(b);
      final current = tools.process();
      service.augments[1].complete(madeFromB);
      await current;
      service.augments[0].complete(madeFromA);
      await old;
      expect(tools.resultBytes, madeFromB);
    });

    test('dispose during a job', () async {
      final job = tools.process();
      tools.dispose();
      service.augments.single.complete(madeFromA);
      await job; // Would throw if it still notified.
    });

    Future<_App> start(WidgetTester tester, {bool autoSave = true}) =>
        _App.start(
          tester,
          const DirectorToolsEditor(),
          source: a,
          autoSave: autoSave,
        );

    testWidgets('auto-save keeps a replaced image\'s result, as its own', (
      tester,
    ) async {
      final app = await start(tester);
      app.tools.selectTool(AugmentTool.sketch);
      await app.run(Icons.auto_fix_high, app.service.augments);
      await tester.runAsync(() => app.tools.setSourceImage(b));
      app.tools.selectTool(AugmentTool.declutter);
      app.service.augments.single.complete(madeFromA);
      await app.settle();
      expect(app.tools.hasResult, isFalse);
      final saved = app.gallery.saved.single;
      expect(saved.bytes, madeFromA);
      expect(saved.source, a);
      expect(saved.name, startsWith('DT_sketch_'));
    });

    testWidgets('auto-save works after the screen is closed', (tester) async {
      final app = await start(tester);
      await app.run(Icons.auto_fix_high, app.service.augments);
      await tester.pumpWidget(const SizedBox());
      app.service.augments.single.complete(madeFromA);
      await app.settle();
      expect(tester.takeException(), isNull);
      expect(app.gallery.saved.single.source, a);
    });

    testWidgets('a normal run saves once; an error saves nothing', (
      tester,
    ) async {
      final app = await start(tester);
      await app.run(Icons.auto_fix_high, app.service.augments);
      app.service.augments.single.completeError(Exception('no'));
      await app.settle();
      expect(app.gallery.saved, isEmpty);
      await app.run(Icons.auto_fix_high, app.service.augments);
      app.service.augments.last.complete(madeFromA);
      await app.settle();
      expect(app.gallery.saved, hasLength(1));
    });

    testWidgets('with auto-save off only the Save button saves', (
      tester,
    ) async {
      final app = await start(tester, autoSave: false);
      await app.run(Icons.auto_fix_high, app.service.augments);
      app.service.augments.single.complete(madeFromA);
      await app.settle();
      expect(app.gallery.saved, isEmpty);
      await tester.tap(find.byIcon(Icons.save_alt));
      await app.settle();
      expect(app.gallery.saved.single.bytes, madeFromA);
      expect(app.gallery.saved.single.source, a);
    });
  });

  group('Enhance', () {
    late _Service service;
    late EnhanceNotifier enhance;
    final renderOfA = GenerationResult(
      imageBytes: madeFromA,
      metadata: const {},
    );

    setUp(() async {
      service = _Service();
      enhance = EnhanceNotifier()..updateService(service);
      await enhance.setSourceImage(a);
    });

    test('replacing the image drops the old result', () async {
      final job = enhance.enhance();
      await _until(() => service.renders.isNotEmpty);
      await enhance.setSourceImage(b);
      expect(enhance.isProcessing, isFalse);
      expect(enhance.status, isEmpty);
      service.renders.single.complete(renderOfA);
      await job;
      expect(enhance.hasResult, isFalse);
    });

    test('an old error does not touch a newer job', () async {
      final old = enhance.enhance();
      await _until(() => service.renders.isNotEmpty);
      await enhance.setSourceImage(b);
      final current = enhance.enhance();
      service.renders.first.completeError(Exception('old'));
      await old;
      expect(enhance.error, isNull);
      expect(enhance.isProcessing, isTrue);
      await _until(() => service.renders.length == 2);
      service.renders.last.complete(
        GenerationResult(imageBytes: madeFromB, metadata: const {}),
      );
      await current;
      expect(enhance.resultBytes, madeFromB);
    });

    test('clearing before the request is sent sends nothing', () async {
      unawaited(enhance.enhance());
      enhance.clear();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(service.renders, isEmpty);
    });

    test('dispose during a job', () async {
      final job = enhance.enhance();
      await _until(() => service.renders.isNotEmpty);
      enhance.dispose();
      service.renders.single.complete(renderOfA);
      await job;
    });

    testWidgets('auto-save keeps a replaced image\'s result, as its own', (
      tester,
    ) async {
      final app = await _App.start(tester, const EnhanceEditor(), source: a);
      await app.run(Icons.auto_awesome, app.service.renders);
      await tester.runAsync(() => app.enhance.setSourceImage(b));
      app.service.renders.single.complete(renderOfA);
      await app.settle();
      expect(app.enhance.hasResult, isFalse);
      expect(app.gallery.saved.single.bytes, madeFromA);
      expect(app.gallery.saved.single.source, a);
    });
  });

  group('img2img', () {
    Future<_App> start(WidgetTester tester) async {
      final app = await _App.start(tester, const Img2ImgEditor(), source: a);
      await app.run(Icons.auto_awesome, app.gen.img2img);
      return app;
    }

    testWidgets('a result shows on its own image', (tester) async {
      final app = await start(tester);
      // Settings may change while it runs; it is still the same image.
      app.img2img.setStrength(0.2);
      app.gen.img2img.single.complete(madeFromA);
      await app.settle();
      expect(app.img2img.session!.resultImageBytes, madeFromA);
    });

    testWidgets('replacing the image drops the old result', (tester) async {
      final app = await start(tester);
      await tester.runAsync(() => app.img2img.loadSourceImage(b));
      app.gen.img2img.single.complete(madeFromA);
      await app.settle();
      expect(app.img2img.session!.sourceImageBytes, b);
      expect(app.img2img.session!.resultImageBytes, isNull);
    });
  });
}
