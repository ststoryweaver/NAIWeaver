@TestOn('browser')
library;

// Run with: flutter test --platform chrome test/web_save_test.dart
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/utils/image_utils.dart';
import 'package:naiweaver/features/gallery/providers/gallery_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web/web.dart' as web;

@JS('URL.createObjectURL')
external set _createObjectURL(JSFunction f);

void main() {
  test('a tool result is downloaded with its source\'s metadata', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final gallery = GalleryNotifier(
        outputDir: '',
        prefs: PreferencesService(await SharedPreferences.getInstance(),
            const FlutterSecureStorage()));

    final names = <String>[];
    web.Blob? blob;
    _createObjectURL = ((web.Blob b) {
      blob = b;
      return 'blob:test';
    }).toJS;
    web.document.addEventListener(
        'click',
        ((web.Event e) {
          names.add((e.target as web.HTMLAnchorElement).download);
          e.preventDefault();
        }).toJS,
        true.toJS);
    Future<Uint8List> downloaded() async =>
        (await blob!.arrayBuffer().toDart).toDart.asUint8List();

    final plain = img.encodePng(img.Image(width: 8, height: 8));
    final source = injectMetadata({
      'bytes': plain,
      'metadata': {'prompt': 'a cat', 'seed': 7},
    });

    await gallery.saveMLResultWithMetadata(plain, 'ENH_1.png',
        sourceBytes: source);
    expect(names, ['ENH_1.png']);
    final comment = extractMetadata(await downloaded())!['Comment']!;
    expect(jsonDecode(comment)['prompt'], 'a cat');

    await gallery.saveMLResult(plain, 'BG_1.png');
    expect(names, ['ENH_1.png', 'BG_1.png']);
    expect(await downloaded(), plain);
    expect(gallery.items, isEmpty);
  });
}
