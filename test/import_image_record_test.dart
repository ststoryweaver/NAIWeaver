import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/widgets/quick_action_overlay.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/generation/services/metadata_import_service.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'guest/support.dart';

// The picture in the main viewer and the record it is saved with belong
// together: importing another image must not leave the old record behind.

MetadataImportResult _import(Uint8List bytes) => MetadataImportResult(
      prompt: 'imported',
      negativePrompt: '',
      imageBytes: bytes,
    );

void main() {
  const record = {'prompt': 'old prompt', 'seed': 7};
  final all = ImportCategory.values.toSet();

  Future<GuestApp> start(WidgetTester tester, {bool autoSave = false}) async {
    final app = GuestApp(GuestApp.tempDir(),
        await GuestApp.newPrefs({'nai_auto_save': autoSave}));
    await app.start(tester, home: const QuickActionOverlay());
    expect(app.gen.state.autoSaveImages, autoSave);
    return app;
  }

  List<String> files(GuestApp app) => [
        for (final f in Directory(app.paths.outputDir)
            .listSync(recursive: true)
            .whereType<File>())
          p.basename(f.path)
      ];

  testWidgets('an imported image does not keep the old record',
      (tester) async {
    final app = await start(tester);
    app.gallery.createAlbum('Mine');
    app.gen.setGeneratedImage(png(1), metadata: record);
    app.gen.adoptSavedBasename('old.png');
    await tester.pump();
    expect(find.byIcon(Icons.photo_album_outlined), findsOneWidget);

    app.gen.applyImportedMetadata(_import(png(2)), all);
    await tester.pump();
    expect(app.gen.lastMetadata, isNull);
    expect(app.gen.lastSavedBasename, isNull);
    expect(app.gen.imageSaved, isFalse);
    expect(app.gen.canSaveCurrentImage, isFalse);
    expect(
        await tester.runAsync(app.gen.ensureSavedAndGetBasename), isNull);
    await tester.runAsync(app.gen.saveCurrentImage);
    expect(files(app), isEmpty);

    // Neither button would do anything now.
    expect(find.byIcon(Icons.save_alt), findsNothing);
    expect(find.byIcon(Icons.photo_album_outlined), findsNothing);
    await app.close(tester);
  });

  testWidgets('importing the image already shown keeps its record',
      (tester) async {
    final app = await start(tester);
    final shown = png(1);
    app.gen.setGeneratedImage(shown, metadata: record);
    app.gen.adoptSavedBasename('shown.png');
    app.gen
        .applyImportedMetadata(_import(Uint8List.fromList(shown)), all);
    expect(app.gen.lastMetadata, record);
    expect(app.gen.lastSavedBasename, 'shown.png');
    expect(app.gen.imageSaved, isTrue);
    expect(app.gen.state.generatedImage, same(shown));
    await app.close(tester);
  });

  testWidgets('an import while a new image is being saved stays without one',
      (tester) async {
    final app = await start(tester, autoSave: true);
    final made = png(3), imported = png(4);
    late Future<void> job;
    await tester.runAsync(() async {
      job = app.gen.generate();
      while (app.service.requests.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    await tester.runAsync(() async {
      app.service.answer(made);
      while (app.gen.state.generatedImage == null) {
        await Future<void>.delayed(Duration.zero);
      }
      // Shown, not on disk yet.
      expect(files(app), isEmpty);
      app.gen.applyImportedMetadata(_import(imported), all);
      await job;
    });
    expect(files(app), hasLength(1));
    expect(app.gen.state.generatedImage, imported);
    expect(app.gen.lastSavedBasename, isNull);
    expect(app.gen.imageSaved, isFalse);
    await app.close(tester);
  });

  testWidgets('an imported library file counts as saved under its own name',
      (tester) async {
    final app = await start(tester);
    app.gallery.createAlbum('Mine');
    app.gen.setGeneratedImage(png(1), metadata: record);
    app.gen.adoptSavedBasename('old.png');
    app.gen.applyImportedMetadata(_import(png(2)), all,
        libraryBasename: 'library.png');
    await tester.pump();
    expect(app.gen.lastMetadata, isNull);
    expect(await app.gen.ensureSavedAndGetBasename(), 'library.png');
    expect(find.byIcon(Icons.save_alt), findsNothing);
    expect(find.byIcon(Icons.photo_album_outlined), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('the same holds in the Guest Mode workspace', (tester) async {
    final app = await start(tester);
    app.gen.setGeneratedImage(png(1), metadata: record);
    app.gen.adoptSavedBasename('old.png');
    await app.guestMode(tester, true);
    final guest = app.page.read<GenerationNotifier>();
    expect(guest, isNot(same(app.gen)));
    guest.setGeneratedImage(png(5), metadata: record);
    guest.applyImportedMetadata(_import(png(6)), all);
    expect(guest.lastMetadata, isNull);
    expect(app.gen.lastMetadata, record);
    expect(app.gen.lastSavedBasename, 'old.png');
    await app.close(tester);
  });
}
