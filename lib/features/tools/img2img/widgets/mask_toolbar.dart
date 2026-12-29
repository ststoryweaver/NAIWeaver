import 'dart:io';
import 'package:file_picker/file_picker.dart';
import '../../../../core/utils/file_picker_helper.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/theme/theme_extensions.dart';
import '../../../../core/theme/vision_tokens.dart';
import '../../../../core/utils/app_snackbar.dart';
import '../../../../core/l10n/l10n_extensions.dart';
import '../../../../core/utils/image_format.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/utils/web_download.dart';
import '../../../../core/widgets/vision_slider.dart';
import '../providers/img2img_notifier.dart';
import '../services/mask_encoder.dart';

/// Preset mask colors for the dropdown.
const _maskColorPresets = <int>[
  0xFFFF0066, // pink (default)
  0xFF2196F3, // blue
  0xFF4CAF50, // green
  0xFFFF9800, // orange
  0xFFFFEB3B, // yellow
  0xFFE040FB, // purple
  0xFFFFFFFF, // white
  0xFFFF0000, // red
];

/// Re-encodes a WebP mask as PNG; null when it can't be decoded.
@visibleForTesting
Uint8List? webpMaskToPng(Uint8List bytes) {
  try {
    final decoded = img.decodeWebP(bytes);
    if (decoded == null) return null;
    return img.encodePng(decoded, singleFrame: true);
  } catch (_) {
    return null;
  }
}

class MaskToolbar extends StatefulWidget {
  const MaskToolbar({super.key});

  @override
  State<MaskToolbar> createState() => _MaskToolbarState();
}

class _MaskToolbarState extends State<MaskToolbar> {
  bool _showSettings = false;

  @override
  Widget build(BuildContext context) {
    final notifier = context.watch<Img2ImgNotifier>();
    final t = context.t;
    final mobile = isMobile(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: t.surfaceHigh,
        border: Border(top: BorderSide(color: t.borderSubtle)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // Undo
              IconButton(
                icon: Icon(Icons.undo, size: 16, color: t.textTertiary),
                onPressed: notifier.canUndoMask ? notifier.undoLastStroke : null,
                tooltip: 'Undo stroke',
                splashRadius: 16,
              ),
              // Clear
              IconButton(
                icon: Icon(Icons.delete_outline, size: 16, color: t.textTertiary),
                // Undoable: Undo restores the cleared mask.
                onPressed: notifier.hasMask ? notifier.clearMask : null,
                tooltip: 'Clear mask',
                splashRadius: 16,
              ),

              const SizedBox(width: 8),

              // Brush shape toggle (round/square)
              IconButton(
                icon: Icon(
                  notifier.maskBrushRound ? Icons.circle_outlined : Icons.square_outlined,
                  size: 16,
                  color: t.textTertiary,
                ),
                onPressed: () => notifier.setMaskBrushRound(!notifier.maskBrushRound),
                tooltip: notifier.maskBrushRound ? 'Round brush' : 'Square brush',
                splashRadius: 16,
              ),

              // Brush size slider (own row on phones, see below)
              if (!mobile) ...[
                const SizedBox(width: 8),
                ..._buildSizeSlider(t, notifier, width: 120),
              ],

              const Spacer(),

              // Mask display settings toggle
              IconButton(
                icon: Icon(
                  Icons.tune,
                  size: 16,
                  color: _showSettings ? t.accentEdit : t.textTertiary,
                ),
                onPressed: () => setState(() => _showSettings = !_showSettings),
                tooltip: 'Mask display settings',
                splashRadius: 16,
              ),

              // Save mask
              IconButton(
                icon: Icon(Icons.save_outlined, size: 16, color: t.textTertiary),
                onPressed: notifier.hasMask ? () => _saveMask(context, notifier) : null,
                tooltip: 'Save mask',
                splashRadius: 16,
              ),
              // Load mask
              IconButton(
                icon: Icon(Icons.folder_open, size: 16, color: t.textTertiary),
                onPressed: () => _loadMask(context, notifier),
                tooltip: 'Load mask',
                splashRadius: 16,
              ),
            ],
          ),
          // On a phone the six 48dp touch targets already fill the row, so
          // the size slider moves to its own row instead of pushing Save /
          // Load mask off the right edge.
          if (mobile)
            Row(children: _buildSizeSlider(t, notifier)),
          // Mask display settings row
          if (_showSettings) ...[
            const SizedBox(height: 6),
            if (mobile)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _buildMaskSettingsRow(t, notifier),
              )
            else
              _buildMaskSettingsRow(t, notifier),
          ],
        ],
      ),
    );
  }

  /// "SIZE" label + brush radius slider. A fixed [width] keeps the desktop
  /// layout; without one the slider takes the rest of its row.
  List<Widget> _buildSizeSlider(VisionTokens t, Img2ImgNotifier notifier, {double? width}) {
    final slider = VisionSlider.subtle(
      value: notifier.brushRadius,
      min: 0.005,
      max: 0.15,
      onChanged: notifier.setBrushRadius,
      t: t,
    );
    return [
      Text(
        'SIZE',
        style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(8), letterSpacing: 1),
      ),
      const SizedBox(width: 8),
      if (width != null)
        SizedBox(width: width, child: slider)
      else
        Expanded(child: slider),
    ];
  }

  Widget _buildMaskSettingsRow(VisionTokens t, Img2ImgNotifier notifier) {
    return Row(
      children: [
        // Color label + swatches
        Text(
          'COLOR',
          style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(7), letterSpacing: 1),
        ),
        const SizedBox(width: 6),
        ...List.generate(_maskColorPresets.length, (i) {
          final color = _maskColorPresets[i];
          final isSelected = notifier.maskColor == color;
          return Padding(
            padding: const EdgeInsets.only(right: 3),
            child: GestureDetector(
              onTap: () => notifier.setMaskColor(color),
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: Color(color),
                  borderRadius: BorderRadius.circular(2),
                  // Ring color contrasts with the swatch itself so selection
                  // stays visible on the white (and black) swatches.
                  border: Border.all(
                    color: isSelected
                        ? (Color(color).computeLuminance() > 0.5
                            ? Colors.black
                            : Colors.white)
                        : t.borderMedium,
                    width: isSelected ? 2 : 1,
                  ),
                ),
              ),
            ),
          );
        }),

        const SizedBox(width: 12),

        // Opacity slider
        Text(
          'OPACITY',
          style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(7), letterSpacing: 1),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: 80,
          child: VisionSlider.subtle(
            value: notifier.maskOpacity,
            min: 0.05,
            onChanged: notifier.setMaskOpacity,
            t: t,
            thumbRadius: 5,
            overlayRadius: 10,
          ),
        ),

        const SizedBox(width: 12),

        // Pattern dropdown
        _MiniDropdown<MaskPattern>(
          value: notifier.maskPattern,
          items: const {
            MaskPattern.solid: 'Solid',
            MaskPattern.stripe: 'Stripe',
            MaskPattern.crosshatch: 'Cross',
          },
          onChanged: notifier.setMaskPattern,
          t: t,
        ),

        const SizedBox(width: 8),

        // Border toggle
        Tooltip(
          message: 'Show mask border',
          child: GestureDetector(
            onTap: () => notifier.setMaskShowBorder(!notifier.maskShowBorder),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: notifier.maskShowBorder
                    ? t.accentEdit.withValues(alpha: 0.2)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(3),
                border: Border.all(
                  color: notifier.maskShowBorder ? t.accentEdit : t.borderSubtle,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.border_style,
                    size: 12,
                    color: notifier.maskShowBorder ? t.accentEdit : t.textTertiary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'BORDER',
                    style: TextStyle(
                      color: notifier.maskShowBorder ? t.accentEdit : t.textTertiary,
                      fontSize: t.fontSize(7),
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _saveMask(BuildContext context, Img2ImgNotifier notifier) async {
    final session = notifier.session;
    if (session == null) return;

    final maskBytes = await MaskEncoder.encodeMask(
      strokes: session.maskStrokes,
      width: session.sourceWidth,
      height: session.sourceHeight,
      prebakedMaskBytes: session.prebakedMaskBytes,
    );
    if (maskBytes == null) return;
    if (!context.mounted) return;

    // Route through the platform's save/share path the same way every other
    // export in the app does. FilePicker.saveFile silently returns null on
    // Android and is unsupported on web, so without this branch the button
    // no-ops on the most common platforms.
    if (kIsWeb) {
      downloadBytes(maskBytes, 'mask.png');
      showAppSnackBar(context, 'Mask saved');
      return;
    }

    if (Platform.isAndroid || Platform.isIOS) {
      await Share.shareXFiles(
        [XFile.fromData(maskBytes, mimeType: 'image/png', name: 'mask.png')],
      );
      return;
    }

    // Desktop: save-file dialog.
    final result = await FilePicker.platform.saveFile(
      dialogTitle: 'Save mask',
      fileName: 'mask.png',
      type: FileType.custom,
      allowedExtensions: ['png'],
    );
    if (result == null) return;

    await File(result).writeAsBytes(maskBytes);
    if (context.mounted) showAppSnackBar(context, 'Mask saved');
  }

  Future<void> _loadMask(BuildContext context, Img2ImgNotifier notifier) async {
    final result = await pickCustomFiles(
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (result == null || result.files.isEmpty) return;

    var bytes = await readPickedFileBytes(result.files.first);
    if (bytes == null) return;
    // A loaded mask is sent to NovelAI byte for byte, so WebP becomes PNG.
    if (ImageFormat.detect(bytes) == ImageFormat.webp) {
      bytes = await compute<Uint8List, Uint8List?>(webpMaskToPng, bytes);
      if (bytes == null) {
        if (context.mounted) {
          showErrorSnackBar(context, context.l.maskLoadFailed);
        }
        return;
      }
    }
    notifier.loadMask(bytes);
  }
}

/// Compact dropdown for mask settings.
class _MiniDropdown<T> extends StatelessWidget {
  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;
  final VisionTokens t;

  const _MiniDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      height: 24,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: t.borderSubtle),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          dropdownColor: t.surfaceHigh,
          icon: Icon(Icons.arrow_drop_down, size: 14, color: t.textMinimal),
          items: items.entries.map((e) {
            return DropdownMenuItem<T>(
              value: e.key,
              child: Text(
                e.value,
                style: TextStyle(
                  color: t.textSecondary,
                  fontSize: t.fontSize(7),
                ),
              ),
            );
          }).toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}
