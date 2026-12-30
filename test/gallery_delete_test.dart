import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:naiweaver/features/gallery/ui/gallery_screen.dart';
import 'package:naiweaver/features/gallery/ui/image_detail_view.dart';

import 'guest/support.dart';

// Windows refuses to delete a file that is open, also when it is the app that
// reads it. A moment later it can be deleted; if not, the user has to know.

/// Makes the system refuse to delete [file] until the result is called.
void Function() _refuseDelete(File file) {
  if (Platform.isWindows) {
    final handle = file.openSync();
    expect(file.deleteSync, throwsA(isA<PathAccessException>()));
    return handle.closeSync;
  }
  // An open file can be deleted here, one in a read-only folder can not.
  Process.runSync('chmod', ['555', file.parent.path]);
  return () => Process.runSync('chmod', ['755', file.parent.path]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GalleryNotifier', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('gallery_delete_'));
    tearDown(() async {
      // For the image being read when the gallery was closed.
      await Future<void>.delayed(const Duration(milliseconds: 250));
      dir.deleteSync(recursive: true);
    });

    /// A gallery of [names], all favorites and on the Guest List.
    Future<GalleryNotifier> gallery(List<String> names) async {
      for (final name in names) {
        File('${dir.path}/$name')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(png(names.indexOf(name)));
      }
      final g =
          GalleryNotifier(outputDir: dir.path, prefs: await GuestApp.newPrefs());
      addTearDown(g.dispose);
      while (g.isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      g.addToFavorites(g.allItems);
      g.addToDemoSafe(g.allItems);
      while (g.isCheckingGuestList) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      return g;
    }

    GalleryItem item(GalleryNotifier g, String name) =>
        g.allItems.singleWhere((i) => i.basename == name);

    test('a file in use for a moment is deleted after it', () async {
      final g = await gallery(['x.png']);
      final file = g.allItems.single.file;
      final handle = file.openSync();
      if (Platform.isWindows) {
        expect(file.deleteSync, throwsA(isA<PathAccessException>()));
      }
      final released = Completer<void>();
      Timer(const Duration(milliseconds: 200), () {
        handle.closeSync();
        released.complete();
      });
      expect(await g.deleteItem(g.allItems.single), isTrue);
      expect(file.existsSync(), isFalse);
      expect(g.allItems, isEmpty);
      expect(g.demoSafeCount, 0);
      await released.future;
    });

    test('a file that stays in use keeps everything and is reported',
        () async {
      final g = await gallery(['a.png', 'kept/b.png', 'c.png', 'kept/d.png']);
      final kept = item(g, 'b.png');
      final before = g.activeItems;
      final release = _refuseDelete(kept.file);
      addTearDown(release);
      final listed = <int>[];
      g.addListener(() => listed.add(g.allItems.length));
      final failed =
          await g.deleteItems([item(g, 'a.png'), kept, item(g, 'c.png')]);
      expect(failed, [kept]);
      expect(listed.first, 2, reason: 'the deleted ones go at once');
      expect(kept.file.existsSync(), isTrue);
      expect(g.activeItems,
          before.where((i) => i.basename == 'b.png' || i.basename == 'd.png'));
      expect(kept.isFavorite, isTrue);
      expect(kept.isDemoSafe, isTrue);
      expect(g.demoSafeCount, 2);

      expect(await g.deleteItem(kept), isFalse);
      expect(g.allItems, hasLength(2));
    });

    test('many files in use do not add up their waits', () async {
      final names = [for (var i = 0; i < 8; i++) '$i.png'];
      final g = await gallery(names);
      if (Platform.isWindows) {
        for (final i in g.allItems) {
          addTearDown(_refuseDelete(i.file));
        }
      } else {
        addTearDown(_refuseDelete(g.allItems.first.file));
      }
      final time = Stopwatch()..start();
      expect(await g.deleteItems(g.allItems), hasLength(8));
      expect(time.elapsed, lessThan(const Duration(seconds: 4)));
      expect(g.allItems, hasLength(8));
    });
  });

  group('a delete that fails is shown', () {
    final message = find.textContaining('Could not delete the image');

    Future<GuestApp> start(WidgetTester tester, Widget home) async {
      final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
      await app.start(tester, home: home, images: ['a.png', 'b.png']);
      await app.settle(tester);
      return app;
    }

    Future<void> confirm(WidgetTester tester, GuestApp app) async {
      await app.settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'DELETE'));
    }

    Future<void> waitForMessage(WidgetTester tester, GuestApp app) async {
      for (var i = 0; i < 100 && message.evaluate().isEmpty; i++) {
        await app.settle(tester, rounds: 1);
      }
      // Also on a page that is still closing.
      expect(message, findsWidgets);
      expect(app.gallery.allItems, hasLength(2));
    }

    testWidgets('in the viewer', (tester) async {
      final app = await start(tester, const ImageDetailView(initialIndex: 0));
      addTearDown(_refuseDelete(app.gallery.activeItems.first.file));
      await tester.tap(find.byIcon(Icons.delete_outline));
      await confirm(tester, app);
      await waitForMessage(tester, app);
      expect(find.byType(ImageDetailView), findsOneWidget);
      await app.close(tester);
    });

    testWidgets('after the viewer was closed', (tester) async {
      final app = await start(tester, const SizedBox());
      addTearDown(_refuseDelete(app.gallery.activeItems.first.file));
      Navigator.of(app.page).push(MaterialPageRoute<void>(
          builder: (_) => const ImageDetailView(initialIndex: 0)));
      await app.settle(tester, rounds: 6);
      await tester.tap(find.byIcon(Icons.delete_outline));
      await confirm(tester, app);
      await tester.pump();
      Navigator.of(app.page).popUntil((route) => route.isFirst);
      await waitForMessage(tester, app);
      await app.settle(tester);
      expect(find.byType(ImageDetailView), findsNothing);
      expect(message, findsOneWidget);
      await app.close(tester);
    });

    testWidgets('in the gallery', (tester) async {
      final app = await start(tester, const GalleryScreen());
      addTearDown(_refuseDelete(app.gallery.activeItems.first.file));
      await tester.tap(find.byIcon(Icons.checklist));
      await app.settle(tester);
      await tester.tap(
          find
              .descendant(
                  of: find.byType(GridView), matching: find.byType(Image))
              .first,
          warnIfMissed: false);
      await app.settle(tester);
      await tester.tap(find.byIcon(Icons.delete_outline));
      await confirm(tester, app);
      await waitForMessage(tester, app);
      await app.close(tester);
    });
  });
}
