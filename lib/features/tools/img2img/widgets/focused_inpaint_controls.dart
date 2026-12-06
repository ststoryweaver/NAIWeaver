import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/l10n/l10n_extensions.dart';
import '../../../../core/services/preferences_service.dart';
import '../../../../core/theme/theme_extensions.dart';
import '../../../../core/widgets/vision_slider.dart';
import '../services/focused_inpaint_service.dart';

/// Focused Inpaint toggle and context slider (issue #22). Both persist in
/// [PreferencesService]; the inpaint settings show this only with a mask.
class FocusedInpaintControls extends StatefulWidget {
  const FocusedInpaintControls({super.key});

  @override
  State<FocusedInpaintControls> createState() => _FocusedInpaintControlsState();
}

class _FocusedInpaintControlsState extends State<FocusedInpaintControls> {
  @override
  Widget build(BuildContext context) {
    final prefs = context.read<PreferencesService>();
    final t = context.t;
    final l = context.l;
    final enabled = prefs.focusedInpaint;
    final contextPx =
        FocusedInpaint.normalizeContext(prefs.focusedInpaintContext).toDouble();
    final label = TextStyle(
      color: t.textDisabled,
      fontSize: t.fontSize(8),
      fontWeight: FontWeight.bold,
      letterSpacing: 1,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.img2imgFocusedInpaint, style: label),
                  Text(
                    l.img2imgFocusedInpaintDesc,
                    style: TextStyle(
                        color: t.textMinimal, fontSize: t.fontSize(8)),
                  ),
                ],
              ),
            ),
            Switch(
              value: enabled,
              onChanged: (v) async {
                await prefs.setFocusedInpaint(v);
                if (mounted) setState(() {});
              },
              activeThumbColor: t.textPrimary,
              activeTrackColor: t.textDisabled,
              inactiveThumbColor: t.textDisabled,
              inactiveTrackColor: t.textMinimal,
            ),
          ],
        ),
        if (enabled) ...[
          Row(
            children: [
              Text(l.img2imgFocusContext, style: label),
              const Spacer(),
              Text(
                '${contextPx.round()} px',
                style: TextStyle(
                    color: t.textSecondary, fontSize: t.fontSize(10)),
              ),
            ],
          ),
          VisionSlider.subtle(
            value: contextPx,
            min: FocusedInpaint.contextMin.toDouble(),
            max: FocusedInpaint.contextMax.toDouble(),
            divisions: (FocusedInpaint.contextMax - FocusedInpaint.contextMin) ~/
                FocusedInpaint.contextStep,
            onChanged: (v) async {
              await prefs.setFocusedInpaintContext(
                  FocusedInpaint.normalizeContext(v));
              if (mounted) setState(() {});
            },
            t: t,
          ),
        ],
      ],
    );
  }
}
