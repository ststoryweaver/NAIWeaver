import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/l10n/locale_notifier.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/features/gallery/models/gallery_album.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/generation/services/session_snapshot_service.dart';
import 'package:naiweaver/features/tools/cascade/providers/cascade_notifier.dart';
import 'package:naiweaver/features/tools/cascade/services/cascade_preview_store.dart';
import 'package:naiweaver/features/tools/widgets/app_settings.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Service implements NovelAIService {
  @override
  Future<NaiSubscription?> getSubscription() async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Settings-screen stand-in whose session delete finishes on demand.
class _Generation extends ChangeNotifier implements GenerationNotifier {
  final Completer<void> deleted = Completer<void>();
  @override
  GenerationState get state => GenerationState();
  @override
  Future<void> deleteSessionSnapshot() => deleted.future;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Gallery extends ChangeNotifier implements GalleryNotifier {
  @override
  List<GalleryAlbum> get albums => [];
  @override
  bool get demoMode => false;
  @override
  int get demoSafeCount => 0;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SessionSnapshot _snapshot(String prompt) => SessionSnapshot.fromJson({
      'prompt': prompt,
      'negativePrompt': '',
      'seed': '',
      'width': 832,
      'height': 1216,
      'scale': 5,
      'steps': 28,
      'sampler': 'k_euler',
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late PreferencesService prefs;
  late File sessionFile;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = PreferencesService(
        await SharedPreferences.getInstance(), const FlutterSecureStorage());
    tmp = Directory.systemTemp.createTempSync('session_delete_test_');
    sessionFile = File(p.join(tmp.path, 'session_snapshot.json'));
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<GenerationNotifier> startNotifier() async {
    final n = GenerationNotifier(
      preferences: prefs,
      tagService: TagService(filePath: p.join(tmp.path, 'tags.json')),
      wildcardService: WildcardService(wildcardDir: p.join(tmp.path, 'wc')),
      outputDir: p.join(tmp.path, 'out'),
      presetsFilePath: p.join(tmp.path, 'presets.json'),
      stylesFilePath: p.join(tmp.path, 'styles.json'),
      serviceFactory: (_) => _Service(),
    );
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return n;
  }

  const pastDebounce = Duration(milliseconds: 5600);

  test('a scheduled save does not bring a deleted session back, and turning '
      'the option on again saves the current one', () async {
    final n = await startNotifier();
    n.promptController.text = 'before';
    n.notifyListeners();

    await prefs.setRememberSession(false);
    await n.deleteSessionSnapshot();
    await Future<void>.delayed(pastDebounce);
    expect(sessionFile.existsSync(), isFalse);

    await prefs.setRememberSession(true);
    n.promptController.text = 'after';
    n.notifyListeners();
    await Future<void>.delayed(pastDebounce);
    final restored =
        await SessionSnapshotService(sessionFilePath: sessionFile.path)
            .restore();
    expect(restored?.prompt, 'after');
    n.dispose();
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('a scheduled save rechecks the preference when it fires', () async {
    final n = await startNotifier();
    n.notifyListeners();
    // Turned off without a delete, as a settings import does.
    await prefs.setRememberSession(false);
    await Future<void>.delayed(pastDebounce);
    expect(sessionFile.existsSync(), isFalse);
    n.dispose();
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('delete waits for a save already in flight', () async {
    final service = SessionSnapshotService(sessionFilePath: sessionFile.path);
    final saving = service.save(_snapshot('old'));
    await service.delete();
    await saving;
    expect(sessionFile.existsSync(), isFalse);

    await service.save(_snapshot('new'));
    expect((await service.restore())?.prompt, 'new');
  });

  test('a file left behind while the option was off is not restored later',
      () async {
    await SessionSnapshotService(sessionFilePath: sessionFile.path)
        .save(_snapshot('left behind'));
    await prefs.setRememberSession(false);
    final first = await startNotifier();
    first.dispose();

    await prefs.setRememberSession(true);
    final second = await startNotifier();
    expect(second.promptController.text, isEmpty);
    second.dispose();
  });

  testWidgets('the settings switch waits for the delete', (tester) async {
    final gen = _Generation();
    final cascade = CascadeNotifier(
        prefs: prefs, previewStore: MemoryCascadePreviewStore());
    addTearDown(cascade.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<PreferencesService>.value(value: prefs),
        ChangeNotifierProvider(create: (_) => ThemeNotifier(prefs)),
        ChangeNotifierProvider(create: (_) => LocaleNotifier(prefs)),
        ChangeNotifierProvider<CascadeNotifier>.value(value: cascade),
        ChangeNotifierProvider<GenerationNotifier>(create: (_) => gen),
        ChangeNotifierProvider<GalleryNotifier>(create: (_) => _Gallery()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: AppSettings()),
      ),
    ));
    await tester.pumpAndSettle();

    final l = AppLocalizations.of(tester.element(find.byType(AppSettings)));
    final toggle = find.descendant(
      of: find
          .ancestor(
            of: find.text(l.settingsRememberSession.toUpperCase()),
            matching: find.byType(Row),
          )
          .first,
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pump();
    expect(prefs.rememberSession, isFalse);
    expect(tester.widget<Switch>(toggle).value, isTrue,
        reason: 'still deleting');

    gen.deleted.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(toggle).value, isFalse);
  });
}
