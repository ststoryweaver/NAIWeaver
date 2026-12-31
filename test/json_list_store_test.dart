import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/json_list_store.dart';
import 'package:naiweaver/core/services/presets.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tmp;
  late File file;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('json_list_store_test_');
    file = File(p.join(tmp.path, 'store.json'));
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  List<String> files() =>
      [for (final f in tmp.listSync()) p.basename(f.path)]..sort();

  // Both ways of reading must agree on everything.
  for (final (label, streamFrom) in [('streamed', 0), ('in one go', 1 << 30)]) {
    group('read $label:', () {
      final store = JsonListStore<String>(
          prefsKey: 'k', decode: _name, streamFrom: streamFrom);

    test('the file is a plain JSON array with one entry per line', () async {
      final entries = [
        {'name': 'line\nbreak, "quotes" and ],\n['},
        {'name': '日本語 — 🎨'},
        {'name': 'last'},
      ];
      await store.save(file.path, entries);
      final text = file.readAsStringSync();
      // What versions before 0.9.8 read it with.
      expect(jsonDecode(text), entries);
      expect(text.split('\n'), hasLength(entries.length + 2));
      expect(await store.load(file.path), [for (final e in entries) e['name']]);
    });

    test('zero and one entry', () async {
      await store.save(file.path, []);
      expect(file.readAsStringSync(), '[]');
      expect(await store.load(file.path), isEmpty);
      await store.save(file.path, [
        {'name': 'one'}
      ]);
      expect(await store.load(file.path), ['one']);
    });

    for (final (label, text) in [
      ('on one line (written before 0.9.8)', '[{"name":"a"},{"name":"b"}]'),
      ('indented by hand', '[\n  {\n    "name": "a"\n  },\n  {"name": "b"}\n]'),
      ('with blank lines', '[\n{"name":"a"},\n\n{"name":"b"}\n]'),
      ('with Windows line breaks', '[\r\n{"name":"a"},\r\n{"name":"b"}\r\n]'),
      ('two entries on a line', '[\n{"name":"a"},{"name":"b"}\n]'),
    ]) {
      test('reads a file $label', () async {
        file.writeAsStringSync(text);
        expect(await store.load(file.path), ['a', 'b']);
        expect(files(), ['store.json']);
      });
    }

    test('a bad line is skipped once and the file copied', () async {
      file.writeAsStringSync('[\n{"name":"a"},\n{"name":7},\n{"name":"b"}\n]');
      expect(await store.load(file.path), ['a', 'b']);
      expect(files(), hasLength(2));
    });

    test('a file cut short is copied, not read in part', () async {
      file.writeAsStringSync('[\n{"name":"a"},\n{"name":"b"');
      await expectLater(store.load(file.path), throwsFormatException);
      expect(files(), hasLength(2));
    });

    test('entries are encoded only when they are written', () async {
      await store.save(file.path, [
        {'name': 'old'}
      ]);
      // Failing half way must leave the stored file alone.
      var made = 0;
      final entries = Iterable.generate(3, (i) {
        made++;
        if (i == 2) throw StateError('no');
        return {'name': '$i'};
      });
      await expectLater(store.save(file.path, entries), throwsStateError);
      expect(made, 3);
      expect(await store.load(file.path), ['old']);
      expect(files(), ['store.json']);
    });

    test('entries longer than one read of the disk', () async {
      final names = ['x' * 2500000, '', 'é' * 700000, 'y' * (1 << 20), 'z'];
      await store.save(file.path, [
        for (final name in names) {'name': name}
      ]);
      expect(await store.load(file.path), names);
    });

    test('loads and saves of one file take turns', () async {
      final results = <Future<Object?>>[];
      for (var i = 0; i < 10; i++) {
        results
          ..add(store.save(file.path, [
            for (var j = 0; j <= i; j++) {'name': '$i ' * 20000}
          ]))
          ..add(store.load(file.path));
      }
      final loaded = await Future.wait(results);
      for (var i = 0; i < 10; i++) {
        expect(loaded[2 * i + 1], List.filled(i + 1, '$i ' * 20000));
      }
      expect(files(), ['store.json']);
    });

    test('running out of memory is not taken for damaged data', () async {
      await store.save(file.path, [
        {'name': 'mine'}
      ]);
      final before = file.readAsStringSync();
      final starved = JsonListStore<String>(
            prefsKey: 'k',
            decode: (_) => throw OutOfMemoryError(),
            streamFrom: streamFrom);
      await expectLater(
          starved.load(file.path), throwsA(isA<OutOfMemoryError>()));
      expect(files(), ['store.json']);

      // The caller now shows an empty list; saving that must not stick.
      await expectLater(store.save(file.path, []), throwsStateError);
      expect(file.readAsStringSync(), before);
      expect(await store.load(file.path), ['mine']);
    });
    });
  }

  test('presets keep their reference images', () async {
    final image = Uint8List.fromList(List.generate(5000, (i) => i % 256));
    GenerationPreset preset(String name) => GenerationPreset(
          name: name,
          prompt: 'a\nb',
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
                id: 'r', originalImageBytes: image, processedBase64: '')
          ],
        );
    final list = [preset('a'), preset('b')];
    final saving = PresetStorage.savePresets(file.path, list);
    list.clear(); // the caller's list may change while the file is written
    expect(await saving, isTrue);
    final loaded = await PresetStorage.loadPresets(file.path);
    expect(loaded.map((e) => e.name), ['a', 'b']);
    expect(loaded.last.directorReferences.single.originalImageBytes, image);
  });
}

String _name(Map<String, dynamic> json) => json['name'] as String;
