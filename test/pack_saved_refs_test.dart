import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/pack_service.dart';
import 'package:naiweaver/core/services/reference_library_service.dart';
import 'package:naiweaver/features/director_ref/models/director_reference.dart';
import 'package:naiweaver/features/vibe_transfer/models/vibe_transfer.dart';

SavedDirectorRef _makeSavedRef(String name, List<int> imgBytes) {
  return SavedDirectorRef(
    name: name,
    reference: DirectorReference(
      id: 'r_$name',
      originalImageBytes: Uint8List.fromList(imgBytes),
      processedBase64: '',
      type: DirectorReferenceType.style,
      strength: 0.42,
      fidelity: 0.71,
    ),
    savedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
  );
}

SavedVibeTransfer _makeSavedVibe(String name, List<int> imgBytes) {
  return SavedVibeTransfer(
    name: name,
    vibe: VibeTransfer(
      id: 'v_$name',
      originalImageBytes: Uint8List.fromList(imgBytes),
      processedPreview: Uint8List.fromList(imgBytes),
      vibeVectorBase64: 'AAAA',
      strength: 0.33,
      infoExtracted: 0.88,
    ),
    savedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
  );
}

void main() {
  group('PackService saved refs/vibes round-trip', () {
    test('exportPack + importPack preserves saved refs', () {
      final originals = [
        _makeSavedRef('moody_lighting', [1, 2, 3, 4]),
        _makeSavedRef('cinematic', [9, 9, 9]),
      ];

      final bytes = PackService.exportPack(
        name: 'test',
        savedRefs: originals,
      );
      final imported = PackService.importPack(bytes);

      expect(imported.savedRefs.length, 2);
      // Order isn't guaranteed by archive iteration; sort by name to compare.
      final sorted = [...imported.savedRefs]
        ..sort((a, b) => a.name.compareTo(b.name));
      expect(sorted[0].name, 'cinematic');
      expect(sorted[0].reference.strength, closeTo(0.42, 1e-9));
      expect(sorted[0].reference.fidelity, closeTo(0.71, 1e-9));
      expect(sorted[0].reference.type, DirectorReferenceType.style);
      expect(sorted[1].name, 'moody_lighting');
      expect(sorted[1].reference.originalImageBytes, [1, 2, 3, 4]);

      // Manifest counts
      expect(imported.manifest.savedRefCount, 2);
    });

    test('exportPack + importPack preserves saved vibes', () {
      final originals = [_makeSavedVibe('warm_pop', [7, 8, 9])];

      final bytes = PackService.exportPack(
        name: 'test',
        savedVibes: originals,
      );
      final imported = PackService.importPack(bytes);

      expect(imported.savedVibes.length, 1);
      final round = imported.savedVibes.single;
      expect(round.name, 'warm_pop');
      expect(round.vibe.strength, closeTo(0.33, 1e-9));
      expect(round.vibe.infoExtracted, closeTo(0.88, 1e-9));
      expect(round.vibe.vibeVectorBase64, 'AAAA');
      expect(imported.manifest.savedVibeCount, 1);
    });

    test('empty saved categories produce zero counts', () {
      final bytes = PackService.exportPack(name: 'empty');
      final imported = PackService.importPack(bytes);
      expect(imported.savedRefs, isEmpty);
      expect(imported.savedVibes, isEmpty);
      expect(imported.manifest.savedRefCount, 0);
      expect(imported.manifest.savedVibeCount, 0);
    });
  
    test('images are stored as real files with @ref: pointers', () {
      final jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 1, 2];
      final png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 3];
      final bytes = PackService.exportPack(
        name: 'test',
        savedRefs: [_makeSavedRef('アニメ', jpeg)],
        savedVibes: [_makeSavedVibe('warm', png)],
      );

      final archive = ZipDecoder().decodeBytes(bytes);
      final names = archive.files.map((f) => f.name).toSet();
      expect(names, contains('references/saved_refs/アニメ_0.jpg'));
      expect(names, contains('references/saved_vibes/warm_0.png'));
      final refJson = utf8.decode(
          archive.findFile('saved_refs/アニメ_0.json')!.content as List<int>);
      expect(refJson, contains('"@ref:saved_refs/アニメ_0.jpg"'));

      final imported = PackService.importPack(bytes);
      expect(imported.savedRefs.single.reference.originalImageBytes, jpeg);
      expect(imported.savedVibes.single.vibe.originalImageBytes, png);
    });

    test('older packs with inline base64 images still import', () {
      final archive = Archive();
      void add(String name, Map<String, dynamic> json) {
        final content = utf8.encode(jsonEncode(json));
        archive.addFile(ArchiveFile(name, content.length, content));
      }

      final ref = _makeSavedRef('old', [5, 6, 7]).toJson()..remove('id');
      final vibe = _makeSavedVibe('oldv', [8, 9]).toJson()..remove('id');
      add('saved_refs/old_0.json', ref);
      add('saved_vibes/oldv_0.json', vibe);
      final zip = Uint8List.fromList(ZipEncoder().encode(archive));

      final imported = PackService.importPack(zip);
      expect(imported.savedRefs.single.name, 'old');
      expect(imported.savedRefs.single.reference.originalImageBytes, [5, 6, 7]);
      expect(imported.savedVibes.single.vibe.originalImageBytes, [8, 9]);
    });

    test('a name with ".." survives the round trip', () {
      final bytes = PackService.exportPack(
          name: 't', savedRefs: [_makeSavedRef('wait...', [1])]);
      final imported = PackService.importPack(bytes);
      expect(imported.savedRefs.single.name, 'wait...');
    });

    test('a pointer to a missing image skips only that entry', () {
      final bytes = PackService.exportPack(name: 't', savedRefs: [
        _makeSavedRef('a', [1]),
        _makeSavedRef('b', [2]),
      ]);
      final archive = ZipDecoder().decodeBytes(bytes);
      final pruned = Archive();
      for (final f in archive.files) {
        if (f.name.startsWith('references/saved_refs/a_0')) continue;
        pruned.addFile(f);
      }
      final imported = PackService.importPack(
          Uint8List.fromList(ZipEncoder().encode(pruned)));
      expect(imported.savedRefs.map((r) => r.name), ['b']);
    });
  });
}
