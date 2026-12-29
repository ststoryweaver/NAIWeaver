import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../l10n/l10n_extensions.dart';
import 'app_snackbar.dart';

/// Whether finished tool results are saved without being asked. Never in a
/// browser, where saving is a download: there the SAVE button stays instead.
bool autoSavesResults(bool autoSaveImages, {bool isWeb = kIsWeb}) =>
    autoSaveImages && !isWeb;

/// The app's own context, for a message that must show even if the page that
/// started the work has been closed since.
BuildContext rootContextOf(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).context;

/// Runs [save]. When it fails, shows why and returns false.
Future<bool> saveOrShowError(
    BuildContext? context, Future<void> Function() save) async {
  final root =
      context != null && context.mounted ? rootContextOf(context) : null;
  try {
    await save();
    return true;
  } catch (e) {
    debugPrint('Image not saved: $e');
    if (root != null && root.mounted) {
      showErrorSnackBar(root, root.l.imageSaveFailed(e.toString()));
    }
    return false;
  }
}
