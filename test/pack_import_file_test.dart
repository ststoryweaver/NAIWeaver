import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/pack_service.dart';
import 'package:naiweaver/core/services/presets.dart';
import 'package:naiweaver/core/services/reference_library_service.dart';
import 'package:naiweaver/core/services/styles.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';
import 'package:naiweaver/features/gallery/models/gallery_album.dart';
import 'package:naiweaver/features/vibe_transfer/models/vibe_transfer.dart';

DirectorReference _ref(List<int> image) => DirectorReference(
  id: 'r',
  originalImageBytes: Uint8List.fromList(image),
  processedBase64: '',
);

VibeTransfer _vibe(List<int> image) => VibeTransfer(
  id: 'v',
  originalImageBytes: Uint8List.fromList(image),
  processedPreview: Uint8List.fromList(image),
  vibeVectorBase64: 'AAAA',
);

GenerationPreset _preset(String name, List<int> image) => GenerationPreset(
  name: name,
  prompt: 'a quiet harbour at dawn',
  negativePrompt: 'blurry',
  width: 832,
  height: 1216,
  scale: 5,
  steps: 28,
  sampler: 'k_euler',
  smea: false,
  smeaDyn: false,
  decrisper: false,
  directorReferences: [_ref(image)],
  vibeTransfers: [_vibe(image)],
);

Uint8List _packBytes() => PackService.exportPack(
  name: 'Harbour',
  description: 'test pack',
  presets: [
    _preset('dawn', [1, 2, 3]),
    _preset('dusk', [4, 5]),
  ],
  styles: [PromptStyle(name: 'ink', prefix: 'ink, ', suffix: '')],
  wildcards: {'weather.txt': 'rain\nfog'},
  savedRefs: [
    SavedDirectorRef(
      name: 'boat',
      reference: _ref([7, 8, 9]),
      savedAt: DateTime.utc(2026),
    ),
  ],
  savedVibes: [
    SavedVibeTransfer(
      name: 'mist',
      vibe: _vibe([6, 6]),
      savedAt: DateTime.utc(2026),
    ),
  ],
  galleryAlbums: [
    GalleryAlbum(id: 'a', name: 'Boats', imageBasenames: {'x.png'}),
  ],
  settings: {'gallery_grid_columns': 4},
);

/// Everything a pack holds, in a comparable form.
String _dump(PackContents c) => jsonEncode({
  'manifest': c.manifest.toJson(),
  'presets': [for (final p in c.presets) p.toJson()],
  'styles': [for (final s in c.styles) s.toJson()],
  'wildcards': c.wildcards,
  'refs': [for (final r in c.savedRefs) r.toJson()],
  'vibes': [for (final v in c.savedVibes) v.toJson()],
  'albums': [for (final a in c.galleryAlbums) a.toJson()],
  'settings': c.settings,
});

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('naiw_pack'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<File> write(String name, List<int> bytes) =>
      File('${dir.path}/$name').writeAsBytes(bytes);

  final notAPack = throwsA(isA<PackFormatException>());

  test('importing by path gives the same contents as by bytes', () async {
    final bytes = _packBytes();
    final file = await write('a.vpack', bytes);

    final fromBytes = PackService.importPack(bytes);
    final fromPath = await PackService.importPackFile(file.path);

    expect(_dump(fromPath), _dump(fromBytes));
    expect(fromPath.presets, hasLength(2));
    final dawn = fromPath.presets.firstWhere((p) => p.name == 'dawn');
    expect(dawn.directorReferences.single.originalImageBytes, [1, 2, 3]);
    expect(dawn.vibeTransfers.single.originalImageBytes, [1, 2, 3]);
    expect(fromPath.savedRefs.single.reference.originalImageBytes, [7, 8, 9]);
  });

  test('a legacy pack with inline images and no manifest imports', () async {
    final archive = Archive()
      ..addFile(
        ArchiveFile.string(
          'presets/old.json',
          jsonEncode(_preset('old', [5, 5]).toJson()),
        ),
      );
    final file = await write('old.vpack', ZipEncoder().encode(archive));

    final contents = await PackService.importPackFile(file.path);
    expect(contents.manifest.name, 'Unnamed Pack');
    expect(
      contents.presets.single.directorReferences.single.originalImageBytes,
      [5, 5],
    );
  });

  test('a preset whose image is missing from the pack is skipped', () {
    final json = _preset('gone', [1]).toJson();
    (json['directorReferences'] as List).first['originalImageBytes'] =
        '@ref:nope.png';
    final archive = Archive()
      ..addFile(ArchiveFile.string('presets/gone.json', jsonEncode(json)))
      ..addFile(ArchiveFile.string('wildcards/w.txt', 'a'));
    final contents = PackService.importPack(ZipEncoder().encodeBytes(archive));
    expect(contents.presets, isEmpty);
    expect(contents.wildcards, {'w.txt': 'a'});
  });

  test('unsafe entry names are still ignored', () async {
    final archive = Archive()
      ..addFile(ArchiveFile.string('wildcards/ok.txt', 'fine'))
      ..addFile(ArchiveFile.string('wildcards/../evil.txt', 'x'))
      ..addFile(ArchiveFile.string('wildcards//abs.txt', 'x'))
      ..addFile(ArchiveFile.string(r'wildcards/a\b.txt', 'x'))
      ..addFile(ArchiveFile.string('wildcards/C:evil.txt', 'x'));
    final file = await write('unsafe.vpack', ZipEncoder().encode(archive));
    final contents = await PackService.importPackFile(file.path);
    expect(contents.wildcards, {'ok.txt': 'fine'});
  });

  test('files that are not packs, or are damaged, fail cleanly', () async {
    final good = _packBytes();
    final flipped = Uint8List.fromList(good);
    // Past the first local header, inside its compressed data.
    for (var i = 60; i < 90; i++) {
      flipped[i] ^= 0xFF;
    }
    final otherZip = ZipEncoder().encode(
      Archive()..addFile(ArchiveFile.string('readme.txt', 'hello')),
    );
    final cases = <String, List<int>>{
      'empty': const [],
      'tiny': const [1, 2, 3],
      'junk': List.filled(200000, 7),
      'cut short': good.sublist(0, good.length - 30),
      'damaged entry': flipped,
      'another zip': otherZip,
    };
    for (final e in cases.entries) {
      final file = await write('bad.vpack', e.value);
      await expectLater(
        PackService.importPackFile(file.path),
        notAPack,
        reason: 'path: ${e.key}',
      );
      expect(
        () => PackService.importPack(Uint8List.fromList(e.value)),
        notAPack,
        reason: 'bytes: ${e.key}',
      );
    }
  });

  test('a missing file is reported as a file error', () async {
    await expectLater(
      PackService.importPackFile('${dir.path}/none.vpack'),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('a large pack imports by path and reports progress', () async {
    // 24 incompressible 1 MB images.
    final random = Random(1);
    final images = [
      for (var i = 0; i < 24; i++)
        Uint8List.fromList(
          List.generate(1 << 20, (_) => random.nextInt(256), growable: false),
        ),
    ];
    final file = await write(
      'large.vpack',
      PackService.exportPack(
        name: 'Large',
        savedRefs: [
          for (var i = 0; i < images.length; i++)
            SavedDirectorRef(
              name: 'image $i',
              reference: _ref(images[i]),
              savedAt: DateTime.utc(2026),
            ),
        ],
      ),
    );
    expect(file.lengthSync(), greaterThan(24 << 20));

    final progress = <double>[];
    final contents = await PackService.importPackFile(
      file.path,
      onProgress: progress.add,
    );

    expect(contents.savedRefs, hasLength(images.length));
    for (final ref in contents.savedRefs) {
      final i = int.parse(ref.name.split(' ').last);
      expect(listEqualsFast(ref.reference.originalImageBytes, images[i]), true);
    }
    expect(progress.length, greaterThan(10));
    expect(progress, orderedEquals([...progress]..sort()));
    expect(progress.last, closeTo(1, 0.02));
  });
}

/// `expect` on megabyte lists is slow; compare them directly.
bool listEqualsFast(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
