import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';

/// Captures the generate-image body and fails the request locally, so no
/// network call is ever made.
class _Capture extends Interceptor {
  Map<String, dynamic>? body;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    body = options.data as Map<String, dynamic>;
    handler.reject(DioException(
      requestOptions: options,
      type: DioExceptionType.cancel,
      error: 'captured',
    ));
  }
}

void main() {
  Future<Map<String, dynamic>> send({
    required String action,
    bool? colorCorrect,
    double strength = 0.5,
    NaiModel model = NaiModel.v45Full,
  }) async {
    final capture = _Capture();
    final dio = Dio()..interceptors.add(capture);
    final service = NovelAIService('test-token', dio: dio);
    await expectLater(
      service.generateImage(
        prompt: 'x',
        width: 64,
        height: 64,
        seed: 1,
        action: action,
        sourceImageBase64: 'S',
        maskBase64: action == 'infill' ? 'M' : null,
        img2imgStrength: strength,
        img2imgNoise: action == 'img2img' ? 0.0 : null,
        img2imgColorCorrect: colorCorrect,
        model: model,
      ),
      throwsA(isA<DioException>()),
    );
    return capture.body!['parameters'] as Map<String, dynamic>;
  }

  test('the Color Correct switch reaches an inpaint body', () async {
    expect((await send(action: 'infill', colorCorrect: false))['img2img'],
        {'strength': 0.5, 'color_correct': false});
    expect((await send(action: 'infill', colorCorrect: true))['img2img'],
        {'strength': 0.5, 'color_correct': true});
    final v5c = await send(
        action: 'infill', colorCorrect: false, model: NaiModel.v5Curated);
    expect(v5c['inpaintImg2ImgStrength'], 0.5);
    expect(v5c['img2img'], {'strength': 0.5, 'color_correct': false});
  });

  test('plain img2img never carries it', () async {
    final params = await send(action: 'img2img', colorCorrect: false);
    expect(params.containsKey('img2img'), isFalse);
    expect(params.containsKey('color_correct'), isFalse);
    expect(params.containsKey('inpaintImg2ImgStrength'), isFalse);
    expect(params['strength'], 0.5);
  });
}
