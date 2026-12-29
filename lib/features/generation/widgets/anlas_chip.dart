import 'package:flutter/material.dart';

import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/models/nai_model.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/utils/responsive.dart';
import '../../../l10n/app_localizations.dart';

/// Explains the Opus V5 allowance, and any purchased extra, in a tooltip.
/// [countImages] adds NovelAI's image estimates, which only hold for High
/// effort; it publishes none for Medium.
String opusUsageTooltip(
  AppLocalizations l,
  NaiUsage usage, {
  bool countImages = true,
}) => [
  if (countImages)
    l.opusUsageRegular(
      usage.remainingPercent.toStringAsFixed(1),
      usage.imagesLeft,
      usage.percentPerDay.toStringAsFixed(1),
      usage.imagesPerDay,
    )
  else
    l.opusUsageRegularPercent(
      usage.remainingPercent.toStringAsFixed(1),
      usage.percentPerDay.toStringAsFixed(1),
    ),
  if (usage.hasPurchased)
    countImages
        ? l.opusUsagePurchased(
            usage.purchasedPercent.toStringAsFixed(1),
            usage.purchasedImagesLeft,
          )
        : l.opusUsagePurchasedPercent(
            usage.purchasedPercent.toStringAsFixed(1),
          ),
  usage.hasPurchased ? l.opusUsageBothEmptyNote : l.opusUsageEmptyNote,
].join('\n');

/// App-bar Anlas count. V5 on Opus is metered by a usage battery (free
/// renders refill over time) while V4.5 stays unlimited, so the battery joins
/// the count whenever a V5 model is active. Usage bought on top is shown
/// separately (`0% +50%`), because it is spent last and never refills.
class AnlasChip extends StatelessWidget {
  final int anlas;
  final NaiSubscription? subscription;
  final bool isV5;

  /// See [opusUsageTooltip].
  final bool countImages;
  final VoidCallback onRefresh;

  const AnlasChip({
    super.key,
    required this.anlas,
    required this.subscription,
    required this.isV5,
    this.countImages = true,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final mobile = isMobile(context);
    final usage = subscription?.usage;
    final showBattery = isV5 && usage != null;
    final low = usage?.isLow ?? false;
    const warn = Color(0xFFFF9800);
    final batteryColor = low ? warn : t.headerText;
    // The phone app bar has no width to spare: with purchased usage to show,
    // stack the two percentages and give up some of the gaps.
    final stacked = mobile && showBattery && usage.hasPurchased;

    final String tip;
    if (showBattery) {
      tip = '${opusUsageTooltip(l, usage, countImages: countImages)}\n${l.mainRefreshAnlas}';
    } else if (isV5 && subscription != null && !subscription!.isOpus) {
      tip =
          'V5 costs Anlas on your plan (V4.5 too, below Opus).\n${l.mainRefreshAnlas}';
    } else {
      tip = l.mainRefreshAnlas;
    }

    TextStyle style(Color color, {double? height}) => TextStyle(
      color: color,
      fontSize: t.fontSize(mobile ? 10 : 8),
      fontWeight: FontWeight.bold,
      letterSpacing: 0.5,
      height: height,
    );

    return Padding(
      // Mobile: a wider gap keeps the chip (which grows a battery +
      // percentage on V5) from crowding the help icon.
      padding: EdgeInsets.only(right: mobile && !stacked ? 10 : 4),
      child: Tooltip(
        message: tip,
        child: InkWell(
          onTap: onRefresh,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: stacked ? 6 : 8,
              vertical: mobile ? 4 : 2,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: low ? warn : t.borderMedium),
              color: t.borderSubtle,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.toll, size: mobile ? 14 : 11, color: t.headerText),
                const SizedBox(width: 4),
                Text('$anlas', style: style(t.headerText)),
                if (showBattery) ...[
                  SizedBox(width: stacked ? 4 : 6),
                  Icon(
                    low ? Icons.battery_alert : Icons.battery_charging_full,
                    size: mobile ? 14 : 11,
                    color: batteryColor,
                  ),
                  const SizedBox(width: 2),
                  if (!usage.hasPurchased)
                    Text(
                      '${usage.remainingPercent.round()}%',
                      style: style(batteryColor),
                    )
                  else if (stacked)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${usage.remainingPercent.round()}%',
                          style: style(batteryColor, height: 1.1),
                        ),
                        Text(
                          '+${usage.purchasedLabel}%',
                          style: style(batteryColor, height: 1.1),
                        ),
                      ],
                    )
                  else
                    Text(
                      '${usage.remainingPercent.round()}% +${usage.purchasedLabel}%',
                      style: style(batteryColor),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
