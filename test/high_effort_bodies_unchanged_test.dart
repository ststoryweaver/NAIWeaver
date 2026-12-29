import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/nai_request_builder.dart';
import 'package:naiweaver/features/generation/models/nai_character.dart';

/// Request bodies recorded before Medium effort was added. Every model other
/// than V5 Full Medium must keep sending exactly these bytes.
const _fixture = 'test/fixtures/request_bodies_before_medium.json';

String _body(NaiModel model, String action) => jsonEncode(
  buildNaiGenerateBody(
    model: model,
    prompt: 'lighthouse, "OPEN"',
    width: 832,
    height: 1216,
    seed: 42,
    steps: 31,
    scale: 6.5,
    sampler: 'k_dpmpp_2m',
    negativePrompt: 'lowres, hat',
    noiseSchedule: 'exponential',
    cfgRescale: 0.4,
    varietyBoostSigma: 58,
    promptPrefix: 'best quality, ',
    promptSuffix: ', no text',
    characters: [
      NaiCharacter(
        prompt: 'girl, red coat',
        uc: 'scarf',
        center: NaiCoordinate(x: 0.3, y: 0.5),
      ),
    ],
    action: action,
    sourceImageBase64: action == 'generate' ? null : 'c291cmNl',
    maskBase64: action == 'infill' ? 'bWFzaw==' : null,
    img2imgStrength: action == 'generate' ? null : 0.6,
    img2imgNoise: action == 'generate' ? null : 0.1,
    upscaledEnhance: action == 'img2img',
    maskBlur: action == 'infill' ? 4 : null,
    directorRefImages: const ['cmVm'],
    directorRefDescriptions: const [
      {'caption': 'character'},
    ],
    directorRefStrengths: const [0.8],
    directorRefSecondaryStrengths: const [0],
    directorRefInfoExtracted: const [1],
    transparentBackground: true,
  ),
);

void main() {
  final recorded = jsonDecode(File(_fixture).readAsStringSync()) as Map;
  for (final id in [
    'nai-diffusion-5-full',
    'nai-diffusion-5-curated',
    'nai-diffusion-4-5-full',
    'nai-diffusion-4-5-curated',
  ]) {
    for (final action in ['generate', 'img2img', 'infill']) {
      test('$id $action is byte-identical', () {
        expect(_body(NaiModel.fromId(id), action), recorded['$id $action']);
      });
    }
  }
}
