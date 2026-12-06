import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/features/generation/models/nai_character.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/generation/widgets/character_shelf.dart';
import 'package:naiweaver/features/tools/img2img/providers/img2img_notifier.dart';
import 'package:naiweaver/features/tools/img2img/widgets/img2img_settings_panel.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stands in for the main page's generation state, which the i2i panel shares.
class _Generation extends ChangeNotifier implements GenerationNotifier {
  @override
  final tagService = TagService(filePath: 'unused');
  GenerationState _state = GenerationState();
  @override
  GenerationState get state => _state;

  @override
  void addCharacter({String name = '', String prompt = '', String uc = ''}) {
    _state = _state.copyWith(characters: [
      ..._state.characters,
      NaiCharacter(
        name: name,
        prompt: prompt,
        uc: uc,
        center: NaiCoordinate(x: 0.5, y: 0.5),
      ),
    ]);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Img2ImgNotifier> _pumpPanel(
  WidgetTester tester, {
  GenerationNotifier? generation,
}) async {
  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final prefs = PreferencesService(
    await SharedPreferences.getInstance(),
    const FlutterSecureStorage(),
  );
  final notifier = Img2ImgNotifier();
  addTearDown(notifier.dispose);
  final bytes = Uint8List.fromList(
    img.encodePng(img.Image(width: 64, height: 64)),
  );
  await tester.runAsync(() => notifier.loadSourceImage(bytes));
  final prompt = TextEditingController();
  final negative = TextEditingController();
  addTearDown(prompt.dispose);
  addTearDown(negative.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<PreferencesService>.value(value: prefs),
        ChangeNotifierProvider(create: (_) => ThemeNotifier(prefs)),
        ChangeNotifierProvider<Img2ImgNotifier>.value(value: notifier),
        ChangeNotifierProvider<GenerationNotifier>.value(
          value: generation ?? _Generation(),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 280,
            child: Img2ImgSettingsPanel(
              promptController: prompt,
              negativePromptController: negative,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return notifier;
}

void main() {
  testWidgets('Noise is offered for img2img but hidden once a mask exists', (
    tester,
  ) async {
    final notifier = await _pumpPanel(tester);
    expect(find.text('NOISE'), findsOneWidget);

    notifier.beginStroke(const Offset(0.5, 0.5));
    notifier.endStroke();
    await tester.pumpAndSettle();
    // Inpaint (infill) requests never carry `noise`, so the slider goes.
    expect(find.text('NOISE'), findsNothing);
    expect(find.text('MASK BLUR'), findsOneWidget);

    notifier.undoLastStroke();
    await tester.pumpAndSettle();
    expect(find.text('NOISE'), findsOneWidget);
  });

  testWidgets('shows the shared main-page characters, labelled as shared', (
    tester,
  ) async {
    final generation = _Generation();
    addTearDown(generation.dispose);
    generation.addCharacter();
    await _pumpPanel(tester, generation: generation);

    expect(find.text('CHARACTERS'), findsOneWidget);
    expect(find.textContaining('Shared with the main page'), findsOneWidget);
    expect(find.byType(CharacterShelf), findsOneWidget);
    expect(find.text('C1'), findsOneWidget);

    // Adding from the i2i panel adds to the main page's list.
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pumpAndSettle();
    expect(generation.state.characters, hasLength(2));
    expect(find.text('C2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
