import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/guest/guest_gate.dart';
import 'package:naiweaver/core/guest/guest_workspace.dart';
import 'package:naiweaver/core/ml/ml_notifier.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/presets.dart';
import 'package:naiweaver/core/services/text_gen_service.dart';
import 'package:naiweaver/core/utils/fixed_settings_metadata.dart';
import 'package:naiweaver/core/widgets/pin_lock_gate.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';
import 'package:naiweaver/features/director_ref/providers/director_ref_notifier.dart';
import 'package:naiweaver/features/generation/models/character_preset.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/generation/services/metadata_import_service.dart';
import 'package:naiweaver/features/generation/widgets/settings_panel.dart';
import 'package:naiweaver/features/text_gen/providers/text_gen_notifier.dart';
import 'package:naiweaver/features/tools/cascade/models/cascade_beat.dart';
import 'package:naiweaver/features/tools/cascade/models/prompt_cascade.dart';
import 'package:naiweaver/features/tools/cascade/providers/cascade_notifier.dart';
import 'package:naiweaver/features/tools/cascade/widgets/cascade_playback_view.dart';
import 'package:naiweaver/features/tools/director_tools/providers/director_tools_notifier.dart';
import 'package:naiweaver/features/tools/director_tools/widgets/director_tools_editor.dart';
import 'package:naiweaver/features/tools/enhance/providers/enhance_notifier.dart';
import 'package:naiweaver/features/tools/enhance/widgets/enhance_editor.dart';
import 'package:naiweaver/features/tools/img2img/providers/img2img_notifier.dart';
import 'package:naiweaver/features/tools/img2img/widgets/img2img_editor.dart';
import 'package:naiweaver/features/tools/slideshow/models/slideshow_config.dart';
import 'package:naiweaver/features/tools/slideshow/widgets/slideshow_launcher.dart';
import 'package:naiweaver/features/tools/tools_hub_screen.dart';
import 'package:naiweaver/main.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

/// Local background removal and upscale that end when the test says so.
class _ML extends MLNotifier {
  _ML(GuestApp app)
    : super(mlModelsDir: app.paths.mlModelsDir, prefs: app.prefs);

  Completer<Uint8List?>? job;
  Future<Uint8List?> _start() => (job = Completer()).future;

  @override
  bool get hasBgRemovalModel => true;
  @override
  bool get hasUpscaleModel => true;
  @override
  Future<Uint8List?> removeBackground(Uint8List imageBytes) => _start();
  @override
  Future<Uint8List?> upscaleImage(Uint8List imageBytes) => _start();
}

/// A text stream that never ends by itself.
class _Stream implements TextGenService {
  @override
  Stream<String> generateStream(TextGenRequest req) =>
      StreamController<String>().stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _workspacePage(Widget child) => PerWorkspace(
  builder: (key) => KeyedSubtree(key: key, child: child),
);

Widget get _mainScreen =>
    PerWorkspace(builder: (key) => SimpleGeneratorApp(key: key));

/// Every text on screen, in a field or in a tooltip.
List<String> _texts() => [
  for (final e in find.byType(RichText).evaluate())
    (e.widget as RichText).text.toPlainText(),
  for (final e in find.byType(EditableText).evaluate())
    (e.widget as EditableText).controller.text,
  for (final e in find.byType(Tooltip).evaluate())
    (e.widget as Tooltip).message ?? '',
];

Future<void> _until(
  GuestApp app,
  WidgetTester tester,
  bool Function() done,
) async {
  for (var i = 0; i < 60 && !done(); i++) {
    await app.settle(tester, rounds: 1);
  }
  expect(done(), isTrue);
}

void main() {
  group('a tool job running when the mode is switched', () {
    for (final tool in ['Enhance', 'Director Tools']) {
      for (final autoSave in [true, false]) {
        final label = '$tool, auto-save ${autoSave ? 'on' : 'off'}';

        Future<GuestApp> start(WidgetTester tester) async {
          final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
          await app.prefs.setAutoSaveImages(autoSave);
          await app.start(
            tester,
            home: _workspacePage(
              tool == 'Enhance'
                  ? const EnhanceEditor()
                  : const DirectorToolsEditor(),
            ),
          );
          return app;
        }

        Future<void> run(GuestApp app, WidgetTester tester) async {
          if (tool == 'Enhance') {
            final n = app.page.read<EnhanceNotifier>();
            await tester.runAsync(() => n.setSourceImage(png(1)));
          } else {
            final n = app.page.read<DirectorToolsNotifier>();
            await tester.runAsync(() => n.setSourceImage(png(1)));
          }
          await app.settle(tester);
          await tester.tap(
            find.byIcon(
              tool == 'Enhance' ? Icons.auto_awesome : Icons.auto_fix_high,
            ),
          );
          await _until(
            app,
            tester,
            () =>
                (app.service.requests.length +
                    app.service.toolRequests.length) ==
                1,
          );
        }

        void answer(GuestApp app, Uint8List image) {
          if (tool == 'Enhance') {
            app.service.answer(image);
          } else {
            app.service.toolRequests.removeAt(0).complete(image);
          }
        }

        testWidgets('$label: a guest\'s is saved exactly once', (tester) async {
          final app = await start(tester);
          await app.guestMode(tester, true);
          await run(app, tester);
          await app.guestMode(tester, false);
          answer(app, png(5));
          await _until(app, tester, () => app.gallery.items.isNotEmpty);
          await app.settle(tester, rounds: 14);
          expect(app.gallery.items, hasLength(1));
          expect(app.gallery.items.single.isDemoSafe, isFalse);
          expect(app.enhance.hasResult, isFalse);
          expect(app.directorTools.hasResult, isFalse);
          expect(tester.takeException(), isNull);
          await app.close(tester);
        });

        testWidgets('$label: the user\'s stays theirs', (tester) async {
          final app = await start(tester);
          await run(app, tester);
          await app.guestMode(tester, true);
          final image = png(5);
          answer(app, image);
          // Writing the file can take a while on a busy machine.
          if (autoSave) {
            await _until(app, tester, () => app.gallery.items.isNotEmpty);
          }
          await app.settle(tester, rounds: 14);
          expect(app.gallery.items, hasLength(autoSave ? 1 : 0));
          expect(app.gallery.visibleItems, isEmpty);
          expect(app.page.read<EnhanceNotifier>().hasResult, isFalse);
          expect(app.page.read<DirectorToolsNotifier>().hasResult, isFalse);
          await app.guestMode(tester, false);
          expect(
            tool == 'Enhance'
                ? app.enhance.resultBytes
                : app.directorTools.resultBytes,
            image,
          );
          await app.close(tester);
        });
      }
    }

    for (final guest in [false, true]) {
      final side = guest ? 'guest' : 'user';

      testWidgets('Cascade beat of the $side', (tester) async {
        final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
        await app.prefs.setAutoSaveImages(false);
        await app.start(
          tester,
          home: _workspacePage(const CascadePlaybackView()),
        );
        if (guest) await app.guestMode(tester, true);
        final cascade = app.page.read<CascadeNotifier>();
        cascade.setActiveCascade(
          PromptCascade(
            name: 'Story',
            characterCount: 0,
            beats: [
              for (var i = 0; i < 2; i++)
                CascadeBeat(characterSlots: [], environmentTags: 'scene $i'),
            ],
          ),
        );
        await app.settle(tester);
        final button = find.byType(ElevatedButton).last;
        await tester.ensureVisible(button);
        await tester.tap(button);
        await _until(app, tester, () => app.service.requests.length == 1);
        await app.guestMode(tester, !guest);
        final image = png(5);
        app.service.answer(image);
        await app.settle(tester, rounds: 14);
        if (guest) {
          expect(app.gallery.items, hasLength(1));
          expect(app.cascade.state.beatPreviews, isEmpty);
          expect(app.gen.state.generatedImage, isNull);
        } else {
          expect(app.page.read<CascadeNotifier>().state.beatPreviews, isEmpty);
          expect(app.gallery.items, isEmpty);
          await app.guestMode(tester, false);
          expect(app.cascade.state.beatPreviews[0], image);
          expect(app.gen.state.isLoading, isFalse);
        }
        expect(tester.takeException(), isNull);
        await app.close(tester);
      });

      for (final icon in [Icons.content_cut, Icons.zoom_out_map]) {
        final job = icon == Icons.content_cut
            ? 'background removal'
            : 'upscale';

        testWidgets('main screen $job of the $side', (tester) async {
          final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
          await app.prefs.setShowBgRemovalButton(true);
          await app.prefs.setShowUpscaleButton(true);
          await app.prefs.setBgRemovalBackend('ml');
          await app.prefs.setUpscaleBackend('ml');
          final ml = _ML(app);
          await app.start(tester, home: _mainScreen, ml: ml);
          if (guest) await app.guestMode(tester, true);
          app.page.read<GenerationNotifier>().setGeneratedImage(png(1));
          await app.settle(tester);
          await tester.tap(find.byIcon(icon).first);
          await app.settle(tester);
          expect(ml.job, isNotNull);
          await app.guestMode(tester, !guest);
          ml.job!.complete(png(9));
          await app.settle(tester, rounds: 14);
          // Kept, and not shown to the other side.
          expect(app.gallery.items, hasLength(1));
          expect(app.gallery.items.single.isDemoSafe, isFalse);
          expect(find.byType(Dialog), findsNothing);
          expect(tester.takeException(), isNull);
          await app.close(tester);
        });

        testWidgets('img2img $job of the $side', (tester) async {
          final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
          final ml = _ML(app);
          await app.start(
            tester,
            home: _workspacePage(const Img2ImgEditor()),
            ml: ml,
          );
          if (guest) await app.guestMode(tester, true);
          final img2img = app.page.read<Img2ImgNotifier>();
          await tester.runAsync(() => img2img.loadSourceImage(png(1)));
          img2img.setResultImage(png(2));
          await app.settle(tester);
          await tester.tap(find.byIcon(icon).first);
          await app.settle(tester);
          expect(ml.job, isNotNull);
          await app.guestMode(tester, !guest);
          final image = png(9);
          ml.job!.complete(image);
          await app.settle(tester, rounds: 8);
          expect(img2img.session!.sourceImageBytes, image);
          if (guest) {
            expect(app.img2img.session, isNull);
          } else {
            expect(app.page.read<Img2ImgNotifier>().session, isNull);
            await app.guestMode(tester, false);
            expect(app.img2img.session!.sourceImageBytes, image);
          }
          expect(tester.takeException(), isNull);
          await app.close(tester);
        });
      }
    }

    testWidgets('Text Gen: only the guest\'s own is cancelled', (tester) async {
      final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
      await app.start(tester);
      final mine = _Stream(), theirs = _Stream();
      app.textGen
        ..updateService(mine)
        ..setInput('private story');
      unawaited(app.textGen.generate());
      await app.guestMode(tester, true);
      final guest = app.page.read<TextGenNotifier>();
      expect(guest.input, isEmpty);
      guest
        ..updateService(theirs)
        ..setInput('guest story');
      unawaited(guest.generate());
      await app.settle(tester);
      expect(guest.isGenerating, isTrue);
      await app.guestMode(tester, false);
      expect(guest.isGenerating, isFalse);
      expect(app.textGen.isGenerating, isTrue);
      app.textGen.cancel();
      await app.close(tester);
    });
  });

  group('what a guest changes', () {
    testWidgets('leaves the user\'s tool settings alone', (tester) async {
      final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
      final prefs = app.prefs;
      await prefs.setFocusedInpaint(true);
      await prefs.setFocusedInpaintContext(128);
      await AdvancedSettingsPanel.saveCustomResolution(
        prefs,
        ResolutionOption('MINE', 640, 960, isCustom: true),
      );
      await app.start(tester);
      app.gen.updateSettings(model: NaiModel.v5Full, steps: 21);
      app.directorRef.setDefaults(strength: 0.4, fidelity: 0.6, prefs: prefs);
      await app.settle(tester);
      final store = await SharedPreferences.getInstance();
      Map<String, Object?> all() => {
        for (final k in store.getKeys())
          if (k != 'demo_mode_active') k: store.get(k),
      };
      final before = all();

      await app.guestMode(tester, true);
      final guest = app.page.read<GenerationNotifier>();
      expect(guest.state.model, NaiModel.v5Full);
      guest.updateSettings(
        model: NaiModel.v45Curated,
        steps: 9,
        scale: 2,
        furryMode: true,
        width: 640,
      );
      await guest.savePreset('Guest preset');
      await guest.saveCharacterPreset(
        CharacterPreset(id: 'g', name: 'Guest', prompt: 'x', uc: ''),
      );
      final refs = app.page.read<DirectorRefNotifier>();
      await tester.runAsync(
        () => refs.setReferences([
          DirectorReference(
            id: 'r',
            originalImageBytes: png(1),
            processedBase64: 'cmVm',
          ),
        ]),
      );
      refs.updateStrength('r', 0.9);
      refs.updateFidelity('r', 0.1);
      await prefs.setFocusedInpaint(false);
      await prefs.setFocusedInpaintContext(32);
      await AdvancedSettingsPanel.deleteCustomResolution(prefs, 0);
      await AdvancedSettingsPanel.saveCustomResolution(
        prefs,
        ResolutionOption('GUEST', 512, 512, isCustom: true),
      );
      // They do work for the guest.
      expect(prefs.focusedInpaint, isFalse);
      expect(prefs.focusedInpaintContext, 32);
      expect(prefs.customResolutions, contains('GUEST'));
      expect(prefs.customResolutions, isNot(contains('MINE')));
      await app.settle(tester);

      await app.guestMode(tester, false);
      await tester.pump(const Duration(seconds: 6));
      await app.settle(tester);
      expect(all(), before);
      expect(prefs.focusedInpaint, isTrue);
      expect(prefs.focusedInpaintContext, 128);
      expect(prefs.customResolutions, contains('MINE'));
      expect(app.gen.state.model, NaiModel.v5Full);
      expect(app.gen.state.steps, 21);
      expect(app.gen.state.width, isNot(640));
      await app.close(tester);
    });

    testWidgets('on the Settings page reaches the user\'s side', (
      tester,
    ) async {
      final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
      await app.start(tester);
      final before = app.gen.state.autoSaveImages;
      await app.guestMode(tester, true);
      await app.page.read<GenerationNotifier>().toggleAutoSave(!before);
      await app.guestMode(tester, false);
      expect(app.gen.state.autoSaveImages, !before);
      expect(app.prefs.autoSaveImages, !before);
      await app.close(tester);
    });
  });

  group('nothing private is left on screen', () {
    /// Fills everything the app keeps with text saying "private".
    Future<GuestApp> filled(WidgetTester tester, {bool startOn = false}) async {
      final app = GuestApp(
        GuestApp.tempDir(),
        await GuestApp.newPrefs({if (startOn) 'demo_mode_active': true}),
      );
      Directory(app.paths.wildcardDir).createSync(recursive: true);
      File(
        '${app.paths.wildcardDir}/private_wild.txt',
      ).writeAsStringSync('private line');
      await tester.runAsync(
        () => PresetStorage.savePresets(app.paths.presetsFilePath, [
          GenerationPreset(
            name: 'Private preset',
            prompt: 'private',
            negativePrompt: 'private',
            width: 832,
            height: 1216,
            scale: 5,
            steps: 20,
            sampler: 'k_euler',
            smea: false,
            smeaDyn: false,
            decrisper: false,
          ),
        ]),
      );
      app.slideshow
        ..addConfig(
          const SlideshowConfig(
            id: 's1',
            name: 'Private slideshow',
            sourceType: ImageSourceType.custom,
            customImageBasenames: ['private_b.png'],
          ),
        )
        ..setDefaultConfigId('s1');
      await app.start(
        tester,
        home: _mainScreen,
        images: ['a.png', 'private_b.png'],
      );
      app.gallery.addToDemoSafe([
        app.gallery.items.firstWhere((i) => i.basename == 'a.png'),
      ]);
      app.gallery.createAlbum('Private diary');
      app.gallery.addToAlbumByBasename(
        app.gallery.albums[0].id,
        'private_b.png',
      );
      await app.prefs.setDefaultSaveAlbumId(app.gallery.albums[0].id);
      app.gen.promptController.text = 'private prompt';
      app.gen.negativePromptController.text = 'private negative';
      app.gen.addCharacter(name: 'Private', prompt: 'private girl', uc: '');
      app.gen.setGeneratedImage(png(1));
      app.textGen.setInput('private story');
      app.cascade
        ..setActiveCascade(
          PromptCascade(
            name: 'Private cascade',
            characterCount: 0,
            beats: [
              CascadeBeat(characterSlots: [], environmentTags: 'private scene'),
            ],
          ),
        )
        ..saveActiveToLibrary()
        ..exitCascadeMode();
      await tester.runAsync(() async {
        await app.img2img.loadSourceImage(
          png(1),
          prompt: 'private i2i',
          negativePrompt: 'private',
        );
        await app.enhance.setSourceImage(png(1));
        await app.directorTools.setSourceImage(png(1));
      });
      app.enhance.setPrompt('private enhance');
      app.directorTools.setPrompt('private mood');
      await app.settle(tester);
      return app;
    }

    const tools = [
      'wildcards', 'tag_library', 'presets', 'styles', 'director_ref',
      'characters', 'cascade', 'img2img', 'director_tools', 'enhance',
      'slideshow', 'ml_models', 'text_gen', 'packs', 'theme', 'settings', //
    ];

    Iterable<String> private() =>
        _texts().where((t) => t.toLowerCase().contains('private'));

    testWidgets('on the main screen and in every tool', (tester) async {
      final app = await filled(tester);
      final seen = <String>{};
      Future<void> visit(String id) async {
        unawaited(
          Navigator.push(
            app.page,
            MaterialPageRoute<void>(
              builder: (_) => ToolsHubScreen(initialToolId: id),
            ),
          ),
        );
        await app.settle(tester);
      }

      expect(private(), isNotEmpty);
      for (final id in tools) {
        await visit(id);
        if (private().isNotEmpty) seen.add(id);
        Navigator.of(app.page).pop();
        await app.settle(tester);
      }
      // The check itself works: these do show private text without the mode.
      expect(
        seen,
        containsAll(['wildcards', 'presets', 'cascade', 'slideshow']),
      );

      final enhancePrompt = app.enhance.prompt;
      await app.guestMode(tester, true);
      expect(private(), isEmpty);
      for (final id in tools) {
        await visit(id);
        expect(private(), isEmpty, reason: id);
        Navigator.of(app.page).pop();
        await app.settle(tester);
      }
      await app.guestMode(tester, false);
      expect(app.gen.promptController.text, 'private prompt');
      expect(app.enhance.prompt, enhancePrompt);
      expect(app.textGen.input, 'private story');
      expect(app.slideshow.configs.single.name, 'Private slideshow');
      await app.close(tester);
    });

    testWidgets('and Undo brings nothing back', (tester) async {
      final app = await filled(tester);
      final field = find.byWidgetPredicate(
        (w) =>
            w is EditableText &&
            identical(w.controller, app.gen.promptController),
      );
      await tester.showKeyboard(field);
      await tester.enterText(field, 'private prompt one');
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(field, 'private prompt two');
      await tester.pump(const Duration(seconds: 1));
      await app.guestMode(tester, true);
      final guest = app.page.read<GenerationNotifier>();
      final guestField = find.byWidgetPredicate(
        (w) =>
            w is EditableText &&
            identical(w.controller, guest.promptController),
      );
      await tester.showKeyboard(guestField);
      await tester.enterText(guestField, 'x');
      await tester.pump(const Duration(seconds: 1));
      final context = tester.state<EditableTextState>(guestField).context;
      for (var i = 0; i < 6; i++) {
        Actions.maybeInvoke(
          context,
          const UndoTextIntent(SelectionChangedCause.keyboard),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(guest.promptController.text, isNot(contains('private')));
      }
      expect(private(), isEmpty);
      await app.close(tester);
    });

    testWidgets('dialogs and sheets below are closed, and answered', (
      tester,
    ) async {
      final app = await filled(tester);
      final answers = <String>[];
      unawaited(
        showDialog<void>(
          context: app.page,
          builder: (_) => const AlertDialog(content: Text('private question')),
        ),
      );
      await app.settle(tester);
      unawaited(
        showModalBottomSheet<bool>(
          context: app.page,
          builder: (_) => const Text('private sheet'),
        ).then((v) => answers.add('sheet $v')),
      );
      await app.settle(tester);
      unawaited(
        Navigator.push(
          app.page,
          MaterialPageRoute<void>(
            builder: (_) => const ToolsHubScreen(initialToolId: 'settings'),
          ),
        ),
      );
      await app.settle(tester);
      await app.guestMode(tester, true);
      expect(answers, ['sheet null']);
      Navigator.of(app.page).pop();
      await app.settle(tester);
      expect(private(), isEmpty);
      expect(Navigator.of(app.page).canPop(), isFalse);
      expect(tester.takeException(), isNull);
      await app.close(tester);
    });
  });

  testWidgets('a guest cannot delete the user\'s slideshows', (tester) async {
    final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
    app.slideshow.addConfig(const SlideshowConfig(id: 's', name: 'Shown'));
    await app.start(tester, home: const SlideshowLauncher(), images: ['a.png']);
    app.gallery.addToDemoSafe(app.gallery.items);
    await app.settle(tester);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    await app.guestMode(tester, true);
    expect(find.text('SHOWN'), findsWidgets);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    await app.guestMode(tester, false);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('a slideshow a guest makes stays listed while it is edited', (
    tester,
  ) async {
    final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
    await app.start(tester, home: const SlideshowLauncher());
    await app.guestMode(tester, true);
    await tester.tap(find.byIcon(Icons.add));
    await app.settle(tester);
    expect(find.text('SLIDESHOW 1'), findsOneWidget);
    app.slideshow.updateConfig(
      app.slideshow.activeConfig!.copyWith(sourceType: ImageSourceType.album),
    );
    await app.settle(tester);
    expect(find.text('SLIDESHOW 1'), findsOneWidget);
    expect(find.text('Slideshow 1'), findsOneWidget);
    await app.close(tester);
  });

  group('importing an image made with the tags', () {
    final service = MetadataImportService();
    Map<String, dynamic> made({required bool style, String negative = 'hat'}) =>
        {
          'prompt':
              '${style ? 'unsafe, ink, ' : ''}safe, calm, '
              '${style ? 'lighthouse, soft' : 'lighthouse'}',
          'uc':
              '${negative.isEmpty ? 'rude' : 'rude, $negative'}'
              '${style ? ', blurry' : ''}',
          'original_prompt': 'lighthouse',
          'original_negative_prompt': negative,
          'v4_negative_prompt': {
            'caption': {'base_caption': 'rude'},
          },
          guestTagsKey: true,
          guestTaggedPromptKey: 'safe, calm, lighthouse',
          guestTaggedNegativeKey: negative.isEmpty ? 'rude' : 'rude, $negative',
          if (style) 'active_style_names': ['Ink'],
        };

    ({String prompt, String negative}) imported(
      Map<String, dynamic> settings, {
      required bool smart,
    }) {
      final result = service.resultFrom(
        {'Comment': jsonEncode(settings)},
        png(1),
        smartStyleImport: smart,
      );
      return (prompt: result.prompt, negative: result.negativePrompt);
    }

    test('never brings the tags along', () {
      for (final smart in [true, false]) {
        expect(imported(made(style: false), smart: smart), (
          prompt: 'lighthouse',
          negative: 'hat',
        ));
        expect(imported(made(style: false, negative: ''), smart: smart), (
          prompt: 'lighthouse',
          negative: '',
        ));
      }
      expect(imported(made(style: true), smart: true), (
        prompt: 'lighthouse',
        negative: 'hat',
      ));
      // Without smart import a style's text comes along, as always.
      expect(imported(made(style: true), smart: false), (
        prompt: 'unsafe, ink, lighthouse, soft',
        negative: 'hat, blurry',
      ));
    });

    test('without the tags nothing changes', () {
      final settings = made(style: true)
        ..remove(guestTagsKey)
        ..remove(guestTaggedPromptKey)
        ..remove(guestTaggedNegativeKey);
      expect(imported(settings, smart: false), (
        prompt: 'unsafe, ink, safe, calm, lighthouse, soft',
        negative: 'rude, hat, blurry',
      ));
    });
  });

  group('the saved session', () {
    File session(GuestApp app) => File(
      '${File(app.paths.presetsFilePath).parent.path}'
      '/session_snapshot.json',
    );

    testWidgets('is written at once when the mode goes on', (tester) async {
      final dir = GuestApp.tempDir();
      final prefs = await GuestApp.newPrefs();
      await prefs.setRememberSession(true);
      final app = GuestApp(dir, prefs);
      await app.start(tester);
      app.gen.promptController.text = 'private prompt';
      app.gen.updateSettings(steps: 21);
      app.gallery.demoMode = true;
      // Less than the usual five seconds, then the app is killed.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(
        (jsonDecode(session(app).readAsStringSync()) as Map)['prompt'],
        'private prompt',
      );
      await app.close(tester);
    });

    testWidgets('missing or damaged: the app starts, and can be left', (
      tester,
    ) async {
      for (final content in [null, '{"prompt": "private pro']) {
        final dir = GuestApp.tempDir();
        final prefs = await GuestApp.newPrefs({'demo_mode_active': true});
        await prefs.setRememberSession(true);
        final app = GuestApp(dir, prefs);
        session(app).parent.createSync(recursive: true);
        if (content != null) session(app).writeAsStringSync(content);
        await app.start(tester);
        expect(app.page.read<GenerationNotifier>().isGuestWorkspace, isTrue);
        await app.guestMode(tester, false);
        expect(app.page.read<GenerationNotifier>(), same(app.gen));
        expect(tester.takeException(), isNull);
        await app.close(tester);
      }
    });

    testWidgets('switching twice quickly loses nothing', (tester) async {
      final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
      await app.start(tester);
      app.gen.promptController.text = 'private prompt';
      for (final on in [true, true, false, true, false, false]) {
        app.gallery.demoMode = on;
      }
      await app.settle(tester);
      expect(app.page.read<GenerationNotifier>(), same(app.gen));
      expect(app.gen.promptController.text, 'private prompt');
      await app.close(tester);
    });
  });

  testWidgets('the API key and service reach a guest at start-up', (
    tester,
  ) async {
    final app = GuestApp(
      GuestApp.tempDir(),
      await GuestApp.newPrefs({'demo_mode_active': true}),
    );
    await app.prefs.setApiKey('pst-key');
    // Not waited for: the mode is on before the key has loaded.
    await app.start(tester, waitForSettings: false);
    final guest = app.page.read<GenerationNotifier>();
    expect(guest.state.apiKey, isEmpty);
    await tester.runAsync(() => app.gen.ready);
    await app.settle(tester);
    expect(guest.state.apiKey, 'pst-key');
    expect(guest.service, same(app.service));
    await tester.runAsync(
      () => app.page.read<EnhanceNotifier>().setSourceImage(png(1)),
    );
    unawaited(app.page.read<EnhanceNotifier>().enhance());
    await _until(app, tester, () => app.service.requests.length == 1);
    app.service.answer(png(2));
    await app.close(tester);
  });

  group('PIN', () {
    const channel = MethodChannel('plugins.flutter.io/local_auth');

    Future<GuestApp> withPin(WidgetTester tester) async {
      resetGuestPinAttempts();
      final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
      await app.prefs.setPinSalt('salt');
      await app.prefs.setPinHash(hashPin('salt', '1234'));
      await app.prefs.setPinHashVersion(1);
      await app.prefs.setPinEnabled(true);
      await app.start(tester);
      await app.guestMode(tester, true);
      return app;
    }

    testWidgets('removed while the mode is on: it can still be left', (
      tester,
    ) async {
      final app = await withPin(tester);
      await app.prefs.setPinEnabled(false);
      await app.prefs.setPinHash('');
      expect(await confirmOwner(app.page), isTrue);
      await app.close(tester);
    });

    testWidgets('failing biometrics leave the PIN to use', (tester) async {
      final app = await withPin(tester);
      await app.prefs.setPinBiometricEnabled(true);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(code: 'broken'),
      );
      final answer = confirmOwner(app.page);
      await app.settle(tester);
      expect(tester.takeException(), isNull);
      for (final digit in '1234'.split('')) {
        await tester.tap(find.text(digit));
        await tester.pump();
      }
      await tester.tap(find.text('UNLOCK'));
      await app.settle(tester);
      expect(await answer, isTrue);
      await app.close(tester);
    });
  });
}
