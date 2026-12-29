import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/presets.dart';
import 'package:naiweaver/core/services/styles.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

GenerationPreset _preset(String name) => GenerationPreset(
      name: name,
      prompt: 'a wizard',
      negativePrompt: '',
      width: 832,
      height: 1216,
      scale: 5,
      steps: 28,
      sampler: 'k_euler',
      smea: false,
      smeaDyn: false,
      decrisper: false,
    );

/// The same cases run against both storages.
class _Kind {
  final String label;
  final Map<String, dynamic> Function(String name) entry;
  final Future<List<String>> Function(String path) load;
  final Future<void> Function(String path, List<String> names) save;

  /// What a wholly unreadable file loads as.
  final List<String> fallback;
  const _Kind(this.label, this.entry, this.load, this.save, this.fallback);
}

final _kinds = [
  _Kind(
    'presets',
    (name) => _preset(name).toJson(),
    (path) async =>
        (await PresetStorage.loadPresets(path)).map((e) => e.name).toList(),
    (path, names) =>
        PresetStorage.savePresets(path, names.map(_preset).toList()),
    const [],
  ),
  _Kind(
    'styles',
    (name) => PromptStyle(name: name, prefix: 'x, ').toJson(),
    (path) async =>
        (await StyleStorage.loadStyles(path)).map((e) => e.name).toList(),
    (path, names) => StyleStorage.saveStyles(
        path, names.map((n) => PromptStyle(name: n)).toList()),
    const ['Quality V4.5 (NAI Default)'],
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('unreadable_store_test_');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  List<File> copies() => tmp
      .listSync()
      .whereType<File>()
      .where((f) => p.basename(f.path).contains('.corrupt-'))
      .toList();

  void chmod(String mode, String path) =>
      expect(Process.runSync('chmod', [mode, path]).exitCode, 0);

  for (final kind in _kinds) {
    group(kind.label, () {
      late File file;
      setUp(() => file = File(p.join(tmp.path, 'store.json')));

      for (final (label, bytes) in [
        ('truncated JSON', utf8.encode('[{"name":"mine"},')),
        ('not a list', utf8.encode('{"name":"mine"}')),
        ('invalid UTF-8', [0x5b, 0xff, 0xfe, 0x5d]),
      ]) {
        test('$label is copied before a save replaces it', () async {
          file.writeAsBytesSync(bytes);
          expect(await kind.load(file.path), kind.fallback);
          expect(file.readAsBytesSync(), bytes);

          await kind.save(file.path, ['new']);
          expect(await kind.load(file.path), ['new']);
          expect(copies().single.readAsBytesSync(), bytes);
          expect(p.basename(copies().single.path),
              matches(r'^store\.json\.corrupt-\d+$'));
        });
      }

      test('one bad entry is skipped, the rest load, and a copy is kept',
          () async {
        final raw = jsonEncode([
          kind.entry('a'),
          {'name': 7},
          'junk',
          kind.entry('b'),
        ]);
        file.writeAsStringSync(raw);
        expect(await kind.load(file.path), ['a', 'b']);
        await kind.save(file.path, ['a', 'b', 'c']);
        expect(await kind.load(file.path), ['a', 'b', 'c']);
        expect(copies().single.readAsStringSync(), raw);
      });

      test('the same bad data is copied once, different bad data again',
          () async {
        file.writeAsStringSync('bad 1');
        await Future.wait([kind.load(file.path), kind.load(file.path)]);
        await kind.load(file.path);
        expect(copies(), hasLength(1));

        file.writeAsStringSync('bad 2');
        await kind.load(file.path);
        expect(copies().map((f) => f.readAsStringSync()).toSet(),
            {'bad 1', 'bad 2'});
      });

      test('a save with no load before it keeps a copy too', () async {
        file.writeAsStringSync('bad');
        await kind.save(file.path, ['new']);
        expect(await kind.load(file.path), ['new']);
        expect(copies().single.readAsStringSync(), 'bad');
      });

      test('nothing is overwritten when the copy cannot be made', () async {
        // Long enough that the copy's longer name is refused by the file
        // system while the save's shorter temp name would still be accepted.
        final long = File(p.join(tmp.path, '${'n' * 230}.json'));
        await kind.save(long.path, ['probe']);
        expect(await kind.load(long.path), ['probe'],
            reason: 'saving works at this name length');

        long.writeAsStringSync('bad');
        expect(await kind.load(long.path), kind.fallback);
        await kind.save(long.path, ['new']);
        expect(long.readAsStringSync(), 'bad');
      });

      test('a file that cannot be read is never overwritten', () async {
        final raw = jsonEncode([kind.entry('mine')]);
        file.writeAsStringSync(raw);
        chmod('000', file.path);
        expect(await kind.load(file.path), kind.fallback);
        await kind.save(file.path, ['new']);
        chmod('600', file.path);
        expect(file.readAsStringSync(), raw);

        // Readable again, but a caller may still hold the empty list from the
        // failed load: its save must leave the old data recoverable.
        await kind.save(file.path, ['new']);
        expect(file.readAsStringSync(), raw);
        expect(await kind.load(file.path), ['mine']);
        await kind.save(file.path, ['new']);
        expect(await kind.load(file.path), ['new']);
        expect(copies().single.readAsStringSync(), raw);
      }, skip: Platform.isWindows ? 'needs chmod' : false);

      test('an empty list and good data make no copy', () async {
        file.writeAsStringSync('[]');
        expect(await kind.load(file.path), isEmpty);
        await kind.save(file.path, ['a']);
        await kind.save(file.path, ['a', 'b']);
        expect(await kind.load(file.path), ['a', 'b']);
        expect(copies(), isEmpty);
      });

      test('a missing or empty file behaves as a first run', () async {
        final first = await kind.load(file.path);
        expect(file.existsSync(), isFalse);
        file.writeAsStringSync('');
        expect(await kind.load(file.path), first);
        await kind.save(file.path, ['a']);
        expect(await kind.load(file.path), ['a']);
        expect(copies(), isEmpty);
      });
    });
  }

  test('reset to defaults works on unreadable styles, with a copy', () async {
    final file = File(p.join(tmp.path, 'styles.json'))
      ..writeAsStringSync('bad');
    await StyleStorage.loadStyles(file.path);
    final defaults = await StyleStorage.resetToDefaults(file.path);
    expect(defaults.length, greaterThan(1));
    expect((await StyleStorage.loadStyles(file.path)).length, defaults.length);
    expect(copies().single.readAsStringSync(), 'bad');
  });

  test('reset to defaults works even when the file cannot be read', () async {
    final file = File(p.join(tmp.path, 'styles.json'))
      ..writeAsStringSync('[]');
    chmod('000', file.path);
    await StyleStorage.loadStyles(file.path);
    final defaults = await StyleStorage.resetToDefaults(file.path);
    expect((await StyleStorage.loadStyles(file.path)).length, defaults.length);
    await StyleStorage.saveStyles(file.path, [PromptStyle(name: 'mine')]);
    expect((await StyleStorage.loadStyles(file.path)).single.name, 'mine');
  }, skip: Platform.isWindows ? 'needs chmod' : false);
}
