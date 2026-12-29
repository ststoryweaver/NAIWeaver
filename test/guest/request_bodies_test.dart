import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/services/tag_service.dart';
import 'package:naiweaver/core/services/wildcard_service.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:naiweaver/features/generation/models/nai_character.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/tools/cascade/services/cascade_stitching_service.dart';
import 'package:naiweaver/features/tools/enhance/providers/enhance_notifier.dart';
import 'package:naiweaver/features/tools/img2img/services/img2img_request_builder.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

/// Bodies recorded with the app as it was before the Guest Mode changes, with
/// Guest Mode off (and tags set, which must not matter then).
const _fixture = 'test/fixtures/request_bodies_before_guest_mode.json';

/// Keeps the generate-image body and fails the request locally.
class _Capture extends Interceptor {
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

class _Service extends NovelAIService {
  final ready = Completer<void>();
  _Service(Dio dio) : super('test-token', dio: dio);

  @override
  Future<NaiSubscription?> getSubscription() async {
    if (!ready.isCompleted) ready.complete();
    return null;
  }
}

class _App {
  final _Capture capture;
  final GalleryNotifier gallery;
  final GenerationNotifier gen;
  final EnhanceNotifier enhance;
  final PreferencesService prefs;
  _App(this.capture, this.gallery, this.gen, this.enhance, this.prefs);

  static Future<_App> start() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = PreferencesService(
        await SharedPreferences.getInstance(), const FlutterSecureStorage());
    await prefs.setAutoSaveImages(false);
    await prefs.setDemoPositivePrefix('safe, calm');
    await prefs.setDemoNegativePrefix('rude, loud');
    final dir = await Directory.systemTemp.createTemp('naiweaver_guest_body_');
    addTearDown(() => dir.delete(recursive: true));
    final wild = Directory(p.join(dir.path, 'wildcards'))..createSync();
    final out = Directory(p.join(dir.path, 'output'))..createSync();
    final capture = _Capture();
    final service = _Service(Dio()..interceptors.add(capture));
    final gallery = GalleryNotifier(outputDir: out.path, prefs: prefs);
    final gen = GenerationNotifier(
      preferences: prefs,
      tagService: TagService(filePath: p.join(dir.path, 'tags.json')),
      wildcardService: WildcardService(wildcardDir: wild.path),
      outputDir: out.path,
      presetsFilePath: p.join(dir.path, 'presets.json'),
      stylesFilePath: p.join(dir.path, 'styles.json'),
      serviceFactory: (_) => service,
      galleryNotifier: gallery,
    );
    addTearDown(gen.dispose);
    await service.ready.future;
    final enhance = EnhanceNotifier();
    gen.updateEnhanceNotifier(enhance);
    gen.promptController.text = 'lighthouse, red coat';
    gen.negativePromptController.text = 'hat';
    return _App(capture, gallery, gen, enhance, prefs);
  }

  Future<Map<String, dynamic>> _body(Future<void> Function() run) async {
    capture.body = null;
    await run();
    final body =
        jsonDecode(jsonEncode(capture.body)) as Map<String, dynamic>;
    (body['parameters'] as Map)
      ..['seed'] = 0
      ..remove('extra_noise_seed');
    return body;
  }

  Future<Map<String, Map<String, dynamic>>> bodies(NaiModel model) async {
    gen.updateSettings(model: model);
    Img2ImgRequest i2i(String? mask) => Img2ImgRequest(
          prompt: 'lighthouse, red coat',
          negativePrompt: 'hat',
          styleNegative: 'style negative',
          promptPrefix: 'style first, ',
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
                prompt: 'boy', uc: 'cap', center: NaiCoordinate(x: 0.5, y: 0.5)),
          ],
        );
    await enhance.setSourceImage(
        img.encodePng(img.Image(width: 64, height: 64)));
    enhance
      ..setPrompt('lighthouse, red coat')
      ..setNegativePrompt('hat')
      ..setStyleData(
          promptPrefix: 'style first, ',
          styleNegativeContent: 'style negative');
    return {
      'txt2img': await _body(gen.generate),
      'img2img': await _body(() => gen.generateImg2Img(i2i(null))),
      'inpaint': await _body(() => gen.generateImg2Img(i2i('bWFzaw=='))),
      'enhance': await _body(enhance.enhance),
      'cascade': await _body(() => gen.generateCascadeBeat(
            CascadeStitchedRequest(
              baseCaption: 'lighthouse, red coat',
              negativePrompt: 'hat',
              characters: const [],
              sampler: 'k_euler',
              steps: 20,
              scale: 5,
              width: 832,
              height: 1216,
            ),
          )),
    };
  }
}

String _prompt(Map<String, dynamic> body) => body['input'] as String;
String _negative(Map<String, dynamic> body) =>
    (((body['parameters'] as Map)['v4_negative_prompt'] as Map)['caption']
        as Map)['base_caption'] as String;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const models = [NaiModel.v5Full, NaiModel.v5FullMedium, NaiModel.v45Full];

  test('with Guest Mode off every request is what it was before', () async {
    final app = await _App.start();
    final bodies = {
      for (final m in models) m.id: await app.bodies(m),
    };
    final file = File(_fixture);
    if (Platform.environment['RECORD_BODIES'] == '1') {
      file.writeAsStringSync(jsonEncode(bodies));
    }
    final recorded = jsonDecode(file.readAsStringSync()) as Map;
    for (final m in models) {
      for (final kind in bodies[m.id]!.keys) {
        expect(jsonEncode(bodies[m.id]![kind]),
            jsonEncode((recorded[m.id] as Map)[kind]),
            reason: '${m.id} $kind');
      }
    }
  });

  test('with Guest Mode on every image request gets the tags once', () async {
    final app = await _App.start();
    final off = await app.bodies(NaiModel.v45Full);
    app.gallery.demoMode = true;
    final on = await app.bodies(NaiModel.v45Full);
    for (final kind in on.keys) {
      expect('safe, calm'.allMatches(_prompt(on[kind]!)).length, 1,
          reason: kind);
      expect('rude, loud'.allMatches(_negative(on[kind]!)).length, 1,
          reason: kind);
      // Nothing else in the request changes.
      expect(_prompt(on[kind]!).replaceFirst('safe, calm, ', ''),
          _prompt(off[kind]!),
          reason: kind);
      expect(_negative(on[kind]!).replaceFirst('rude, loud, ', ''),
          _negative(off[kind]!),
          reason: kind);
    }
    // After a style's prefix, as txt2img always did.
    expect(_prompt(on['img2img']!), startsWith('style first, safe, calm, '));
    expect(_prompt(on['enhance']!), startsWith('style first, safe, calm, '));
    // The user's own text is left alone.
    expect(app.gen.promptController.text, 'lighthouse, red coat');
    expect(app.gen.negativePromptController.text, 'hat');
    expect(app.enhance.prompt, 'lighthouse, red coat');
  });

  test('tags already in the prompt are not added again', () async {
    final app = await _App.start();
    app.gallery.demoMode = true;
    app.gen.promptController.text = 'Safe, calm, lighthouse';
    app.gen.negativePromptController.text = 'rude, loud';
    final body = await app._body(app.gen.generate);
    expect('calm'.allMatches(_prompt(body)).length, 1);
    expect('loud'.allMatches(_negative(body)).length, 1);
  });

  test('Medium still gets no negative at all', () async {
    final app = await _App.start();
    app.gallery.demoMode = true;
    final on = await app.bodies(NaiModel.v5FullMedium);
    for (final body in on.values) {
      expect(jsonEncode(body), isNot(contains('rude, loud')));
      expect(_prompt(body), contains('safe, calm'));
    }
  });
}
