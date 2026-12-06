import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/core/widgets/tag_suggestion_overlay.dart';
import 'package:naiweaver/features/characters/providers/character_library_notifier.dart';
import 'package:naiweaver/features/characters/services/character_library_service.dart';
import 'package:naiweaver/features/characters/services/closet_service.dart';
import 'package:naiweaver/features/generation/models/nai_character.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/generation/widgets/character_editor_sheet.dart';
import 'package:naiweaver/features/generation/widgets/inline_character_editor.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

NaiCharacter _char(String prompt) =>
    NaiCharacter(prompt: prompt, uc: '', center: NaiCoordinate(x: 0.5, y: 0.5));

class _Generation extends ChangeNotifier implements GenerationNotifier {
  _Generation(this.tagService, this.wildcardService, String prompt)
    : _state = GenerationState(
        characters: [_char(prompt)],
        characterEditorMode: 'expanded',
      );

  @override
  final TagService tagService;
  @override
  final WildcardService wildcardService;

  GenerationState _state;
  @override
  GenerationState get state => _state;

  @override
  void updateCharacter(int index, NaiCharacter character) {
    final chars = [..._state.characters];
    chars[index] = character;
    _state = _state.copyWith(characters: chars);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The text the user is "editing": cursor goes right after `smi`, in the
/// middle of the tag list — the case that used to get no suggestions.
const _prompt = '1girl, smi, red hair';
final _cursor = _prompt.indexOf('smi') + 3;

void main() {
  late Directory dir;
  late TagService tagService;
  late WildcardService wildcardService;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('char_suggest_');
    final file = File('${dir.path}/tags.json');
    await file.writeAsString(
      jsonEncode([
        DanbooruTag(tag: 'smile', count: 100).toJson(),
        DanbooruTag(tag: 'red hair', count: 100).toJson(),
      ]),
    );
    tagService = TagService(filePath: file.path);
    await tagService.loadTags();
    wildcardService = WildcardService(wildcardDir: '${dir.path}/wildcards');
  });

  tearDownAll(() => dir.delete(recursive: true));

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'ui_char_show_uc': true});
    final prefs = PreferencesService(
      await SharedPreferences.getInstance(),
      const FlutterSecureStorage(),
    );
    final library = CharacterLibraryNotifier(
      service: CharacterLibraryService(charactersDir: '${dir.path}/chars'),
      closetService: ClosetService(charactersDir: '${dir.path}/chars'),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<PreferencesService>.value(value: prefs),
          ChangeNotifierProvider(create: (_) => ThemeNotifier(prefs)),
          ChangeNotifierProvider<CharacterLibraryNotifier>.value(
            value: library,
          ),
          ChangeNotifierProvider<GenerationNotifier>(
            create: (_) => _Generation(tagService, wildcardService, _prompt),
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
  }

  /// Places the cursor mid-text in the first prompt field (as a tap would),
  /// waits out the debounce, then picks `smile` from the overlay.
  Future<void> completeMidText(WidgetTester tester) async {
    final field = find.byWidgetPredicate(
      (w) => w is TextField && w.controller?.text == _prompt,
    );
    expect(field, findsOneWidget);
    final controller = tester.widget<TextField>(field).controller!;
    await tester.showKeyboard(field);
    controller.selection = TextSelection.collapsed(offset: _cursor);
    await tester.pump(const Duration(milliseconds: 200));

    // Suggestions are for the tag under the cursor, not the last tag.
    final smileChip = find.descendant(
      of: find.byType(TagSuggestionOverlay),
      matching: find.text('smile'),
    );
    expect(smileChip, findsOneWidget);

    await tester.tap(smileChip);
    await tester.pump(const Duration(milliseconds: 200));

    // Only the tag under the cursor was replaced; the cursor sits right
    // after it, and the overlay does not re-open.
    expect(controller.text, '1girl, smile, red hair');
    expect(controller.selection.baseOffset, '1girl, smile, '.length);
    expect(smileChip, findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  }

  testWidgets('inline character editor completes the tag under the cursor', (
    tester,
  ) async {
    await pump(tester, const InlineCharacterEditor());
    await completeMidText(tester);
  });

  testWidgets('character editor sheet completes the tag under the cursor', (
    tester,
  ) async {
    await pump(
      tester,
      CharacterEditorSheet(
        index: 0,
        character: _char(_prompt),
        onSave: (_) {},
        onDelete: () {},
      ),
    );
    await completeMidText(tester);
  });
}
