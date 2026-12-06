import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/providers/reference_library_notifier.dart';
import 'package:naiweaver/core/services/reference_library_service.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';
import 'package:naiweaver/features/vibe_transfer/models/vibe_transfer.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

final png = Uint8List.fromList(
    [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3]);
final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 4, 5, 6]);

SavedDirectorRef ref(String name, Uint8List bytes, {String? id}) =>
    SavedDirectorRef(
      id: id,
      name: name,
      reference: DirectorReference(
        id: 'r_$name',
        originalImageBytes: bytes,
        processedBase64: '',
        type: DirectorReferenceType.outfit,
        strength: 0.4,
        preferSameOutfit: true,
      ),
      savedAt: DateTime.utc(2026, 1, 2),
    );

SavedVibeTransfer vibe(String name, Uint8List bytes) => SavedVibeTransfer(
      name: name,
      vibe: VibeTransfer(
        id: 'v_$name',
        originalImageBytes: bytes,
        processedPreview: bytes,
        vibeVectorBase64: 'VEC',
        strength: 0.3,
      ),
      savedAt: DateTime.utc(2026, 1, 3),
    );

/// The pre-split format: one JSON object, images inlined, no ids.
String legacyBlob(List<SavedDirectorRef> refs, List<SavedVibeTransfer> vibes) {
  Map<String, dynamic> noId(Map<String, dynamic> j) => j..remove('id');
  return jsonEncode({
    'directorRefs': refs.map((r) => noId(r.toJson())).toList(),
    'vibeTransfers': vibes.map((v) => noId(v.toJson())).toList(),
  });
}

void main() {
  late Directory tmp;
  late FileReferenceLibraryStorage storage;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('ref_lib_test_');
    storage = FileReferenceLibraryStorage(baseDir: tmp.path);
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  List<String> imageFiles() {
    final dir = Directory(storage.imagesDir);
    if (!dir.existsSync()) return [];
    return dir.listSync().map((e) => p.basename(e.path)).toList()..sort();
  }

  group('migration from the single-blob file', () {
    test('splits images into files, keeps data, renames the old file',
        () async {
      await File(storage.legacyPath).writeAsString(legacyBlob(
          [ref('a', png), ref('b', jpeg)], [vibe('v', jpeg)]));

      final lib = await storage.load();
      expect(lib.directorRefs.map((r) => r.name), ['a', 'b']);
      expect(lib.vibeTransfers.single.name, 'v');
      expect(lib.directorRefs[1].reference.originalImageBytes, jpeg);
      expect(lib.directorRefs[0].reference.type, DirectorReferenceType.outfit);
      expect(lib.directorRefs[0].reference.preferSameOutfit, isTrue);

      // New layout on disk, real extensions.
      expect(File(storage.indexPath).existsSync(), isTrue);
      expect(imageFiles(), [
        '${lib.directorRefs[0].id}.png',
        '${lib.directorRefs[1].id}.jpg',
        '${lib.vibeTransfers[0].id}.jpg',
      ]..sort());
      // The index no longer carries base64 images.
      expect(File(storage.indexPath).readAsStringSync(),
          isNot(contains('originalImageBytes')));
      // Old file kept as a backup, not read again.
      expect(File(storage.legacyPath).existsSync(), isFalse);
      expect(File(storage.migratedLegacyPath).existsSync(), isTrue);

      // A fresh instance reads the same library back from the new layout.
      final again =
          await FileReferenceLibraryStorage(baseDir: tmp.path).load();
      expect(again.directorRefs.map((r) => r.id),
          lib.directorRefs.map((r) => r.id));
      expect(again.directorRefs[0].reference.originalImageBytes, png);
      expect(again.vibeTransfers.single.vibe.vibeVectorBase64, 'VEC');
    });

    test('no stored library loads empty and writes nothing', () async {
      final lib = await storage.load();
      expect(lib.directorRefs, isEmpty);
      expect(File(storage.indexPath).existsSync(), isFalse);
    });

    test('a malformed entry survives migration raw', () async {
      final blob = jsonDecode(legacyBlob([ref('ok', png)], [])) as Map;
      (blob['directorRefs'] as List).add({'name': 'broken'});
      await File(storage.legacyPath).writeAsString(jsonEncode(blob));

      final lib = await storage.load();
      expect(lib.directorRefs.single.name, 'ok');
      expect(lib.unreadableDirectorRefs.single['name'], 'broken');
      final index = jsonDecode(File(storage.indexPath).readAsStringSync());
      expect((index['directorRefs'] as List).length, 2);
    });
  });

  group('corrupt files', () {
    test('unparseable index: backup kept, load throws, file untouched',
        () async {
      Directory(storage.libraryDir).createSync(recursive: true);
      File(storage.indexPath).writeAsStringSync('{"directorRefs": [tru');

      await expectLater(
          storage.load(), throwsA(isA<ReferenceLibraryCorruptException>()));
      expect(File('${storage.indexPath}.corrupt').readAsStringSync(),
          '{"directorRefs": [tru');
      expect(File(storage.indexPath).readAsStringSync(),
          '{"directorRefs": [tru');
    });

    test('unparseable legacy file is backed up and not migrated', () async {
      File(storage.legacyPath).writeAsStringSync('not json');
      await expectLater(
          storage.load(), throwsA(isA<ReferenceLibraryCorruptException>()));
      expect(File(storage.legacyPath).readAsStringSync(), 'not json');
      expect(File('${storage.legacyPath}.corrupt').existsSync(), isTrue);
      expect(File(storage.indexPath).existsSync(), isFalse);
    });

    test('a second corruption never overwrites the first backup', () async {
      Directory(storage.libraryDir).createSync(recursive: true);
      File(storage.indexPath).writeAsStringSync('bad 1');
      await expectLater(storage.load(), throwsA(anything));
      File(storage.indexPath).writeAsStringSync('bad 2');
      await expectLater(storage.load(), throwsA(anything));
      expect(File('${storage.indexPath}.corrupt').readAsStringSync(), 'bad 1');
      final backups = Directory(storage.libraryDir)
          .listSync()
          .where((e) => e.path.endsWith('.corrupt'));
      expect(backups.length, 2);
    });

    test('notifier refuses every change after a corrupt load', () async {
      Directory(storage.libraryDir).createSync(recursive: true);
      File(storage.indexPath).writeAsStringSync('garbage');
      final notifier = ReferenceLibraryNotifier(storage);

      expect(await notifier.addDirectorRef(ref('new', png)), isFalse);
      expect(notifier.isReadOnly, isTrue);
      expect(notifier.loadError!.backupPath, '${storage.indexPath}.corrupt');
      expect(await notifier.importEntries(vibes: [vibe('v', png)]), isFalse);
      await notifier.flush();
      expect(File(storage.indexPath).readAsStringSync(), 'garbage');
    });

    /// An index this version must not trust, next to one real image.
    Future<void> writeIndex(Object index) async {
      Directory(storage.imagesDir).createSync(recursive: true);
      File(p.join(storage.imagesDir, 'abc.png')).writeAsBytesSync(png);
      File(storage.indexPath).writeAsStringSync(jsonEncode(index));
    }

    Future<void> expectUntouchedAndReadOnly(String indexBefore) async {
      final notifier = ReferenceLibraryNotifier(storage);
      await notifier.ensureLoaded();
      expect(notifier.isReadOnly, isTrue);
      expect(notifier.loadError, isNotNull);
      expect(notifier.loadError!.backupPath, '${storage.indexPath}.corrupt');
      expect(await notifier.addDirectorRef(ref('new', jpeg)), isFalse);
      expect(await notifier.addVibe(vibe('v', jpeg)), isFalse);
      await notifier.flush();
      expect(imageFiles(), ['abc.png']);
      expect(File(p.join(storage.imagesDir, 'abc.png')).readAsBytesSync(), png);
      expect(File(storage.indexPath).readAsStringSync(), indexBefore);
    }

    test('an index from a newer version is read-only and keeps its images',
        () async {
      final entry = ref('a', png, id: 'abc').toJson(includeImage: false)
        ..['image'] = 'images/abc.png';
      await writeIndex({
        'version': FileReferenceLibraryStorage.formatVersion + 1,
        'entries': [entry],
      });
      await expectUntouchedAndReadOnly(
          File(storage.indexPath).readAsStringSync());
    });

    test('a newer version keeps its images even with familiar fields',
        () async {
      final entry = ref('a', png, id: 'abc').toJson(includeImage: false)
        ..['image'] = 'images/abc.png';
      await writeIndex({
        'version': FileReferenceLibraryStorage.formatVersion + 1,
        'directorRefs': [entry],
        'vibeTransfers': [],
      });
      await expectUntouchedAndReadOnly(
          File(storage.indexPath).readAsStringSync());
    });

    for (final bad in <String, Map<String, Object?>>{
      'directorRefs is a map': {
        'version': 2,
        'directorRefs': {'abc': 'images/abc.png'},
        'vibeTransfers': [],
      },
      'vibeTransfers is a string': {
        'version': 2,
        'directorRefs': [],
        'vibeTransfers': 'images/abc.png',
      },
      'a list field is missing': {'version': 2, 'directorRefs': []},
      'the version is missing': {'directorRefs': [], 'vibeTransfers': []},
      'the version is not a number': {
        'version': '2',
        'directorRefs': [],
        'vibeTransfers': [],
      },
    }.entries) {
      test('an index where ${bad.key} is read-only and keeps its images',
          () async {
        await writeIndex(bad.value);
        await expectUntouchedAndReadOnly(
            File(storage.indexPath).readAsStringSync());
      });
    }

    test('a top-level list is read-only and keeps its images', () async {
      await writeIndex([
        {'image': 'images/abc.png'}
      ]);
      await expectUntouchedAndReadOnly(
          File(storage.indexPath).readAsStringSync());
    });

    test('a missing index never deletes the images it left behind',
        () async {
      Directory(storage.imagesDir).createSync(recursive: true);
      File(p.join(storage.imagesDir, 'abc.png')).writeAsBytesSync(png);
      File(p.join(storage.imagesDir, 'def.jpg')).writeAsBytesSync(jpeg);

      final notifier = ReferenceLibraryNotifier(storage);
      await notifier.ensureLoaded();
      expect(notifier.isReadOnly, isTrue);
      expect(notifier.loadError, isA<ReferenceLibraryIndexMissingException>());
      expect(
          (notifier.loadError! as ReferenceLibraryIndexMissingException)
              .imagesDir,
          storage.imagesDir);
      expect(await notifier.addDirectorRef(ref('new', png)), isFalse);
      await notifier.flush();
      // The storage itself refuses too, so no index ever lands next to
      // images it does not list (the next clean load would delete them).
      await expectLater(
          storage.save(ReferenceLibrary()..directorRefs = [ref('x', png)]),
          throwsStateError);
      expect(File(storage.indexPath).existsSync(), isFalse);

      // A later launch is still read-only, still deleting nothing.
      await expectLater(FileReferenceLibraryStorage(baseDir: tmp.path).load(),
          throwsA(isA<ReferenceLibraryIndexMissingException>()));
      expect(imageFiles(), ['abc.png', 'def.jpg']);
    });

    test('a missing index with an empty images/ folder is a fresh library',
        () async {
      Directory(storage.imagesDir).createSync(recursive: true);
      final notifier = ReferenceLibraryNotifier(storage);
      expect(await notifier.addDirectorRef(ref('a', png)), isTrue);
      await notifier.flush();
      expect(notifier.isReadOnly, isFalse);
      expect(imageFiles(), ['${notifier.directorRefs.single.id}.png']);
    });

    test('missing image keeps the entry raw through later saves', () async {
      final notifier = ReferenceLibraryNotifier(storage);
      await notifier.addDirectorRef(ref('a', png));
      await notifier.addDirectorRef(ref('b', jpeg));
      await notifier.flush();
      final lost = notifier.directorRefs.first;
      File(p.join(storage.imagesDir, '${lost.id}.png')).deleteSync();

      final reopened = ReferenceLibraryNotifier(
          FileReferenceLibraryStorage(baseDir: tmp.path));
      await reopened.ensureLoaded();
      expect(reopened.directorRefs.map((r) => r.name), ['b']);
      await reopened.addVibe(vibe('v', png));
      await reopened.flush();

      final index = jsonDecode(File(storage.indexPath).readAsStringSync());
      expect((index['directorRefs'] as List).map((e) => e['name']),
          containsAll(['a', 'b']));
    });

    test('an image path outside images/ is never read or deleted', () async {
      final outside = File(p.join(tmp.path, 'secret.txt'))
        ..writeAsStringSync('keep me');
      Directory(storage.imagesDir).createSync(recursive: true);
      final entry = ref('evil', png).toJson(includeImage: false)
        ..['image'] = '../secret.txt';
      File(storage.indexPath).writeAsStringSync(jsonEncode({
        'version': 2,
        'directorRefs': [entry],
        'vibeTransfers': [],
      }));

      final lib = await storage.load();
      expect(lib.directorRefs, isEmpty);
      expect(lib.unreadableDirectorRefs, hasLength(1));
      await storage.save(lib);
      expect(outside.readAsStringSync(), 'keep me');
    });
  });

  group('saving', () {
    test('delete removes the image file; reorder rewrites only the index',
        () async {
      final notifier = ReferenceLibraryNotifier(storage);
      await notifier.addDirectorRef(ref('a', png));
      await notifier.addDirectorRef(ref('b', jpeg));
      await notifier.addDirectorRef(ref('c', png));
      await notifier.flush();
      final ids = notifier.directorRefs.map((r) => r.id).toList();
      expect(imageFiles(), hasLength(3));

      final before = File(p.join(storage.imagesDir, '${ids[0]}.png'))
          .lastModifiedSync();
      await notifier.moveDirectorRef(ids[2], beforeId: ids[0]);
      await notifier.flush();
      expect(notifier.directorRefs.map((r) => r.name), ['c', 'a', 'b']);
      expect(
          File(p.join(storage.imagesDir, '${ids[0]}.png')).lastModifiedSync(),
          before);

      await notifier.removeDirectorRef(ids[1]);
      await notifier.flush();
      expect(imageFiles(), ['${ids[0]}.png', '${ids[2]}.png']..sort());

      final reloaded =
          await FileReferenceLibraryStorage(baseDir: tmp.path).load();
      expect(reloaded.directorRefs.map((r) => r.name), ['c', 'a']);
    });

    test('rapid changes are coalesced and all land on disk', () async {
      final notifier = ReferenceLibraryNotifier(storage);
      await Future.wait([
        for (var i = 0; i < 20; i++) notifier.addDirectorRef(ref('r$i', png)),
      ]);
      await notifier.flush();
      final reloaded =
          await FileReferenceLibraryStorage(baseDir: tmp.path).load();
      expect(reloaded.directorRefs, hasLength(20));
      expect(imageFiles(), hasLength(20));
      expect(
          Directory(storage.libraryDir)
              .listSync(recursive: true)
              .where((e) => e.path.endsWith('.tmp')),
          isEmpty);
    });

    test('stray files in images/ are cleaned up on load', () async {
      final notifier = ReferenceLibraryNotifier(storage);
      await notifier.addDirectorRef(ref('a', png));
      await notifier.flush();
      File(p.join(storage.imagesDir, 'orphan.png')).writeAsBytesSync(png);
      File(p.join(storage.imagesDir, 'x.png.1_2.tmp')).writeAsBytesSync(png);

      await FileReferenceLibraryStorage(baseDir: tmp.path).load();
      expect(imageFiles(), ['${notifier.directorRefs.single.id}.png']);
    });

    test('import replaces by name and gives imported entries fresh ids',
        () async {
      final notifier = ReferenceLibraryNotifier(storage);
      await notifier.addDirectorRef(ref('same', png, id: 'fixed'));
      await notifier.addDirectorRef(ref('other', png));
      await notifier.importEntries(
          refs: [ref('same', jpeg, id: 'fixed'), ref('new', png)]);
      await notifier.flush();

      final names = notifier.directorRefs.map((r) => r.name).toList();
      expect(names, ['same', 'other', 'new']);
      final same = notifier.directorRefs.first;
      expect(same.id, isNot('fixed'));
      expect(same.reference.originalImageBytes, jpeg);
      expect(imageFiles(), contains('${same.id}.jpg'));
      expect(imageFiles(), isNot(contains('fixed.png')));
    });

    test('duplicate ids in the index are split apart on load', () async {
      Directory(storage.imagesDir).createSync(recursive: true);
      File(p.join(storage.imagesDir, 'a.png')).writeAsBytesSync(png);
      File(p.join(storage.imagesDir, 'b.jpg')).writeAsBytesSync(jpeg);
      Map<String, dynamic> entry(String name, String image) =>
          ref(name, png, id: 'dup').toJson(includeImage: false)
            ..['image'] = image;
      File(storage.indexPath).writeAsStringSync(jsonEncode({
        'version': 2,
        'directorRefs': [entry('one', 'images/a.png'), entry('two', 'images/b.jpg')],
        'vibeTransfers': [],
      }));

      final lib = await storage.load();
      expect(lib.directorRefs.map((r) => r.id).toSet(), hasLength(2));
      expect(lib.directorRefs[1].reference.originalImageBytes, jpeg);
      await storage.save(lib);
      // Both images survive: each entry still owns its own file.
      expect(imageFiles(), ['a.png', 'b.jpg']);
    });
  });

  group('web (single preferences blob)', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('round-trips through KvStore', () async {
      // KvStore only routes to SharedPreferences on web; exercise the blob
      // codec directly with a file path instead.
      final kv = KvReferenceLibraryStorage(
          legacyPath: p.join(tmp.path, 'reference_library.json'));
      final lib = ReferenceLibrary(directorRefs: [ref('a', jpeg)]);
      await kv.save(lib);
      final back = await kv.load();
      expect(back.directorRefs.single.id, lib.directorRefs.single.id);
      expect(back.directorRefs.single.reference.originalImageBytes, jpeg);
    });

    test('corrupt blob is backed up and load throws', () async {
      final path = p.join(tmp.path, 'reference_library.json');
      File(path).writeAsStringSync('{oops');
      final kv = KvReferenceLibraryStorage(legacyPath: path);
      await expectLater(
          kv.load(), throwsA(isA<ReferenceLibraryCorruptException>()));
      expect(File('$path.corrupt').readAsStringSync(), '{oops');
      expect(File(path).readAsStringSync(), '{oops');
    });
  });
}
