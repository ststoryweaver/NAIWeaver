import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/models/nai_model.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/utils/responsive.dart';
import '../../gallery/providers/gallery_notifier.dart';
import '../providers/generation_notifier.dart';

/// V5 Full's Effort choice. NovelAI serves Medium as a separate model, so
/// picking one simply switches between the two (see [NaiModel.pickerModel]).
class EffortSelector extends StatelessWidget {
  final NaiModel model;
  final ValueChanged<NaiModel> onChanged;

  const EffortSelector({
    super.key,
    required this.model,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final mobile = isMobile(context);

    Widget chip(NaiModel target, String label, String tooltip) {
      final selected = target == model;
      return Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            onTap: selected ? null : () => onChanged(target),
            borderRadius: BorderRadius.circular(4),
            child: Container(
              constraints: BoxConstraints(
                minHeight: mobile ? 40 : 28,
                minWidth: 72,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: selected ? t.accent : t.borderMedium),
                color: selected
                    ? t.accent.withValues(alpha: 0.15)
                    : Colors.transparent,
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    color: selected ? t.accent : t.textDisabled,
                    fontSize: t.fontSize(mobile ? 10 : 9),
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        Text(
          l.effortLabel.toUpperCase(),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: t.fontSize(mobile ? 11 : 9),
            letterSpacing: 2,
            color: t.secondaryText,
          ),
        ),
        const SizedBox(width: 12),
        chip(NaiModel.v5FullMedium, l.effortMedium, l.effortMediumTooltip),
        const SizedBox(width: 8),
        chip(NaiModel.v5Full, l.effortHigh, l.effortHighTooltip),
      ],
    );
  }
}

/// A small explanatory line; [warning] marks something the user is losing.
class EffortNote extends StatelessWidget {
  final String text;
  final bool warning;

  const EffortNote(this.text, {super.key, this.warning = false});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final mobile = isMobile(context);
    final color = warning ? const Color(0xFFFF9800) : t.textTertiary;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            warning ? Icons.warning_amber : Icons.info_outline,
            size: mobile ? 14 : 12,
            color: color,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: t.fontSize(mobile ? 10 : 9),
                color: color,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Stands in for a control the model fixes: the value that is really sent,
/// and the user's own, which waits for High.
class LockedSetting extends StatelessWidget {
  final String value;
  final String userValue;

  const LockedSetting({
    super.key,
    required this.value,
    required this.userValue,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final mobile = isMobile(context);
    final note = context.l.effortLockedSetting(userValue);
    return Tooltip(
      message: note,
      excludeFromSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: t.borderSubtle,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            Icon(
              Icons.lock_outline,
              size: mobile ? 16 : 14,
              color: t.textDisabled,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: t.fontSize(mobile ? 12 : 10),
                      fontWeight: FontWeight.bold,
                      color: t.textSecondary,
                    ),
                  ),
                  Text(
                    note,
                    style: TextStyle(
                      fontSize: t.fontSize(mobile ? 10 : 9),
                      color: t.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Whether the active model replaces the user's negatives with its own.
bool _negativesFixed(BuildContext context) =>
    context.select<GenerationNotifier?, bool>(
      (n) => n?.state.model.caps.fixedSettings != null,
    );

/// Goes under a negative prompt field; empty unless the active model ignores
/// what is typed there. [forCharacter] is the short form for one character.
class NegativeNotSentNote extends StatelessWidget {
  final bool forCharacter;

  const NegativeNotSentNote({super.key, this.forCharacter = false});

  @override
  Widget build(BuildContext context) {
    if (!_negativesFixed(context)) return const SizedBox.shrink();
    return EffortNote(
      forCharacter
          ? context.l.effortCharacterNegativeNotSent
          : context.l.effortNegativeNotSent,
    );
  }
}

/// Warns that demo mode's negative prefix, which people rely on to keep
/// output safe, is not sent by the active model.
class DemoNegativeNotSentNote extends StatelessWidget {
  /// Null reads the saved one.
  final String? prefix;

  const DemoNegativeNotSentNote({super.key, this.prefix});

  @override
  Widget build(BuildContext context) {
    final demo = context.select<GalleryNotifier?, bool>(
      (n) => n?.demoMode ?? false,
    );
    if (!_negativesFixed(context) || !demo) return const SizedBox.shrink();
    final prefix =
        this.prefix ?? context.read<PreferencesService>().demoNegativePrefix;
    if (prefix.isEmpty) return const SizedBox.shrink();
    return EffortNote(context.l.effortDemoNotSent(prefix), warning: true);
  }
}
