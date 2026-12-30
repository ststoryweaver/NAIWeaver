import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/services/kv_store_io.dart'
    show fileRetryDelays;
import 'package:naiweaver/core/services/output_migration_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/utils/migration_planner.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:naiweaver/features/tools/canvas/models/canvas_layer.dart';
import 'package:naiweaver/features/tools/canvas/models/canvas_session.dart';
import 'package:naiweaver/features/tools/canvas/services/canvas_gallery_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory d;
  late PreferencesService prefs;
  final png = img.encodePng(img.Image(width: 2, height: 2));

  Future<void> settle() => Future.delayed(const Duration(milliseconds: 250));

  setUp(() async {
    d = Directory.systemTemp.createTempSync('gallery_safety_');
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = PreferencesService(
        await SharedPreferences.getInstance(), const FlutterSecureStorage());
  });
  tearDown(() async {
    await settle();
    d.deleteSync(recursive: true);
  });

  File put(String rel) => File('${d.path}/$rel')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(png);

  /// Deletes [f] as another program would: on Windows only once the app does
  /// not have it open.
  Future<void> deleteOutside(File f) async {
    for (final wait in fileRetryDelays) {
      try {
        return f.deleteSync();
      } on PathAccessException {
        await Future<void>.delayed(wait);
      }
    }
    f.deleteSync();
  }

  Future<GalleryNotifier> gallery([String dir = 'g']) async {
    final g = GalleryNotifier(outputDir: '${d.path}/$dir', prefs: prefs);
    await settle();
    return g;
  }

  GalleryItem at(GalleryNotifier g, String rel) => g.allItems
      .singleWhere((i) => i.file.path.replaceAll('\\', '/').endsWith(rel));

  final deleters = <String, Future<void> Function(GalleryNotifier, GalleryItem)>{
    'deleteItem': (g, i) => g.deleteItem(i),
    'deleteItems': (g, i) => g.deleteItems([i]),
  };
  deleters.forEach((name, delete) {
    group(name, () {
      test('drops favorite and demo approval, so a reused name is unapproved',
          () async {
        final f = put('g/x.png');
        final g = await gallery();
        g.addToDemoSafe(g.allItems);
        g.addToFavorites(g.allItems);
        await delete(g, g.allItems.single);
        expect(prefs.demoSafe, isEmpty);
        expect(prefs.favorites, isEmpty);
        f.writeAsBytesSync(png);
        await g.refresh();
        g.demoMode = true;
        expect(g.activeItems, isEmpty);
      });

      test('cleans up when the file was already gone', () async {
        final f = put('g/x.png');
        final g = await gallery();
        g.addToDemoSafe(g.allItems);
        g.addToFavorites(g.allItems);
        await deleteOutside(f);
        await delete(g, g.allItems.single);
        expect(g.allItems, isEmpty);
        expect(prefs.demoSafe, isEmpty);
        expect(prefs.favorites, isEmpty);
      });

      test('a same-named twin loses approval but keeps its favorite',
          () async {
        put('g/a/1.png');
        put('g/b/1.png');
        final g = await gallery();
        g.addToDemoSafe(g.allItems);
        g.addToFavorites(g.allItems);
        await delete(g, at(g, 'a/1.png'));
        expect(prefs.demoSafe, isEmpty);
        expect(at(g, 'b/1.png').isDemoSafe, isFalse);
        expect(prefs.favorites, {'1.png'});
        expect(at(g, 'b/1.png').isFavorite, isTrue);
      });

      test('a twin that is not a favorite does not keep the favorite',
          () async {
        put('g/a/1.png');
        put('g/b/1.png');
        final g = await gallery();
        g.toggleFavorite(at(g, 'a/1.png'));
        await delete(g, at(g, 'a/1.png'));
        expect(prefs.favorites, isEmpty);
      });

      test('works on an item from before a refresh', () async {
        put('g/x.png');
        final g = await gallery();
        final old = g.allItems.single;
        await g.refresh();
        await delete(g, old);
        expect(g.allItems, isEmpty);
      });

      test('a failed delete keeps everything', () async {
        put('g/x.png');
        final g = await gallery();
        g.addToDemoSafe(g.allItems);
        g.addToFavorites(g.allItems);
        Process.runSync('chmod', ['555', '${d.path}/g']);
        addTearDown(() => Process.runSync('chmod', ['755', '${d.path}/g']));
        await delete(g, g.allItems.single);
        Process.runSync('chmod', ['755', '${d.path}/g']);
        expect(g.allItems, hasLength(1));
        expect(prefs.demoSafe, {'x.png'});
        expect(prefs.favorites, {'x.png'});
      }, skip: Platform.isWindows);
    });
  });

  group('refresh', () {
    test('switching to an empty folder and back keeps both lists', () async {
      put('g/x.png');
      Directory('${d.path}/empty').createSync();
      final g = await gallery();
      g.addToDemoSafe(g.allItems);
      g.addToFavorites(g.allItems);
      g.setOutputDir('${d.path}/empty');
      await settle();
      expect(g.allItems, isEmpty);
      expect(prefs.favorites, {'x.png'});
      expect(prefs.demoSafe, {'x.png'});
      g.setOutputDir('${d.path}/g');
      await settle();
      expect(g.allItems.single.isFavorite, isTrue);
      expect(g.allItems.single.isDemoSafe, isTrue);
    });

    test('an approval outlives its file, but not for a different image',
        () async {
      final f = put('g/x.png');
      final g = await gallery();
      g.addToDemoSafe(g.allItems);
      g.addToFavorites(g.allItems);
      await settle();
      await deleteOutside(f);
      await g.refresh();
      expect(g.demoSafeCount, 0);
      expect(prefs.favorites, {'x.png'});
      f.writeAsBytesSync([...png, 0]);
      await g.refresh();
      expect(g.allItems.single.isDemoSafe, isFalse);
      f.writeAsBytesSync(png);
      await g.refresh();
      expect(g.allItems.single.isDemoSafe, isTrue);
    });

    test('a refresh right behind a folder switch does not prune', () async {
      put('g/x.png');
      Directory('${d.path}/empty').createSync();
      final g = await gallery();
      g.addToDemoSafe(g.allItems);
      g.setOutputDir('${d.path}/empty');
      await g.refresh();
      expect(prefs.demoSafe, {'x.png'});
    });

    test('refreshes while a file is being moved keep its approval', () async {
      final f = put('g/x.png');
      final g = await gallery();
      g.addToDemoSafe(g.allItems);
      await settle();
      f.renameSync('${d.path}/away.png');
      await g.refresh();
      await g.refresh();
      expect(prefs.demoSafe, {'x.png'});
      File('${d.path}/away.png').renameSync(f.path);
      await g.refresh();
      expect(g.allItems.single.isDemoSafe, isTrue);
    });

    test('approvals of files waiting in an unfinished SD move are kept',
        () async {
      await prefs.setDemoSafe({'waiting.png'});
      await prefs.setSdMigrationSource('${d.path}/old');
      put('g/x.png');
      final g = await gallery();
      expect(prefs.demoSafe, {'waiting.png'});
      await prefs.setSdMigrationSource('');
      await g.refresh();
      expect(prefs.demoSafe, isEmpty);
    });

    test('saving an image does not stop the reading of the others', () async {
      for (var i = 0; i < 20; i++) {
        put('g/$i.png');
      }
      final g = GalleryNotifier(outputDir: '${d.path}/g', prefs: prefs);
      while (g.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(g.allItems.where((i) => i.prompt == null), isNotEmpty);
      g.addFile(put('g/new.png'), DateTime.now());
      await settle();
      expect(g.allItems, hasLength(21));
      expect(g.allItems.where((i) => i.prompt == null), isEmpty);
    });

    test('a slow scan of the previous folder does not win', () async {
      for (var i = 0; i < 400; i++) {
        put('big/$i.png');
      }
      put('g/x.png');
      final g = await gallery();
      g.outputDir = '${d.path}/big';
      final slow = g.refresh();
      g.setOutputDir('${d.path}/g');
      await slow;
      await settle();
      expect(g.allItems.map((i) => i.basename), ['x.png']);
      expect(g.isLoading, isFalse);
    });
  });

  group('approvals and different files', () {
    test('an unrelated file does not inherit an approval from an SD move',
        () async {
      File('${d.path}/old/x.png')
        ..parent.createSync()
        ..writeAsBytesSync([1, ...png]);
      File('${d.path}/old/y.png').writeAsBytesSync(png);
      put('g/x.png');
      // x_(2).png: a stale approval the renamed file must not pick up either.
      await prefs.setDemoSafe({'x.png', 'x_(2).png', 'y.png'});
      await prefs.setFavorites({'x.png'});
      await prefs.setSdMigrationSource('${d.path}/old');
      final g = await gallery();
      g.demoMode = true;
      final r = await OutputMigrationService.run(
        sourceDir: '${d.path}/old',
        destDir: '${d.path}/g',
        plan: planMigration(
          source: await OutputMigrationService.scanDir('${d.path}/old'),
          destination: await OutputMigrationService.scanDir('${d.path}/g'),
        ),
        onRenamed: g.approveRenamed,
      );
      expect(r.renamed, 1);
      expect(g.activeItems, isEmpty); // Before any refresh.
      expect(prefs.demoSafe, {'y.png'});
      expect(prefs.favorites, {'x.png'});
      await g.refresh();
      expect(g.activeItems.map((i) => i.basename), ['y.png']);
      expect(prefs.demoSafe, {'y.png'});
    });

    test('a new file does not pick up an approval held without a file',
        () async {
      await prefs.setSdMigrationSource('${d.path}/old');
      await prefs.setDemoSafe({'x.png', 'y.png'});
      Directory('${d.path}/g').createSync();
      final g = await gallery();
      g.addFile(put('g/x.png'), DateTime.now());
      expect(prefs.demoSafe, {'y.png'});
      await g.refresh();
      g.demoMode = true;
      expect(g.allItems.single.isDemoSafe, isFalse);
      expect(g.activeItems, isEmpty);
    });

    test('a new file with a loaded twin leaves the approval alone', () async {
      put('g/a/1.png');
      final g = await gallery();
      g.addToDemoSafe(g.allItems);
      g.addFile(put('g/b/1.png'), DateTime.now());
      expect(prefs.demoSafe, {'1.png'});
      expect(at(g, 'a/1.png').isDemoSafe, isTrue);
    });

    test('items still shown from the previous folder are no twins', () async {
      put('g/x.png');
      Directory('${d.path}/new').createSync();
      final g = await gallery();
      g.addToDemoSafe(g.allItems);
      g.setOutputDir('${d.path}/new');
      // Before the scan is done.
      g.addFile(put('new/x.png')..writeAsBytesSync([...png, 0]), DateTime.now());
      expect(g.allItems.first.isDemoSafe, isFalse);
      await settle();
      expect(g.allItems.single.isDemoSafe, isFalse);
      // The one in the old folder keeps its own.
      expect(prefs.demoSafe, {'x.png'});
    });
  });

  test('canvas layers are hidden, look-alike names are not', () async {
    Directory('${d.path}/g').createSync();
    final saved = await CanvasGalleryService.saveToGallery(
      CanvasSession(
        sourceImageBytes: png,
        sessionId: 's',
        sourceWidth: 2,
        sourceHeight: 2,
        activeLayerId: 'layer_1',
        layers: [
          CanvasLayer(id: 'layer_1', name: 'L', imageBytes: png),
        ],
        history: const [],
        historyIndex: 0,
      ),
      png,
      '${d.path}/g',
    );
    put('g/a.canvas.painting.png');
    put('g/oil on.canvas.layer_ of paint.png');
    final g = await gallery();
    expect(Directory('${d.path}/g').listSync(), hasLength(6));
    expect(
        g.allItems.map((i) => i.basename),
        unorderedEquals([
          saved.uri.pathSegments.last,
          'a.canvas.painting.png',
          'oil on.canvas.layer_ of paint.png',
        ]));
    final session = await CanvasGalleryService.loadSession(saved.path);
    expect(session!.layers.single.imageBytes, png);
  });
}
