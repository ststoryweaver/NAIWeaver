import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/l10n/locale_notifier.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/features/characters/providers/character_library_notifier.dart';
import 'package:naiweaver/features/characters/services/character_library_service.dart';
import 'package:naiweaver/features/characters/services/closet_service.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:naiweaver/features/generation/models/nai_character.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/generation/widgets/character_chip.dart';
import 'package:naiweaver/features/generation/widgets/character_shelf.dart';
import 'package:naiweaver/features/generation/widgets/inline_character_editor.dart';
import 'package:naiweaver/features/generation/widgets/settings_panel.dart';
import 'package:naiweaver/features/tools/cascade/providers/cascade_notifier.dart';
import 'package:naiweaver/features/tools/cascade/services/cascade_preview_store.dart';
import 'package:naiweaver/features/tools/providers/tag_library_notifier.dart';
import 'package:naiweaver/features/tools/slideshow/models/slideshow_config.dart';
import 'package:naiweaver/features/tools/slideshow/providers/slideshow_notifier.dart';
import 'package:naiweaver/features/tools/slideshow/widgets/slideshow_launcher.dart';
import 'package:naiweaver/features/tools/widgets/app_settings.dart';
import 'package:naiweaver/features/tools/widgets/preset_manager.dart';
import 'package:naiweaver/features/tools/widgets/tag_library_manager.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'finish_saves.dart';

/// Never touches the network.
class _Service implements NovelAIService {
  @override
  Future<NaiSubscription?> getSubscription() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<NaiCharacter> _cast(int n, [String word = 'person']) => [
  for (var i = 0; i < n; i++)
    NaiCharacter(
      name: '',
      prompt: '$word $i',
      uc: 'not $word $i',
      center: NaiCoordinate(x: 0.5, y: 0.5),
    ),
];

class _App {
  final GenerationNotifier gen;
  final SlideshowNotifier slideshow;
  final TagLibraryNotifier tags;
  final PreferencesService prefs;
  final Widget Function(Widget child) wrap;
  _App(this.prefs, this.gen, this.slideshow, this.tags, this.wrap);
}

Future<_App> _app(WidgetTester tester, Size size, {Locale? locale}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  return (await tester.runAsync(() async {
    final prefs = PreferencesService(
      await SharedPreferences.getInstance(),
      const FlutterSecureStorage(),
    );
    final dir = Directory.systemTemp.createTempSync('naiweaver_fields_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final tagService = TagService(filePath: '${dir.path}/tags.json');
    final gen = GenerationNotifier(
      preferences: prefs,
      tagService: tagService,
      wildcardService: WildcardService(wildcardDir: '${dir.path}/w'),
      outputDir: '${dir.path}/o',
      presetsFilePath: '${dir.path}/presets.json',
      stylesFilePath: '${dir.path}/styles.json',
      serviceFactory: (_) => _Service(),
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final slideshow = SlideshowNotifier();
    final tags = TagLibraryNotifier(
      tagService: tagService,
      examplesDir: '${dir.path}/e',
    );
    final library = CharacterLibraryNotifier(
      service: CharacterLibraryService(charactersDir: '${dir.path}/c'),
      closetService: ClosetService(charactersDir: '${dir.path}/c'),
    );
    final gallery = GalleryNotifier(outputDir: '${dir.path}/o', prefs: prefs);
    return _App(
      prefs,
      gen,
      slideshow,
      tags,
      (child) => MultiProvider(
        providers: [
          Provider<PreferencesService>.value(value: prefs),
          ChangeNotifierProvider(create: (_) => ThemeNotifier(prefs)),
          ChangeNotifierProvider<GenerationNotifier>.value(value: gen),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: gallery),
          ChangeNotifierProvider.value(value: slideshow),
          ChangeNotifierProvider.value(value: tags),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        ),
      ),
    );
  }))!;
}

/// Lets the notifier's delayed session save run out before the test ends.
void _test(String name, WidgetTesterCallback body, {TestVariant<Object?>? on}) =>
    testWidgets(name, variant: on ?? const DefaultTestVariant(), (tester) async {
      await body(tester);
      await tester.pumpWidget(const SizedBox());
      await finishSaves(tester);
    });

/// The field at [index] of its kind, whatever its text is by now.
class _Field {
  final WidgetTester tester;
  final int index;

  /// Finds the field now showing [text] and remembers its place.
  _Field(this.tester, String text)
    : index = tester
          .widgetList<EditableText>(find.byType(EditableText))
          .toList()
          .indexWhere((e) => e.controller.text == text);

  Finder get finder => find.byType(EditableText).at(index);
  TextEditingController get controller =>
      tester.widget<EditableText>(finder).controller;
  TextEditingValue get value => controller.value;
  bool get focused => tester.widget<EditableText>(finder).focusNode.hasFocus;

  Future<void> caretAt(int offset) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pump();
    controller.selection = TextSelection.collapsed(offset: offset);
    await tester.pump();
  }

  /// What a keyboard does: insert where the field says the cursor is.
  Future<void> type(String char) async {
    final v = value;
    final at = v.selection.isValid ? v.selection.start : v.text.length;
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: v.text.replaceRange(at, at, char),
        selection: TextSelection.collapsed(offset: at + char.length),
      ),
    );
    await tester.pump();
  }
}

Future<void> _typesInTheMiddle(WidgetTester tester, String text, String typed) async {
  final field = _Field(tester, text);
  await field.caretAt(2);
  var expected = text;
  for (var i = 0; i < typed.length; i++) {
    await field.type(typed[i]);
    expected = expected.replaceRange(2 + i, 2 + i, typed[i]);
    expect(field.value.text, expected);
    expect(
      field.value.selection,
      TextSelection.collapsed(offset: 3 + i),
      reason: 'cursor after typing "${typed.substring(0, i + 1)}"',
    );
  }
  expect(field.focused, isTrue);
}

void main() {
  group('compact character shelf', () {
    Finder chips() => find.byType(CharacterChip, skipOffstage: false);
    final add = find.byIcon(Icons.add);

    _test('V5 can add up to 32', (tester) async {
      final app = await _app(tester, const Size(6000, 800));
      app.gen.updateSettings(model: NaiModel.v5Full, characters: _cast(6));
      await tester.pumpWidget(app.wrap(const CharacterShelf()));
      await tester.pumpAndSettle();
      for (final n in [7, 8]) {
        await tester.tap(add);
        await tester.pumpAndSettle();
        expect(app.gen.state.characters, hasLength(n));
        expect(chips(), findsNWidgets(n));
      }
      for (final n in [12, 31]) {
        app.gen.updateSettings(characters: _cast(n));
        await tester.pumpAndSettle();
        expect(chips(), findsNWidgets(n));
        expect(find.byIcon(Icons.link), findsNWidgets(n - 1));
        expect(add, findsOneWidget);
      }
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(chips(), findsNWidgets(32));
      expect(find.byIcon(Icons.link), findsNWidgets(31));
      expect(add, findsNothing);
      expect(tester.takeException(), isNull);
    });

    _test('follows a model change with no other edit', (tester) async {
      final app = await _app(tester, const Size(6000, 800));
      app.gen.updateSettings(model: NaiModel.v45Full, characters: _cast(6));
      await tester.pumpWidget(app.wrap(const CharacterShelf()));
      await tester.pumpAndSettle();
      expect(add, findsNothing);
      app.gen.updateSettings(model: NaiModel.v5Full);
      await tester.pumpAndSettle();
      expect(add, findsOneWidget);
      app.gen.updateSettings(model: NaiModel.v45Full);
      await tester.pumpAndSettle();
      expect(add, findsNothing);
    });

    _test('over the limit: all kept, no add, and the panel says so', (
      tester,
    ) async {
      final app = await _app(tester, const Size(1400, 800));
      app.gen.updateSettings(model: NaiModel.v5Full, characters: _cast(8));
      app.gen.setCharacterEditorMode('compact');
      await tester.pumpWidget(
        app.wrap(
          const Column(children: [CharacterShelf(), InlineCharacterEditor()]),
        ),
      );
      app.gen.updateSettings(model: NaiModel.v45Full);
      await tester.pumpAndSettle();
      expect(chips(), findsNWidgets(8));
      expect(add, findsNothing);
      expect(find.textContaining('Only the first 6 characters'), findsOneWidget);
      app.gen.updateSettings(model: NaiModel.v5Full);
      await tester.pumpAndSettle();
      expect(find.textContaining('Only the first'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('preset character fields', () {
    Future<_App> open(WidgetTester tester, {Size size = const Size(1280, 2400)}) async {
      final app = await _app(tester, size);
      app.gen.updateSettings(characters: _cast(2, 'girl'));
      await tester.runAsync(() => app.gen.savePreset('first'));
      app.gen.updateSettings(characters: _cast(2, 'boy'));
      await tester.runAsync(() => app.gen.savePreset('second'));
      await tester.pumpWidget(app.wrap(const PresetManager()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('FIRST'));
      await tester.pumpAndSettle();
      return app;
    }

    _test('typing mid-text keeps the cursor', (tester) async {
      await open(tester);
      await _typesInTheMiddle(tester, 'girl 0', 'abc');
      await _typesInTheMiddle(tester, 'not girl 1', 'xyz');
    });

    _test('a half-typed Japanese word stays open in the keyboard', (tester) async {
      await open(tester);
      final field = _Field(tester, 'girl 0');
      await field.caretAt(4);
      tester.testTextInput.log.clear();
      for (final kana in ['に', 'にほ', 'にほん']) {
        final value = TextEditingValue(
          text: 'girl$kana 0',
          selection: TextSelection.collapsed(offset: 4 + kana.length),
          composing: TextRange(start: 4, end: 4 + kana.length),
        );
        tester.testTextInput.updateEditingValue(value);
        await tester.pump();
        expect(field.value, value);
      }
      expect(
        tester.testTextInput.log.map((c) => c.method),
        isNot(contains('TextInput.setEditingState')),
        reason: 'overwriting the keyboard ends the composition',
      );
    });

    _test('undo steps back, not into another preset', (tester) async {
      await open(tester);
      final name = _Field(tester, 'first');
      final field = _Field(tester, 'girl 0');
      await name.caretAt(5);
      await tester.pump(const Duration(seconds: 1));
      await name.type('!');
      await tester.pump(const Duration(seconds: 1));
      await field.caretAt(4);
      await tester.pump(const Duration(seconds: 1));
      await field.type('s');
      await tester.pump(const Duration(seconds: 1));
      Future<void> undo() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
        await tester.pump();
      }

      await undo();
      expect(field.value.text, 'girl 0');
      await field.type('X');
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('SECOND'));
      await tester.pumpAndSettle();
      expect(field.value.text, 'boy 0');
      await field.caretAt(1);
      await undo();
      expect(field.value.text, 'boy 0');
      await name.caretAt(1);
      await undo();
      expect(name.value.text, 'second');
    }, on: TargetPlatformVariant.only(TargetPlatform.macOS));

    _test('switching presets or removing a character updates open fields', (
      tester,
    ) async {
      await open(tester);
      final field = _Field(tester, 'girl 0');
      await field.caretAt(2);
      await field.type('Z');
      await tester.tap(find.byIcon(Icons.close).first);
      await tester.pumpAndSettle();
      expect(field.value.text, 'girl 1');
      await field.caretAt(2);
      await field.type('Z');
      expect(field.value.text, 'giZrl 1');
      await tester.tap(find.text('SECOND'));
      await tester.pumpAndSettle();
      expect(field.value.text, 'boy 0');
      expect(tester.takeException(), isNull);
    });
  });

  _test('slideshow name: typing mid-text keeps the cursor', (tester) async {
    final app = await _app(tester, const Size(1280, 2400));
    app.slideshow.addConfig(SlideshowConfig(id: 's', name: 'Harbour'));
    await tester.pumpWidget(app.wrap(const SlideshowLauncher()));
    await tester.pumpAndSettle();
    await _typesInTheMiddle(tester, 'Harbour', 'abc');
  });

  _test('tag preview seed: typing mid-number keeps the cursor', (tester) async {
    final app = await _app(tester, const Size(1280, 1600));
    app.tags.updatePreviewSettings(app.tags.state.previewSettings.copyWith(seed: 987654));
    await tester.pumpWidget(app.wrap(const TagLibraryManager()));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings).first);
    await tester.pumpAndSettle();
    await _typesInTheMiddle(tester, '987654', '123');
    final field = _Field(tester, '98123' '7654');
    tester.testTextInput.updateEditingValue(TextEditingValue.empty);
    await tester.pump();
    expect(field.value.text, '');
    expect(app.tags.state.previewSettings.seed, isNull);
  });

  group('export album name', () {
    // The row only exists on phones.
    _test('is saved as typed, and an emptied box keeps the last name', (
      tester,
    ) async {
      final app = await _app(tester, const Size(1280, 6000));
      final cascade = CascadeNotifier(
        prefs: app.prefs,
        previewStore: MemoryCascadePreviewStore(),
      );
      addTearDown(cascade.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => LocaleNotifier(app.prefs)),
            ChangeNotifierProvider<CascadeNotifier>.value(value: cascade),
          ],
          child: app.wrap(const AppSettings()),
        ),
      );
      await tester.pumpAndSettle();
      final field = _Field(tester, 'NAIWeaver');
      await field.caretAt(3);
      await field.type('-');
      expect(app.prefs.exportAlbumName, 'NAI-Weaver');
      expect(field.value.selection, const TextSelection.collapsed(offset: 4));

      // Another switch rebuilds the page: the name must not revert.
      final l = AppLocalizations.of(tester.element(find.byType(AppSettings)));
      await tester.tap(
        find.descendant(
          of: find
              .ancestor(
                of: find.text(l.settingsAutoExport.toUpperCase()),
                matching: find.byType(Row),
              )
              .first,
          matching: find.byType(Switch),
        ),
      );
      await tester.pumpAndSettle();
      expect(app.prefs.autoExportToDevice, isTrue);
      expect(field.value.text, 'NAI-Weaver');
      expect(app.prefs.exportAlbumName, 'NAI-Weaver');

      for (final empty in ['', '  ']) {
        await tester.enterText(field.finder, empty);
        await tester.pumpAndSettle();
        expect(app.prefs.exportAlbumName, 'NAI-Weaver');
      }
    }, on: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));
  });

  for (final lang in ['en', 'ja', 'zh']) {
    _test('$lang: SAVE CHANGES fits the preset header at 360', (tester) async {
      final app = await _app(tester, const Size(360, 1600), locale: Locale(lang));
      app.gen.updateSettings(characters: _cast(1));
      await tester.runAsync(() => app.gen.savePreset('first'));
      await tester.pumpWidget(app.wrap(const PresetManager()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('FIRST'));
      await tester.pumpAndSettle();
      // Other rows of the editor are not what this is about.
      tester.takeException();
      final field = _Field(tester, 'person 0');
      await field.caretAt(2);
      await field.type('Z');
      await tester.pumpAndSettle();
      tester.takeException();

      final l = AppLocalizations.of(tester.element(find.byType(PresetManager)));
      final label = find.text(l.commonSaveChanges);
      expect(label, findsOneWidget);
      final button = find.ancestor(
        of: label,
        matching: find.byWidgetPredicate((w) => w is TextButton),
      );
      final rect = tester.getRect(button);
      expect(rect.right, lessThanOrEqualTo(360));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(tester.getRect(find.text(l.presetManager)).right, lessThanOrEqualTo(rect.left));
      await tester.tap(button);
      for (var i = 0; i < 50 && label.evaluate().isNotEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(label, findsNothing);
    });
  }

  // The test font is wider than the app's, so this is stricter than a phone:
  // it stands in for large text sizes too.
  group('settings panel on a phone', () {
    for (final lang in ['en', 'ja', 'zh']) {
      for (final width in [320.0, 360.0, 390.0, 412.0]) {
        _test('$lang $width: title on one line, dropdowns fit', (tester) async {
          final app = await _app(tester, Size(width, 4000), locale: Locale(lang));
          app.gen.updateSettings(model: NaiModel.v45Full, characters: _cast(2));
          await tester.pumpWidget(
            app.wrap(
              ExpandedSettingsContent(onManageStyles: () {}, onSavePreset: () {}),
            ),
          );
          await tester.pumpAndSettle();
          final l = AppLocalizations.of(
            tester.element(find.byType(InlineCharacterEditor)),
          );
          final title = l.charEditorTitle.toUpperCase();
          final size = tester.widget<Text>(find.text(title)).style!.fontSize!;
          expect(tester.getSize(find.text(title)).height, lessThan(size * 1.9));
          final rows = find.descendant(
            of: find.byType(DropdownButton<String>),
            matching: find.byType(Row),
          );
          expect(rows, findsWidgets);
          for (final row in tester.renderObjectList(rows)) {
            expect(row.toStringShort(), isNot(contains('OVERFLOWING')));
          }
          // Other rows may still overflow in the wide test font at 320.
          tester.takeException();
        });
      }
    }
  });
}
