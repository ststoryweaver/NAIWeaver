import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/guest/guest_gate.dart';
import 'package:naiweaver/core/widgets/pin_lock_gate.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:naiweaver/features/gallery/ui/gallery_screen.dart';
import 'package:naiweaver/features/gallery/ui/image_detail_view.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/tools/slideshow/models/slideshow_config.dart';
import 'package:naiweaver/features/tools/slideshow/widgets/image_source_selector.dart';
import 'package:naiweaver/features/tools/tools_hub_screen.dart';
import 'package:naiweaver/features/tools/widgets/app_settings.dart';
import 'package:naiweaver/features/tools/widgets/demo_image_picker.dart';
import 'package:provider/provider.dart';

import 'support.dart';

const images = ['a.png', 'b.png', 'c.png', 'd.png'];

extension on GuestApp {
  GalleryItem item(String name) =>
      gallery.allItems.firstWhere((i) => i.basename == name);

  Future<void> setPin(String pin) async {
    await prefs.setPinSalt('salt');
    await prefs.setPinHash(hashPin('salt', pin));
    await prefs.setPinHashVersion(1);
    await prefs.setPinEnabled(true);
  }

  Future<void> enter(WidgetTester tester, String pin) async {
    for (final digit in pin.split('')) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.tap(find.text('UNLOCK'));
    await settle(tester);
  }

  /// Scrolls the Settings page to its Guest Mode switch.
  Future<Finder> guestSwitch(WidgetTester tester) async {
    final label = find.text('GUEST MODE').last;
    await tester.scrollUntilVisible(label, 300,
        scrollable: find.byType(Scrollable).last, maxScrolls: 100);
    await tester.ensureVisible(label);
    await settle(tester);
    return find.descendant(
      of: find.ancestor(of: label, matching: find.byType(Row)).first,
      matching: find.byType(Switch),
    );
  }
}

Future<GuestApp> _start(WidgetTester tester,
    {Widget home = const SizedBox(),
    Map<String, Object> prefs = const {}}) async {
  resetGuestPinAttempts();
  final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs(prefs));
  await app.start(tester, home: home, images: images);
  return app;
}

void main() {
  group('gallery', () {
    testWidgets('lists, counts and album names leave hidden images out',
        (tester) async {
      final app = await _start(tester);
      final g = app.gallery;
      g.addToDemoSafe([app.item('a.png')]);
      g.createAlbum('Mixed');
      await app.settle(tester);
      g.createAlbum('Private diary');
      g.addToAlbumByBasename(g.albums[0].id, 'a.png');
      g.addToAlbumByBasename(g.albums[0].id, 'b.png');
      g.addToAlbumByBasename(g.albums[1].id, 'c.png');
      final mixed = g.albums[0].id;
      expect(g.visibleItems, hasLength(4));
      expect(g.visibleAlbums, same(g.albums));
      expect(g.albumItemCount(mixed), 2);

      g.setSearchQuery('private search');
      g.setActiveAlbum(g.albums[1].id);
      g.demoMode = true;
      expect(g.searchQuery, isEmpty);
      expect(g.activeAlbumId, isNull);
      expect(g.visibleItems.single.basename, 'a.png');
      expect(g.visibleAlbums.single.name, 'Mixed');
      expect(g.albumItemCount(mixed), 1);
      g.reorderAlbum(0, 1);
      g.createAlbum('Guest album');
      expect(g.visibleAlbums.map((a) => a.name), ['Mixed', 'Guest album']);

      g.demoMode = false;
      expect(g.searchQuery, 'private search');
      expect(g.activeAlbumId, g.albums[1].id);
      expect(g.albums.map((a) => a.name),
          ['Mixed', 'Private diary', 'Guest album']);
      expect(g.albumItemCount(mixed), 2);
      await app.close(tester);
    });

    testWidgets('an empty Guest List shows nothing', (tester) async {
      final app = await _start(tester, home: const GalleryScreen());
      app.gallery.createAlbum('Private diary');
      app.gallery.addToAlbumByBasename(app.gallery.albums[0].id, 'c.png');
      await app.settle(tester);
      expect(find.textContaining(RegExp('private diary', caseSensitive: false)), findsOneWidget);
      await app.guestMode(tester, true);
      expect(find.textContaining(RegExp('private diary', caseSensitive: false)), findsNothing);
      expect(app.gallery.activeItems, isEmpty);
      expect(tester.takeException(), isNull);
      await app.close(tester);
    });

    testWidgets('the selection bar puts images on the Guest List',
        (tester) async {
      final app = await _start(tester, home: const GalleryScreen());
      await tester.tap(find.byIcon(Icons.checklist));
      await app.settle(tester);
      await tester.tap(
          find
              .descendant(
                  of: find.byType(GridView), matching: find.byType(Image))
              .first,
          warnIfMissed: false);
      await app.settle(tester);
      await tester.tap(find.byIcon(Icons.person_add));
      await app.settle(tester);
      expect(app.gallery.demoSafeCount, 1);
      await app.close(tester);
    });

    testWidgets('taking an image off in Guest Mode asks for the PIN',
        (tester) async {
      final app =
          await _start(tester, home: const ImageDetailView(initialIndex: 0));
      app.gallery.addToDemoSafe([app.item('a.png'), app.item('b.png')]);
      await app.setPin('1234');
      await app.guestMode(tester, true);
      final button = find.byIcon(Icons.person_remove_outlined);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await app.settle(tester);
      expect(find.byType(PinEntryScreen), findsOneWidget);
      expect(app.gallery.demoSafeCount, 2);
      await app.enter(tester, '1234');
      expect(app.gallery.demoSafeCount, 1);
      expect(tester.takeException(), isNull);
      await app.close(tester);
    });
  });

  group('slideshow', () {
    testWidgets('plays Guest List images only', (tester) async {
      final app = await _start(tester);
      final g = app.gallery;
      g.addToDemoSafe([app.item('a.png')]);
      g.toggleFavorite(app.item('a.png'));
      g.toggleFavorite(app.item('b.png'));
      g.createAlbum('Mixed');
      g.addToAlbumByBasename(g.albums[0].id, 'a.png');
      g.addToAlbumByBasename(g.albums[0].id, 'c.png');
      app.slideshow.createNew();
      List<String> play(ImageSourceType type) => (app.slideshow.buildPlaylist(
                  app.slideshow.activeConfig!.copyWith(
                      sourceType: type,
                      albumId: g.albums[0].id,
                      customImageBasenames: ['a.png', 'd.png']),
                  g)
              .map((i) => i.basename)
              .toList()
            ..sort());
      final filtered = [
        ImageSourceType.favorites,
        ImageSourceType.album,
        ImageSourceType.custom,
      ];
      for (final type in filtered) {
        expect(play(type), hasLength(2), reason: '$type');
      }
      g.demoMode = true;
      for (final type in ImageSourceType.values) {
        expect(play(type), ['a.png'], reason: '$type');
      }
      await app.close(tester);
    });

    testWidgets('changing the selection keeps the hidden images',
        (tester) async {
      final app = await _start(tester);
      app.gallery.addToDemoSafe([app.item('a.png'), app.item('b.png')]);
      app.gallery.demoMode = true;
      app.slideshow.createNew();
      var config = app.slideshow.activeConfig!.copyWith(
          sourceType: ImageSourceType.custom,
          customImageBasenames: ['a.png', 'c.png', 'd.png']);
      await tester.pumpWidget(const SizedBox());
      final second = GuestApp(app.dir, app.prefs);
      await second.start(tester,
          home: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: ImageSourceSelector(
                config: config,
                onChanged: (c) => setState(() => config = c),
              ),
            ),
          ));
      await second.settle(tester);
      expect(find.byType(Image), findsNWidgets(2));
      expect(find.textContaining('3'), findsNothing);
      for (final icon in [find.byType(Image).first, find.byType(Image).last]) {
        await tester.tap(icon, warnIfMissed: false);
        await second.settle(tester);
        expect(config.customImageBasenames, containsAll(['c.png', 'd.png']));
      }
      for (final button in find.byType(TextButton).evaluate().toList()) {
        await tester.tap(find.byWidget(button.widget));
        await second.settle(tester);
        expect(config.customImageBasenames, containsAll(['c.png', 'd.png']));
      }
      await second.close(tester);
    });
  });

  group('turning it off', () {
    testWidgets('asks for the PIN, and a wrong one does nothing',
        (tester) async {
      final app =
          await _start(tester, home: const AppSettings(), prefs: const {});
      await app.setPin('1234');
      await app.guestMode(tester, true);
      await tester.tap(await app.guestSwitch(tester));
      await app.settle(tester);
      expect(find.byType(PinEntryScreen), findsOneWidget);
      await app.enter(tester, '9999');
      expect(app.gallery.demoMode, isTrue);
      expect(find.byType(PinEntryScreen), findsOneWidget);
      await app.enter(tester, '1234');
      await app.settle(tester);
      expect(find.byType(PinEntryScreen), findsNothing);
      expect(app.gallery.demoMode, isFalse);
      expect(app.prefs.demoMode, isFalse);
      await app.close(tester);
    });

    testWidgets('can be cancelled, and wrong tries keep counting',
        (tester) async {
      final app = await _start(tester);
      await app.setPin('1234');
      await app.guestMode(tester, true);
      for (var i = 0; i < 4; i++) {
        final answer = confirmOwner(app.page);
        await app.settle(tester);
        for (var j = 0; j < 5; j++) {
          await app.enter(tester, '9999');
        }
        await tester.tap(find.byIcon(Icons.close));
        await app.settle(tester);
        expect(await answer, isFalse);
      }
      final answer = confirmOwner(app.page);
      await app.settle(tester);
      expect(find.textContaining('Too many attempts'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await app.settle(tester);
      expect(await answer, isFalse);
      resetGuestPinAttempts();
      await app.close(tester);
    });

    testWidgets('works without a PIN, which is said when turning it on',
        (tester) async {
      final app = await _start(tester, home: const AppSettings());
      await tester.tap(await app.guestSwitch(tester));
      await app.settle(tester);
      expect(app.gallery.demoMode, isFalse);
      expect(find.textContaining('Without a PIN, anyone can turn it off'),
          findsOneWidget);
      expect(find.text('SET PIN'), findsWidgets);
      await tester.tap(find.text('TURN ON'));
      await app.settle(tester);
      expect(app.gallery.demoMode, isTrue);
      await tester.tap(await app.guestSwitch(tester));
      await app.settle(tester);
      expect(app.gallery.demoMode, isFalse);
      await app.close(tester);
    });

    testWidgets('a PIN lock without a stored PIN locks nobody out',
        (tester) async {
      final app = await _start(tester);
      await app.prefs.setPinEnabled(true);
      expect(await confirmOwner(app.page), isTrue);
      await app.close(tester);
    });
  });

  group('Guest List editor', () {
    testWidgets('warns first when there is no PIN', (tester) async {
      final app = await _start(tester);
      expect(await confirmShowWholeGallery(app.page), isTrue);
      await app.guestMode(tester, true);
      final answer = confirmShowWholeGallery(app.page);
      await app.settle(tester);
      expect(find.textContaining('every image in your gallery'),
          findsOneWidget);
      await tester.tap(find.text('CANCEL'));
      await app.settle(tester);
      expect(await answer, isFalse);
      await app.close(tester);
    });

    testWidgets('asks before ALL and CLEAR, with the number of images',
        (tester) async {
      final app = await _start(tester, home: const DemoImagePicker());
      app.gallery.addToDemoSafe([app.item('a.png')]);
      await app.settle(tester);
      await tester.tap(find.text('ALL'));
      await app.settle(tester);
      expect(find.textContaining('Add 3 images'), findsOneWidget);
      await tester.tap(find.text('CANCEL'));
      await app.settle(tester);
      expect(app.gallery.demoSafeCount, 1);
      await tester.tap(find.text('ALL'));
      await app.settle(tester);
      await tester.tap(find.text('ALL').last);
      await app.settle(tester);
      expect(app.gallery.demoSafeCount, 4);
      await tester.tap(find.text('CLEAR'));
      await app.settle(tester);
      expect(find.textContaining('Remove all 4 images'), findsOneWidget);
      await tester.tap(find.text('CLEAR').last);
      await app.settle(tester);
      expect(app.gallery.demoSafeCount, 0);
      await app.close(tester);
    });
  });

  testWidgets('tools with the user\'s collections are covered',
      (tester) async {
    for (final id in [
      'wildcards',
      'tag_library',
      'presets',
      'styles',
      'packs',
    ]) {
      final app = await _start(tester, home: ToolsHubScreen(initialToolId: id));
      expect(find.byType(GuestHiddenNotice), findsNothing, reason: id);
      await app.guestMode(tester, true);
      expect(find.byType(GuestHiddenNotice), findsOneWidget, reason: id);
      await app.close(tester);
    }
    // The app starting with Guest Mode on.
    final app = await _start(tester,
        home: const ToolsHubScreen(initialToolId: 'characters'),
        prefs: {'demo_mode_active': true});
    expect(find.byType(GuestHiddenNotice), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('the gallery ZIP offers Guest List images only', (tester) async {
    final app =
        await _start(tester, home: const ToolsHubScreen(initialToolId: 'packs'));
    app.gallery.addToDemoSafe([app.item('a.png')]);
    app.gallery.createAlbum('Private diary');
    app.gallery.addToAlbumByBasename(app.gallery.albums[0].id, 'c.png');
    await app.guestMode(tester, true);
    await tester.tap(find.text('EXPORT GALLERY AS ZIP'));
    await app.settle(tester);
    expect(find.textContaining(RegExp('private diary', caseSensitive: false)),
        findsNothing);
    expect(find.textContaining('4'), findsNothing);
    expect(find.textContaining('1'), findsWidgets);
    await app.close(tester);
  });

  testWidgets('an update that left names unclear says so once, not to guests',
      (tester) async {
    resetGuestPinAttempts();
    final app = GuestApp(
        GuestApp.tempDir(),
        await GuestApp.newPrefs({
          'gallery_demo_safe': ['a.png', 'b.png'],
          'demo_mode_active': true,
        }));
    for (final name in ['a.png', 'b.png']) {
      File('${app.paths.outputDir}/sub/$name')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(png(99));
    }
    await app.start(tester, home: const GalleryScreen(), images: images);
    await app.settle(tester);
    final message = find.textContaining('2 images on your Guest List');
    expect(message, findsNothing);
    expect(app.gallery.activeItems, isEmpty);
    await app.guestMode(tester, false);
    expect(message, findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await app.settle(tester);
    app.gallery.setSearchQuery('');
    await app.settle(tester);
    expect(message, findsNothing);
    await app.close(tester);
  });

  testWidgets('turning it on hides a file replaced meanwhile', (tester) async {
    final app = await _start(tester, home: const AppSettings());
    app.gallery.addToDemoSafe([app.item('a.png'), app.item('b.png')]);
    await app.settle(tester);
    app.item('a.png').file.writeAsBytesSync([...png(99), 0]);
    final seen = <String>{};
    app.gallery.addListener(() {
      if (app.gallery.demoMode) {
        seen.addAll(app.gallery.visibleItems.map((i) => i.basename));
      }
    });
    await tester.tap(await app.guestSwitch(tester));
    await app.settle(tester);
    await tester.tap(find.text('TURN ON'));
    await app.settle(tester);
    expect(app.gallery.demoMode, isTrue);
    expect(seen, {'b.png'});
    await app.close(tester);
  });

  testWidgets('new images are not on the Guest List by themselves',
      (tester) async {
    final app = await _start(tester);
    await app.guestMode(tester, true);
    final guest = app.page.read<GenerationNotifier>();
    guest.promptController.text = 'x';
    final job = guest.generate();
    await app.settle(tester);
    app.service.answer(png(77));
    await app.settle(tester, rounds: 12);
    await job;
    expect(app.gallery.items, hasLength(5));
    expect(app.gallery.visibleItems, isEmpty);
    await app.close(tester);
  });
}
