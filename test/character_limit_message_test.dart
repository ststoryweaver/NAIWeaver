import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/jukebox/providers/jukebox_notifier.dart';
import 'package:naiweaver/core/l10n/locale_notifier.dart';
import 'package:naiweaver/core/ml/ml_notifier.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/providers/reference_library_notifier.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/reference_library_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/core/widgets/tag_suggestion_overlay.dart';
import 'package:naiweaver/features/characters/providers/character_library_notifier.dart';
import 'package:naiweaver/features/characters/services/character_library_service.dart';
import 'package:naiweaver/features/characters/services/closet_service.dart';
import 'package:naiweaver/features/director_ref/providers/director_ref_notifier.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:naiweaver/features/generation/models/nai_character.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/tools/cascade/providers/cascade_notifier.dart';
import 'package:naiweaver/features/tools/cascade/services/cascade_preview_store.dart';
import 'package:naiweaver/features/vibe_transfer/providers/vibe_transfer_notifier.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:naiweaver/main.dart';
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

/// Picking a saved character on the real main screen when the cast is full.
void main() {
  for (final (lang, model, message) in [
    ('en', NaiModel.v5Full, 'Character limit reached (32)'),
    ('en', NaiModel.v45Full, 'Character limit reached (6)'),
    ('ja', NaiModel.v5Full, 'キャラクターの上限に達しました（32）'),
    ('zh', NaiModel.v5Full, '已达角色上限（32）'),
  ]) {
    testWidgets('$lang ${model.name}: $message', (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        // No update check, so no request.
        'last_update_check': DateTime.now().millisecondsSinceEpoch,
      });
      FlutterSecureStorage.setMockInitialValues({});
      final dir = Directory.systemTemp.createTempSync('naiweaver_limit_');
      addTearDown(() => dir.deleteSync(recursive: true));
      late PreferencesService prefs;
      late GenerationNotifier gen;
      final tags = TagService(filePath: '${dir.path}/tags.json');
      await tester.runAsync(() async {
        prefs = PreferencesService(
          await SharedPreferences.getInstance(),
          const FlutterSecureStorage(),
        );
        await prefs.setLastUpdateCheck(DateTime.now().millisecondsSinceEpoch);
        gen = GenerationNotifier(
          preferences: prefs,
          tagService: tags,
          wildcardService: WildcardService(wildcardDir: '${dir.path}/w'),
          outputDir: '${dir.path}/o',
          presetsFilePath: '${dir.path}/presets.json',
          stylesFilePath: '${dir.path}/styles.json',
          serviceFactory: (_) => _Service(),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      gen.updateSettings(
        model: model,
        characters: [
          for (var i = 0; i < model.maxCharacters; i++)
            NaiCharacter(
              prompt: 'person $i',
              uc: '',
              center: NaiCoordinate(x: 0.5, y: 0.5),
            ),
        ],
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<PreferencesService>.value(value: prefs),
            Provider<TagService>.value(value: tags),
            ChangeNotifierProvider(create: (_) => ThemeNotifier(prefs)),
            ChangeNotifierProvider(create: (_) => LocaleNotifier(prefs)),
            ChangeNotifierProvider.value(value: gen),
            ChangeNotifierProvider(create: (_) => DirectorRefNotifier()),
            ChangeNotifierProvider(create: (_) => VibeTransferNotifier()),
            ChangeNotifierProvider(
              create: (_) => ReferenceLibraryNotifier(
                ReferenceLibraryStorage.forBaseDir(dir.path),
              ),
            ),
            ChangeNotifierProvider(
              create: (_) =>
                  GalleryNotifier(outputDir: '${dir.path}/o', prefs: prefs),
            ),
            ChangeNotifierProvider(
              create: (_) => CharacterLibraryNotifier(
                service: CharacterLibraryService(charactersDir: '${dir.path}/c'),
                closetService: ClosetService(charactersDir: '${dir.path}/c'),
              ),
            ),
            ChangeNotifierProvider(
              create: (_) => CascadeNotifier(
                prefs: prefs,
                previewStore: MemoryCascadePreviewStore(),
              ),
            ),
            ChangeNotifierProvider(
              create: (_) =>
                  MLNotifier(mlModelsDir: '${dir.path}/ml', prefs: prefs),
            ),
            ChangeNotifierProvider(
              create: (_) => JukeboxNotifier(
                soundfontsDir: '${dir.path}/sf',
                customSongsDir: '${dir.path}/songs',
                customSongsJsonPath: '${dir.path}/songs.json',
                prefs: prefs,
              ),
            ),
          ],
          child: MaterialApp(
            locale: Locale(lang),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SimpleGeneratorApp(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      tester
          .widget<TagSuggestionOverlay>(find.byType(TagSuggestionOverlay).first)
          .onTagSelected(
            DanbooruTag(
              tag: 'Keeper',
              count: 0,
              typeName: 'saved_character',
              expansion: 'girl, red coat',
            ),
          );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(message), findsOneWidget);
      expect(gen.state.characters, hasLength(model.maxCharacters));

      // It reports what the device can do some time after the start.
      final ml = tester
          .element(find.byType(SimpleGeneratorApp))
          .read<MLNotifier>();
      for (var i = 0; i < 250 && ml.deviceCapabilities == null; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpWidget(const SizedBox());
      // The main screen looks up a provider while it is being disposed. The
      // app never removes that screen, so only a test can see it.
      tester.takeException();
      await finishSaves(tester);
    });
  }
}
