import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/ml/widgets/upscale_comparison_view.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/utils/save_result.dart';
import 'package:naiweaver/core/widgets/quick_action_overlay.dart';
import 'package:naiweaver/features/tools/director_tools/widgets/director_tools_editor.dart';
import 'package:naiweaver/features/tools/enhance/widgets/enhance_editor.dart';

import 'guest/support.dart';

// A save that fails has to say so, and a paid request that got no answer has
// to say that it may have been charged.

final _saveError = find.textContaining('Could not save the image');
final _chargeWarning = find.textContaining('may have charged');

/// The library folder can't be written to.
Future<GuestApp> _start(WidgetTester tester, Widget home,
    {bool autoSave = false}) async {
  final app = GuestApp(
      GuestApp.tempDir(), await GuestApp.newPrefs({'nai_auto_save': autoSave}));
  await app.start(tester, home: home, size: const Size(1400, 1000));
  app.gallery.outputDir = '${app.dir.path}/missing';
  await tester.runAsync(() async {
    await app.enhance.setSourceImage(png(1));
    await app.directorTools.setSourceImage(png(1));
  });
  await app.settle(tester);
  return app;
}

void main() {
  test('nothing is saved by itself in a browser', () {
    expect(autoSavesResults(true, isWeb: false), isTrue);
    expect(autoSavesResults(false, isWeb: false), isFalse);
    expect(autoSavesResults(true, isWeb: true), isFalse);
  });

  test('the ALBUM button is only there for what can be filed', () {
    for (final (isWeb, hasAlbums, saved, canSave, shown) in [
      (false, true, true, false, true),
      (false, true, false, true, true),
      (false, true, false, false, false),
      (false, false, true, true, false),
      (true, true, true, true, false),
    ]) {
      expect(
          shouldShowAlbumButton(
              isWeb: isWeb,
              hasAlbums: hasAlbums,
              imageSaved: saved,
              canSave: canSave),
          shown);
    }
  });

  for (final autoSave in [true, false]) {
    testWidgets('Enhance shows a failed save (auto-save: $autoSave)',
        (tester) async {
      final app =
          await _start(tester, const EnhanceEditor(), autoSave: autoSave);
      await tester.tap(find.byIcon(Icons.auto_awesome).first);
      await app.settle(tester, rounds: 10);
      app.service.answer(png(2));
      await app.settle(tester);
      if (!autoSave) {
        await tester.tap(find.byIcon(Icons.save_alt));
        await app.settle(tester);
      }
      expect(_saveError, findsOneWidget);
      expect(find.text('ENHANCED IMAGE SAVED TO GALLERY'), findsNothing);
      await app.close(tester);
    });

    testWidgets('Director Tools shows a failed save (auto-save: $autoSave)',
        (tester) async {
      final app =
          await _start(tester, const DirectorToolsEditor(), autoSave: autoSave);
      await tester.tap(find.byIcon(Icons.auto_fix_high).first);
      await app.settle(tester);
      app.service.toolRequests.single.complete(png(2));
      await app.settle(tester);
      if (!autoSave) {
        await tester.tap(find.byIcon(Icons.save_alt));
        await app.settle(tester);
      }
      expect(_saveError, findsOneWidget);
      await app.close(tester);
    });
  }

  testWidgets('a failed auto-save of an upscale can be tried again',
      (tester) async {
    var fails = true;
    var saves = 0;
    final app = await _start(
        tester,
        UpscaleComparisonView(
          originalBytes: png(1),
          upscaledBytes: png(2),
          outputName: 'UP.png',
          autoSave: true,
          onSave: () async {
            saves++;
            if (fails) throw Exception('full');
          },
        ));
    expect(_saveError, findsOneWidget);
    fails = false;
    await tester.tap(find.text('SAVE'));
    await app.settle(tester);
    expect(saves, 2);
    expect(find.text('SAVED'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('Remove BG: a failed save leaves the page alone',
      (tester) async {
    final app = await _start(tester, const QuickActionOverlay());
    await app.prefs.setBgRemovalBackend('novelai');
    app.gen.setGeneratedImage(png(1), metadata: {'prompt': 'x', 'seed': 1});
    await app.settle(tester);
    await tester.tap(find.byIcon(Icons.content_cut));
    await app.settle(tester, rounds: 10);
    app.service.toolRequests.single.complete(png(2));
    await app.settle(tester);
    expect(find.byType(QuickActionOverlay), findsOneWidget);
    expect(_saveError, findsOneWidget);
    await app.close(tester);
  });

  testWidgets('a request without an answer warns about the charge',
      (tester) async {
    final timeout = DioException.receiveTimeout(
        timeout: const Duration(minutes: 5), requestOptions: RequestOptions());
    final refused = DioException.badResponse(
        statusCode: 400,
        requestOptions: RequestOptions(),
        response: Response(requestOptions: RequestOptions(), statusCode: 400));
    final app = await _start(tester, const EnhanceEditor());
    for (final (error, warned) in [(timeout, true), (refused, false)]) {
      await tester.tap(find.byIcon(Icons.auto_awesome).first);
      await app.settle(tester, rounds: 10);
      app.service.requests.removeAt(0).completeError(error);
      await app.settle(tester);
      expect(app.enhance.errorMayBeCharged, warned);
      expect(_chargeWarning, warned ? findsOneWidget : findsNothing);

      final job = app.gen.generate();
      await app.settle(tester);
      app.service.requests.removeAt(0).completeError(error);
      await tester.runAsync(() => job);
      expect(app.gen.state.errorMessage, isNotNull);
      expect(app.gen.state.errorMayBeCharged, warned);
      app.gen.clearError();
      expect(app.gen.state.errorMayBeCharged, isFalse);
    }
    await app.close(tester);
  });

  test('in a browser no failure is certain', () {
    final e = DioException.connectionTimeout(
        timeout: const Duration(minutes: 1), requestOptions: RequestOptions());
    expect(mayHaveBeenCharged(e, isWeb: false), isFalse);
    expect(mayHaveBeenCharged(e, isWeb: true), isTrue);
  });
}
