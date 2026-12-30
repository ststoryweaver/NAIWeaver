import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/nai_request_builder.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/presets.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_processor.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/features/characters/providers/character_library_notifier.dart';
import 'package:naiweaver/features/characters/services/character_library_service.dart';
import 'package:naiweaver/features/characters/services/closet_service.dart';
import 'package:naiweaver/features/generation/models/character_preset.dart';
import 'package:naiweaver/features/generation/models/nai_character.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/generation/services/active_characters.dart';
import 'package:naiweaver/features/generation/widgets/character_editor_sheet.dart';
import 'package:naiweaver/features/generation/widgets/character_shelf.dart';
import 'package:naiweaver/features/generation/widgets/character_toggle.dart';
import 'package:naiweaver/features/generation/widgets/inline_character_editor.dart';
import 'package:naiweaver/features/tools/img2img/services/img2img_request_builder.dart';
import 'package:naiweaver/features/tools/widgets/preset_manager.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'finish_saves.dart';

NaiCharacter _char(String prompt, {bool enabled = true, String? uc}) =>
    NaiCharacter(
      name: prompt.toUpperCase(),
      prompt: prompt,
      uc: uc ?? 'no $prompt',
      center: NaiCoordinate(x: 0.3, y: 0.5),
      enabled: enabled,
    );

/// Characters a, b, c, … with the ones in [off] turned off.
List<NaiCharacter> _cast(int n, {Set<int> off = const {}}) => [
  for (var i = 0; i < n; i++)
    _char(String.fromCharCode(97 + i), enabled: !off.contains(i)),
];

NaiInteraction _act(List<int> from, List<int> to, [String name = 'hug']) =>
    NaiInteraction(
      sourceCharacterIndices: from,
      targetCharacterIndices: to,
      actionName: name,
      type: InteractionType.sourceTarget,
    );

NaiInteraction _mutual(List<int> who, [List<int> to = const []]) =>
    NaiInteraction(
      sourceCharacterIndices: who,
      targetCharacterIndices: to,
      actionName: 'dance',
      type: InteractionType.mutual,
    );

Map<String, dynamic> _build(
  List<NaiCharacter> characters,
  List<NaiInteraction> interactions, {
  NaiModel model = NaiModel.v5Full,
  String action = 'generate',
  bool? useCoords,
}) => buildNaiGenerateBody(
  model: model,
  prompt: 'pier',
  width: 832,
  height: 1216,
  seed: 1,
  characters: characters,
  interactions: interactions,
  action: action,
  useCoords: useCoords,
);

Map<String, dynamic> _v4(Map<String, dynamic> body) =>
    (body['parameters'] as Map)['v4_prompt'] as Map<String, dynamic>;

List<String> _captions(Map<String, dynamic> body) => [
  for (final c in (_v4(body)['caption'] as Map)['char_captions'] as List)
    (c as Map)['char_caption'] as String,
];

/// Records generateImage's arguments; never touches the network.
class _Service implements NovelAIService {
  final ready = Completer<void>();
  Map<Symbol, dynamic>? args;

  @override
  Future<NaiSubscription?> getSubscription() async {
    if (!ready.isCompleted) ready.complete();
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #generateImage) {
      args = invocation.namedArguments;
      return Future<GenerationResult>.value(
        GenerationResult(imageBytes: Uint8List(0), metadata: {}),
      );
    }
    return super.noSuchMethod(invocation);
  }
}

typedef _App = ({
  GenerationNotifier gen,
  _Service service,
  PreferencesService prefs,
  Directory dir,
});

Future<_App> _app() async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final prefs = PreferencesService(
    await SharedPreferences.getInstance(),
    const FlutterSecureStorage(),
  );
  await prefs.setAutoSaveImages(false);
  final dir = Directory.systemTemp.createTempSync('naiweaver_toggle_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final wildcards = Directory('${dir.path}/wildcards')..createSync();
  File('${wildcards.path}/hat.txt').writeAsStringSync('cap\nberet\nfez\n');
  final wildcardService = WildcardService(wildcardDir: wildcards.path);
  await wildcardService.setMode('hat', WildcardMode.sequential);
  final service = _Service();
  final gen = GenerationNotifier(
    preferences: prefs,
    tagService: TagService(filePath: '${dir.path}/tags.json'),
    wildcardService: wildcardService,
    outputDir: '${dir.path}/output',
    presetsFilePath: '${dir.path}/presets.json',
    stylesFilePath: '${dir.path}/styles.json',
    serviceFactory: (_) => service,
  );
  addTearDown(gen.dispose);
  await service.ready.future;
  return (gen: gen, service: service, prefs: prefs, dir: dir);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ActiveCharacters', () {
    test('returns the same lists when every character is on', () {
      final chars = _cast(2);
      // Even an odd interaction is left alone.
      final acts = [
        _act([0], [7]),
      ];
      final active = ActiveCharacters.of(chars, acts);
      expect(active.characters, same(chars));
      expect(active.interactions, same(acts));
      expect(active.useCoords(true), isTrue);
      expect(active.useCoords(null), isNull);
    });

    for (final (off, name) in [(0, 'first'), (1, 'middle'), (2, 'last')]) {
      test('remaps when the $name of three is off', () {
        final kept = [0, 1, 2]..remove(off);
        final acts = [
          _act([kept[0]], [kept[1]], 'kept'),
          _act([off], [kept[0]], 'lost source'),
          _act([kept[0]], [off], 'lost target'),
        ];
        final active = ActiveCharacters.of(_cast(3, off: {off}), acts);
        expect(active.characters, hasLength(2));
        expect(active.interactions.single.actionName, 'kept');
        expect(active.interactions.single.sourceCharacterIndices, [0]);
        expect(active.interactions.single.targetCharacterIndices, [1]);
        // The stored interactions are untouched.
        expect(acts[0].sourceCharacterIndices, [kept[0]]);
        expect(acts, hasLength(3));
      });
    }

    test('several participants: one left on each side is enough', () {
      final active = ActiveCharacters.of(_cast(5, off: {0, 3}), [
        _act([0, 1], [3, 4]),
        _act([0, 3], [1]),
      ]);
      final act = active.interactions.single;
      expect(act.sourceCharacterIndices, [0]);
      expect(act.targetCharacterIndices, [2]);
    });

    test('mutual needs two, unless it was saved with one', () {
      List<List<int>> left(Set<int> off, NaiInteraction act) => [
        for (final i in ActiveCharacters.of(_cast(4, off: off), [
          act,
        ]).interactions)
          i.sourceCharacterIndices,
      ];
      expect(left({0}, _mutual([0, 1, 2])), [
        [0, 1],
      ]);
      expect(left({0, 1}, _mutual([0, 1, 2])), isEmpty);
      expect(left({1}, _mutual([0, 1])), isEmpty);
      expect(left({3}, _mutual([1])), [
        [1],
      ]);
      expect(left({1}, _mutual([1])), isEmpty);
      // Old saves keep a mutual pair as one source and one target.
      expect(left({1}, _mutual([0], [1])), isEmpty);
      expect(left({3}, _mutual([0], [1])), [
        [0],
      ]);
    });

    test('is safe to apply twice', () {
      final once = ActiveCharacters.of(_cast(4, off: {0, 2}), [
        _act([1], [3]),
        _mutual([1, 2, 3]),
      ]);
      final twice = ActiveCharacters.of(once.characters, once.interactions);
      expect(twice.characters, same(once.characters));
      expect(twice.interactions, same(once.interactions));
      expect(twice.interactions.first.targetCharacterIndices, [1]);
    });
  });

  group('request body', () {
    for (final action in ['generate', 'img2img', 'infill']) {
      for (final model in [
        NaiModel.v5Full,
        NaiModel.v5Curated,
        NaiModel.v45Full,
        NaiModel.v5FullMedium,
      ]) {
        test('$action ${model.id}: off equals never added', () {
          final off = _build(
            _cast(3, off: {1}),
            [
              _act([2], [0]),
              _act([0], [1], 'wave'),
              _mutual([0, 1, 2]),
            ],
            model: model,
            action: action,
          );
          final all = _cast(3);
          final without = _build(
            [all[0], all[2]],
            [
              _act([1], [0]),
              _mutual([0, 1]),
            ],
            model: model,
            action: action,
          );
          expect(jsonEncode(off), jsonEncode(without));
          expect(_captions(off), [
            'mutual#dance, target#hug, a',
            'mutual#dance, source#hug, c',
          ]);
        });
      }
    }

    test('the cap counts only characters that are on', () {
      final body = _build(
        _cast(8, off: {0, 1}),
        const [],
        model: NaiModel.v45Full,
      );
      expect(_captions(body), ['c', 'd', 'e', 'f', 'g', 'h']);
    });

    test('auto text ignores quotes from an off character', () {
      final body = _build([
        _char('sign "OPEN"', enabled: false),
        _char('sign "SHUT"'),
      ], const []);
      expect(body['input'], endsWith('teXt: SHUT'));
    });

    test('everyone off: no characters and no coordinates', () {
      final body = _build(_cast(2, off: {0, 1}), [
        _act([0], [1]),
      ], useCoords: true);
      expect(_captions(body), isEmpty);
      expect(_v4(body)['use_coords'], isFalse);
      expect((body['parameters'] as Map)['characterPrompts'], isNull);
    });
  });

  group('saved data', () {
    test('missing flag means on; off survives a round trip', () {
      final json = _char('a', enabled: false).toJson();
      expect(NaiCharacter.fromJson(json).enabled, isFalse);
      json.remove('enabled');
      expect(NaiCharacter.fromJson(json).enabled, isTrue);
    });

    test('presets keep the flag', () {
      final preset = GenerationPreset(
        name: 'p',
        prompt: '',
        negativePrompt: '',
        width: 832,
        height: 1216,
        scale: 5,
        steps: 28,
        sampler: 'k_euler_ancestral',
        smea: false,
        smeaDyn: false,
        decrisper: false,
        characters: _cast(2, off: {1}),
      );
      final back = GenerationPreset.fromJson(
        jsonDecode(jsonEncode(preset.toJson())) as Map<String, dynamic>,
      );
      expect(back.characters.map((c) => c.enabled), [true, false]);
    });
  });

  group('notifier', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.windows);
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    List<NaiCharacter> hats() => [
      _char('__hat__', enabled: false, uc: '__hat__'),
      _char('girl __hat__', uc: ''),
    ];

    test('txt2img: an off character does not advance wildcards', () async {
      final app = await _app();
      app.gen.updateSettings(characters: hats());
      app.gen.updateInteraction(_act([0], [1]));

      for (final hat in ['cap', 'beret']) {
        await app.gen.generate();
        final sent = app.service.args![#characters] as List<NaiCharacter>;
        expect(sent.map((c) => c.prompt), ['girl $hat']);
        expect(app.service.args![#interactions], isEmpty);
      }

      app.gen.setCharacterEnabled(1, false);
      await app.gen.generate();
      expect(app.service.args![#characters], isEmpty);
      expect(app.service.args![#useCoords], isFalse);

      // Back on: the stored interaction is sent again.
      app.gen.setCharacterEnabled(0, true);
      app.gen.setCharacterEnabled(1, true);
      await app.gen.generate();
      expect(app.service.args![#characters], hasLength(2));
      expect(app.service.args![#interactions], hasLength(1));
      expect(app.service.args![#useCoords], isTrue);
    });

    test('img2img and inpaint: the same', () async {
      final app = await _app();
      Future<void> run(String? mask, List<NaiCharacter> characters) =>
          app.gen.generateImg2Img(
            Img2ImgRequest(
              prompt: 'x',
              negativePrompt: '',
              width: 64,
              height: 64,
              scale: 5,
              steps: 28,
              sampler: 'k_euler_ancestral',
              sourceImageBase64: 'c3Jj',
              maskBase64: mask,
              strength: 0.7,
              noise: 0,
              colorCorrect: true,
              maskBlur: 0,
              characters: characters,
              interactions: [
                _act([0], [1]),
              ],
              useCoords: true,
            ),
          );
      for (final (mask, hat) in [(null, 'cap'), ('bWFzaw==', 'beret')]) {
        await run(mask, hats());
        final sent = app.service.args![#characters] as List<NaiCharacter>;
        expect(sent.map((c) => c.prompt), ['girl $hat']);
        expect(app.service.args![#interactions], isEmpty);
        expect(app.service.args![#useCoords], isTrue);
      }
      await run(null, _cast(2, off: {0, 1}));
      expect(app.service.args![#useCoords], isFalse);
    });

    test('applying a character preset keeps the flag', () async {
      final app = await _app();
      app.gen.updateSettings(characters: _cast(1, off: {0}));
      app.gen.applyCharacterPreset(
        0,
        CharacterPreset(id: '1', name: 'n', prompt: 'new', uc: ''),
      );
      expect(app.gen.state.characters.single.prompt, 'new');
      expect(app.gen.state.characters.single.enabled, isFalse);
    });
  });

  group('widgets', () {
    /// Lets the notifier's delayed session save run out before the test ends.
    void toggleTest(String name, WidgetTesterCallback body) =>
        testWidgets(name, (tester) async {
          await body(tester);
          await tester.pumpWidget(const SizedBox());
          await finishSaves(tester);
        });

    Future<_App> pump(
      WidgetTester tester,
      Widget child, {
      Size size = const Size(390, 1600),
      List<NaiCharacter>? characters,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = (await tester.runAsync(_app))!;
      app.gen.updateSettings(characters: characters ?? _cast(2));
      app.gen.updateInteraction(_act([0], [1]));
      if (child is PresetManager) {
        await tester.runAsync(() => app.gen.savePreset('Cast'));
      }
      final library = CharacterLibraryNotifier(
        service: CharacterLibraryService(charactersDir: '${app.dir.path}/c'),
        closetService: ClosetService(charactersDir: '${app.dir.path}/c'),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<PreferencesService>.value(value: app.prefs),
            ChangeNotifierProvider(create: (_) => ThemeNotifier(app.prefs)),
            ChangeNotifierProvider<GenerationNotifier>.value(value: app.gen),
            ChangeNotifierProvider.value(value: library),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: child is PresetManager
                  ? child
                  : SingleChildScrollView(child: child),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return app;
    }

    List<bool> flags(_App app) => [
      for (final c in app.gen.state.characters) c.enabled,
    ];

    toggleTest('card: one tap off and on, text still editable', (tester) async {
      final app = await pump(tester, const InlineCharacterEditor());
      expect(find.text('OFF'), findsNothing);
      expect(
        tester.getSize(find.byType(CharacterToggle).first).height,
        greaterThanOrEqualTo(40),
      );

      await tester.tap(find.byType(CharacterToggle).last);
      await tester.pumpAndSettle();
      expect(flags(app), [true, false]);
      expect(find.text('OFF'), findsOneWidget);
      expect(find.text('Off: kept here, not sent.'), findsOneWidget);
      expect(find.text('A → B (off): hug'), findsOneWidget);
      expect(find.text('Not sent while a character is off'), findsOneWidget);
      // The card did not collapse, and an edit keeps it off.
      await tester.enterText(find.widgetWithText(TextField, 'b'), 'b, scarf');
      await tester.pump(const Duration(seconds: 1));
      expect(app.gen.state.characters[1].prompt, 'b, scarf');
      expect(flags(app), [true, false]);

      await tester.tap(find.byType(CharacterToggle).last);
      await tester.pumpAndSettle();
      expect(flags(app), [true, true]);
      expect(find.text('A → B: hug'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    toggleTest('toggling does not drop text typed a moment earlier', (
      tester,
    ) async {
      final app = await pump(tester, const InlineCharacterEditor());
      await tester.enterText(find.widgetWithText(TextField, 'a'), 'a, hat');
      await tester.tap(find.byType(CharacterToggle).first);
      await tester.pump(const Duration(seconds: 1));
      expect(app.gen.state.characters[0].prompt, 'a, hat');
      expect(flags(app), [false, true]);
    });

    toggleTest('chip: toggle, tap to edit and long-press all still work', (
      tester,
    ) async {
      final app = await pump(tester, const CharacterShelf());
      await tester.tap(find.byType(CharacterToggle).first);
      await tester.pumpAndSettle();
      expect(flags(app), [false, true]);
      expect(find.byType(CharacterEditorSheet), findsNothing);
      expect(find.byIcon(Icons.link_off), findsOneWidget);

      // The sheet opens showing OFF; turning it on there is saved on close.
      await tester.tap(find.text('C1'));
      await tester.pumpAndSettle();
      final toggle = find.descendant(
        of: find.byType(CharacterEditorSheet),
        matching: find.byType(CharacterToggle),
      );
      expect(tester.widget<CharacterToggle>(toggle).enabled, isFalse);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SAVE CHARACTER'));
      await tester.pumpAndSettle();
      expect(flags(app), [true, true]);

      await tester.longPress(find.text('C2'));
      await tester.pumpAndSettle();
      expect(app.gen.state.characters, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    toggleTest('the toggle tells screen readers its state', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        const CharacterShelf(),
        characters: _cast(2, off: {1}),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('B')),
        containsSemantics(
          label: 'B',
          isButton: true,
          hasToggledState: true,
          isToggled: false,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    toggleTest('a wrapping shelf keeps every chip inside a narrow panel', (
      tester,
    ) async {
      await pump(
        tester,
        const SizedBox(width: 248, child: CharacterShelf(wrap: true)),
        size: const Size(1280, 800),
        characters: _cast(5),
      );
      expect(find.byType(CharacterToggle), findsNWidgets(5));
      for (final e in find.byType(CharacterToggle).evaluate()) {
        final rect = tester.getRect(find.byWidget(e.widget));
        expect(rect.right, lessThanOrEqualTo(248));
      }
      expect(tester.getRect(find.byIcon(Icons.add)).right, lessThan(248));
      expect(tester.takeException(), isNull);
    });

    toggleTest('preset editor: editing keeps the name and the flag', (
      tester,
    ) async {
      await pump(
        tester,
        const PresetManager(),
        size: const Size(1280, 2400),
        characters: _cast(2, off: {1}),
      );
      await tester.tap(find.text('CAST'));
      await tester.pumpAndSettle();
      List<bool> shown() => [
        for (final w in tester.widgetList<CharacterToggle>(
          find.byType(CharacterToggle),
        ))
          w.enabled,
      ];
      expect(shown(), [true, false]);
      await tester.enterText(find.widgetWithText(TextField, 'b'), 'b2');
      await tester.enterText(find.widgetWithText(TextField, 'no b'), 'x');
      await tester.pumpAndSettle();
      expect(shown(), [true, false]);
      expect(
        tester.widget<CharacterToggle>(find.byType(CharacterToggle).last).name,
        'B',
      );
      await tester.tap(find.byType(CharacterToggle).last);
      await tester.pumpAndSettle();
      expect(shown(), [true, true]);
    });
  });
}
