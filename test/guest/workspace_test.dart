import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/providers/reference_library_notifier.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/utils/fixed_settings_metadata.dart';
import 'package:naiweaver/core/utils/tag_suggestion_helper.dart';
import 'package:naiweaver/core/widgets/tag_suggestion_overlay.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';
import 'package:naiweaver/features/director_ref/providers/director_ref_notifier.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/text_gen/providers/text_gen_notifier.dart';
import 'package:naiweaver/features/tools/canvas/providers/canvas_notifier.dart';
import 'package:naiweaver/features/tools/cascade/models/prompt_cascade.dart';
import 'package:naiweaver/features/tools/cascade/providers/cascade_notifier.dart';
import 'package:naiweaver/features/tools/director_tools/providers/director_tools_notifier.dart';
import 'package:naiweaver/features/tools/enhance/providers/enhance_notifier.dart';
import 'package:naiweaver/features/tools/img2img/providers/img2img_notifier.dart';
import 'package:naiweaver/features/vibe_transfer/providers/vibe_transfer_notifier.dart';
import 'package:provider/provider.dart';

import 'support.dart';

DirectorReference _reference(String id) => DirectorReference(
      id: id,
      originalImageBytes: png(200),
      processedBase64: 'cmVm',
    );

void main() {
  testWidgets('everything is put away, and comes back exactly', (tester) async {
    final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
    await app.start(tester);
    final image = png(1);
    app.gen.promptController.text = 'private prompt';
    app.gen.negativePromptController.text = 'private negative';
    app.gen.addCharacter(name: 'Private', prompt: 'private character', uc: '');
    app.gen.setGeneratedImage(image);
    await tester.runAsync(
        () => app.directorRef.setReferences([_reference('r')]));
    app.cascade.setActiveCascade(
        PromptCascade(name: 'Private story', characterCount: 0, beats: const []));
    app.cascade.saveActiveToLibrary();
    await tester.runAsync(() => app.img2img.loadSourceImage(image));
    await tester.runAsync(() => app.enhance.setSourceImage(image));
    await tester.runAsync(() => app.directorTools.setSourceImage(image));
    app.enhance.setPrompt('private enhance');
    await app.settle(tester);
    final session = app.img2img.session;
    expect(session, isNotNull);

    await app.guestMode(tester, true);
    final gen = app.page.read<GenerationNotifier>();
    expect(gen, isNot(same(app.gen)));
    expect(gen.promptController.text, isEmpty);
    expect(gen.negativePromptController.text, isEmpty);
    expect(gen.state.characters, isEmpty);
    expect(gen.state.generatedImage, isNull);
    expect(gen.state.presets, isEmpty);
    expect(app.page.read<DirectorRefNotifier>().references, isEmpty);
    expect(app.page.read<VibeTransferNotifier>().vibes, isEmpty);
    expect(app.page.read<Img2ImgNotifier>().session, isNull);
    expect(app.page.read<EnhanceNotifier>().hasSource, isFalse);
    expect(app.page.read<EnhanceNotifier>().prompt, isEmpty);
    expect(app.page.read<DirectorToolsNotifier>().sourceImageBytes, isNull);
    expect(app.page.read<CascadeNotifier>().state.activeCascade, isNull);
    expect(app.page.read<CascadeNotifier>().state.savedCascades, isEmpty);
    expect(app.page.read<CanvasNotifier>(), isNot(same(app.canvas)));
    expect(app.page.read<TextGenNotifier>(), isNot(same(app.textGen)));
    expect(app.page.read<ReferenceLibraryNotifier>(),
        isNot(same(app.references)));

    // What the guest does...
    gen.promptController.text = 'guest prompt';
    gen.addCharacter(name: 'Guest', prompt: 'guest character', uc: '');
    gen.setGeneratedImage(png(9));
    app.page.read<CascadeNotifier>()
      ..setActiveCascade(
          PromptCascade(name: 'Guest story', characterCount: 0, beats: const []))
      ..saveActiveToLibrary();
    await app.settle(tester);

    // ...does not reach the user.
    await app.guestMode(tester, false);
    expect(app.page.read<GenerationNotifier>(), same(app.gen));
    expect(app.gen.promptController.text, 'private prompt');
    expect(app.gen.negativePromptController.text, 'private negative');
    expect(app.gen.state.characters.single.prompt, 'private character');
    expect(app.gen.state.generatedImage, same(image));
    expect(app.page.read<DirectorRefNotifier>().references.single.id, 'r');
    expect(app.page.read<Img2ImgNotifier>().session, same(session));
    expect(app.page.read<EnhanceNotifier>().prompt, 'private enhance');
    expect(app.page.read<DirectorToolsNotifier>().sourceImageBytes, image);
    expect(app.page.read<CascadeNotifier>().state.activeCascade!.name,
        'Private story');
    final reloaded = CascadeNotifier(prefs: app.prefs);
    await app.settle(tester);
    expect(reloaded.state.savedCascades.map((c) => c.name), ['Private story']);
    await app.close(tester);
  });

  testWidgets('a restart with Guest Mode on keeps the session, unseen',
      (tester) async {
    final dir = GuestApp.tempDir();
    final prefs = await GuestApp.newPrefs();
    await prefs.setRememberSession(true);
    final first = GuestApp(dir, prefs);
    await first.start(tester);
    first.gen.promptController.text = 'private prompt';
    first.gen.updateSettings(steps: 21);
    await first.settle(tester);
    await tester.pump(const Duration(seconds: 6));
    await first.settle(tester, rounds: 12);
    await first.guestMode(tester, true);
    first.page.read<GenerationNotifier>().promptController.text = 'guest';
    await first.settle(tester);
    await first.close(tester);
    final file = File('${File(first.paths.presetsFilePath).parent.path}'
        '/session_snapshot.json');
    expect((jsonDecode(file.readAsStringSync()) as Map)['prompt'],
        'private prompt');

    final second = GuestApp(dir, prefs);
    await second.start(tester);
    expect(second.gallery.demoMode, isTrue);
    final guest = second.page.read<GenerationNotifier>();
    expect(guest.isGuestWorkspace, isTrue);
    expect(guest.promptController.text, isEmpty);
    guest.promptController.text = 'guest again';
    guest.updateSettings(steps: 12);
    await tester.pump(const Duration(seconds: 10));
    await second.settle(tester);
    expect(file.readAsStringSync(), isNot(contains('guest again')));
    expect((jsonDecode(file.readAsStringSync()) as Map)['prompt'],
        'private prompt');

    await second.guestMode(tester, false);
    expect(second.page.read<GenerationNotifier>().promptController.text,
        'private prompt');
    await second.close(tester);
  });

  testWidgets('without Remember Session nothing is written', (tester) async {
    final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
    await app.prefs.setRememberSession(false);
    await app.start(tester);
    app.gen.promptController.text = 'private prompt';
    app.gen.updateSettings(steps: 21);
    await app.guestMode(tester, true);
    await tester.pump(const Duration(seconds: 10));
    await app.settle(tester);
    for (final f in app.dir.listSync(recursive: true).whereType<File>()) {
      expect(latin1.decode(f.readAsBytesSync()),
          isNot(contains('private prompt')),
          reason: f.path);
    }
    await app.close(tester);
  });

  testWidgets('an image being made when it turns on ends up with the user',
      (tester) async {
    final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
    await app.prefs.setAutoSaveImages(false);
    await app.start(tester);
    app.gen.promptController.text = 'private prompt';
    final job = app.gen.generate();
    await app.settle(tester);
    expect(app.gen.state.isLoading, isTrue);

    await app.guestMode(tester, true);
    final guest = app.page.read<GenerationNotifier>();
    expect(guest.state.isLoading, isFalse);
    final image = png(5);
    app.service.answer(image);
    await app.settle(tester);
    await job;
    expect(guest.state.generatedImage, isNull);

    await app.guestMode(tester, false);
    expect(app.page.read<GenerationNotifier>().state.generatedImage, image);
    await app.close(tester);
  });

  testWidgets('a guest image still being made when it turns off is saved',
      (tester) async {
    final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
    await app.prefs.setAutoSaveImages(false);
    await app.start(tester);
    final mine = png(1);
    app.gen.setGeneratedImage(mine);
    await app.guestMode(tester, true);
    final guest = app.page.read<GenerationNotifier>();
    guest.promptController.text = 'guest prompt';
    final job = guest.generate();
    final enhance = app.page.read<EnhanceNotifier>();
    await tester.runAsync(() => enhance.setSourceImage(png(3)));
    final enhancing = enhance.enhance();
    await app.settle(tester);
    expect(app.service.requests, hasLength(2));

    await app.guestMode(tester, false);
    app.service.answer(png(5));
    app.service.answer(png(6));
    await app.settle(tester, rounds: 12);
    await job;
    await enhancing;
    expect(app.gen.state.generatedImage, same(mine));
    expect(app.gallery.items, hasLength(2));
    // A new image is never on the Guest List by itself.
    expect(app.gallery.items.where((i) => i.isDemoSafe), isEmpty);
    await app.close(tester);
  });

  testWidgets('an image made with the tags records the prompt without them',
      (tester) async {
    final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
    await app.prefs.setDemoPositivePrefix('calm');
    await app.prefs.setDemoNegativePrefix('rude');
    await app.start(tester);
    await app.guestMode(tester, true);
    final guest = app.page.read<GenerationNotifier>();
    guest.promptController.text = 'lighthouse';
    guest.negativePromptController.text = 'hat';
    final job = guest.generate();
    await app.settle(tester);
    app.service.answer(png(5));
    await app.settle(tester, rounds: 12);
    await job;
    final metadata = guest.lastMetadata!;
    expect(metadata['original_prompt'], 'lighthouse');
    expect(importedNegative({...metadata, 'uc': 'rude, hat'}), 'hat');
    expect(importedNegative({'uc': 'rude, hat'}), 'rude, hat');
    await app.close(tester);
  });

  testWidgets('pages open below the current one are closed', (tester) async {
    final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
    await app.start(tester);
    final nav = Navigator.of(app.page);
    for (final name in ['private image', 'tools', 'settings']) {
      nav.push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: Text(name))));
      await app.settle(tester);
    }
    await app.guestMode(tester, true);
    expect(find.text('settings'), findsOneWidget);
    nav.pop();
    await app.settle(tester);
    expect(find.text('tools', skipOffstage: false), findsNothing);
    expect(find.text('private image', skipOffstage: false), findsNothing);
    expect(nav.canPop(), isFalse);
    await app.close(tester);
  });

  testWidgets('tag suggestions are hidden wherever they would show',
      (tester) async {
    final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
    final tag = DanbooruTag(tag: 'private_tag', count: 1, typeName: 'general');
    await app.start(tester,
        home: TagSuggestionOverlay(suggestions: [tag], onTagSelected: (_) {}));
    expect(find.textContaining('private_tag'), findsOneWidget);
    TagSuggestionResult ask() => TagSuggestionHelper.getSuggestions(
          text: 'artist:',
          selection: const TextSelection.collapsed(offset: 2),
          tagService: app.gen.tagService,
        );
    expect(ask().suggestions, isNotEmpty);
    await app.guestMode(tester, true);
    expect(find.textContaining('private_tag'), findsNothing);
    expect(ask().suggestions, isEmpty);
    await app.guestMode(tester, false);
    expect(find.textContaining('private_tag'), findsOneWidget);
    expect(ask().suggestions, isNotEmpty);
    await app.close(tester);
  });
}
