import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/l10n_extensions.dart';
import '../services/image_exporter.dart';
import '../services/preferences_service.dart';
import '../services/saf_export_service.dart';
import '../theme/theme_extensions.dart';
import 'app_snackbar.dart';
import 'image_format.dart';
import 'web_download.dart';

/// [name] made safe as a file name on every platform. Non-ASCII is kept (a
/// reference called after an anime title stays readable); only characters
/// that file systems reject are replaced.
String exportFileBaseName(String name, {String fallback = 'reference'}) {
  final cleaned = name
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
      .trim()
      .replaceAll(RegExp(r'[. ]+$'), '');
  return cleaned.isEmpty ? fallback : cleaned;
}

/// Writes [bytes] exactly as stored into [folder] (plain or SAF) under a free
/// name, never replacing another file. Returns the name used.
Future<String> saveOriginalToFolder(
    String folder, Uint8List bytes, String baseName) async {
  final format = ImageFormat.detect(bytes);
  final base = exportFileBaseName(baseName);
  if (SafExportService.isSafUri(folder)) {
    return SafExportService.instance
        .writeFile(folder, format.fileName(base), format.mimeType, bytes);
  }
  return p.basename(
      await writeExportFile(folder, base, format.extension, bytes));
}

/// Saves [bytes] exactly as stored (no re-encode, no metadata strip) under
/// [baseName] plus the extension that matches the bytes' real format.
///
/// Same routing as the app's other exports: browser download on web; on
/// Android/iOS the user's export folder when one is set (SAF or plain path),
/// otherwise the share sheet ("Save to Files", Photos, …); a save-file dialog
/// on desktop.
Future<void> exportOriginalImage(
    BuildContext context, Uint8List bytes, String baseName) async {
  final format = ImageFormat.detect(bytes);
  final fileName = format.fileName(exportFileBaseName(baseName));
  final l = context.l;
  final t = context.tRead;
  try {
    if (kIsWeb) {
      downloadBytes(bytes, fileName, mimeType: format.mimeType);
      return;
    }

    if (Platform.isAndroid || Platform.isIOS) {
      final folder = context.read<PreferencesService>().exportFolderPath;
      final usable = folder.isNotEmpty &&
          !SafExportService.isStalePlainPath(folder) &&
          (!SafExportService.isSafUri(folder) ||
              await SafExportService.instance.hasWriteAccess(folder));
      if (usable) {
        final saved = await saveOriginalToFolder(folder, bytes, baseName);
        if (context.mounted) {
          showAppSnackBar(context, l.gallerySavedTo(saved), color: t.accent);
        }
        return;
      }
      await Share.shareXFiles(
          [XFile.fromData(bytes, mimeType: format.mimeType, name: fileName)]);
      return;
    }

    final result = await FilePicker.platform.saveFile(
      dialogTitle: l.galleryExportImageDialog,
      fileName: fileName,
      type: format == ImageFormat.unknown ? FileType.any : FileType.custom,
      allowedExtensions:
          format == ImageFormat.unknown ? null : [format.extension],
    );
    if (result == null) return;
    await File(result).writeAsBytes(bytes);
    if (context.mounted) {
      showAppSnackBar(context, l.gallerySavedTo(p.basename(result)),
          color: t.accent);
    }
  } catch (e) {
    if (context.mounted) {
      showErrorSnackBar(context, l.galleryExportFailed(e.toString()));
    }
  }
}
