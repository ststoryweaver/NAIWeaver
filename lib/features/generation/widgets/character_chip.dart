import 'package:flutter/material.dart';
import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/utils/responsive.dart';
import '../models/nai_character.dart';
import 'character_toggle.dart';

class CharacterChip extends StatelessWidget {
  final int index;
  final NaiCharacter character;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final ValueChanged<bool> onToggle;

  const CharacterChip({
    super.key,
    required this.index,
    required this.character,
    required this.onTap,
    required this.onLongPress,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final scheme = Theme.of(context).colorScheme;
    final mobile = isMobile(context);
    final enabled = character.enabled;
    final filled = enabled && character.prompt.isNotEmpty;
    final foreground = filled
        ? scheme.onPrimaryContainer
        : enabled
        ? t.textSecondary
        : t.textTertiary;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: mobile ? 2 : 4),
      child: Material(
        color: filled
            ? scheme.primaryContainer
            : enabled
            ? t.textMinimal
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(
            color: filled
                ? scheme.primary
                : enabled
                ? t.textMinimal
                : t.borderStrong,
            width: 0.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                onLongPress: onLongPress,
                child: Container(
                  height: mobile ? 40 : 28,
                  padding: EdgeInsets.only(left: mobile ? 12 : 9, right: 4),
                  alignment: Alignment.center,
                  child: Text(
                    'C${index + 1}',
                    style: TextStyle(
                      fontSize: t.fontSize(10),
                      fontWeight: FontWeight.bold,
                      color: foreground,
                      decoration: enabled ? null : TextDecoration.lineThrough,
                      decorationColor: foreground,
                    ),
                  ),
                ),
              ),
            ),
            CharacterToggle(
              enabled: enabled,
              onChanged: onToggle,
              name: character.name.isNotEmpty
                  ? character.name
                  : context.l.charEditorCharacterN(index + 1),
              showLabel: false,
              color: foreground,
            ),
          ],
        ),
      ),
    );
  }
}
