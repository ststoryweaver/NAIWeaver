import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/kv_store.dart';
import 'package:naiweaver/core/services/kv_store_io.dart' as io_backend;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tmp = await Directory.systemTemp.createTemp('kv_store_test_');
  });

  tearDown(() async {
    if (await tmp.exists()) {
      await tmp.delete(recursive: true);
    }
  });

  group('KvStore (native)', () {
    test('returns null when file does not exist', () async {
      final result = await KvStore.readString(
        path: p.join(tmp.path, 'missing.json'),
        prefsKey: 'kv_test_missing',
      );
      expect(result, isNull);
    });

    test('round-trips a string via the file backend', () async {
      final path = p.join(tmp.path, 'value.json');
      await KvStore.writeString(
        path: path,
        prefsKey: 'kv_test_value',
        value: '{"a":1}',
      );

      expect(await File(path).exists(), isTrue);
      expect(await File(path).readAsString(), '{"a":1}');

      final read = await KvStore.readString(
        path: path,
        prefsKey: 'kv_test_value',
      );
      expect(read, '{"a":1}');
    });

    test('overwrites existing file content', () async {
      final path = p.join(tmp.path, 'value.json');
      await KvStore.writeString(path: path, prefsKey: 'k', value: 'first');
      await KvStore.writeString(path: path, prefsKey: 'k', value: 'second');
      expect(await KvStore.readString(path: path, prefsKey: 'k'), 'second');
    });

    test('creates parent directories on write', () async {
      final path = p.join(tmp.path, 'nested', 'deeper', 'file.json');
      await KvStore.writeString(path: path, prefsKey: 'k', value: 'hi');
      expect(await File(path).exists(), isTrue);
    });

    test('treats empty file as null', () async {
      final path = p.join(tmp.path, 'empty.json');
      await File(path).writeAsString('');
      expect(
        await KvStore.readString(path: path, prefsKey: 'k'),
        isNull,
      );
    });

    test('exists() reflects file presence', () async {
      final path = p.join(tmp.path, 'present.json');
      expect(await KvStore.exists(path: path, prefsKey: 'k'), isFalse);
      await KvStore.writeString(path: path, prefsKey: 'k', value: 'x');
      expect(await KvStore.exists(path: path, prefsKey: 'k'), isTrue);
    });

    test('remove() deletes the file', () async {
      final path = p.join(tmp.path, 'gone.json');
      await KvStore.writeString(path: path, prefsKey: 'k', value: 'x');
      await KvStore.remove(path: path, prefsKey: 'k');
      expect(await File(path).exists(), isFalse);
    });

    test('remove() of missing file is a no-op', () async {
      await KvStore.remove(
        path: p.join(tmp.path, 'never_existed.json'),
        prefsKey: 'k',
      );
    });
    test('overlapping writes leave one complete value and no temp files',
        () async {
      final path = p.join(tmp.path, 'race.json');
      final a = 'a' * 200000;
      final b = 'b' * 200000;
      await Future.wait([
        KvStore.writeString(path: path, prefsKey: 'k', value: a),
        KvStore.writeString(path: path, prefsKey: 'k', value: b),
      ]);
      // Writes to one path are queued, so the last call wins.
      expect(await File(path).readAsString(), b);
      final leftovers = tmp
          .listSync()
          .where((e) => e.path.endsWith('.tmp'))
          .toList();
      expect(leftovers, isEmpty);
    });

    test('a failed write keeps the previous file intact', () async {
      final path = p.join(tmp.path, 'keep.json');
      await KvStore.writeString(path: path, prefsKey: 'k', value: 'original');
      await expectLater(
        io_backend.writeFileAtomic(path, (f) async {
          await f.writeAsString('partial');
          throw const FileSystemException('disk full');
        }),
        throwsA(isA<FileSystemException>()),
      );
      expect(await File(path).readAsString(), 'original');
      expect(tmp.listSync().where((e) => e.path.endsWith('.tmp')), isEmpty);
    });

    List<String> temps() => tmp
        .listSync()
        .where((e) => e.path.endsWith('.tmp'))
        .map((e) => p.basename(e.path))
        .toList();

    test('a refused rename is retried until it goes through', () async {
      final path = p.join(tmp.path, 'retry.json');
      await KvStore.writeString(path: path, prefsKey: 'k', value: 'old');
      var calls = 0;
      await io_backend.writeFileAtomic(
        path,
        (f) => f.writeAsString('new', flush: true),
        retryDelays: const [Duration.zero, Duration.zero, Duration.zero],
        rename: (t, target) async {
          if (++calls < 3) {
            throw PathAccessException(
                target, const OSError('Access is denied', 5));
          }
          await t.rename(target);
        },
      );
      expect(calls, 3);
      expect(await File(path).readAsString(), 'new');
      expect(temps(), isEmpty);
    });

    test('a rename that keeps failing removes the temp file and rethrows',
        () async {
      final path = p.join(tmp.path, 'stuck.json');
      await KvStore.writeString(path: path, prefsKey: 'k', value: 'old');
      var calls = 0;
      await expectLater(
        io_backend.writeFileAtomic(
          path,
          (f) => f.writeAsString('new', flush: true),
          retryDelays: const [Duration.zero, Duration.zero],
          rename: (t, target) async {
            calls++;
            throw PathAccessException(
                target, const OSError('Access is denied', 5));
          },
        ),
        throwsA(isA<PathAccessException>()),
      );
      expect(calls, 3);
      expect(await File(path).readAsString(), 'old');
      expect(temps(), isEmpty);
    });

    test('a non-filesystem rename error is not retried', () async {
      final path = p.join(tmp.path, 'bug.json');
      var calls = 0;
      await expectLater(
        io_backend.writeFileAtomic(
          path,
          (f) => f.writeAsString('new', flush: true),
          retryDelays: const [Duration.zero, Duration.zero],
          rename: (t, target) async {
            calls++;
            throw StateError('bug');
          },
        ),
        throwsStateError,
      );
      expect(calls, 1);
      expect(temps(), isEmpty);
    });

    test('a write succeeds once another handle on the target is released',
        () async {
      final path = p.join(tmp.path, 'held.json');
      await KvStore.writeString(path: path, prefsKey: 'k', value: 'old');
      // An open handle (as OneDrive, Defender or a backup tool would hold)
      // makes Windows refuse to replace the file.
      final handle = await File(path).open();
      Future<void>.delayed(const Duration(milliseconds: 100), handle.close);
      await KvStore.writeString(path: path, prefsKey: 'k', value: 'new');
      expect(await File(path).readAsString(), 'new');
      expect(temps(), isEmpty);
    }, skip: Platform.isWindows ? false : 'only Windows locks open files');

    test('stale temp files of the same target are swept; others are not',
        () async {
      final path = p.join(tmp.path, 'sweep.json');
      final old = DateTime.now().subtract(const Duration(hours: 2));
      File staleTemp(String name) => File(p.join(tmp.path, name))
        ..writeAsStringSync('x')
        ..setLastModifiedSync(old);
      staleTemp('sweep.json.123_4.tmp');
      staleTemp('other.json.123_4.tmp');
      staleTemp('sweep.json.backup.tmp');
      File(p.join(tmp.path, 'sweep.json.456_7.tmp')).writeAsStringSync('new');

      await KvStore.writeString(path: path, prefsKey: 'k', value: 'v');
      expect(temps()..sort(), [
        'other.json.123_4.tmp',
        'sweep.json.456_7.tmp',
        'sweep.json.backup.tmp',
      ]);
    });
  });
}
