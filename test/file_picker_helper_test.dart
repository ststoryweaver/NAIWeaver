import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/utils/file_picker_helper.dart';
import 'package:naiweaver/features/tools/img2img/widgets/mask_toolbar.dart';

/// Records how the platform picker was called and answers with [files].
class _Picker extends FilePicker {
  List<PlatformFile>? files;
  FileType? type;
  List<String>? extensions;
  bool? withData;
  int? compressionQuality;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    this.type = type;
    this.withData = withData;
    this.compressionQuality = compressionQuality;
    extensions = allowedExtensions;
    return files == null ? null : FilePickerResult(files!);
  }
}

PlatformFile _file(String name) =>
    PlatformFile(name: name, path: '/cache/$name', size: 1);

void main() {
  late _Picker picker;
  setUp(() => FilePicker.platform = picker = _Picker());
  tearDown(() => debugPickerOs = null);

  for (final os in ['windows', 'linux', 'macos']) {
    test('$os image dialog lists webp', () async {
      debugPickerOs = os;
      await pickImageFiles();
      expect(picker.type, FileType.custom);
      expect(picker.extensions, containsAll(['png', 'jpg', 'jpeg', 'webp']));
      expect(picker.compressionQuality, 0);
    });
  }

  for (final os in ['android', 'ios']) {
    test('$os keeps the media picker', () async {
      debugPickerOs = os;
      await pickImageFiles();
      expect(picker.type, FileType.image);
      expect(picker.extensions, isNull);
      expect(picker.compressionQuality, 0);
    });
  }

  test('Android reports files with the wrong extension', () async {
    debugPickerOs = 'android';
    final rejected = <String>[];
    Future<FilePickerResult?> pick() => pickCustomFiles(
      allowedExtensions: ['vpack'],
      onRejected: (files) => rejected.addAll(files.map((f) => f.name)),
    );

    picker.files = [_file('backup.zip')];
    expect(await pick(), isNull);
    expect(rejected, ['backup.zip']);
    expect(picker.withData, isFalse);

    rejected.clear();
    picker.files = [_file('Backup.VPACK')];
    expect((await pick())!.files.single.name, 'Backup.VPACK');
    expect(rejected, isEmpty);

    // Cancelling is not a wrong file.
    picker.files = null;
    expect(await pick(), isNull);
    expect(rejected, isEmpty);
  });

  test('a WebP mask is re-encoded as PNG, and junk is refused', () {
    final webp = base64Decode(
      'UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA',
    );
    final png = webpMaskToPng(webp)!;
    final decoded = img.decodePng(png)!;
    expect((decoded.width, decoded.height), (1, 1));
    expect(webpMaskToPng(webp.sublist(0, 14)), isNull);
  });
}
