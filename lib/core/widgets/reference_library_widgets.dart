import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n_extensions.dart';
import '../providers/reference_library_notifier.dart';
import '../theme/theme_extensions.dart';
import '../utils/app_snackbar.dart';

String _readOnlyMessage(BuildContext context, ReferenceLibraryNotifier lib) {
  final backup = lib.loadError?.backupPath ?? '';
  return backup.isEmpty
      ? context.l.refLibraryUnreadableNoBackup
      : context.l.refLibraryUnreadable(backup);
}

/// Shown when a library change was refused because the stored library could
/// not be read (see [ReferenceLibraryNotifier.isReadOnly]).
void showLibraryReadOnlySnackBar(BuildContext context) {
  showErrorSnackBar(
      context, _readOnlyMessage(context, context.read<ReferenceLibraryNotifier>()));
}

/// A one-line warning above the saved library when it is read-only or the last
/// write failed. Renders nothing otherwise.
class ReferenceLibraryStatusBanner extends StatelessWidget {
  const ReferenceLibraryStatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<ReferenceLibraryNotifier>();
    final String? message;
    if (lib.isReadOnly) {
      message = _readOnlyMessage(context, lib);
    } else if (lib.saveError != null) {
      message = context.l.refLibrarySaveFailed(lib.saveError.toString());
    } else {
      message = null;
    }
    if (message == null) return const SizedBox.shrink();
    final t = context.t;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: t.accentDanger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: t.accentDanger.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 14, color: t.accentDanger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                  fontSize: t.fontSize(9), color: t.textSecondary, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
