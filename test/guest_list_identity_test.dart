import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/services/output_migration_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/utils/migration_planner.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Guest List approves an image, not a file name.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory d;
  late PreferencesService prefs;

  Uint8List picture(int shade) => img.encodePng(
      img.fill(img.Image(width: 8, height: 8), color: img.ColorRgb8(shade, 0, 0)));
  final approved = picture(10), private = picture(200);

  Future<void> settle() => Future.delayed(const Duration(milliseconds: 300));

  Future<void> newPrefs([Map<String, Object> values = const {}]) async {
    SharedPreferences.setMockInitialValues(values);
    FlutterSecureStorage.setMockInitialValues({});
    prefs = PreferencesService(
        await SharedPreferences.getInstance(), const FlutterSecureStorage());
  }

  setUp(() async {
    d = Directory.systemTemp.createTempSync('guest_identity_');
    await newPrefs();
  });
  tearDown(() async {
    await settle();
    d.deleteSync(recursive: true);
  });

  File put(String rel, List<int> bytes) => File('${d.path}/$rel')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);

  Future<GalleryNotifier> gallery([String dir = 'g']) async {
    final g = GalleryNotifier(outputDir: '${d.path}/$dir', prefs: prefs);
    await settle();
    return g;
  }

  String rel(GalleryItem i) => i.file.path
      .replaceAll('\\', '/')
      .substring(d.path.replaceAll('\\', '/').length + 1);
  GalleryItem at(GalleryNotifier g, String path) =>
      g.allItems.singleWhere((i) => rel(i) == path);
  List<String> shown(GalleryNotifier g) => g.activeItems.map(rel).toList()..sort();

  /// Everything guests were able to see at any notification.
  Set<String> watch(GalleryNotifier g) {
    final seen = <String>{};
    g.addListener(() {
      if (g.demoMode) seen.addAll(g.visibleItems.map(rel));
    });
    return seen;
  }

  test('a private twin in another subfolder stays hidden', () async {
    put('g/a/1.png', approved);
    put('g/b/1.png', private);
    final g = await gallery();
    g.addToDemoSafe([at(g, 'g/a/1.png')]);
    await settle();
    await g.refresh();
    g.demoMode = true;
    expect(shown(g), ['g/a/1.png']);
    expect(g.demoSafeCount, 1);
  });

  test('a same-named image in another folder stays hidden, and switching '
      'back shows the approved one', () async {
    put('g/x.png', approved);
    put('other/x.png', private);
    final g = await gallery();
    g.addToDemoSafe(g.allItems);
    g.demoMode = true;
    final seen = watch(g);
    await settle();
    g.setOutputDir('${d.path}/other');
    await settle();
    await g.refresh();
    expect(shown(g), isEmpty);
    g.setOutputDir('${d.path}/g');
    await settle();
    expect(shown(g), ['g/x.png']);
    expect(seen, {'g/x.png'});
  });

  test('a copy with the same name and content counts', () async {
    put('g/x.png', approved);
    final g = await gallery();
    g.addToDemoSafe(g.allItems);
    await settle();
    put('g/copy/x.png', approved);
    await g.refresh();
    g.demoMode = true;
    expect(shown(g), ['g/copy/x.png', 'g/x.png']);
    // Taking one off takes the image off.
    g.toggleDemoSafe(at(g, 'g/x.png'));
    expect(shown(g), isEmpty);
    await g.refresh();
    expect(shown(g), isEmpty);
  });

  group('a file replaced at the same path', () {
    test('is hidden after a refresh', () async {
      put('g/x.png', approved);
      final g = await gallery();
      g.addToDemoSafe(g.allItems);
      g.demoMode = true;
      await settle();
      put('g/x.png', private);
      await g.refresh();
      expect(shown(g), isEmpty);
    });

    test('is hidden when the gallery is opened', () async {
      put('g/x.png', approved);
      final g = await gallery();
      g.addToDemoSafe(g.allItems);
      g.demoMode = true;
      await settle();
      put('g/x.png', [...private, 0]);
      await g.reconcileWithDisk();
      expect(shown(g), isEmpty);
      await settle();
      expect(shown(g), isEmpty);
    });

    test('is hidden when the app saved it, also in the old entry', () async {
      final f = put('g/x.png', approved);
      final g = await gallery();
      g.addToDemoSafe(g.allItems);
      g.demoMode = true;
      await settle();
      put('g/x.png', private);
      g.addFile(f, DateTime.now());
      expect(shown(g), isEmpty);
      await settle();
      expect(shown(g), isEmpty);
    });

    test('before the approval was finished is not approved', () async {
      put('g/x.png', approved);
      final g = await gallery();
      put('g/x.png', [...private, 0]); // Not what the user saw.
      g.addToDemoSafe(g.allItems);
      await settle();
      expect(g.allItems.single.isDemoSafe, isFalse);
      await g.refresh();
      expect(g.allItems.single.isDemoSafe, isFalse);
    });
  });

  test('deleting outside the app, then a new file with that name', () async {
    final f = put('g/x.png', approved);
    final g = await gallery();
    g.addToDemoSafe(g.allItems);
    await settle();
    f.deleteSync();
    await g.refresh();
    put('g/x.png', private);
    g.addFile(f, DateTime.now());
    g.demoMode = true;
    expect(shown(g), isEmpty);
    await settle();
    await g.refresh();
    expect(shown(g), isEmpty);
  });

  test('images that differ in a few bytes are different images', () async {
    // The same length, start and end; an incompressible middle.
    Uint8List noise(int at) {
      final i = img.Image(width: 300, height: 300);
      var s = 1;
      for (final p in i) {
        s = (s * 1103515245 + 12345) & 0x7fffffff;
        p.setRgb(s >> 8 & 255, s >> 16 & 255, s & 255);
      }
      i.setPixelRgb(150, 150, at, 0, 0);
      return img.encodePng(i, level: 0);
    }

    final a = noise(1), b = noise(2);
    expect(a.length, b.length);
    for (final (ext, x, y) in [
      ('png', a, b),
      // Not a PNG inside.
      ('webp', a.sublist(8), b.sublist(8)),
    ]) {
      put('$ext/a/1.$ext', x);
      put('$ext/b/1.$ext', y);
      final g = await gallery(ext);
      g.addToDemoSafe([at(g, '$ext/a/1.$ext')]);
      await settle();
      await g.refresh();
      expect(at(g, '$ext/a/1.$ext').isDemoSafe, isTrue);
      expect(at(g, '$ext/b/1.$ext').isDemoSafe, isFalse);
    }
  });

  group('races', () {
    test('taking an image off before it was fingerprinted', () async {
      put('g/x.png', approved);
      final g = await gallery();
      g.toggleDemoSafe(g.allItems.single);
      g.toggleDemoSafe(g.allItems.single);
      await settle();
      await g.refresh();
      expect(g.demoSafeCount, 0);
      expect(prefs.demoSafe, isEmpty);
    });

    test('CLEAR while ALL is still working', () async {
      for (var i = 0; i < 300; i++) {
        put('g/$i.png', picture(i % 256));
      }
      final g = await gallery();
      g.addToDemoSafe(g.allItems);
      expect(g.demoSafeCount, 300);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      g.clearDemoSafe();
      await settle();
      await g.refresh();
      expect(g.demoSafeCount, 0);
      expect(prefs.demoSafe, isEmpty);
      g.dispose(); // It may still be reading the images.
    });

    test('an approval survives a refresh and a folder switch right after it',
        () async {
      put('g/x.png', approved);
      put('other/x.png', private);
      final g = await gallery();
      g.addToDemoSafe(g.allItems);
      unawaited(g.refresh());
      g.setOutputDir('${d.path}/other');
      await settle();
      expect(g.allItems.single.isDemoSafe, isFalse);
      g.setOutputDir('${d.path}/g');
      await settle();
      expect(g.allItems.single.isDemoSafe, isTrue);
    });
  });

  test('a file replaced while fingerprints are being taken', () async {
    for (var delay = 0; delay < 40; delay++) {
      final f = put('$delay/x.png', approved);
      final g = await gallery('$delay');
      g.addToDemoSafe(g.allItems);
      await settle();
      g.demoMode = true;
      unawaited(g.refresh()); // Recent files are fingerprinted again.
      await Future<void>.delayed(Duration(milliseconds: delay));
      put('$delay/x.png', private);
      g.addFile(f, DateTime.now());
      final seen = watch(g);
      expect(shown(g), isEmpty, reason: '$delay ms');
      await settle();
      expect(seen, isEmpty, reason: '$delay ms');
      expect(shown(g), isEmpty, reason: '$delay ms');
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a closed gallery stops reading its images', () async {
    for (var i = 0; i < 300; i++) {
      put('g/$i.png', approved);
    }
    final g = GalleryNotifier(outputDir: '${d.path}/g', prefs: prefs);
    while (g.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    g.dispose();
    int unread() => g.allItems.where((i) => i.prompt == null).length;
    await settle(); // For the one being read.
    final left = unread();
    expect(left, greaterThan(0));
    await settle();
    expect(unread(), left);
  });

  test('an approval survives closing the app at once, for that file only',
      () async {
    final x = put('g/x.png', approved);
    put('g/y.png', approved);
    final g = await gallery();
    g.addToDemoSafe(g.allItems);
    g.dispose();
    x.writeAsBytesSync([...private, 0]);
    final again = await gallery();
    again.demoMode = true;
    expect(shown(again), ['g/y.png']);
  });

  test('a start with Guest Mode on shows approved images only, at all times',
      () async {
    put('g/a/1.png', approved);
    put('g/b/1.png', private);
    put('g/c.png', private);
    final first = await gallery();
    first.addToDemoSafe([at(first, 'g/a/1.png')]);
    first.demoMode = true;
    await settle();
    final g = GalleryNotifier(outputDir: '${d.path}/g', prefs: prefs);
    final seen = watch(g);
    expect(shown(g), isEmpty);
    await settle();
    await g.refresh();
    expect(g.isLoading, isFalse);
    expect(shown(g), ['g/a/1.png']);
    expect(seen, {'g/a/1.png'});
  });

  group('a list from before (names only)', () {
    test('binds a name with one file, and only to that file', () async {
      await newPrefs({
        'gallery_demo_safe': ['x.png'],
        'demo_mode_active': true,
      });
      put('g/x.png', approved);
      final g = await gallery();
      expect(shown(g), ['g/x.png']);
      expect(g.guestReapprovals, 0);
      put('g/later/x.png', private);
      await g.refresh();
      expect(shown(g), ['g/x.png']);
      expect(prefs.demoSafe, {'x.png'});
      expect(shown(await gallery()), ['g/x.png']);
    });

    test('approves none of several and says so once', () async {
      await newPrefs({
        'gallery_demo_safe': ['1.png', 'x.png'],
        'demo_mode_active': true,
      });
      put('g/a/1.png', approved);
      put('g/b/1.png', private);
      put('g/x.png', approved);
      final g = await gallery();
      expect(shown(g), ['g/x.png']);
      // Kept until it was shown.
      final again = await gallery();
      expect(again.guestReapprovals, 1);
      expect(again.takeGuestReapprovals(), 1);
      expect(again.takeGuestReapprovals(), 0);
      expect((await gallery()).guestReapprovals, 0);
      // One of them being gone does not decide it.
      File('${d.path}/g/a/1.png').deleteSync();
      expect(shown(await gallery()), ['g/x.png']);
    });

    for (final other in [true, false]) {
      test('a name without a file never attaches later '
          '(${other ? 'other images' : 'empty folder'})', () async {
        await newPrefs({
          'gallery_demo_safe': ['x.png'],
          'demo_mode_active': true,
        });
        Directory('${d.path}/g').createSync();
        if (other) put('g/y.png', approved);
        final g = await gallery();
        put('g/x.png', private);
        await g.refresh();
        expect(shown(g), isEmpty);
        expect(shown(await gallery()), isEmpty);
        expect(prefs.demoSafe, isEmpty);
        expect(prefs.gallery.guestList, contains('x.png'));
      });
    }

    test('a missing folder binds and drops nothing', () async {
      await newPrefs({
        'gallery_demo_safe': ['x.png'],
      });
      final g = await gallery();
      expect(prefs.demoSafe, {'x.png'});
      put('g/x.png', approved);
      await g.refresh();
      expect(g.allItems.single.isDemoSafe, isTrue);
    });

    test('an unreadable subfolder binds and drops nothing', () async {
      await newPrefs({
        'gallery_demo_safe': ['x.png'],
      });
      put('g/x.png', private);
      put('g/sub/x.png', approved);
      Process.runSync('chmod', ['000', '${d.path}/g/sub']);
      addTearDown(() => Process.runSync('chmod', ['755', '${d.path}/g/sub']));
      final g = await gallery();
      Process.runSync('chmod', ['755', '${d.path}/g/sub']);
      expect(prefs.demoSafe, {'x.png'});
      await g.refresh();
      expect(g.demoSafeCount, 0);
      expect(g.guestReapprovals, 1);
    }, skip: Platform.isWindows);

    test('is not bound in the fallback folder while the SD card is out',
        () async {
      await newPrefs({
        'gallery_demo_safe': ['x.png'],
        'custom_output_dir': '${d.path}/sd',
      });
      expect(prefs.customOutputDir, '${d.path}/sd');
      put('g/x.png', private);
      final g = await gallery();
      expect(g.demoSafeCount, 0);
      put('sd/x.png', approved);
      final back = await gallery('sd');
      expect(back.demoSafeCount, 1);
      expect((await gallery()).demoSafeCount, 0);
    });

    test('is not bound in a folder switched to before the first scan',
        () async {
      await newPrefs({
        'gallery_demo_safe': ['x.png'],
      });
      put('other/x.png', private);
      final g = await gallery('missing');
      g.setOutputDir('${d.path}/other');
      await settle();
      expect(g.demoSafeCount, 0);
      expect(g.guestReapprovals, 1);
    });
  });

  group('unreadable data approves nothing', () {
    for (final (name, value) in <(String, Object)>[
      ('no JSON', '{"v":1,'),
      ('another shape', '{"v":1,"approved":["x.png"]}'),
      ('another version', '{"v":2,"approved":{},"pending":[],"unbound":[],"approving":[],"notice":0}'),
      ('another type', 5),
    ]) {
      test(name, () async {
        await newPrefs({
          'gallery_demo_safe': ['x.png'],
          'gallery_guest_list': value,
        });
        put('g/x.png', private);
        final g = await gallery();
        expect(g.demoSafeCount, 0);
        expect(g.guestReapprovals, 1);
      });
    }

    test('names', () async {
      await newPrefs({'gallery_demo_safe': 'x.png'});
      put('g/x.png', private);
      expect((await gallery()).demoSafeCount, 0);
    });
  });

  test('v0.9.7 in between: what it took off stays off', () async {
    put('g/x.png', approved);
    put('g/y.png', approved);
    final g = await gallery();
    g.addToDemoSafe(g.allItems);
    await settle();
    expect(prefs.demoSafe, {'x.png', 'y.png'});
    await prefs.setDemoSafe({'y.png'});
    final back = await gallery();
    back.demoMode = true;
    expect(shown(back), ['g/y.png']);
  });

  test('packs carry neither list', () async {
    put('g/x.png', approved);
    final g = await gallery();
    g.addToDemoSafe(g.allItems);
    await settle();
    expect(jsonEncode(prefs.exportableSettings()), isNot(contains('x.png')));
    await prefs.importSettings({
      'gallery_demo_safe': ['z.png'],
      'gallery_guest_list': '{}',
    });
    expect(prefs.demoSafe, {'x.png'});
    expect(prefs.gallery.guestList, contains('x.png'));
  });

  test('an SD move keeps approvals, also under a new name', () async {
    put('old/x.png', approved);
    put('old/y.png', private);
    put('new/x.png', private);
    final g = await gallery('old');
    g.addToDemoSafe([at(g, 'old/x.png')]);
    await settle();
    g.setOutputDir('${d.path}/new');
    await prefs.setSdMigrationSource('${d.path}/old');
    await settle();
    g.demoMode = true;
    final seen = watch(g);
    final r = await OutputMigrationService.run(
      sourceDir: '${d.path}/old',
      destDir: '${d.path}/new',
      plan: planMigration(
        source: await OutputMigrationService.scanDir('${d.path}/old'),
        destination: await OutputMigrationService.scanDir('${d.path}/new'),
      ),
      onRenamed: g.approveRenamed,
    );
    expect(r.renamed, 1);
    await g.refresh();
    expect(shown(g), ['new/x_(2).png']);
    expect(seen, {'new/x_(2).png'});
  });

  test('5,000 images stay responsive', () async {
    for (var i = 0; i < 5000; i++) {
      put('g/${i % 50}/$i.png', picture(i % 256));
    }
    final g = GalleryNotifier(outputDir: '${d.path}/g', prefs: prefs);
    while (g.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    var longest = 0;
    final clock = Stopwatch()..start();
    final ticker = Timer.periodic(const Duration(milliseconds: 5), (_) {
      if (clock.elapsedMilliseconds > longest) longest = clock.elapsedMilliseconds;
      clock.reset();
    });
    final total = Stopwatch()..start();
    g.addToDemoSafe(g.allItems);
    final call = total.elapsedMilliseconds;
    while (g.isCheckingGuestList) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    ticker.cancel();
    // ignore: avoid_print
    print('ALL on 5,000: call $call ms, done ${total.elapsedMilliseconds} ms, '
        'longest pause $longest ms');
    expect(longest, lessThan(400));
    expect(g.demoSafeCount, 5000);
    final again = GalleryNotifier(outputDir: '${d.path}/g', prefs: prefs);
    await again.refresh();
    expect(again.demoSafeCount, 5000);
    // Or they go on reading the images while the folder is deleted.
    g.dispose();
    again.dispose();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
