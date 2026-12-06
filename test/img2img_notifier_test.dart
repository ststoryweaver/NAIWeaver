import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/features/tools/img2img/models/img2img_preset.dart';

void main() {
  test('presets saved before Color Correct was removed still load', () {
    const legacy =
        '[{"name":"old","strength":0.6,"noise":0.1,"colorCorrect":false,'
        '"maskBlur":4}]';
    final presets = Img2ImgPreset.listFromJson(legacy);
    expect(presets, hasLength(1));
    expect(presets.single.name, 'old');
    expect(presets.single.strength, 0.6);
    expect(presets.single.noise, 0.1);
    expect(presets.single.maskBlur, 4);
    // The dead flag is no longer written back out.
    expect(Img2ImgPreset.listToJson(presets), isNot(contains('colorCorrect')));
  });
}
