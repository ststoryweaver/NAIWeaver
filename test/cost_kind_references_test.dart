import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';
import 'package:naiweaver/features/director_ref/providers/director_ref_notifier.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/vibe_transfer/models/vibe_transfer.dart';
import 'package:naiweaver/features/vibe_transfer/providers/vibe_transfer_notifier.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

/// An Opus account with half its V5 allowance left; never touches the network.
class _OpusService implements NovelAIService {
  final ready = Completer<void>();

  @override
  Future<NaiSubscription?> getSubscription() async {
    if (!ready.isCompleted) ready.complete();
    return const NaiSubscription(
      tier: 3,
      active: true,
      anlas: 1000,
      usage: NaiUsage(percent: 50, isNegative: false, secondsPerPercent: 7888),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the cost chip counts the references and vibes generate would send',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = PreferencesService(
        await SharedPreferences.getInstance(),
        const FlutterSecureStorage(),
      );
      final directory = await Directory.systemTemp.createTemp(
        'naiweaver_cost_',
      );
      addTearDown(() async {
        expect(p.basename(directory.path), startsWith('naiweaver_cost_'));
        await directory.delete(recursive: true);
      });

      final service = _OpusService();
      final notifier = GenerationNotifier(
        preferences: prefs,
        tagService: TagService(filePath: p.join(directory.path, 'tags.json')),
        wildcardService: WildcardService(
          wildcardDir: p.join(directory.path, 'wildcards'),
        ),
        outputDir: p.join(directory.path, 'output'),
        presetsFilePath: p.join(directory.path, 'presets.json'),
        stylesFilePath: p.join(directory.path, 'styles.json'),
        serviceFactory: (_) => service,
      );
      addTearDown(notifier.dispose);
      await service.ready.future;
      await notifier.fetchAnlas();

      final refs = DirectorRefNotifier();
      final vibes = VibeTransferNotifier();
      addTearDown(refs.dispose);
      addTearDown(vibes.dispose);
      notifier.updateDirectorRefNotifier(refs);
      notifier.updateVibeTransferNotifier(vibes);
      notifier.updateSettings(model: NaiModel.v45Full);
      expect(notifier.costKind, NaiCostKind.free);

      VibeTransfer vibe(String id, {bool enabled = true}) => VibeTransfer(
        id: id,
        originalImageBytes: Uint8List(0),
        processedPreview: Uint8List(0),
        vibeVectorBase64: 'V',
        enabled: enabled,
      );
      vibes.setVibes([
        for (var i = 0; i < 4; i++) vibe('v$i'),
        vibe('off', enabled: false),
      ]);
      expect(
        notifier.costKind,
        NaiCostKind.free,
        reason: 'four vibes are free',
      );
      vibes.setVibes([for (var i = 0; i < 5; i++) vibe('v$i')]);
      expect(notifier.costKind, NaiCostKind.anlas);
      // V5 never sends vibes, so they do not count there.
      notifier.updateSettings(model: NaiModel.v5Full);
      expect(notifier.costKind, NaiCostKind.allowance);
      vibes.clearAll();

      DirectorReference ref(
        DirectorReferenceType type, {
        bool enabled = true,
      }) => DirectorReference(
        id: 'r_${type.name}_$enabled',
        originalImageBytes: Uint8List(0),
        processedBase64: 'P',
        processedV5Base64: 'P5',
        type: type,
        enabled: enabled,
      );
      await refs.setReferences([
        ref(DirectorReferenceType.character, enabled: false),
      ]);
      expect(
        notifier.costKind,
        NaiCostKind.allowance,
        reason: 'a disabled reference is not sent',
      );
      await refs.setReferences([ref(DirectorReferenceType.character)]);
      expect(notifier.costKind, NaiCostKind.anlas);
      notifier.updateSettings(model: NaiModel.v45Full);
      expect(notifier.costKind, NaiCostKind.anlas);
      // An Outfit reference is V5-only: V4.5 does not send it, so it is free.
      await refs.setReferences([ref(DirectorReferenceType.outfit)]);
      expect(notifier.costKind, NaiCostKind.free);
    },
  );
}
