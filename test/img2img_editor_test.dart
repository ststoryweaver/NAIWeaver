import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/ml/ml_notifier.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/core/widgets/syntax_highlight_controller.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/tools/img2img/providers/img2img_notifier.dart';
import 'package:naiweaver/features/tools/img2img/widgets/img2img_editor.dart';
import 'package:naiweaver/features/tools/img2img/widgets/img2img_settings_panel.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Generation extends ChangeNotifier implements GenerationNotifier {
  @override
  final tagService = TagService(filePath: 'unused');
  @override
  final promptController = SyntaxHighlightController();
  @override
  final negativePromptController = SyntaxHighlightController();
  @override
  GenerationState get state => GenerationState();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

Future<Img2ImgNotifier> pumpEditor(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final prefs = PreferencesService(
    await SharedPreferences.getInstance(),
    const FlutterSecureStorage(),
  );
  final notifier = Img2ImgNotifier();
  addTearDown(notifier.dispose);
  final bytes = Uint8List.fromList(
    img.encodePng(img.Image(width: 64, height: 64)),
  );
  await tester.runAsync(() => notifier.loadSourceImage(bytes));
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<PreferencesService>.value(value: prefs),
        ChangeNotifierProvider(create: (_) => ThemeNotifier(prefs)),
        ChangeNotifierProvider<Img2ImgNotifier>.value(value: notifier),
        ChangeNotifierProvider<GenerationNotifier>(create: (_) => _Generation()),
        ChangeNotifierProvider<MLNotifier>(create: (_) => _ML()),
        // The source picker shown after leaving reads the gallery.
        ChangeNotifierProvider<GalleryNotifier>(create: (_) => _Gallery()),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Img2ImgEditor()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return notifier;
}

void main() {
  testWidgets('mobile settings button sits in the header, clear of the mask toolbar', (
    tester,
  ) async {
    await pumpEditor(tester, const Size(400, 800));
    expect(tester.takeException(), isNull);

    final settings = find.byKey(const ValueKey('img2img-settings-button'));
    expect(settings, findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

    final loadMask = find.byTooltip('Load mask');
    expect(loadMask, findsOneWidget);
    final settingsRect = tester.getRect(settings);
    final loadRect = tester.getRect(loadMask);
    expect(settingsRect.overlaps(loadRect), isFalse);
    // The header is above the canvas, the toolbar below it.
    expect(settingsRect.bottom, lessThan(loadRect.top));

    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.byType(Img2ImgSettingsPanel), findsOneWidget);
  });

  for (final width in [360.0, 412.0]) {
    testWidgets('mask toolbar fits a ${width.toInt()}dp phone', (tester) async {
      await pumpEditor(tester, Size(width, 800));
      expect(tester.takeException(), isNull);
      final screen = tester.view.physicalSize.width;
      for (final tip in ['Undo stroke', 'Clear mask', 'Save mask', 'Load mask']) {
        final rect = tester.getRect(find.byTooltip(tip));
        expect(rect.right, lessThanOrEqualTo(screen), reason: tip);
      }
      // The colour/opacity/pattern row scrolls instead of overflowing.
      await tester.tap(find.byTooltip('Mask display settings'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('OPACITY'), findsOneWidget);
    });
  }

  testWidgets('desktop keeps the side panel and has no settings button', (
    tester,
  ) async {
    await pumpEditor(tester, const Size(1400, 900));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('img2img-settings-button')), findsNothing);
    expect(find.byType(Img2ImgSettingsPanel), findsOneWidget);
  });

  group('back arrow', () {
    Finder back() => find.byTooltip('Back to picker');

    testWidgets('leaves straight away when there is nothing to lose', (
      tester,
    ) async {
      final notifier = await pumpEditor(tester, const Size(1400, 900));
      await tester.tap(back());
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(notifier.hasSession, isFalse);
    });

    testWidgets('asks first when a mask is painted', (tester) async {
      final notifier = await pumpEditor(tester, const Size(1400, 900));
      notifier.beginStroke(const Offset(0.5, 0.5));
      notifier.endStroke();
      await tester.pumpAndSettle();

      await tester.tap(back());
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('CANCEL'));
      await tester.pumpAndSettle();
      expect(notifier.hasSession, isTrue);
      expect(notifier.hasMask, isTrue);

      await tester.tap(back());
      await tester.pumpAndSettle();
      await tester.tap(find.text('DISCARD'));
      await tester.pumpAndSettle();
      expect(notifier.hasSession, isFalse);
    });

    testWidgets('asks first when there is a result', (tester) async {
      final notifier = await pumpEditor(tester, const Size(1400, 900));
      notifier.setResultImage(
        Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 8))),
      );
      await tester.pumpAndSettle();
      await tester.tap(back());
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });

  testWidgets('toolbar Clear mask is undone by the Undo button', (
    tester,
  ) async {
    final notifier = await pumpEditor(tester, const Size(1400, 900));
    notifier.beginStroke(const Offset(0.5, 0.5));
    notifier.endStroke();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Clear mask'));
    await tester.pumpAndSettle();
    expect(notifier.hasMask, isFalse);

    await tester.tap(find.byTooltip('Undo stroke'));
    await tester.pumpAndSettle();
    expect(notifier.hasMask, isTrue);
    expect(tester.takeException(), isNull);
  });
}
