import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/l10n/l10n_extensions.dart';
import '../../../../core/services/preferences_service.dart';
import '../../../../core/theme/theme_extensions.dart';
import '../../../../core/theme/vision_tokens.dart';
import '../../../../core/widgets/custom_resolution_dialog.dart';
import '../../../../core/widgets/vision_slider.dart';
import '../../../generation/widgets/character_shelf.dart';
import '../../../generation/widgets/effort_controls.dart';
import '../../../generation/widgets/settings_panel.dart';
import '../models/img2img_session.dart';
import '../providers/img2img_notifier.dart';
import 'focused_inpaint_controls.dart';

class Img2ImgSettingsPanel extends StatefulWidget {
  final TextEditingController promptController;
  final TextEditingController negativePromptController;

  const Img2ImgSettingsPanel({
    super.key,
    required this.promptController,
    required this.negativePromptController,
  });

  @override
  State<Img2ImgSettingsPanel> createState() => _Img2ImgSettingsPanelState();
}

class _Img2ImgSettingsPanelState extends State<Img2ImgSettingsPanel> {
  @override
  Widget build(BuildContext context) {
    final notifier = context.watch<Img2ImgNotifier>();
    final session = notifier.session;
    if (session == null) return const SizedBox.shrink();
    final settings = session.settings;
    final t = context.t;
    final l = context.l;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surfaceMid,
        border: Border(left: BorderSide(color: t.borderSubtle)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.img2imgSettings,
              style: TextStyle(
                color: t.textTertiary,
                fontSize: t.fontSize(9),
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 16),

            // Prompt field
            Text(l.img2imgPrompt, style: _labelStyle(t)),
            const SizedBox(height: 4),
            TextField(
              controller: widget.promptController,
              maxLines: 3,
              onChanged: notifier.setPrompt,
              style: TextStyle(fontSize: t.fontSize(12), color: t.textPrimary),
              decoration: _inputDecoration(l.img2imgPromptHint, t),
            ),
            const SizedBox(height: 12),

            // Negative prompt field
            Text(l.img2imgNegative, style: _labelStyle(t)),
            const SizedBox(height: 4),
            TextField(
              controller: widget.negativePromptController,
              maxLines: 2,
              onChanged: notifier.setNegativePrompt,
              style: TextStyle(fontSize: t.fontSize(12), color: t.textPrimary),
              decoration: _inputDecoration(l.img2imgNegativeHint, t),
            ),
            const NegativeNotSentNote(),
            const DemoNegativeNotSentNote(),
            const SizedBox(height: 12),

            // Characters. These are the main page's characters (plus their
            // interactions and AUTO positioning), and every img2img / inpaint
            // request already sends them, so show them here rather than
            // sending something the user cannot see.
            Text(l.img2imgCharacters, style: _labelStyle(t)),
            const SizedBox(height: 2),
            Text(
              l.img2imgCharactersShared,
              style: TextStyle(color: t.textMinimal, fontSize: t.fontSize(8)),
            ),
            const CharacterShelf(wrap: true),
            const SizedBox(height: 16),

            // Strength slider
            _buildSlider(
              label: l.img2imgStrength,
              value: settings.strength,
              min: 0.0,
              max: 1.0,
              onChanged: notifier.setStrength,
              t: t,
            ),
            // Noise slider. Only img2img takes `noise`; an inpaint (infill)
            // request never sends it, and NovelAI's own inpaint UI has no
            // noise control, so the slider would be dead while masking.
            if (!session.hasMask) ...[
              const SizedBox(height: 8),
              _buildSlider(
                label: l.img2imgNoise,
                value: settings.noise,
                min: 0.0,
                max: 1.0,
                onChanged: notifier.setNoise,
                t: t,
              ),
            ],
            // Mask blur slider (only when mask is active)
            if (session.hasMask) ...[
              const SizedBox(height: 8),
              _buildSlider(
                label: l.img2imgMaskBlur,
                value: settings.maskBlur.toDouble(),
                min: 0,
                max: 20,
                onChanged: (v) => notifier.setMaskBlur(v.round()),
                t: t,
                asInteger: true,
              ),
              const SizedBox(height: 8),
              const FocusedInpaintControls(),
            ],

            const SizedBox(height: 12),

            // Color correct toggle
            Row(
              children: [
                Text(l.img2imgColorCorrect, style: _labelStyle(t)),
                const Spacer(),
                Switch(
                  value: settings.colorCorrect,
                  onChanged: notifier.setColorCorrect,
                  activeThumbColor: t.textPrimary,
                  activeTrackColor: t.textDisabled,
                  inactiveThumbColor: t.textDisabled,
                  inactiveTrackColor: t.textMinimal,
                ),
              ],
            ),

            const SizedBox(height: 8),

            // Import prompt toggle
            StatefulBuilder(
              builder: (context, setLocalState) {
                final prefs = context.read<PreferencesService>();
                return Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.img2imgImportPrompt.toUpperCase(), style: _labelStyle(t)),
                          Text(
                            l.img2imgImportPromptDesc,
                            style: TextStyle(color: t.textMinimal, fontSize: t.fontSize(8)),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: prefs.img2imgImportPrompt,
                      onChanged: (val) async {
                        await prefs.setImg2ImgImportPrompt(val);
                        setLocalState(() {});
                      },
                      activeThumbColor: t.textPrimary,
                      activeTrackColor: t.textDisabled,
                      inactiveThumbColor: t.textDisabled,
                      inactiveTrackColor: t.textMinimal,
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: 16),

            // Source info
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: t.textPrimary.withValues(alpha: 0.02),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.img2imgSourceInfo, style: _labelStyle(t)),
                  const SizedBox(height: 4),
                  Text(
                    '${session.sourceWidth} x ${session.sourceHeight}',
                    style: TextStyle(color: t.textSecondary, fontSize: t.fontSize(11)),
                  ),
                  Text(
                    session.hasMask ? l.img2imgMaskStrokes(session.maskStrokes.length) : l.img2imgNoMask,
                    style: TextStyle(
                      color: session.hasMask ? t.accentEdit : t.textDisabled,
                      fontSize: t.fontSize(10),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Output resolution
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: t.textPrimary.withValues(alpha: 0.02),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.img2imgOutputRes, style: _labelStyle(t)),
                  const SizedBox(height: 4),
                  _buildResolutionDropdown(session, notifier, t, l),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResolutionDropdown(
    Img2ImgSession session,
    Img2ImgNotifier notifier,
    VisionTokens t,
    dynamic l,
  ) {
    final sourceValue = '__source__';
    final options = AdvancedSettingsPanel.resolutionOptions(context);
    final builtInCount = 8;

    // Determine current dropdown value
    String? currentValue;
    if (session.outputWidth == null) {
      currentValue = sourceValue;
    } else {
      final w = session.effectiveOutputWidth;
      final h = session.effectiveOutputHeight;
      final match = options.any((opt) => opt.width == w && opt.height == h);
      currentValue = match ? '${w}x$h' : null;
    }

    return DropdownButtonFormField<String>(
      initialValue: currentValue,
      dropdownColor: t.surfaceHigh,
      isExpanded: true,
      hint: currentValue == null && session.outputWidth != null
          ? Text(
              '${session.effectiveOutputWidth}x${session.effectiveOutputHeight} (${context.l.panelCustom.toUpperCase()})',
              style: TextStyle(color: t.accent, fontSize: t.fontSize(10)),
            )
          : null,
      style: TextStyle(color: t.textPrimary, fontSize: t.fontSize(10), letterSpacing: 1),
      decoration: InputDecoration(
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        fillColor: t.background,
        filled: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: t.borderMedium)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: t.borderMedium)),
      ),
      onChanged: (String? newValue) async {
        if (newValue == sourceValue) {
          notifier.resetOutputResolution();
          return;
        }
        if (newValue == '__custom__') {
          final result = await showCustomResolutionDialog(context);
          if (result != null) {
            notifier.setOutputResolution(result.width, result.height);
            if (mounted) setState(() {});
          }
          return;
        }
        if (newValue != null) {
          final parts = newValue.split('x');
          notifier.setOutputResolution(int.parse(parts[0]), int.parse(parts[1]));
        }
      },
      items: [
        // Source resolution option
        DropdownMenuItem<String>(
          value: sourceValue,
          child: Text(
            'SOURCE ${session.sourceWidth}x${session.sourceHeight}',
            style: TextStyle(fontSize: t.fontSize(10), color: t.textSecondary),
          ),
        ),
        // Built-in + custom presets
        ...options.asMap().entries.map<DropdownMenuItem<String>>((entry) {
          final opt = entry.value;
          return DropdownMenuItem<String>(
            value: opt.value,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(opt.displayLabel, style: TextStyle(fontSize: t.fontSize(10)), overflow: TextOverflow.ellipsis)),
                if (opt.isCustom)
                  GestureDetector(
                    onTap: () {
                      final prefs = context.read<PreferencesService>();
                      AdvancedSettingsPanel.deleteCustomResolution(prefs, entry.key - builtInCount);
                      setState(() {});
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Icon(Icons.close, size: 14, color: t.textMinimal),
                    ),
                  ),
              ],
            ),
          );
        }),
        // Custom entry option
        DropdownMenuItem<String>(
          value: '__custom__',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add, size: 14, color: t.accent),
              const SizedBox(width: 8),
              Text(context.l.resCustomEntry.toUpperCase(), style: TextStyle(fontSize: t.fontSize(10), color: t.accent)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSlider({
    required String label,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
    required VisionTokens t,
    bool asInteger = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: _labelStyle(t)),
            const Spacer(),
            Text(
              asInteger ? value.round().toString() : value.toStringAsFixed(2),
              style: TextStyle(color: t.textSecondary, fontSize: t.fontSize(10)),
            ),
          ],
        ),
        VisionSlider.subtle(
          value: value,
          min: min,
          max: max,
          onChanged: onChanged,
          t: t,
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(String hint, VisionTokens t) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: t.textMinimal, fontSize: t.fontSize(10)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      fillColor: t.background,
      filled: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: t.borderMedium),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: t.borderMedium),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: t.borderStrong),
      ),
    );
  }
}

TextStyle _labelStyle(VisionTokens t) {
  return TextStyle(
    color: t.textDisabled,
    fontSize: t.fontSize(8),
    fontWeight: FontWeight.bold,
    letterSpacing: 1,
  );
}
