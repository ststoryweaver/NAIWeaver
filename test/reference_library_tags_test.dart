import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/providers/reference_library_notifier.dart';
import 'package:naiweaver/core/services/pack_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/reference_library_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';
import 'package:naiweaver/features/director_ref/providers/director_ref_notifier.dart';
import 'package:naiweaver/features/director_ref/widgets/director_ref_manager.dart';
import 'package:naiweaver/features/director_ref/widgets/director_ref_shelf.dart';
import 'package:naiweaver/features/vibe_transfer/models/vibe_transfer.dart';
import 'package:naiweaver/features/vibe_transfer/providers/vibe_transfer_notifier.dart';
import 'package:naiweaver/features/vibe_transfer/widgets/vibe_transfer_manager.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final png = Uint8List.fromList(
    [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1]);

SavedDirectorRef ref(String name, {List<String> tags = const []}) =>
    SavedDirectorRef(
      name: name,
      tags: tags,
      reference: DirectorReference(
          id: 'r', originalImageBytes: png, processedBase64: ''),
      savedAt: DateTime.utc(2026),
    );

SavedVibeTransfer vibe(String name, {List<String> tags = const []}) =>
    SavedVibeTransfer(
      name: name,
      tags: tags,
      vibe: VibeTransfer(
        id: 'v',
        originalImageBytes: png,
        processedPreview: png,
        vibeVectorBase64: 'V',
      ),
      savedAt: DateTime.utc(2026),
    );

/// In-memory storage for widget tests.
class MemoryStorage implements ReferenceLibraryStorage {
  ReferenceLibrary stored;
  MemoryStorage(this.stored);
  @override
  Future<ReferenceLibrary> load() async => stored.copy();
  @override
  Future<void> save(ReferenceLibrary library) async => stored = library;
}

void main() {
  group('normalizeTags', () {
    test('trims, collapses spaces, drops empties and case-duplicates', () {
      expect(
        normalizeTags([' anime ', 'Attack  on   Titan', '', 'ANIME', '進撃']),
        ['anime', 'Attack on Titan', '進撃'],
      );
    });

    test('the model constructors normalise too', () {
      expect(ref('a', tags: ['x', 'X', ' y ']).tags, ['x', 'y']);
    });
  });

  group('libraryEntryMatches', () {
    final entry = ref('Mikasa winter coat', tags: ['anime', 'Attack on Titan']);

    test('empty query and no tags matches everything', () {
      expect(entry.matches('', {}), isTrue);
    });

    test('case-insensitive substring of the name or a tag', () {
      expect(entry.matches('MIKASA', {}), isTrue);
      expect(entry.matches('titan', {}), isTrue);
      expect(entry.matches('ani', {}), isTrue);
      expect(entry.matches('eren', {}), isFalse);
    });

    test('every term must match, each in the name or any tag', () {
      expect(entry.matches('mikasa titan', {}), isTrue);
      expect(entry.matches('mikasa eren', {}), isFalse);
      expect(entry.matches('  winter   coat ', {}), isTrue);
    });

    test('required tags all have to be present, ignoring case', () {
      expect(entry.matches('', {'ANIME'}), isTrue);
      expect(entry.matches('', {'anime', 'attack on titan'}), isTrue);
      expect(entry.matches('', {'anime', 'manga'}), isFalse);
      // A required tag is matched whole, not as a substring.
      expect(entry.matches('', {'anim'}), isFalse);
      expect(entry.matches('coat', {'anime'}), isTrue);
    });

    test('vibes use the same rules', () {
      final v = vibe('Warm sunset', tags: ['palette']);
      expect(v.matches('sun', {}), isTrue);
      expect(v.matches('', {'Palette'}), isTrue);
      expect(v.matches('', {'anime'}), isFalse);
    });
  });

  group('tagsInUse', () {
    test('counts per tag ignoring case, most used first then A-Z', () {
      final tags = tagsInUse([
        ['anime', 'Titan'],
        ['Anime', 'bleach'],
        ['ANIME', 'titan'],
        ['art'],
      ]);
      expect(tags.map((e) => '${e.key}:${e.value}'),
          ['anime:3', 'Titan:2', 'art:1', 'bleach:1']);
    });
  });

  group('tags persist', () {
    test('JSON round trip, and older JSON without tags reads as none', () {
      final j = ref('a', tags: ['anime', 'Titan']).toJson();
      expect(SavedDirectorRef.fromJson(j).tags, ['anime', 'Titan']);
      final v = vibe('v', tags: ['x']).toJson();
      expect(SavedVibeTransfer.fromJson(v).tags, ['x']);

      final old = ref('old').toJson()..remove('tags');
      expect(SavedDirectorRef.fromJson(old).tags, isEmpty);
      // Junk in the field is ignored rather than failing the entry.
      final junk = ref('j').toJson()..['tags'] = ['ok', 3, null, ''];
      expect(SavedDirectorRef.fromJson(junk).tags, ['ok']);
    });

    test('through the on-disk library and a reload', () async {
      final tmp = await Directory.systemTemp.createTemp('ref_tags_');
      addTearDown(() => tmp.delete(recursive: true));
      final notifier =
          ReferenceLibraryNotifier(FileReferenceLibraryStorage(baseDir: tmp.path));
      await notifier.addDirectorRef(ref('a'));
      await notifier.addVibe(vibe('v', tags: ['palette']));
      final saved = notifier.directorRefs.single;
      await notifier.updateDirectorRef(
          saved.copyWith(name: 'renamed', tags: ['anime', 'Titan']));
      await notifier.flush();

      final back =
          await FileReferenceLibraryStorage(baseDir: tmp.path).load();
      expect(back.directorRefs.single.name, 'renamed');
      expect(back.directorRefs.single.tags, ['anime', 'Titan']);
      expect(back.directorRefs.single.id, saved.id);
      expect(back.vibeTransfers.single.tags, ['palette']);
    });

    test('through the web blob form', () {
      final lib = ReferenceLibrary(
          directorRefs: [ref('a', tags: ['t1'])],
          vibeTransfers: [vibe('v', tags: ['t2'])]);
      final back = ReferenceLibrary.fromJson(
          jsonDecode(jsonEncode(lib.toJson())) as Map<String, dynamic>);
      expect(back.directorRefs.single.tags, ['t1']);
      expect(back.vibeTransfers.single.tags, ['t2']);
    });

    test('through .vpack export and import', () {
      final bytes = PackService.exportPack(
        name: 'p',
        savedRefs: [ref('a', tags: ['anime', '進撃の巨人'])],
        savedVibes: [vibe('v', tags: ['palette'])],
      );
      final imported = PackService.importPack(bytes);
      expect(imported.savedRefs.single.tags, ['anime', '進撃の巨人']);
      expect(imported.savedVibes.single.tags, ['palette']);
    });

    test('pack import into the library keeps tags', () async {
      final storage = MemoryStorage(ReferenceLibrary());
      final notifier = ReferenceLibraryNotifier(storage);
      await notifier.importEntries(
          refs: [ref('a', tags: ['anime'])], vibes: [vibe('v', tags: ['x'])]);
      await notifier.flush();
      expect(storage.stored.directorRefs.single.tags, ['anime']);
      expect(storage.stored.vibeTransfers.single.tags, ['x']);
    });
  });

  group('saved-reference picker', () {
    Future<void> pumpSheet(
        WidgetTester tester, ReferenceLibraryNotifier notifier) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final prefsService =
          PreferencesService(prefs, const FlutterSecureStorage());
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeNotifier(prefsService)),
          ChangeNotifierProvider.value(value: notifier),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: SavedRefsSheet(onLoad: (_) async {}),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('search text and tag chips filter the list', (tester) async {
      final notifier = ReferenceLibraryNotifier(MemoryStorage(ReferenceLibrary(
        directorRefs: [
          ref('Mikasa', tags: ['anime', 'Titan']),
          ref('Ichigo', tags: ['anime', 'Bleach']),
          ref('Oil painting', tags: ['style']),
        ],
      )));
      await pumpSheet(tester, notifier);

      expect(find.text('MIKASA'), findsOneWidget);
      expect(find.text('ICHIGO'), findsOneWidget);
      expect(find.text('OIL PAINTING'), findsOneWidget);

      // Tag chip (label carries the use count).
      await tester.tap(find.text('anime 2'));
      await tester.pumpAndSettle();
      expect(find.text('OIL PAINTING'), findsNothing);
      expect(find.text('MIKASA'), findsOneWidget);
      expect(find.text('2 / 3'), findsOneWidget);

      // Search narrows further, by tag text.
      await tester.enterText(find.byType(TextField), 'bleach');
      await tester.pumpAndSettle();
      expect(find.text('MIKASA'), findsNothing);
      expect(find.text('ICHIGO'), findsOneWidget);

      // No match shows the empty-result message; clearing restores all.
      await tester.enterText(find.byType(TextField), 'nothing like this');
      await tester.pumpAndSettle();
      expect(find.text('Nothing matches this search'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search and tag filters'));
      await tester.pumpAndSettle();
      expect(find.text('OIL PAINTING'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('hundreds of entries are built lazily', (tester) async {
      final notifier = ReferenceLibraryNotifier(MemoryStorage(ReferenceLibrary(
        directorRefs: [for (var i = 0; i < 300; i++) ref('entry $i')],
      )));
      await pumpSheet(tester, notifier);
      expect(find.text('ENTRY 0'), findsOneWidget);
      expect(find.text('ENTRY 299'), findsNothing);

      await tester.enterText(find.byType(TextField), 'entry 299');
      await tester.pumpAndSettle();
      expect(find.text('ENTRY 299'), findsOneWidget);
      expect(find.text('1 / 300'), findsOneWidget);
    });
  });

  group('reference manager', () {
    testWidgets('long-press edits name and tags; chips then filter',
        (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final prefsService =
          PreferencesService(prefs, const FlutterSecureStorage());
      final storage = MemoryStorage(ReferenceLibrary(directorRefs: [
        ref('Mikasa'),
        ref('Ichigo', tags: ['anime']),
      ]));
      final library = ReferenceLibraryNotifier(storage);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeNotifier(prefsService)),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider(create: (_) => DirectorRefNotifier()),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: DirectorRefManager()),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Mikasa'), findsOneWidget);
      expect(find.text('#anime'), findsOneWidget);

      await tester.longPress(find.text('Mikasa'));
      await tester.pumpAndSettle();
      expect(find.text('EDIT NAME, TYPE & TAGS'), findsOneWidget);
      // Existing library tags are offered as one-tap suggestions.
      await tester.tap(find.text('+ anime'));
      await tester.pumpAndSettle();
      // Typing with a comma commits a tag.
      final tagField = find.widgetWithText(
          TextField, 'Add tags, separated by commas or Enter');
      await tester.enterText(tagField, 'Attack on Titan,');
      await tester.pumpAndSettle();
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();
      await library.flush();

      expect(storage.stored.directorRefs.first.tags,
          ['anime', 'Attack on Titan']);
      expect(find.text('#anime  #Attack on Titan'), findsOneWidget);

      await tester.tap(find.text('Attack on Titan 1'));
      await tester.pumpAndSettle();
      expect(find.text('Ichigo'), findsNothing);
      expect(find.text('Mikasa'), findsOneWidget);
    });

    testWidgets('the type of a saved reference can be changed', (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final saved = ref('Mikasa', tags: ['anime']);
      final storage = MemoryStorage(ReferenceLibrary(directorRefs: [
        saved.copyWith(
            reference: saved.reference
                .copyWith(strength: 0.7, preferSameOutfit: true)),
      ]));
      final library = ReferenceLibraryNotifier(storage);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(
              create: (_) => ThemeNotifier(
                  PreferencesService(prefs, const FlutterSecureStorage()))),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider(create: (_) => DirectorRefNotifier()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: DirectorRefManager()),
        ),
      ));
      await tester.pumpAndSettle();

      Future<void> edit(String? type) async {
        await tester.tap(find.byIcon(Icons.sell_outlined));
        await tester.pumpAndSettle();
        if (type != null) await tester.tap(find.text(type));
        await tester.pumpAndSettle();
        await tester.tap(find.text('SAVE'));
        await tester.pumpAndSettle();
        await library.flush();
      }

      // Saving without touching the type leaves the reference as it was.
      await edit(null);
      var entry = storage.stored.directorRefs.single;
      expect(entry.reference.type, DirectorReferenceType.character);
      expect(entry.reference.preferSameOutfit, isTrue);

      await edit('OUTFIT');
      entry = storage.stored.directorRefs.single;
      expect(entry.reference.type, DirectorReferenceType.outfit);
      expect(entry.reference.preferSameOutfit, isNull);
      expect(entry.reference.strength, 0.7);
      expect(entry.id, saved.id);
      expect(entry.name, 'Mikasa');
      expect(entry.tags, ['anime']);
      expect(find.textContaining('OUTFIT'), findsOneWidget);
    });

    testWidgets('vibe manager filters and reorders within a filtered view',
        (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final prefsService =
          PreferencesService(prefs, const FlutterSecureStorage());
      final storage = MemoryStorage(ReferenceLibrary(vibeTransfers: [
        vibe('Sunset', tags: ['warm']),
        vibe('Night'),
        vibe('Desert', tags: ['warm']),
      ]));
      final library = ReferenceLibraryNotifier(storage);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeNotifier(prefsService)),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider(create: (_) => VibeTransferNotifier()),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: VibeTransferManager()),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Night'), findsOneWidget);

      await tester.tap(find.text('warm 2'));
      await tester.pumpAndSettle();
      expect(find.text('Night'), findsNothing);

      // Drag Desert above Sunset in the filtered view; Night (hidden)
      // keeps its place relative to the others.
      final handle = find.byIcon(Icons.drag_handle);
      expect(handle, findsNWidgets(2));
      final gesture =
          await tester.startGesture(tester.getCenter(handle.last));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, -20));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();
      await library.flush();
      expect(storage.stored.vibeTransfers.map((v) => v.name),
          ['Desert', 'Sunset', 'Night']);
    });
  });
}
