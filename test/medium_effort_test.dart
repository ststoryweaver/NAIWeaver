import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/nai_cost_estimator.dart';
import 'package:naiweaver/core/services/nai_request_builder.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/presets.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/core/utils/image_utils.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';
import 'package:naiweaver/features/director_ref/providers/director_ref_notifier.dart';
import 'package:naiweaver/features/generation/models/nai_character.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/generation/services/metadata_import_service.dart';
import 'package:naiweaver/features/generation/services/session_snapshot_service.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

const _medium = NaiModel.v5FullMedium;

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

/// Answers generate-image locally with a one-image ZIP; no network.
class _LocalAnswer extends Interceptor {
  Map<String, dynamic>? body;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    body = options.data as Map<String, dynamic>;
    final png = _png();
    final zip = ZipEncoder().encode(
      Archive()..addFile(ArchiveFile('image_0.png', png.length, png)),
    );
    handler.resolve(
      Response(
        requestOptions: options,
        statusCode: 200,
        data: Uint8List.fromList(zip),
      ),
    );
  }
}

Uint8List _png([Map<String, String>? text]) => Uint8List.fromList(
  img.encodePng(img.Image(width: 4, height: 4)..textData = text),
);

NaiCharacter _character() => NaiCharacter(
  prompt: 'girl, red coat',
  uc: 'scarf',
  center: NaiCoordinate(x: 0.3, y: 0.5),
);

Map<String, dynamic> _body({
  String action = 'generate',
  String prompt = 'lighthouse',
  bool transparent = false,
  bool upscaledEnhance = false,
}) => buildNaiGenerateBody(
  model: _medium,
  prompt: prompt,
  width: 832,
  height: 1216,
  seed: 42,
  steps: 31,
  scale: 6.5,
  sampler: 'k_dpmpp_2m',
  negativePrompt: 'demo prefix, lowres, hat, style negative',
  cfgRescale: 0.4,
  characters: [_character()],
  action: action,
  sourceImageBase64: action == 'generate' ? null : 'c291cmNl',
  maskBase64: action == 'infill' ? 'bWFzaw==' : null,
  img2imgStrength: action == 'generate' ? null : 0.6,
  upscaledEnhance: upscaledEnhance,
  directorRefImages: const ['cmVm'],
  directorRefDescriptions: const [
    {'caption': 'character'},
  ],
  directorRefStrengths: const [0.8],
  directorRefSecondaryStrengths: const [0],
  directorRefInfoExtracted: const [1],
  transparentBackground: transparent,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('model', () {
    test('ids, inpaint id and Source hashes parse to Medium', () {
      expect(_medium.id, 'nai-diffusion-5-full-medium');
      for (final raw in [
        'nai-diffusion-5-full-medium',
        'nai-diffusion-5-full-medium-inpainting',
        'NovelAI Diffusion V5 93F4BD30',
        'NovelAI Diffusion V5 70AB5786',
      ]) {
        expect(NaiModel.tryParse(raw), _medium, reason: raw);
      }
      expect(
        NaiModel.tryParse('nai-diffusion-5-full-inpainting'),
        NaiModel.v5Full,
      );
      expect(
        NaiModel.tryParse('NovelAI Diffusion V5 ABCDEF01'),
        NaiModel.v5Full,
      );
    });

    test('pickers show it as V5 Full with an effort, not a fifth model', () {
      expect(NaiModel.pickable, hasLength(4));
      expect(NaiModel.pickable, isNot(contains(_medium)));
      expect(_medium.pickerModel, NaiModel.v5Full);
      expect(NaiModel.values.where((m) => m.hasEffort), [
        NaiModel.v5Full,
        _medium,
      ]);
    });
  });

  group('request body', () {
    for (final action in ['generate', 'img2img', 'infill']) {
      test('$action sends the fixed settings, not the user\'s', () {
        final body = _body(
          action: action,
          upscaledEnhance: action == 'img2img',
        );
        final params = body['parameters'] as Map<String, dynamic>;
        final heavy = 'nsfw, ${NaiModel.ucHeavy}';
        expect(
          body['model'],
          action == 'infill'
              ? 'nai-diffusion-5-full-medium-inpainting'
              : 'nai-diffusion-5-full-medium',
        );
        expect(params['steps'], 14);
        expect(params['sampler'], 'k_euler_ancestral');
        expect(params['scale'], 6.5);
        expect(params['tag_hint_uc_preset'], 2);
        expect(params.containsKey('cfg_rescale'), isFalse);
        final caption = params['v4_negative_prompt']['caption'] as Map;
        expect(caption['base_caption'], heavy);
        expect((caption['char_captions'] as List).single['char_caption'], '');
        final sent = jsonEncode(body);
        for (final own in ['hat', 'demo prefix', 'style negative', 'scarf']) {
          expect(sent, isNot(contains(own)));
        }
        expect(
          params.keys.where((k) => k.startsWith('director_reference')),
          isEmpty,
          reason: 'see NaiCaps.mediumPreciseReference',
        );
      });
    }

    test('nsfw leads the preset only when the prompt does not mention it', () {
      final params = _body(prompt: 'lighthouse, NSFW')['parameters'] as Map;
      expect(
        params['v4_negative_prompt']['caption']['base_caption'],
        NaiModel.ucHeavy,
      );
    });

    test('transparency still works', () {
      final params = _body(transparent: true)['parameters'] as Map;
      expect(params['straight_alpha'], isTrue);
      expect(params['steps'], 14);
    });
  });

  group('cost', () {
    NaiImageCostEstimate cost({
      bool isOpus = false,
      double strength = 1,
      int references = 0,
    }) => estimateNaiImageCost(
      width: 832,
      height: 1216,
      steps: 14,
      smea: false,
      smeaDyn: false,
      isOpus: isOpus,
      mediumEffort: true,
      strengthFactor: strength,
      directorReferenceCount: references,
    );

    test('Medium price at the default size', () {
      expect(cost().totalAnlas, 15);
      expect(cost(strength: 0.5).totalAnlas, lessThan(15));
      expect(cost(isOpus: true).totalAnlas, 0);
    });

    test('the badge goes by the 14 steps sent, not the user\'s 40', () {
      NaiCostKind kind(NaiModel model) => estimateCostKind(
        model: model,
        width: 832,
        height: 1216,
        steps: 40,
        subscription: const NaiSubscription(
          tier: 3,
          active: true,
          anlas: 10,
          usage: NaiUsage(percent: 50, isNegative: false, secondsPerPercent: 1),
        ),
      );
      expect(kind(NaiModel.v5Full), NaiCostKind.anlas);
      expect(kind(_medium), NaiCostKind.allowance);
    });
  });

  group('round trips', () {
    test('preferences and settings backup', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(
        await SharedPreferences.getInstance(),
        const FlutterSecureStorage(),
      );
      expect(prefs.naiModel, NaiModel.v45Full, reason: 'nobody is migrated');
      await prefs.setNaiModel(_medium);
      expect(prefs.naiModel, _medium);
      expect(prefs.exportableSettings()['nai_model'], _medium.id);
    });

    test('session snapshot', () {
      final json = SessionSnapshot(
        prompt: 'p',
        negativePrompt: 'n',
        seed: '1',
        width: 832,
        height: 1216,
        scale: 7,
        steps: 31,
        sampler: 'k_dpmpp_2m',
        smea: false,
        smeaDyn: false,
        decrisper: false,
        randomizeSeed: true,
        autoPositioning: false,
        activeStyleNames: const [],
        isStyleEnabled: true,
        furryMode: false,
        model: _medium,
        transparentBackground: false,
        characters: const [],
        interactions: const [],
        directorReferences: const [],
        vibeTransfers: const [],
      ).toJson();
      final back = SessionSnapshot.fromJson(json);
      expect(back.model, _medium);
      expect(back.steps, 31);
      expect(back.sampler, 'k_dpmpp_2m');
    });

    test('preset', () {
      final back = GenerationPreset.fromJson(
        GenerationPreset(
          name: 'n',
          prompt: 'p',
          negativePrompt: 'hat',
          width: 832,
          height: 1216,
          scale: 7,
          steps: 31,
          sampler: 'k_dpmpp_2m',
          smea: false,
          smeaDyn: false,
          decrisper: false,
          model: _medium.id,
        ).toJson(),
      );
      expect(NaiModel.tryParse(back.model), _medium);
      expect(back.steps, 31);
      expect(back.negativePrompt, 'hat');
    });
  });

  group('metadata', () {
    late Directory tmp;
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('medium_meta_');
    });
    tearDown(() => tmp.delete(recursive: true));

    Future<MetadataImportResult> import(Uint8List bytes) async {
      final file = File(p.join(tmp.path, 'x.png'));
      await file.writeAsBytes(bytes);
      return MetadataImportService().parseImageMetadata(
        file,
        smartStyleImport: false,
      );
    }

    test('records what was sent, and imports the user\'s own back', () async {
      final answer = _LocalAnswer();
      final service = NovelAIService(
        'test-token',
        dio: Dio()..interceptors.add(answer),
      );
      final result = await service.generateImage(
        prompt: 'lighthouse',
        width: 832,
        height: 1216,
        seed: 1,
        steps: 31,
        sampler: 'k_dpmpp_2m',
        negativePrompt: 'hat',
        characters: [_character()],
        model: _medium,
      );
      expect(result.metadata['model'], _medium.id);
      expect(result.metadata['steps'], 14);
      expect(result.metadata['sampler'], 'k_euler_ancestral');
      expect(result.metadata['uc'], 'nsfw, ${NaiModel.ucHeavy}');
      // The user's own negatives are only noted locally, never sent.
      expect(jsonEncode(answer.body), isNot(contains('unsent_')));

      final back = await import(
        injectMetadata({'bytes': _png(), 'metadata': result.metadata}),
      );
      expect(NaiModel.tryParse(back.model), _medium);
      expect(back.negativePrompt, 'hat');
      expect(back.characters.single.uc, 'scarf');
      expect(back.steps, isNull);
      expect(back.sampler, isNull);
    });

    test('an image from NovelAI\'s site is known by its Source hash', () async {
      Future<MetadataImportResult> site(String source) => import(
        _png({
          'Source': source,
          'Comment': jsonEncode({
            'prompt': 'lighthouse',
            'uc': 'nsfw, ${NaiModel.ucHeavy}',
            'steps': 14,
            'sampler': 'k_euler_ancestral',
            'scale': 6,
          }),
        }),
      );
      final medium = await site('NovelAI Diffusion V5 93F4BD30');
      expect(NaiModel.tryParse(medium.model), _medium);
      expect(medium.steps, isNull);
      expect(medium.negativePrompt, isEmpty);
      expect(medium.scale, 6);

      final other = await site('NovelAI Diffusion V5 ABCDEF01');
      expect(other.model, isNull);
      expect(other.steps, 14);
    });
  });

  test('Medium leaves the user\'s settings alone and High has them', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp('medium_state_');
    addTearDown(() => directory.delete(recursive: true));
    final service = _OpusService();
    final notifier = GenerationNotifier(
      preferences: PreferencesService(
        await SharedPreferences.getInstance(),
        const FlutterSecureStorage(),
      ),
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
    addTearDown(refs.dispose);
    notifier.updateDirectorRefNotifier(refs);

    notifier.updateSettings(model: NaiModel.v5Full);
    notifier.updateSettings(
      steps: 26,
      scale: 9,
      sampler: 'k_dpmpp_2m',
      cfgRescale: 0.3,
    );
    notifier.negativePromptController.text = 'hat';
    await refs.setReferences([
      DirectorReference(
        id: 'r',
        originalImageBytes: Uint8List(0),
        processedBase64: 'P',
        processedV5Base64: 'P5',
        type: DirectorReferenceType.character,
      ),
    ]);
    expect(notifier.costKind, NaiCostKind.anlas);

    notifier.updateSettings(model: _medium);
    expect(
      notifier.costKind,
      NaiCostKind.allowance,
      reason: 'an unsent reference costs nothing',
    );
    notifier.applyModelDefaults();
    notifier.applyImportedMetadata(
      MetadataImportResult(
        prompt: 'x',
        negativePrompt: '',
        imageBytes: Uint8List(0),
        model: _medium.id,
      ),
      ImportCategory.values.toSet(),
    );

    notifier.updateSettings(model: NaiModel.v5Full);
    expect(notifier.state.steps, 26);
    expect(notifier.state.sampler, 'k_dpmpp_2m');
    expect(notifier.state.cfgRescale, 0.3);
    expect(notifier.state.scale, NaiModel.v5Full.defaults.scale);
    expect(notifier.negativePromptController.text, 'hat');
    expect(refs.references, hasLength(1));
    expect(notifier.costKind, NaiCostKind.anlas);
  });
}
