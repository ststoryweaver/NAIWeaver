import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/output_migration_service.dart';
import 'package:naiweaver/core/utils/migration_planner.dart';
import 'package:naiweaver/features/tools/canvas/services/canvas_gallery_service.dart';
import 'package:path/path.dart' as p;

const _json = '{"sessionId":"s","sourceWidth":1,"sourceHeight":1,'
    '"activeLayerId":"q","layers":[{"id":"q","name":"q","hasImage":true}]}';
const _tempName = '.naiweaver_move.tmp';

/// Name collisions while moving a library: no distinct content may be lost.
void main() {
  late Directory tmp;
  late String source;
  late String dest;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('migration_conflict_');
    source = p.join(tmp.path, 'src');
    dest = p.join(tmp.path, 'dst');
    Directory(source).createSync();
    Directory(dest).createSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  void put(String root, Map<String, String> files) {
    files.forEach((rel, content) => File(p.join(root, rel))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content));
  }

  Map<String, String> tree(String root) => {
        for (final f
            in Directory(root).listSync(recursive: true).whereType<File>())
          p.relative(f.path, from: root).replaceAll('\\', '/'):
              f.readAsStringSync(),
      };

  Future<MigrationPlan> plan() async => planMigration(
        source: await OutputMigrationService.scanDir(source),
        destination: await OutputMigrationService.scanDir(dest),
      );

  Future<OutputMigrationResult> move({
    MigrationPlan? withPlan,
    void Function(int, int)? onProgress,
    bool Function()? shouldCancel,
    void Function(String, String)? onRenamed,
  }) async =>
      OutputMigrationService.run(
        sourceDir: source,
        destDir: dest,
        plan: withPlan ?? await plan(),
        onProgress: onProgress,
        shouldCancel: shouldCancel,
        onRenamed: onRenamed,
      );

  Map<String, String> canvas(String name, String tag) => {
        '$name.canvas.json': _json.replaceFirst('"s"', '"$tag"'),
        '$name.canvas.layer_q.png': '$tag layer',
        '$name.canvas.src': '$tag src',
        '$name.png': '$tag png',
      };

  Future<void> expectCanvasOpens(String name, String tag) async {
    final s =
        await CanvasGalleryService.loadSession(p.join(dest, '$name.png'));
    expect(s, isNotNull);
    expect(s!.sessionId, tag);
    expect(String.fromCharCodes(s.sourceImageBytes), '$tag src');
    expect(String.fromCharCodes(s.layers.single.imageBytes!), '$tag layer');
  }

  test('same size, different contents: both survive', () async {
    put(source, {'d/a.png': '123'});
    put(dest, {'d/a.png': '999'});
    final r = await move();
    expect(tree(dest), {'d/a.png': '999', 'd/a_(2).png': '123'});
    expect(tree(source), isEmpty);
    expect((r.moved, r.renamed, r.failed), (1, 1, 0));
  });

  test('different size, not a partial copy: both survive', () async {
    put(source, {'a.png': '123', 'b.png': '123'});
    put(dest, {'a.png': '99999', 'b.png': '9'});
    final r = await move();
    expect(tree(dest), {
      'a.png': '99999',
      'a_(2).png': '123',
      'b.png': '9',
      'b_(2).png': '123',
    });
    expect(tree(source), isEmpty);
    expect(r.renamed, 2);
  });

  test('a longer destination that starts with the source is unrelated',
      () async {
    put(source, {'a.png': '123'});
    put(dest, {'a.png': '12345'});
    await move();
    expect(tree(dest), {'a.png': '12345', 'a_(2).png': '123'});
  });

  test('contents are compared beyond the first read chunk', () async {
    final big = 'x' * (3 * 1024 * 1024);
    put(source, {'a.png': '${big}1', 'b.png': '${big}1'});
    put(dest, {'a.png': '${big}2', 'b.png': big});
    final r = await move();
    expect(r.renamed, 1);
    final t = tree(dest);
    expect(t.keys, unorderedEquals(['a.png', 'a_(2).png', 'b.png']));
    expect(t['a.png']!.endsWith('2'), isTrue);
    expect(t['a_(2).png']!.endsWith('1'), isTrue);
    expect(t['b.png']!.length, big.length + 1);
  });

  test('a file landing at the destination after planning is kept', () async {
    put(source, {'a.png': '123', 'b.png': '123', 'c.png': '123'});
    final stale = await plan();
    put(dest, {'a.png': '7777'});
    var dropped = false;
    final r = await move(
      withPlan: stale,
      onProgress: (done, _) {
        if (!dropped) put(dest, {'c.png': '888'});
        dropped = true;
      },
    );
    expect(tree(dest), {
      'a.png': '7777',
      'a_(2).png': '123',
      'b.png': '123',
      'c.png': '888',
      'c_(2).png': '123',
    });
    expect((r.moved, r.renamed, r.failed), (3, 2, 0));
  });

  test('a destination replaced after planning as verified is not trusted',
      () async {
    put(source, {'a.png': '123'});
    put(dest, {'a.png': '123'});
    final stale = await plan();
    put(dest, {'a.png': '456'});
    await move(withPlan: stale);
    expect(tree(dest), {'a.png': '456', 'a_(2).png': '123'});
  });

  test('the free name avoids names taken on either side', () async {
    put(source, {'a.png': '123', 'a_(2).png': 'two'});
    put(dest, {'a.png': '999', 'a_(3).png': 'three'});
    final r = await move();
    expect(tree(dest), {
      'a.png': '999',
      'a_(2).png': 'two',
      'a_(3).png': 'three',
      'a_(4).png': '123',
    });
    expect(r.renamed, 1);
  });

  test('resuming after a rename does not copy the file twice', () async {
    put(source, {'a.png': '123'});
    put(dest, {'a.png': '999', 'a_(2).png': '123'});
    await move();
    expect(tree(dest), {'a.png': '999', 'a_(2).png': '123'});
    expect(tree(source), isEmpty);
  });

  test('renames are reported, also when the run then fails or is cancelled',
      () async {
    put(source, {'d/a.png': '123', 'b.png': 'b', 'c.png': 'c', 'e.png': 'e'});
    put(dest, {'d/a.png': '999', 'b.png': 'b', 'c.png': 'other'});
    final renames = <(String, String)>[];
    final r = await move(
      onRenamed: (from, to) => renames.add((from, to)),
      shouldCancel: () => renames.length == 2,
    );
    expect(r.cancelled, isTrue);
    expect(renames, [('c.png', 'c_(2).png'), ('a.png', 'a_(2).png')]);

    // Interrupted after the copy: the resumed run reports it again.
    renames.clear();
    put(source, {'c.png': 'c', 'f.png': 'f'});
    Directory(p.join(dest, 'f.png')).createSync();
    final second = await move(onRenamed: (from, to) => renames.add((from, to)));
    expect(second.failed, 1);
    expect(renames, [('c.png', 'c_(2).png')]);
  });

  test('a canvas and its sidecars are renamed together', () async {
    for (final conflict in ['c.png', 'c.canvas.json', 'c.canvas.src']) {
      put(source, canvas('c', 'mine'));
      put(dest, {conflict: 'unrelated'});
      final r = await move();
      final t = tree(dest);
      expect(t, {conflict: 'unrelated', ...canvas('c_(2)', 'mine')});
      expect(tree(source), isEmpty);
      expect((r.moved, r.renamed), (4, 4));
      await expectCanvasOpens('c_(2)', 'mine');
      Directory(dest)
        ..deleteSync(recursive: true)
        ..createSync();
    }
  });

  test('two canvases with one name both still open', () async {
    put(source, canvas('c', 'mine'));
    put(dest, canvas('c', 'other'));
    await move();
    await expectCanvasOpens('c', 'other');
    await expectCanvasOpens('c_(2)', 'mine');
  });

  test('a renamed image is not attached to foreign sidecars', () async {
    put(source, {'c.png': 'plain'});
    put(dest, {'c.png': 'x', 'c_(2).canvas.json': 'foreign'});
    await move();
    expect(tree(dest)['c_(3).png'], 'plain');
  });

  test('an interrupted canvas move without conflicts is completed', () async {
    // What earlier versions left behind: some members moved, one partial.
    final all = canvas('c', 'mine');
    put(dest, {
      'c.canvas.json': all['c.canvas.json']!,
      'c.canvas.layer_q.png': 'mine l',
    });
    put(source, {...all}..remove('c.canvas.json'));
    final r = await move();
    expect(tree(dest), all);
    expect(tree(source), isEmpty);
    expect(r.renamed, 0);
    await expectCanvasOpens('c', 'mine');
  });

  test('an interrupted renamed canvas resumes under the same name', () async {
    final all = canvas('c', 'mine');
    final renamed = canvas('c_(2)', 'mine');
    // Interrupted while copying.
    put(dest, {
      'c.canvas.json': 'unrelated',
      'c_(2).canvas.json': renamed['c_(2).canvas.json']!,
    });
    put(source, all);
    await move();
    expect(tree(dest), {'c.canvas.json': 'unrelated', ...renamed});
    // Interrupted while deleting the originals.
    put(source, {
      'c.canvas.src': all['c.canvas.src']!,
      'c.png': all['c.png']!,
    });
    await move();
    expect(tree(dest), {'c.canvas.json': 'unrelated', ...renamed});
    expect(tree(source), isEmpty);
    await expectCanvasOpens('c_(2)', 'mine');
  });

  test('an image landing while a canvas is being copied renames all of it',
      () async {
    final files = {
      ...canvas('c', 'mine'),
      for (var i = 0; i < 80; i++) 'c.canvas.layer_x$i.png': 'x$i',
    };
    put(source, files);
    final running = move();
    while (!File(p.join(dest, 'c.canvas.json')).existsSync()) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(File(p.join(dest, 'c.png')).existsSync(), isFalse);
    put(dest, {'c.png': 'new render'});
    final r = await running;
    expect((r.moved, r.renamed, r.failed), (84, 84, 0));
    expect(tree(dest), {
      'c.png': 'new render',
      for (final e in files.entries)
        e.key.replaceFirst('c.', 'c_(2).'): e.value,
    });
    expect(tree(source), isEmpty);
  });

  test('a destination file that links to the source is not "copied"',
      () async {
    put(source, {'a.png': '123'});
    Link(p.join(dest, 'a.png')).createSync(p.join(source, 'a.png'));
    final r = await move();
    expect(r.failed, 1);
    expect(tree(source), {'a.png': '123'});
  }, skip: Platform.isWindows);

  test('cancelling never splits a canvas, and a rerun finishes', () async {
    put(source, {'a.png': 'a', ...canvas('c', 'mine'), 'z.png': 'z'});
    put(dest, {'c.png': 'unrelated', 'z.png': 'other'});
    var done = 0;
    final r = await move(
      onProgress: (d, _) => done = d,
      shouldCancel: () => done >= 2,
    );
    expect(r.cancelled, isTrue);
    expect(r.moved, 5);
    expect(tree(source), {'z.png': 'z'});
    await expectCanvasOpens('c_(2)', 'mine');
    await move();
    expect(tree(source), isEmpty);
    expect(tree(dest), {
      'a.png': 'a',
      'c.png': 'unrelated',
      ...canvas('c_(2)', 'mine'),
      'z.png': 'other',
      'z_(2).png': 'z',
    });
  });

  test('a canvas that cannot be fully copied stays whole at the source',
      () async {
    put(source, canvas('c', 'mine'));
    Directory(p.join(dest, 'c.png')).createSync();
    final r = await move();
    expect(r.failed, 4);
    expect(r.moved, 0);
    expect(tree(source), canvas('c', 'mine'));
    expect(tree(dest), isEmpty);
  });

  test('own leftover temp is ignored and removed, other .tmp files move',
      () async {
    put(source, {'a.png': '123', _tempName: 'junk', 'keep.tmp': 'user'});
    put(dest, {_tempName: 'half', 'mine.tmp': 'user2'});
    final scanned = await OutputMigrationService.scanDir(source);
    expect(scanned.map((f) => f.relPath),
        unorderedEquals(['a.png', 'keep.tmp']));
    await move();
    expect(tree(source), isEmpty);
    expect(tree(dest),
        {'a.png': '123', 'keep.tmp': 'user', 'mine.tmp': 'user2'});
  });

  test('refuses a destination that is a link to the source', () async {
    put(source, {'a.png': '123'});
    final link = p.join(tmp.path, 'link');
    Link(link).createSync(source);
    final pl = planMigration(
      source: await OutputMigrationService.scanDir(source),
      destination: await OutputMigrationService.scanDir(link),
    );
    await expectLater(
      OutputMigrationService.run(sourceDir: source, destDir: link, plan: pl),
      throwsArgumentError,
    );
    expect(tree(source), {'a.png': '123'});
  }, skip: Platform.isWindows);
}
