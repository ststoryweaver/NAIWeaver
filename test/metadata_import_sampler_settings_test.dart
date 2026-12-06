import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/utils/image_utils.dart';
import 'package:naiweaver/features/generation/services/metadata_import_service.dart';

/// Issue #35: noise schedule, Prompt Guidance Rescale (`cfg_rescale`) and
/// Variety+ (`skip_cfg_above_sigma`) are part of the Comment JSON in both our
/// own PNGs and NovelAI's, and must round-trip through metadata import.
void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('meta_import_');
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  /// [naiComment] simulates NovelAI's own Comment chunk already in the
  /// bytes; the app record then goes into the separate NAIWeaver chunk.
  Future<File> pngWith(Map<String, dynamic> comment,
      {String? naiComment}) async {
    final base = img.Image(width: 4, height: 4);
    if (naiComment != null) base.textData = {'Comment': naiComment};
    final plain = Uint8List.fromList(img.encodePng(base));
    final withMeta = injectMetadata({'bytes': plain, 'metadata': comment});
    final file = File('${tmp.path}/gen.png');
    await file.writeAsBytes(withMeta);
    return file;
  }

  final service = MetadataImportService();

  test('reads noise_schedule, cfg_rescale and an active Variety+ sigma',
      () async {
    final file = await pngWith({
      'prompt': '1girl',
      'uc': 'lowres',
      'width': 832,
      'height': 1216,
      'noise_schedule': 'exponential',
      'cfg_rescale': 0.3,
      'skip_cfg_above_sigma': 58,
    });
    final r = await service.parseImageMetadata(file, smartStyleImport: false);
    expect(r.noiseSchedule, 'exponential');
    expect(r.cfgRescale, 0.3);
    expect(r.hasVarietyBoostKey, isTrue);
    expect(r.varietyBoostSigma, 58.0);
  });

  test('an explicit null skip_cfg_above_sigma means Variety+ off', () async {
    final file = await pngWith({
      'prompt': '1girl',
      'uc': 'lowres',
      'width': 832,
      'noise_schedule': 'karras',
      'cfg_rescale': 0,
      'skip_cfg_above_sigma': null,
    });
    final r = await service.parseImageMetadata(file, smartStyleImport: false);
    expect(r.hasVarietyBoostKey, isTrue,
        reason: 'NovelAI writes the key as null when the toggle is off');
    expect(r.varietyBoostSigma, isNull);
    expect(r.cfgRescale, 0);
  });

  test('images that predate the keys leave them unset', () async {
    final file = await pngWith({
      'prompt': '1girl',
      'uc': 'lowres',
      'width': 832,
      'sampler': 'k_euler',
    });
    final r = await service.parseImageMetadata(file, smartStyleImport: false);
    expect(r.noiseSchedule, isNull);
    expect(r.cfgRescale, isNull);
    expect(r.hasVarietyBoostKey, isFalse);
    expect(r.varietyBoostSigma, isNull);
  });

  test('model imports from an explicit model key', () async {
    final file = await pngWith({'prompt': '1girl', 'model': 'nai-diffusion-5-full'});
    final r = await service.parseImageMetadata(file, smartStyleImport: false);
    expect(r.model, 'nai-diffusion-5-full');
  });

  test('model is never sniffed from the Source chunk', () async {
    // NAI-style PNG: `Source` names the family but never the Curated
    // variant, and the Comment has no `model` key. Sniffing Source parsed
    // to the Full model and silently switched (and persisted) a Curated
    // user's model on any settings import — the model must stay unset.
    final image = img.Image(width: 4, height: 4);
    image.textData = {
      'Source': 'NovelAI Diffusion V4.5 4BDE2A90',
      'Comment': jsonEncode({'prompt': '1girl', 'uc': 'x', 'width': 832}),
    };
    final file = File('${tmp.path}/nai.png');
    await file.writeAsBytes(img.PngEncoder().encode(image));
    final r = await service.parseImageMetadata(file, smartStyleImport: false);
    expect(r.model, isNull);
  });

  test('the Comment JSON written by injectMetadata is what we parse', () async {
    // Sanity: the helper used above writes a NovelAI-shaped Comment chunk.
    final file = await pngWith({'prompt': 'x', 'cfg_rescale': 0.5});
    final meta = extractMetadata(await file.readAsBytes())!;
    expect(jsonDecode(meta['Comment']!)['cfg_rescale'], 0.5);
  });

  test('a focused inpaint imports the full image size, Comment untouched',
      () async {
    // NovelAI generated a 1024x1024 crop; the saved image is the 2048x1536
    // composite. NovelAI's Comment keeps the crop size; the app record wins.
    final naiComment = jsonEncode({
      'prompt': '1girl',
      'uc': 'lowres',
      'width': 1024,
      'height': 1024,
      'steps': 28,
    });
    final file = await pngWith({
      'prompt': '1girl',
      'uc': 'lowres',
      'width': 2048,
      'height': 1536,
      'steps': 28,
      'focused_inpaint': {
        'crop': {'x': 512, 'y': 256, 'width': 1024, 'height': 1024},
        'gen_width': 1024,
        'gen_height': 1024,
      },
    }, naiComment: naiComment);
    final bytes = await file.readAsBytes();

    final r = await service.parseImageMetadata(file, smartStyleImport: false);
    expect(r.width, 2048);
    expect(r.height, 1536);

    // The merged reader view (gallery chip, drag-and-drop) has the full size.
    final merged = parseCommentJson(extractMetadata(bytes)!['Comment']!)!;
    expect([merged['width'], merged['height']], [2048, 1536]);
    expect(merged['focused_inpaint']['gen_width'], 1024);

    // NovelAI's own chunk on disk is byte-identical.
    expect(img.decodePng(bytes)!.textData!['Comment'], naiComment);
  });

  test('a V5 Curated inpaint re-imports as V5 Curated, not V4.5', () async {
    final file = await pngWith({
      'prompt': '1girl',
      'width': 832,
      'height': 1216,
      'model': 'nai-diffusion-4-5-curated-inpainting',
      'base_model': 'nai-diffusion-5-curated',
    }, naiComment: jsonEncode({'prompt': '1girl', 'width': 832}));
    final r = await service.parseImageMetadata(file, smartStyleImport: false);
    expect(NaiModel.tryParse(r.model), NaiModel.v5Curated);

    // Older inpaints without the key still fall back to the wire id.
    final old = await pngWith({
      'prompt': '1girl',
      'model': 'nai-diffusion-4-5-curated-inpainting',
    });
    final r2 = await service.parseImageMetadata(old, smartStyleImport: false);
    expect(NaiModel.tryParse(r2.model), NaiModel.v45Curated);
  });
}
