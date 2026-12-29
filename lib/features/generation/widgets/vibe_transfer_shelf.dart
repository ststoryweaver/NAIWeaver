import '../../../core/utils/file_picker_helper.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/utils/app_snackbar.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/services/novel_ai_service.dart';
import '../../../core/widgets/model_gate.dart';
import '../../vibe_transfer/providers/vibe_transfer_notifier.dart';
import '../../vibe_transfer/widgets/vibe_transfer_chip.dart';
import '../../vibe_transfer/widgets/vibe_transfer_editor_sheet.dart';

class VibeTransferShelf extends StatelessWidget {
  const VibeTransferShelf({super.key});

  Future<void> _pickAndAdd(BuildContext context) async {
    final result = await pickImageFiles(allowMultiple: true);
    if (result != null && context.mounted) {
      final notifier = context.read<VibeTransferNotifier>();
      for (final file in result.files) {
        final bytes = await readPickedFileBytes(file);
        if (bytes != null) {
          if (!context.mounted) return;
          try {
            await notifier.addVibe(bytes);
          } on UnauthorizedException {
            if (context.mounted) {
              showErrorSnackBar(context, 'API key missing or invalid');
            }
            return;
          } catch (e) {
            if (context.mounted) {
              showErrorSnackBar(context, 'Failed to encode vibe image', mayBeCharged: mayHaveBeenCharged(e));
            }
            return;
          }
        }
      }
    }
  }

  void _openEditor(BuildContext context, VibeTransferNotifier notifier, vibeTransfer) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => VibeTransferEditorSheet(
        vibe: vibeTransfer,
        onStrengthChanged: (v) => notifier.updateStrength(vibeTransfer.id, v),
        onInfoExtractedChanged: (v) => notifier.updateInfoExtracted(vibeTransfer.id, v),
        onToggleEnabled: () => notifier.toggleEnabled(vibeTransfer.id),
        onRemove: () => notifier.removeVibe(vibeTransfer.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<VibeTransferNotifier>(
      builder: (context, notifier, _) {
        final vibes = notifier.vibes;
        final mobile = isMobile(context);

        return AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: ModelGate(
            capability: (caps) => caps.vibeTransfer,
            feature: 'Vibe Transfer',
            conflictsWithDirectorRef: true,
            child: Container(
              height: mobile ? 52 : 44,
              margin: const EdgeInsets.only(top: 2, bottom: 2),
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ...vibes.map((vibe) => VibeTransferChip(
                        vibe: vibe,
                        onTap: () => _openEditor(context, notifier, vibe),
                        onLongPress: () => notifier.removeVibe(vibe.id),
                      )),
                  _AddVibeButton(
                    isProcessing: notifier.isProcessing,
                    onTap: () => _pickAndAdd(context),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AddVibeButton extends StatelessWidget {
  final VoidCallback onTap;
  final bool isProcessing;

  const _AddVibeButton({required this.onTap, this.isProcessing = false});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final mobile = isMobile(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: GestureDetector(
        onTap: isProcessing ? null : onTap,
        child: Container(
          height: mobile ? 44 : 36,
          width: mobile ? 52 : 42,
          decoration: BoxDecoration(
            color: t.accentVibeTransfer.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(4),
          ),
          alignment: Alignment.center,
          child: Text('VIBE', style: TextStyle(
            fontSize: t.fontSize(mobile ? 9 : 7),
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
            color: t.accentVibeTransfer,
          )),
        ),
      ),
    );
  }
}
