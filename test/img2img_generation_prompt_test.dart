import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/features/generation/models/nai_character.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/tools/img2img/models/img2img_session.dart';
import 'package:naiweaver/features/tools/img2img/services/img2img_request_builder.dart';
import 'package:naiweaver/features/vibe_transfer/models/vibe_transfer.dart';
import 'package:naiweaver/features/vibe_transfer/providers/vibe_transfer_notifier.dart';

/// Records the named arguments of the last generateImage call.
class _Service implements NovelAIService {
  final ready = Completer<void>();
  Map<Symbol, dynamic>? lastArgs;

  @override
  Future<NaiSubscription?> getSubscription() async {
    if (!ready.isCompleted) ready.complete();
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #generateImage) {
      lastArgs = invocation.namedArguments;
      return Future<GenerationResult>.value(
        GenerationResult(imageBytes: Uint8List(0), metadata: {}),
      );
    }
    return super.noSuchMethod(invocation);
  }
}

/// Captures the generate-image body and fails every request locally, so no
/// network call is ever made.
class _CaptureBody extends Interceptor {
  Map<String, dynamic>? body;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.path.endsWith('/ai/generate-image')) {
      body = options.data as Map<String, dynamic>;
    }
    handler.reject(DioException(
      requestOptions: options,
      type: DioExceptionType.cancel,
      error: 'captured',
    ));
  }
}

/// The real service (so the real request body is built), with the
/// subscription fetch answered at once: the notifier fires one after every
/// generation without awaiting it, and a slow one would outlive the test.
class _BodyService extends NovelAIService {
  final ready = Completer<void>();
  _BodyService(Dio dio) : super('test-token', dio: dio);

  @override
  Future<NaiSubscription?> getSubscription() async {
    // The first fetch marks the notifier's initial load done.
    if (!ready.isCompleted) ready.complete();
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('img2img / inpaint expand wildcards like txt2img does', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = PreferencesService(
      await SharedPreferences.getInstance(),
      const FlutterSecureStorage(),
    );
    await prefs.setAutoSaveImages(false);
    final directory = await Directory.systemTemp.createTemp(
      'naiweaver_i2i_prompt_',
    );
    addTearDown(() async {
      expect(p.basename(directory.path), startsWith('naiweaver_i2i_prompt_'));
      await directory.delete(recursive: true);
    });
    final wildcards = Directory(p.join(directory.path, 'wildcards'));
    await wildcards.create();
    // Single-line files make the random pick deterministic.
    await File(p.join(wildcards.path, 'hair.txt')).writeAsString('red hair\n');
    await File(p.join(wildcards.path, 'bad.txt')).writeAsString('blurry\n');
    await File(p.join(wildcards.path, 'pose.txt')).writeAsString('sitting\n');

    final service = _Service();
    final notifier = GenerationNotifier(
      preferences: prefs,
      tagService: TagService(filePath: p.join(directory.path, 'tags.json')),
      wildcardService: WildcardService(wildcardDir: wildcards.path),
      outputDir: p.join(directory.path, 'output'),
      presetsFilePath: p.join(directory.path, 'presets.json'),
      stylesFilePath: p.join(directory.path, 'styles.json'),
      serviceFactory: (_) => service,
    );
    addTearDown(notifier.dispose);
    await service.ready.future;

    for (final mask in [null, 'bWFzaw==']) {
      service.lastArgs = null;
      await notifier.generateImg2Img(
        Img2ImgRequest(
          prompt: '1girl, __hair__',
          negativePrompt: 'lowres, __bad__',
          styleNegative: 'style neg __kept__',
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
          characters: [
            NaiCharacter(
              prompt: 'boy, __pose__',
              uc: '__bad__',
              center: NaiCoordinate(x: 0.5, y: 0.5),
            ),
          ],
        ),
      );

      final args = service.lastArgs;
      expect(args, isNotNull, reason: 'mask: $mask');
      expect(args![#action], mask == null ? 'img2img' : 'infill');
      // The Color Correct switch is handed to the service (which only puts
      // it in infill bodies).
      expect(args[#img2imgColorCorrect], isTrue);
      expect(args[#prompt], '1girl, red hair');
      // Style negative is appended after processing, untouched, as on txt2img.
      expect(args[#negativePrompt], 'lowres, blurry, style neg __kept__');
      final characters = args[#characters] as List<NaiCharacter>;
      expect(characters.single.prompt, 'boy, sitting');
      expect(characters.single.uc, 'blurry');
      // Inpaints note the selected model for re-import; img2img's `model`
      // already is it.
      expect(notifier.lastMetadata!['base_model'],
          mask == null ? isNull : notifier.state.model.id);
    }

    // V5 Curated inpaints through V4.5 Curated's wire model; the saved
    // record must still say V5 Curated so re-import keeps it.
    notifier.updateSettings(model: NaiModel.v5Curated);
    await notifier.generateImg2Img(
      Img2ImgRequest(
        prompt: 'x',
        negativePrompt: '',
        width: 64,
        height: 64,
        scale: 5,
        steps: 28,
        sampler: 'k_euler_ancestral',
        sourceImageBase64: 'c3Jj',
        maskBase64: 'bWFzaw==',
        strength: 0.5,
        noise: 0,
        colorCorrect: true,
        maskBlur: 0,
      ),
    );
    expect(service.lastArgs![#model], NaiModel.v5Curated);
    expect(notifier.lastMetadata!['base_model'], NaiModel.v5Curated.id);
  });

  test('the request builder keeps the style negative separate', () async {
    // generateImg2Img appends it after wildcard processing; merging it in the
    // builder too would send it twice (or wildcard-expand style text).
    final request = await Img2ImgRequestBuilder.build(
      session: Img2ImgSession(
        sourceImageBytes: Uint8List.fromList(
          img.encodePng(img.Image(width: 8, height: 8)),
        ),
        sourceWidth: 8,
        sourceHeight: 8,
        prompt: 'a',
        negativePrompt: 'b',
      ),
      targetWidth: 8,
      targetHeight: 8,
      styleNegativeContent: 'c',
    );
    expect(request.negativePrompt, 'b');
    expect(request.styleNegative, 'c');
  });

  test('a V5 Curated inpaint never sends vibes (its body is V4.5 Curated)',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = PreferencesService(
      await SharedPreferences.getInstance(),
      const FlutterSecureStorage(),
    );
    await prefs.setAutoSaveImages(false);
    final directory = await Directory.systemTemp.createTemp(
      'naiweaver_i2i_vibes_',
    );
    addTearDown(() async {
      expect(p.basename(directory.path), startsWith('naiweaver_i2i_vibes_'));
      await directory.delete(recursive: true);
    });

    final capture = _CaptureBody();
    final service = _BodyService(Dio()..interceptors.add(capture));
    final notifier = GenerationNotifier(
      preferences: prefs,
      tagService: TagService(filePath: p.join(directory.path, 'tags.json')),
      wildcardService:
          WildcardService(wildcardDir: p.join(directory.path, 'wildcards')),
      outputDir: p.join(directory.path, 'output'),
      presetsFilePath: p.join(directory.path, 'presets.json'),
      stylesFilePath: p.join(directory.path, 'styles.json'),
      serviceFactory: (_) => service,
    );
    addTearDown(notifier.dispose);
    await service.ready.future;
    final vibes = VibeTransferNotifier();
    addTearDown(vibes.dispose);
    notifier.updateVibeTransferNotifier(vibes);
    vibes.setVibes([
      VibeTransfer(
        id: 'v1',
        originalImageBytes: Uint8List(0),
        processedPreview: Uint8List(0),
        vibeVectorBase64: 'VIBE',
      ),
    ]);

    Future<Map<String, dynamic>> inpaint(NaiModel model) async {
      notifier.updateSettings(model: model);
      capture.body = null;
      await notifier.generateImg2Img(
        Img2ImgRequest(
          prompt: 'x',
          negativePrompt: '',
          width: 64,
          height: 64,
          scale: 5,
          steps: 28,
          sampler: 'k_euler_ancestral',
          sourceImageBase64: 'c3Jj',
          maskBase64: 'bWFzaw==',
          strength: 0.5,
          noise: 0,
          colorCorrect: true,
          maskBlur: 0,
        ),
      );
      expect(capture.body, isNotNull, reason: model.id);
      return capture.body!['parameters'] as Map<String, dynamic>;
    }

    final v5 = await inpaint(NaiModel.v5Curated);
    expect(capture.body!['model'], NaiModel.v45Curated.inpaintingId);
    expect(v5.containsKey('reference_image_multiple'), isFalse);
    expect(v5.containsKey('reference_strength_multiple'), isFalse);
    expect(v5.containsKey('reference_information_extracted_multiple'), isFalse);

    // Control: the same vibe on V4.5 Curated still goes out.
    final v45 = await inpaint(NaiModel.v45Curated);
    expect(v45['reference_image_multiple'], ['VIBE']);
  });
}
