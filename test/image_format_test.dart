import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/pack_service.dart';
import 'package:naiweaver/core/services/presets.dart';
import 'package:naiweaver/core/utils/image_export.dart';
import 'package:naiweaver/core/utils/image_format.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';

final pngHeader = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13];
final jpegHeader = [0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10, 0x4A, 0x46];
final webpHeader = [
  0x52, 0x49, 0x46, 0x46, 0x24, 0, 0, 0, //
  0x57, 0x45, 0x42, 0x50, 0x56, 0x50, 0x38, 0x20,
];

GenerationPreset _presetWithRef(List<int> bytes) => GenerationPreset(
      name: 'p',
      prompt: '',
      negativePrompt: '',
      width: 832,
      height: 1216,
      scale: 5,
      steps: 28,
      sampler: 'k_euler',
      smea: false,
      smeaDyn: false,
      decrisper: false,
      directorReferences: [
        DirectorReference(
          id: 'r0',
          originalImageBytes: Uint8List.fromList(bytes),
          processedBase64: '',
        ),
      ],
    );

void main() {
  group('ImageFormat.detect', () {
    test('recognises PNG, JPEG, WebP, GIF and BMP headers', () {
      expect(ImageFormat.detect(pngHeader), ImageFormat.png);
      expect(ImageFormat.detect(jpegHeader), ImageFormat.jpeg);
      expect(ImageFormat.detect(webpHeader), ImageFormat.webp);
      expect(ImageFormat.detect('GIF89a'.codeUnits), ImageFormat.gif);
      expect(ImageFormat.detect([0x42, 0x4D, 0, 0]), ImageFormat.bmp);
    });

    test('RIFF without the WEBP tag is not WebP', () {
      final wav = [...webpHeader]..setRange(8, 12, 'WAVE'.codeUnits);
      expect(ImageFormat.detect(wav), ImageFormat.unknown);
    });

    test('short or empty input is unknown', () {
      expect(ImageFormat.detect(const []), ImageFormat.unknown);
      expect(ImageFormat.detect(const [0x89, 0x50]), ImageFormat.unknown);
      expect(ImageFormat.detect(const [1, 2, 3, 4]), ImageFormat.unknown);
    });

    test('extensions and mime types', () {
      expect(ImageFormat.jpeg.fileName('a'), 'a.jpg');
      expect(ImageFormat.webp.mimeType, 'image/webp');
      expect(ImageFormat.unknown.fileName('a'), 'a.bin');
    });
  });

  group('preset reference files in packs', () {
    test('a JPEG reference is written as .jpg, not .png', () {
      final bytes = PackService.exportPack(
          name: 't', presets: [_presetWithRef(jpegHeader)]);
      final names = ZipDecoder()
          .decodeBytes(bytes)
          .files
          .map((f) => f.name)
          .where((n) => n.startsWith('references/'))
          .toList();
      expect(names, ['references/ref_0_0.jpg']);

      final imported = PackService.importPack(bytes);
      expect(imported.presets.single.directorReferences.single
          .originalImageBytes, jpegHeader);
    });

    test('older packs with a .png pointer to JPEG bytes still import', () {
      // Build the archive the way pre-fix versions did.
      final archive = Archive();
      final presetJson = _presetWithRef(jpegHeader).toJson();
      (presetJson['directorReferences'] as List).single['originalImageBytes'] =
          '@ref:ref_0_0.png';
      archive.addFile(ArchiveFile(
          'references/ref_0_0.png', jpegHeader.length, jpegHeader));
      final json = utf8.encode(jsonEncode(presetJson));
      archive.addFile(ArchiveFile('presets/p.json', json.length, json));
      final zip = Uint8List.fromList(ZipEncoder().encode(archive));

      final imported = PackService.importPack(zip);
      expect(imported.presets.single.directorReferences.single
          .originalImageBytes, jpegHeader);
    });
  });

  group('exportFileBaseName', () {
    test('keeps non-ASCII names, replaces reserved characters', () {
      expect(exportFileBaseName('進撃の巨人 / Mikasa'), '進撃の巨人 _ Mikasa');
      expect(exportFileBaseName('a:b*c?"d"<e>|f'), 'a_b_c__d__e__f');
    });

    test('drops trailing dots and spaces, falls back when empty', () {
      expect(exportFileBaseName('name. . '), 'name');
      expect(exportFileBaseName('   '), 'reference');
      expect(exportFileBaseName('', fallback: 'vibe'), 'vibe');
    });

    test('combined with format detection gives the real extension', () {
      expect(ImageFormat.detect(webpHeader).fileName(exportFileBaseName('x')),
          'x.webp');
    });
  });
}
