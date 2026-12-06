import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/utils/image_utils.dart';
import 'package:naiweaver/core/utils/nai_filename.dart';

/// Regression: package:image writes text chunks as Latin-1 and throws on
/// anything else, so a prompt with one em dash / curly quote / CJK character
/// / emoji made every save fail silently ("long prompts don't auto-save").
void main() {
  Uint8List plainPng() =>
      Uint8List.fromList(img.encodePng(img.Image(width: 4, height: 4)));

  const prompts = [
    'a — b',
    'it’s raining',
    '少女, 桜, 「こんにちは」',
    'cat 🐱',
    'café', // Latin-1: must stay a plain tEXt round-trip
  ];

  for (final prompt in prompts) {
    test('injectMetadata round-trips "$prompt"', () {
      final out = injectMetadata({
        'bytes': plainPng(),
        'metadata': {
          'prompt': prompt,
          'uc': 'lowres — 低品質',
          'characterPrompts': [
            {'prompt': prompt}
          ],
        },
      });
      final meta = extractMetadata(out)!;
      expect(meta['Description'], prompt);
      final comment = jsonDecode(meta['Comment']!) as Map<String, dynamic>;
      expect(comment['prompt'], prompt);
      expect(comment['uc'], 'lowres — 低品質');
      expect((comment['characterPrompts'] as List).single['prompt'], prompt);
      // Still decodable as an image.
      expect(img.decodePng(out), isNotNull);
    });
  }

  test('a NovelAI Comment is kept; our record goes to NAIWeaver, escaped', () {
    final nai = img.Image(width: 4, height: 4)
      ..textData = {'Comment': jsonEncode({'prompt': 'from nai'})};
    final out = injectMetadata({
      'bytes': Uint8List.fromList(img.encodePng(nai)),
      'metadata': {'prompt': '少女'},
    });
    final meta = extractMetadata(out)!;
    expect(jsonDecode(meta['NAIWeaver']!)['prompt'], '少女');
  });

  test('convertToPngPreservingMetadata accepts non-Latin-1 iTXt sources', () {
    final src = injectMetadata({
      'bytes': plainPng(),
      'metadata': {'prompt': '少女 🐱'},
    });
    final out = convertToPngPreservingMetadata(
        {'bytes': src, 'originalBytes': src})!;
    expect(extractMetadata(out)!['Description'], '少女 🐱');
  });

  test('asciiEscapeJson is lossless', () {
    const v = {'p': '— ’ 少女 🐱 café'};
    final escaped = asciiEscapeJson(jsonEncode(v));
    expect(escaped.codeUnits.every((c) => c < 0x80), isTrue);
    expect(jsonDecode(escaped), v);
  });

  group('filename truncation is byte-aware', () {
    test('CJK prompt stays within the byte budget', () {
      final base = naiFilenameBase('少' * 200, '4294967295');
      final promptPart = base.substring(0, base.indexOf(' s-'));
      expect(utf8.encode(promptPart).length,
          lessThanOrEqualTo(naiFilenamePromptMaxBytes));
      // Whole name incl. " s-<seed>_(99).png" fits Android/Linux 255 bytes.
      expect(utf8.encode('${base}_(99).png').length, lessThan(255));
    });

    test('never splits an emoji surrogate pair', () {
      final s = naiSanitizeForFilename('a${'🐱' * 80}', maxLength: 100);
      expect(() => utf8.encode(s), returnsNormally);
      expect(s.runes.every((r) => r == 0x61 || r == 0x1F431), isTrue);
    });

    test('ASCII names are unchanged (100 chars)', () {
      expect(naiSanitizeForFilename('x' * 150, maxLength: 100), 'x' * 100);
    });
  });
}
