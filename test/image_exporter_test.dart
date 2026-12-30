import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/services/image_exporter.dart';
import 'package:naiweaver/core/utils/image_utils.dart';
import 'package:path/path.dart' as p;

img.Image _image(int red, {int width = 8, int height = 8}) {
  final i = img.Image(width: width, height: height);
  img.fill(i, color: img.ColorRgb8(red, 0, 0));
  return i;
}

Uint8List _png(int red) => injectMetadata({
      'bytes': Uint8List.fromList(img.encodePng(_image(red))),
      'metadata': {'prompt': 'secret 猫', 'seed': 5},
    });

/// 16x8 JPEG with the prompt in EXIF and "rotate 90°" as its orientation.
Uint8List _jpeg() {
  final i = _image(200, width: 16);
  i.exif.imageIfd[0x010E] = img.IfdValueAscii('secret prompt');
  i.exif.imageIfd.orientation = 6;
  return Uint8List.fromList(img.encodeJpg(i));
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('exporter_test_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  File put(String rel, List<int> bytes) => File(p.join(tmp.path, rel))
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  String at(String rel) => p.normalize(p.join(tmp.path, rel));
  List<String> names(String rel) => Directory(at(rel))
      .listSync()
      .map((f) => p.basename(f.path))
      .toList()
    ..sort();

  group('gallery files', () {
    test('same-named images from two subfolders both survive', () async {
      final a = put('lib/a/1.png', _png(10));
      final b = put('lib/b/1.png', _png(20));
      for (var round = 0; round < 2; round++) {
        await exportLibraryFile(a, at('out'), strip: false);
        await exportLibraryFile(b, at('out'), strip: false);
      }
      expect(names('out'), ['1.png', '1_(2).png']);
      expect(File(at('out/1.png')).readAsBytesSync(), a.readAsBytesSync());
      expect(File(at('out/1_(2).png')).readAsBytesSync(), b.readAsBytesSync());
    });

    test('exporting into the library folder never touches the original',
        () async {
      final source = put('lib/1.png', _png(10));
      final before = source.readAsBytesSync();
      await exportLibraryFile(source, at('lib'), strip: false);
      expect(names('lib'), ['1.png']);
      await exportLibraryFile(source, at('lib'), strip: true);
      await exportLibraryFile(source, at('lib'), strip: true);
      expect(names('lib'), ['1.png', '1_(2).png']);
      expect(source.readAsBytesSync(), before);
      expect(extractMetadata(File(at('lib/1_(2).png')).readAsBytesSync()),
          isNull);
    });

    test('non-PNG: unchanged when off, clean upright PNG when on', () async {
      final source = put('lib/1.jpg', _jpeg());
      expect(extractMetadata(source.readAsBytesSync())?['Description'],
          contains('secret'));
      await exportLibraryFile(source, at('off'), strip: false);
      expect(File(at('off/1.jpg')).readAsBytesSync(), _jpeg());

      await exportLibraryFile(source, at('on'), strip: true);
      expect(names('on'), ['1.png']);
      final out = File(at('on/1.png')).readAsBytesSync();
      expect(isPng(out), isTrue);
      expect(String.fromCharCodes(out), isNot(contains('secret')));
      expect(pngSize(out), (width: 8, height: 16));
      expect(source.readAsBytesSync(), _jpeg());
    });

    test('a file that cannot be stripped is not exported', () async {
      final source = put('lib/1.png', Uint8List.sublistView(_png(10), 0, 60));
      await expectLater(exportLibraryFile(source, at('out'), strip: true),
          throwsA(isA<MetadataStripException>()));
      expect(Directory(at('out')).existsSync(), isFalse);
    });
  });

  test('stripping clears every frame of an animated PNG', () {
    final anim = _image(10)..addFrame(_image(20));
    for (final f in anim.frames) {
      f.textData = {'Comment': 'secret'};
    }
    final bytes = Uint8List.fromList(img.encodePng(anim));
    expect(String.fromCharCodes(bytes), contains('secret'));
    final out = stripMetadataStrict(bytes);
    expect(String.fromCharCodes(out), isNot(contains('secret')));
    expect(img.decodePng(out)!.numFrames, 2);
  });

  group('stripping clears the lowest alpha bit', () {
    const secret = 'stealth_pngcomp: secret prompt';
    final bits = [
      for (final c in secret.codeUnits)
        for (var b = 7; b >= 0; b--) (c >> b) & 1
    ];
    // Column by column, like NovelAI.
    String read(img.Image i, int Function(img.Pixel) alpha) {
      final out = StringBuffer();
      for (var n = 0; n + 8 <= bits.length; n += 8) {
        var c = 0;
        for (var k = n; k < n + 8; k++) {
          c = c << 1 | alpha(i.getPixel(k ~/ i.height, k % i.height)) & 1;
        }
        out.writeCharCode(c);
      }
      return out.toString();
    }

    void hide(img.Image i, int channel, int Function(int bit) value) {
      for (var n = 0; n < bits.length; n++) {
        i.getPixel(n ~/ i.height, n % i.height)[channel] = value(bits[n]);
      }
    }

    test('8-bit RGBA; colours and the look of the alpha stay', () {
      final i = img.Image(width: 20, height: 16, numChannels: 4);
      for (final px in i) {
        px.setRgba(px.x * 3 + 1, px.y * 5, 77, 255);
      }
      hide(i, 3, (bit) => 254 | bit);
      i.getPixel(19, 0).a = 0;
      i.getPixel(19, 1).a = 1;
      i.getPixel(19, 2).a = 127;
      i.getPixel(19, 3).a = 128;
      final bytes = img.encodePng(i);
      expect(read(img.decodePng(bytes)!, (px) => px.a.toInt()), secret);

      final out = img.decodePng(stripMetadataStrict(bytes))!;
      expect(read(out, (px) => px.a.toInt()), isNot(contains('s')));
      for (final px in out) {
        final was = i.getPixel(px.x, px.y);
        expect([px.r, px.g, px.b], [was.r, was.g, was.b]);
      }
      expect(out.getPixel(0, 0).a, 255);
      expect([for (var y = 0; y < 4; y++) out.getPixel(19, y).a],
          [0, 0, 126, 129]);
    });

    test('grey with alpha', () {
      final i = img.Image(width: 20, height: 16, numChannels: 2);
      hide(i, 1, (bit) => 254 | bit);
      final bytes = img.encodePng(i);
      expect(read(img.decodePng(bytes)!, (px) => px[1].toInt()), secret);
      expect(
          read(img.decodePng(stripMetadataStrict(bytes))!,
              (px) => px[1].toInt()),
          isNot(contains('s')));
    });

    test('16-bit: also what an 8-bit reader would see', () {
      final i = img.Image(
          width: 20, height: 16, numChannels: 4, format: img.Format.uint16);
      hide(i, 3, (bit) => (254 | bit) * 257);
      i.getPixel(19, 0).setRgba(300, 40000, 65535, 65535);
      final bytes = img.encodePng(i);
      expect(read(img.decodePng(bytes)!, (px) => px.a.toInt() >> 8), secret);
      final out = img.decodePng(stripMetadataStrict(bytes))!;
      expect(out.format, img.Format.uint16);
      expect(read(out, (px) => px.a.toInt() >> 8), isNot(contains('s')));
      expect(read(out, (px) => px.a.toInt()), isNot(contains('s')));
      final px = out.getPixel(19, 0);
      expect([px.r, px.g, px.b, px.a], [300, 40000, 65535, 65535]);
    });

    test('palette with alpha', () {
      final palette = img.PaletteUint8(256, 4)
        ..setRgba(0, 10, 20, 30, 254)
        ..setRgba(1, 10, 20, 30, 255)
        ..setRgba(2, 40, 50, 60, 0);
      final i = img.Image(
          width: 20, height: 16, withPalette: true, palette: palette);
      for (var n = 0; n < bits.length; n++) {
        i.setPixelIndex(n ~/ i.height, n % i.height, bits[n]);
      }
      i.setPixelIndex(19, 0, 2);
      final bytes = img.encodePng(i);
      expect(read(img.decodePng(bytes)!, (px) => px.a.toInt()), secret);
      final out = img.decodePng(stripMetadataStrict(bytes))!;
      expect(read(out, (px) => px.a.toInt()), isNot(contains('s')));
      final px = out.getPixel(0, 0);
      expect([px.r, px.g, px.b, px.a], [10, 20, 30, 255]);
      expect(out.getPixel(19, 0).a, 0);
    });

    test('every frame of an animation', () {
      img.Image frame() {
        final i = img.Image(width: 20, height: 16, numChannels: 4);
        hide(i, 3, (bit) => 254 | bit);
        return i;
      }

      final bytes = img.encodePng(frame()..addFrame(frame()));
      final out = img.decodePng(stripMetadataStrict(bytes))!;
      expect(out.numFrames, 2);
      for (final f in out.frames) {
        expect(read(f, (px) => px.a.toInt()), isNot(contains('s')));
      }
    });

    test('an image without alpha gets none', () {
      final out = img.decodePng(stripMetadataStrict(_png(77)))!;
      expect(out.numChannels, 3);
      expect(out.getPixel(3, 3).r, 77);
    });
  });

  test('exports running at the same time get their own names', () async {
    final images = [for (var i = 0; i < 4; i++) _png(i * 10)];
    final paths = await Future.wait(
        [for (final b in images) writeExportFile(at('out'), 'cat', 'png', b)]);
    expect(paths.toSet(), hasLength(4));
    for (var i = 0; i < 4; i++) {
      expect(File(paths[i]).readAsBytesSync(), images[i]);
    }
  });

  test('a save dialog replaces the picked file unless it is the original',
      () async {
    final picked = put('x/1.png', [1]);
    final bytes = Uint8List.fromList([2]);
    expect(await writePickedExport(picked.path, bytes, isOriginal: true),
        at('x/1_(2).png'));
    expect(picked.readAsBytesSync(), [1]);
    expect(await writePickedExport(picked.path, bytes, isOriginal: false),
        picked.path);
    expect(picked.readAsBytesSync(), [2]);
  });
}
