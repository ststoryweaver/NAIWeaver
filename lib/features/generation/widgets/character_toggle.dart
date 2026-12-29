import 'package:flutter/material.dart';

import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/utils/responsive.dart';

/// Turns one character on or off without deleting it. An off character stays
/// in the list and stays editable, but is left out of requests.
///
/// The icon changes with the state as well as the colour. [showLabel] adds
/// ON / OFF; compact chips leave it out.
class CharacterToggle extends StatelessWidget {
  final bool enabled;
  final ValueChanged<bool> onChanged;

  /// Names the character for screen readers.
  final String name;
  final bool showLabel;

  /// Overrides the colour, for use on a filled chip.
  final Color? color;

  const CharacterToggle({
    super.key,
    required this.enabled,
    required this.onChanged,
    required this.name,
    this.showLabel = true,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final mobile = isMobile(context);
    final color = this.color ?? (enabled ? t.textSecondary : t.textTertiary);
    final icon = Icon(
      enabled ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      size: mobile ? 18 : 14,
      color: color,
    );
    return Tooltip(
      message: enabled ? l.charEditorTurnOff : l.charEditorTurnOn,
      excludeFromSemantics: true,
      child: Semantics(
        container: true,
        button: true,
        toggled: enabled,
        label: name,
        hint: enabled ? l.charEditorTurnOff : l.charEditorTurnOn,
        excludeSemantics: true,
        onTap: () => onChanged(!enabled),
        child: InkWell(
          onTap: () => onChanged(!enabled),
          borderRadius: BorderRadius.circular(4),
          child: showLabel
              ? ConstrainedBox(
                  constraints: BoxConstraints(minHeight: mobile ? 40 : 24),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: mobile ? 10 : 6,
                        vertical: mobile ? 5 : 3,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: enabled ? t.borderStrong : t.borderMedium,
                          width: 0.5,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          icon,
                          const SizedBox(width: 6),
                          Text(
                            enabled ? l.charEditorOn : l.charEditorOff,
                            style: TextStyle(
                              fontSize: t.fontSize(mobile ? 10 : 8),
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : SizedBox(
                  width: mobile ? 36 : 26,
                  height: mobile ? 40 : 28,
                  child: Center(child: icon),
                ),
        ),
      ),
    );
  }
}
