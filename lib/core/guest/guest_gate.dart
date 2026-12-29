import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/gallery/providers/gallery_notifier.dart';
import '../l10n/l10n_extensions.dart';
import '../services/preferences_service.dart';
import '../theme/theme_extensions.dart';
import '../utils/app_snackbar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/pin_lock_gate.dart';

/// Whether an app PIN is there to ask for. A PIN lock without a stored PIN
/// could never be answered, so it does not count.
bool hasAppPin(PreferencesService prefs) =>
    prefs.pinEnabled && prefs.pinHash.isNotEmpty;

/// Wrong PINs entered here, shared by every time the PIN is asked for: closing
/// and reopening the screen does not give more tries.
final PinAttempts _attempts = PinAttempts();

@visibleForTesting
void resetGuestPinAttempts() => _attempts.reset();

/// Asks for the app PIN (or biometrics, if on) before something that would
/// undo Guest Mode. True when it was given, or when there is no PIN.
Future<bool> confirmOwner(BuildContext context) async {
  final prefs = context.read<PreferencesService>();
  if (!hasAppPin(prefs)) return true;
  final ok = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _GuestPinPage(prefs: prefs),
    ),
  );
  return ok == true;
}

/// Asks before opening the Guest List editor, which shows every image, while
/// Guest Mode is on: for the PIN if there is one, otherwise with a warning.
Future<bool> confirmShowWholeGallery(BuildContext context) async {
  if (!context.read<GalleryNotifier>().demoMode) return true;
  if (hasAppPin(context.read<PreferencesService>())) {
    return confirmOwner(context);
  }
  final l = context.l;
  final ok = await showConfirmDialog(
    context,
    title: l.settingsSelectDemoImages,
    message: l.guestListWarning,
    confirmLabel: l.guestShowAll,
    cancelLabel: l.commonCancel,
  );
  return ok == true;
}

/// Puts [items] on the Guest List, or takes them off when all of them are on
/// it. While Guest Mode is on this asks for the PIN first. Returns false if
/// nothing was changed.
Future<bool> toggleGuestList(
    BuildContext context, List<GalleryItem> items) async {
  final gallery = context.read<GalleryNotifier>();
  final remove = items.every((i) => i.isDemoSafe);
  if (items.isEmpty) return false;
  if (gallery.demoMode && !await confirmOwner(context)) return false;
  if (remove) {
    gallery.removeFromDemoSafe(items);
  } else {
    gallery.addToDemoSafe(items);
  }
  return true;
}

/// Tells the user once how many images have to be approved again after an
/// update. For screens that show the gallery, from their build method. Guests
/// are not told.
void tellGuestReapprovals(BuildContext context, GalleryNotifier gallery) {
  if (gallery.demoMode || gallery.guestReapprovals == 0) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted || gallery.demoMode) return;
    final count = gallery.takeGuestReapprovals();
    if (count > 0) {
      showAppSnackBar(context, context.l.guestListReapprove(count));
    }
  });
}

class _GuestPinPage extends StatefulWidget {
  final PreferencesService prefs;
  const _GuestPinPage({required this.prefs});

  @override
  State<_GuestPinPage> createState() => _GuestPinPageState();
}

class _GuestPinPageState extends State<_GuestPinPage> {
  bool _done = false;

  @override
  void initState() {
    super.initState();
    if (widget.prefs.pinBiometricEnabled) _biometric();
  }

  Future<void> _biometric() async {
    if (await authenticateWithBiometrics()) _close(true);
  }

  void _close(bool ok) {
    // PIN and biometrics can both answer; only the first one closes the page.
    if (_done || !mounted) return;
    _done = true;
    Navigator.pop(context, ok);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return PopScope(
      // A late biometric answer must not close the page underneath.
      onPopInvokedWithResult: (didPop, _) => _done = _done || didPop,
      child: Stack(
      children: [
        PinEntryScreen(
          prefs: widget.prefs,
          attempts: _attempts,
          onUnlock: () => _close(true),
          onBiometric: widget.prefs.pinBiometricEnabled ? _biometric : null,
        ),
        SafeArea(
          child: Material(
            type: MaterialType.transparency,
            child: IconButton(
              icon: Icon(Icons.close, color: t.textSecondary),
              tooltip: context.l.commonCancel,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => _close(false),
            ),
          ),
        ),
      ],
      ),
    );
  }
}

/// What a tool shows instead of its content while Guest Mode is on. Its data
/// is left alone.
class GuestHiddenNotice extends StatelessWidget {
  const GuestHiddenNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.visibility_off_outlined, size: 32, color: t.textDisabled),
            const SizedBox(height: 16),
            Text(
              context.l.guestToolHidden,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: t.textSecondary, fontSize: t.fontSize(12), height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}
