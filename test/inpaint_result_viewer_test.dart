import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/core/widgets/comparison_slider.dart';
import 'package:naiweaver/features/tools/img2img/widgets/inpaint_result_viewer.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _png(int w, int h) =>
    Uint8List.fromList(img.encodePng(img.Image(width: w, height: h)));

final _resultFinder = find.byKey(
  const ValueKey('inpaint-result-image'),
  skipOffstage: false,
);
final _sourceFinder = find.byKey(
  const ValueKey('inpaint-source-image'),
  skipOffstage: false,
);
final _sourceToggle = find.byKey(const ValueKey('inpaint-source-toggle'));
final _resetZoom = find.byKey(const ValueKey('inpaint-reset-zoom'));
final _sliderToggle = find.byKey(const ValueKey('inpaint-slider-toggle'));

/// Hosts the viewer in an 800x600 viewport; records every
/// onShowingSourceChanged call.
Future<List<bool>> pumpViewer(
  WidgetTester tester, {
  Uint8List? result,
  Uint8List? source,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final prefsService = PreferencesService(prefs, const FlutterSecureStorage());
  final changes = <bool>[];
  await tester.pumpWidget(
    ChangeNotifierProvider<ThemeNotifier>(
      create: (_) => ThemeNotifier(prefsService),
      child: MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 800,
              height: 600,
              child: InpaintResultViewer(
                resultBytes: result ?? _png(64, 64),
                sourceBytes: source ?? _png(64, 64),
                onShowingSourceChanged: changes.add,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return changes;
}

InpaintResultViewerState _state(WidgetTester tester) =>
    tester.state<InpaintResultViewerState>(find.byType(InpaintResultViewer));

double _scale(WidgetTester tester) =>
    _state(tester).transformationController.value.getMaxScaleOnAxis();

bool _sourceVisible(WidgetTester tester) =>
    tester.widget<IndexedStack>(find.byType(IndexedStack)).index == 1;

Future<void> _wheel(WidgetTester tester, Offset at, double dy) async {
  final pointer = TestPointer(1, PointerDeviceKind.mouse);
  pointer.hover(at);
  await tester.sendEventToBinding(pointer.scroll(Offset(0, dy)));
  await tester.pump();
}

void main() {
  testWidgets('mouse wheel zooms in around the cursor and back out to fit', (
    tester,
  ) async {
    await pumpViewer(tester);
    final center = tester.getCenter(find.byType(InpaintResultViewer));
    expect(_scale(tester), closeTo(1, 1e-6));

    await _wheel(tester, center + const Offset(100, 50), -120);
    await _wheel(tester, center + const Offset(100, 50), -120);
    // Exactly two 1.1x ticks — the viewer's own wheel zoom is disabled so
    // each tick applies once.
    expect(_scale(tester), closeTo(1.21, 1e-6));
    expect(_resetZoom, findsOneWidget);

    for (var i = 0; i < 5; i++) {
      await _wheel(tester, center, 120);
    }
    expect(_scale(tester), closeTo(1, 1e-6));
    expect(_resetZoom, findsNothing);
  });

  testWidgets('pinch zooms the result', (tester) async {
    await pumpViewer(tester);
    final center = tester.getCenter(find.byType(InpaintResultViewer));
    final a = await tester.startGesture(center - const Offset(40, 0),
        pointer: 1);
    final b = await tester.startGesture(center + const Offset(40, 0),
        pointer: 2);
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await a.moveBy(const Offset(-20, 0));
      await b.moveBy(const Offset(20, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(_scale(tester), greaterThan(1.5));
  });

  testWidgets('double-tap zooms in, double-tap again returns to fit', (
    tester,
  ) async {
    await pumpViewer(tester);
    final center = tester.getCenter(find.byType(InpaintResultViewer));

    Future<void> doubleTap() async {
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(center);
      await tester.pumpAndSettle();
    }

    await doubleTap();
    expect(_scale(tester), closeTo(2.5, 1e-6));
    await doubleTap();
    expect(_scale(tester), closeTo(1, 1e-6));
  });

  testWidgets('reset-zoom button appears when zoomed and restores fit', (
    tester,
  ) async {
    await pumpViewer(tester);
    final center = tester.getCenter(find.byType(InpaintResultViewer));
    await _wheel(tester, center, -120);
    expect(_resetZoom, findsOneWidget);
    await tester.tap(_resetZoom);
    await tester.pumpAndSettle();
    expect(_scale(tester), closeTo(1, 1e-6));
    expect(_resetZoom, findsNothing);
  });

  testWidgets('quick tap on the source button latches the source on and off',
      (tester) async {
    final changes = await pumpViewer(tester);
    expect(_sourceVisible(tester), isFalse);

    await tester.tap(_sourceToggle);
    await tester.pump();
    expect(_sourceVisible(tester), isTrue);
    expect(changes, [true]);

    await tester.tap(_sourceToggle);
    await tester.pump();
    expect(_sourceVisible(tester), isFalse);
    // The press flips to the result instantly and the latch release keeps it.
    expect(changes.last, isFalse);
  });

  testWidgets('press-and-hold peeks at the source only while held', (
    tester,
  ) async {
    final changes = await pumpViewer(tester);
    final gesture = await tester.startGesture(tester.getCenter(_sourceToggle));
    await tester.pump();
    // Flips on press, before any hold timeout.
    expect(_sourceVisible(tester), isTrue);

    await tester.runAsync(() => Future<void>.delayed(
        kSourcePeekHoldThreshold + const Duration(milliseconds: 50)));
    await tester.pump();
    expect(_sourceVisible(tester), isTrue);

    await gesture.up();
    await tester.pump();
    expect(_sourceVisible(tester), isFalse);
    expect(changes, [true, false]);
  });

  testWidgets('holding Space peeks at the source', (tester) async {
    await pumpViewer(tester);
    // Focus the viewer the way a user would: click the image.
    await tester.tapAt(tester.getCenter(find.byType(InpaintResultViewer)));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(_sourceVisible(tester), isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(_sourceVisible(tester), isFalse);
  });

  testWidgets('source is laid out in the result rect when sizes differ, '
      'so the shared zoom lines up', (tester) async {
    // Output 128x192 (2:3) from a 100x100 source.
    await pumpViewer(tester, result: _png(128, 192), source: _png(100, 100));
    final resultRect = tester.getRect(_resultFinder);
    final sourceRect = tester.getRect(_sourceFinder);
    expect(sourceRect, resultRect);
    expect(resultRect.width / resultRect.height, closeTo(128 / 192, 1e-3));
    expect(resultRect.height, closeTo(600, 1e-6));

    // Zoom, flip to the source: one controller drives both layers.
    await _wheel(tester, tester.getCenter(_resultFinder), -120);
    final zoomed = tester.getRect(_resultFinder);
    await tester.tap(_sourceToggle);
    await tester.pump();
    expect(tester.getRect(_sourceFinder), zoomed);
    expect(_scale(tester), closeTo(1.1, 1e-6));
  });

  testWidgets('slider mode swaps in a ComparisonSlider and back', (
    tester,
  ) async {
    final changes = await pumpViewer(tester);
    await tester.tap(_sourceToggle);
    await tester.pump();
    expect(changes, [true]);

    await tester.tap(_sliderToggle);
    await tester.pump();
    expect(find.byType(ComparisonSlider), findsOneWidget);
    expect(_sourceToggle, findsNothing);
    // Entering slider mode drops the latched source so the badge resets.
    expect(changes, [true, false]);

    await tester.tap(_sliderToggle);
    await tester.pump();
    expect(find.byType(ComparisonSlider), findsNothing);
    expect(_sourceVisible(tester), isFalse);
    // ComparisonSlider decodes asynchronously; let it settle before teardown.
    await tester.pumpAndSettle();
  });
}
