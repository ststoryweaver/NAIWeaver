import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/nai_request_builder.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/core/utils/image_utils.dart';
import 'package:naiweaver/features/characters/providers/character_library_notifier.dart';
import 'package:naiweaver/features/characters/services/character_library_service.dart';
import 'package:naiweaver/features/characters/services/closet_service.dart';
import 'package:naiweaver/features/generation/models/nai_character.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/generation/services/character_manager.dart';
import 'package:naiweaver/features/generation/services/metadata_import_service.dart';
import 'package:naiweaver/features/generation/widgets/action_interaction_sheet.dart';
import 'package:naiweaver/features/generation/widgets/character_shelf.dart';
import 'package:naiweaver/features/generation/widgets/inline_character_editor.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'finish_saves.dart';

List<NaiCharacter> _cast(int n) => [
  for (var i = 0; i < n; i++)
    NaiCharacter(
      prompt: 'girl ${i + 1}',
      uc: '',
      center: NaiCoordinate(x: 0.5, y: 0.5),
    ),
];

NaiInteraction _link(List<int> from, List<int> to, [String name = 'hug']) =>
    NaiInteraction(
      sourceCharacterIndices: from,
      targetCharacterIndices: to,
      actionName: name,
      type: InteractionType.sourceTarget,
    );

NaiInteraction _mutual(
  List<int> who, [
  List<int> to = const [],
  String name = 'hug',
]) => NaiInteraction(
  sourceCharacterIndices: who,
  targetCharacterIndices: to,
  actionName: name,
  type: InteractionType.mutual,
);

/// `0>1 hug`, or `0,1> hug (mutual)`.
List<String> _show(List<NaiInteraction> links) => [
  for (final i in links)
    '${i.sourceCharacterIndices.join(',')}>'
        '${i.targetCharacterIndices.join(',')} ${i.actionName}'
        '${i.type == InteractionType.mutual ? ' (mutual)' : ''}',
];

Map<String, dynamic> _v4Prompt(
  int characters,
  List<NaiInteraction> interactions,
) {
  final body = buildNaiGenerateBody(
    model: NaiModel.v5Full,
    prompt: 'pier',
    width: 832,
    height: 1216,
    seed: 1,
    characters: _cast(characters),
    interactions: interactions,
  );
  return (body['parameters'] as Map)['v4_prompt'] as Map<String, dynamic>;
}

List<String> _captions(int characters, List<NaiInteraction> interactions) => [
  for (final c
      in (_v4Prompt(characters, interactions)['caption']
              as Map)['char_captions']
          as List)
    (c as Map)['char_caption'] as String,
];

/// Never touches the network.
class _Service implements NovelAIService {
  final ready = Completer<void>();

  @override
  Future<NaiSubscription?> getSubscription() async {
    if (!ready.isCompleted) ready.complete();
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

typedef _App = ({GenerationNotifier gen, PreferencesService prefs, String dir});

Future<_App> _app([int characters = 8]) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final prefs = PreferencesService(
    await SharedPreferences.getInstance(),
    const FlutterSecureStorage(),
  );
  final dir = Directory.systemTemp.createTempSync('naiweaver_links_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final service = _Service();
  final gen = GenerationNotifier(
    preferences: prefs,
    tagService: TagService(filePath: '${dir.path}/tags.json'),
    wildcardService: WildcardService(wildcardDir: '${dir.path}/wildcards'),
    outputDir: '${dir.path}/output',
    presetsFilePath: '${dir.path}/presets.json',
    stylesFilePath: '${dir.path}/styles.json',
    serviceFactory: (_) => service,
  );
  addTearDown(gen.dispose);
  await service.ready.future;
  gen.updateSettings(model: NaiModel.v5Full, characters: _cast(characters));
  return (gen: gen, prefs: prefs, dir: dir.path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('manager', () {
    late CharacterManager manager;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      manager = CharacterManager(
        prefs: PreferencesService(
          await SharedPreferences.getInstance(),
          const FlutterSecureStorage(),
        ),
      );
    });

    test('a new link never overwrites one between other characters', () {
      var links = <NaiInteraction>[];
      for (final link in [
        _link([0], [1]),
        _link([6], [7]),
        _link([1], [0]), // the other way round
        _link([0], [2]), // shares one character
        _link([0, 6], [1]), // shares two
        _mutual([0, 1]), // another type
      ]) {
        links = manager.updateInteraction(links, link);
      }
      expect(_show(links), [
        '0>1 hug',
        '6>7 hug',
        '1>0 hug',
        '0>2 hug',
        '0,6>1 hug',
        '0,1> hug (mutual)',
      ]);
    });

    test('editing or deleting touches only the opened link', () {
      final links = [
        _link([0], [1]),
        _link([6], [7]),
        _mutual([2, 3]),
        _mutual([4, 5]),
      ];
      expect(
        _show(
          manager.updateInteraction(
            links,
            _link([6], [7], 'kiss'),
            replacing: links[1],
          ),
        ),
        ['0>1 hug', '6>7 kiss', '2,3> hug (mutual)', '4,5> hug (mutual)'],
      );
      expect(_show(manager.removeInteraction(links, links[3])), [
        '0>1 hug',
        '6>7 hug',
        '2,3> hug (mutual)',
      ]);
      expect(
        manager.updateInteraction(
          links,
          _link([6], [7], ''),
          replacing: links[1],
        ),
        [links[0], links[2], links[3]],
      );
      expect(links, hasLength(4), reason: 'the input list is not changed');
    });

    test('deleting one link keeps the others with its name', () {
      final links = [
        _link([0], [1]),
        _link([6], [7]),
      ];
      expect(_show(manager.removeInteraction(links, links[1])), ['0>1 hug']);
    });

    test('the same link is not added twice', () {
      final other = _link([6], [7]);
      for (final (old, again) in [
        (_link([0], [1]), _link([0], [1])),
        (_link([0, 2], [1]), _link([2, 0], [1])),
        (_mutual([0, 1]), _mutual([1, 0])),
        // Old saves split a mutual pair; the new form replaces it.
        (_mutual([0], [1]), _mutual([0, 1])),
      ]) {
        expect(manager.updateInteraction([old, other], again), [again, other]);
      }
    });

    test('renaming a link into an existing one leaves one of them', () {
      final links = [
        _link([0], [1]),
        _link([6], [7]),
        _link([0], [1], 'kiss'),
      ];
      expect(
        _show(
          manager.updateInteraction(
            links,
            _link([0], [1]),
            replacing: links[2],
          ),
        ),
        ['6>7 hug', '0>1 hug'],
      );
    });

    test('closing the sheet without a change leaves saved doubles alone', () {
      final links = [
        _link([0], [1]),
        _link([0], [1]),
      ];
      expect(
        manager.updateInteraction(links, _link([0], [1]), replacing: links[0]),
        hasLength(2),
      );
    });

    test('a stale original: no wrong hit, the edit is kept', () {
      final opened = _link([0], [1]);
      // Character 1 went away: what was 1 > 2 now sits at the same positions.
      final now = manager.removeCharacter(_cast(3), [
        opened,
        _link([1], [2]),
      ], 0)!.interactions;
      expect(_show(now), ['0>1 hug']);

      expect(manager.removeInteraction(now, opened), now);
      expect(
        manager.updateInteraction(now, _link([0], [1]), replacing: opened),
        now,
        reason: 'nothing was edited',
      );
      expect(
        _show(
          manager.updateInteraction(
            now,
            _link([0], [1], 'kiss'),
            replacing: opened,
          ),
        ),
        ['0>1 hug', '0>1 kiss'],
      );
      // Not edited and gone altogether: it does not come back.
      expect(
        manager.updateInteraction([], _link([0], [1]), replacing: opened),
        isEmpty,
      );
    });
  });

  group('notifier', () {
    test('two pairs keep their own hug through add, edit and delete', () async {
      final gen = (await _app()).gen;
      List<NaiInteraction> links() => gen.state.interactions;
      gen.updateInteraction(_link([0], [1]));
      gen.updateInteraction(_link([6], [7]));
      expect(_show(links()), ['0>1 hug', '6>7 hug']);

      gen.updateInteraction(_link([7], [6]), replacing: links()[1]);
      expect(_show(links()), ['0>1 hug', '7>6 hug']);

      gen.removeInteraction(links()[1]);
      expect(_show(links()), ['0>1 hug']);
    });

    test('deleting one hug keeps the other', () async {
      final gen = (await _app()).gen;
      gen.updateInteraction(_link([0], [1]));
      gen.updateInteraction(_link([6], [7], 'kiss'));
      gen.updateInteraction(
        _link([6], [7]),
        replacing: gen.state.interactions[1],
      );
      expect(_show(gen.state.interactions), ['0>1 hug', '6>7 hug']);
      gen.removeInteraction(gen.state.interactions[1]);
      expect(_show(gen.state.interactions), ['0>1 hug']);
    });

    test('a preset saves and restores both', () async {
      final gen = (await _app()).gen;
      gen.updateInteraction(_link([0], [1]));
      gen.updateInteraction(_link([6], [7]));
      await gen.savePreset('Two hugs');
      final preset = gen.state.presets.firstWhere((p) => p.name == 'Two hugs');
      gen.removeInteraction(gen.state.interactions.first);
      gen.applyPreset(preset);
      expect(_show(gen.state.interactions), ['0>1 hug', '6>7 hug']);
      gen.removeInteraction(gen.state.interactions.first);
      expect(_show(gen.state.interactions), ['6>7 hug']);
      expect(preset.interactions, hasLength(2));
    });
  });

  test('the request tags every pair', () {
    expect(
      _captions(4, [
        _link([0], [1]),
        _link([2], [3]),
      ]),
      [
        'source#hug, girl 1',
        'target#hug, girl 2',
        'source#hug, girl 3',
        'target#hug, girl 4',
      ],
    );
    expect(
      _captions(3, [
        _link([0], [1]),
        _link([1], [2]),
      ]),
      [
        'source#hug, girl 1',
        'source#hug, target#hug, girl 2',
        'target#hug, girl 3',
      ],
    );
  });

  group('image import', () {
    Future<List<NaiInteraction>> reimport(
      int characters,
      List<NaiInteraction> links,
    ) async {
      final dir = Directory.systemTemp.createTempSync('naiweaver_import_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/gen.png');
      file.writeAsBytesSync(
        injectMetadata({
          'bytes': Uint8List.fromList(
            img.encodePng(img.Image(width: 4, height: 4)),
          ),
          'metadata':
              jsonDecode(
                    jsonEncode({
                      'prompt': 'pier',
                      'width': 832,
                      'height': 1216,
                      'v4_prompt': _v4Prompt(characters, links),
                    }),
                  )
                  as Map<String, dynamic>,
        }),
      );
      final result = await MetadataImportService().parseImageMetadata(
        file,
        smartStyleImport: false,
      );
      return result.interactions;
    }

    /// Tag order within a caption carries no meaning here.
    List<List<String>> tags(int characters, List<NaiInteraction> links) => [
      for (final c in _captions(characters, links)) c.split(', ')..sort(),
    ];

    for (final (name, links, shown) in [
      (
        'A hugs B, B hugs C',
        [
          _link([0], [1]),
          _link([1], [2]),
        ],
        ['0>1 hug', '1>2 hug'],
      ),
      (
        'both ways',
        [
          _link([0], [1]),
          _link([1], [0]),
        ],
        ['0>1 hug', '1>0 hug'],
      ),
      (
        'one hugs two, separately',
        [
          _link([0], [1]),
          _link([0], [2]),
        ],
        ['0>1 hug', '0>2 hug'],
      ),
      (
        'two hug one, who hugs back',
        [
          _link([0, 1], [2]),
          _link([2], [0]),
        ],
        null,
      ),
      (
        'a ring',
        [
          _link([0], [1]),
          _link([1], [2]),
          _link([2], [0]),
        ],
        null,
      ),
      // The tags cannot say which pairs these were; the request is the same.
      (
        'separate pairs',
        [
          _link([0], [1]),
          _link([2], [3]),
        ],
        ['0,2>1,3 hug'],
      ),
    ]) {
      test('$name: sends the same tags again', () async {
        final imported = await reimport(4, links);
        if (shown != null) expect(_show(imported), shown);
        expect(tags(4, imported), tags(4, links));
      });
    }

    test('overlapping mutual links list everyone once', () async {
      final imported = await reimport(3, [
        _mutual([0, 1]),
        _mutual([0, 2]),
      ]);
      expect(_show(imported), ['0,1,2> hug (mutual)']);
    });
  });

  group('widgets', () {
    /// Lets the notifier's delayed session save run out before the test ends.
    void linkTest(String name, WidgetTesterCallback body) =>
        testWidgets(name, (tester) async {
          await body(tester);
          await tester.pumpWidget(const SizedBox());
          await finishSaves(tester);
        });

    Future<GenerationNotifier> pump(
      WidgetTester tester,
      Widget child, {
      int characters = 4,
    }) async {
      tester.view.physicalSize = const Size(1000, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = (await tester.runAsync(() => _app(characters)))!;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<PreferencesService>.value(value: app.prefs),
            ChangeNotifierProvider(create: (_) => ThemeNotifier(app.prefs)),
            ChangeNotifierProvider<GenerationNotifier>.value(value: app.gen),
            ChangeNotifierProvider(
              create: (_) => CharacterLibraryNotifier(
                service: CharacterLibraryService(charactersDir: '${app.dir}/c'),
                closetService: ClosetService(charactersDir: '${app.dir}/c'),
              ),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return app.gen;
    }

    Finder inSheet(Finder f) =>
        find.descendant(of: find.byType(ActionInteractionSheet), matching: f);

    Future<void> save(WidgetTester tester, String action) async {
      await tester.enterText(inSheet(find.byType(TextFormField)), action);
      await tester.tap(find.text('SAVE INTERACTION'));
      await tester.pumpAndSettle();
    }

    linkTest('shelf: link two pairs with hug, then delete one', (tester) async {
      final gen = await pump(tester, const CharacterShelf());
      // Link buttons sit between neighbours: 1-2, 2-3, 3-4.
      for (final button in [0, 2]) {
        await tester.tap(find.byIcon(Icons.link).at(button));
        await tester.pumpAndSettle();
        await save(tester, 'hug');
      }
      expect(_show(gen.state.interactions), ['0>1 hug', '2>3 hug']);

      await tester.tap(find.byIcon(Icons.link).at(2));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.byIcon(Icons.delete_outline)));
      await tester.pumpAndSettle();
      expect(_show(gen.state.interactions), ['0>1 hug']);
      expect(tester.takeException(), isNull);
    });

    linkTest('cards: rename, close unchanged and delete the second hug', (
      tester,
    ) async {
      final gen = await pump(tester, const InlineCharacterEditor());
      gen.updateInteraction(_link([0], [1]));
      gen.updateInteraction(_link([2], [3]));
      await tester.pumpAndSettle();
      Finder tile(String action) =>
          find.textContaining('3 → Character 4: $action');

      await tester.tap(tile('hug'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(_show(gen.state.interactions), ['0>1 hug', '2>3 hug']);

      await tester.tap(tile('hug'));
      await tester.pumpAndSettle();
      await save(tester, 'kiss');
      expect(_show(gen.state.interactions), ['0>1 hug', '2>3 kiss']);

      // An edit is also saved when the sheet is closed by tapping outside.
      await tester.tap(tile('kiss'));
      await tester.pumpAndSettle();
      await tester.enterText(inSheet(find.byType(TextFormField)), 'hug');
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(_show(gen.state.interactions), ['0>1 hug', '2>3 hug']);

      await tester.tap(tile('hug'));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.byIcon(Icons.delete_outline)));
      await tester.pumpAndSettle();
      expect(_show(gen.state.interactions), ['0>1 hug']);
      expect(tester.takeException(), isNull);
    });

    // The sheet saves as it closes, which must not bring back a deleted link.
    for (final (name, editor) in [
      ('shelf', const CharacterShelf() as Widget),
      ('cards', const InlineCharacterEditor()),
    ]) {
      linkTest('$name: an edited link stays deleted', (tester) async {
        final gen = await pump(tester, editor);
        gen.updateInteraction(_link([0], [1]));
        gen.updateInteraction(_link([2], [3]));
        await tester.pumpAndSettle();
        await tester.tap(
          name == 'shelf'
              ? find.byIcon(Icons.link).at(2)
              : find.textContaining('3 → Character 4: hug'),
        );
        await tester.pumpAndSettle();
        await tester.enterText(inSheet(find.byType(TextFormField)), 'kiss');
        // Turn the arrow round too.
        await tester.tap(inSheet(find.byType(OutlinedButton)));
        await tester.pumpAndSettle();
        await tester.tap(inSheet(find.byIcon(Icons.delete_outline)));
        await tester.pumpAndSettle();
        expect(find.byType(ActionInteractionSheet), findsNothing);
        expect(_show(gen.state.interactions), ['0>1 hug']);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
