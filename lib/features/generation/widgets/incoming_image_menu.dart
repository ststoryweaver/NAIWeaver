import 'package:flutter/material.dart';

import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/models/nai_model.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/utils/responsive.dart';
import '../../director_ref/models/director_reference.dart';
import '../services/incoming_image_service.dart';

enum IncomingAction { importSettings, img2img, reference, vibe, directorTools }

/// What the user picked. [referenceType] is set for [IncomingAction.reference].
typedef IncomingChoice = ({
  IncomingAction action,
  DirectorReferenceType? referenceType,
});

/// The label of a Precise Reference type, as the reference editor shows it.
String referenceTypeLabel(BuildContext context, DirectorReferenceType type) {
  final l = context.l;
  return switch (type) {
    DirectorReferenceType.character => l.refTypeCharacter,
    DirectorReferenceType.style => l.refTypeStyle,
    DirectorReferenceType.characterAndStyle => l.refTypeCharAndStyle,
    DirectorReferenceType.outfit => l.refTypeOutfit,
  };
}

/// Asks what to do with dropped or pasted [images]. Null when dismissed.
///
/// [canImport]: the (single) image has settings to import. [skipped]: names
/// of files that came along but can't be used. [vibeConflict]: an active
/// Precise Reference keeps vibes from being sent.
Future<IncomingChoice?> showIncomingImageMenu(
  BuildContext context, {
  required List<IncomingImage> images,
  required NaiModel model,
  bool canImport = false,
  bool vibeConflict = false,
  List<String> skipped = const [],
}) {
  return showDialog<IncomingChoice>(
    context: context,
    builder: (_) => IncomingImageMenu(
      images: images,
      model: model,
      canImport: canImport,
      vibeConflict: vibeConflict,
      skipped: skipped,
    ),
  );
}

class IncomingImageMenu extends StatelessWidget {
  final List<IncomingImage> images;
  final NaiModel model;
  final bool canImport;
  final bool vibeConflict;
  final List<String> skipped;

  const IncomingImageMenu({
    super.key,
    required this.images,
    required this.model,
    this.canImport = false,
    this.vibeConflict = false,
    this.skipped = const [],
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final mobile = isMobile(context);
    final caps = model.caps;
    final single = images.length == 1;

    void pick(IncomingAction action, [DirectorReferenceType? type]) =>
        Navigator.pop(context, (action: action, referenceType: type));

    // Only Medium effort can be in the way of a feature its model otherwise
    // has; then the fix is High, not another model.
    String? blocked(bool Function(NaiCaps caps) capability) {
      if (capability(caps)) return null;
      return capability(model.pickerModel.caps)
          ? l.effortRefsNotSent
          : l.dropNotOnModel(model.pickerModel.label);
    }

    final referenceBlocked = blocked((c) => c.characterReference);
    final vibeBlocked =
        blocked((c) => c.vibeTransfer) ??
        (vibeConflict ? l.dropVibeConflict : null);

    Widget note(String text) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        text,
        style: TextStyle(
          color: t.textTertiary,
          fontSize: t.fontSize(mobile ? 11 : 9),
          height: 1.4,
        ),
      ),
    );

    return Dialog(
      backgroundColor: t.surfaceHigh,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: t.borderMedium),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (single)
                _SingleHeader(image: images.first, canImport: canImport)
              else
                _ManyHeader(images: images),
              const SizedBox(height: 12),
              if (single && canImport)
                _ActionTile(
                  icon: Icons.settings_backup_restore,
                  color: t.accent,
                  title: l.dropImportSettings,
                  detail: l.dropImportSettingsDesc,
                  highlighted: true,
                  onTap: () => pick(IncomingAction.importSettings),
                ),
              if (single)
                _ActionTile(
                  icon: Icons.brush,
                  color: t.accentEdit,
                  title: l.dropImg2img,
                  detail: l.dropImg2imgDesc,
                  onTap: () => pick(IncomingAction.img2img),
                ),
              _ActionTile(
                icon: Icons.person_outline,
                color: t.accentRefCharacter,
                title: l.dropReference,
                detail: l.dropReferenceDesc,
                blocked: referenceBlocked,
                options: [
                  for (final type in DirectorReferenceType.values)
                    if (caps.preciseReferenceV5 || !type.isV5Only)
                      (
                        label: referenceTypeLabel(context, type),
                        onTap: () => pick(IncomingAction.reference, type),
                      ),
                ],
              ),
              _ActionTile(
                icon: Icons.palette_outlined,
                color: t.accentVibeTransfer,
                title: l.dropVibe,
                detail: single
                    ? l.dropVibeDesc
                    : l.dropVibeManyDesc(images.length),
                blocked: vibeBlocked,
                onTap: () => pick(IncomingAction.vibe),
              ),
              if (single)
                _ActionTile(
                  icon: Icons.auto_fix_high,
                  color: t.accent,
                  title: l.dropDirectorTools,
                  detail: l.dropDirectorToolsDesc,
                  onTap: () => pick(IncomingAction.directorTools),
                ),
              if (!single) note(l.dropManyHint),
              if (single && !canImport && images.first.isPasted)
                note(l.dropPastedNoSettings),
              if (skipped.isNotEmpty) note(l.dropSkipped(skipped.join(', '))),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(
                    minimumSize: Size(64, mobile ? 44 : 32),
                  ),
                  child: Text(
                    l.commonCancel.toUpperCase(),
                    style: TextStyle(
                      color: t.textSecondary,
                      fontSize: t.fontSize(mobile ? 11 : 9),
                      letterSpacing: 1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  final IncomingImage image;
  final double size;
  final BoxFit fit;

  const _Thumbnail(this.image, {required this.size, this.fit = BoxFit.contain});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: t.borderSubtle,
        border: Border.all(color: t.borderMedium),
        borderRadius: BorderRadius.circular(4),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.memory(
        image.thumbnail,
        fit: fit,
        gaplessPlayback: true,
        semanticLabel: image.name,
      ),
    );
  }
}

class _Title extends StatelessWidget {
  final String text;

  const _Title(this.text);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(
          color: t.textPrimary,
          fontSize: t.fontSize(isMobile(context) ? 14 : 12),
          fontWeight: FontWeight.bold,
          height: 1.3,
        ),
      ),
    );
  }
}

class _SingleHeader extends StatelessWidget {
  final IncomingImage image;
  final bool canImport;

  const _SingleHeader({required this.image, required this.canImport});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final mobile = isMobile(context);
    final small = t.fontSize(mobile ? 11 : 9);
    return Row(
      children: [
        _Thumbnail(image, size: 96),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Title(context.l.dropTitle),
              const SizedBox(height: 6),
              Tooltip(
                message: image.name,
                excludeFromSemantics: true,
                child: Text(
                  '${image.name}\n${image.width}×${image.height} '
                  '${image.format.name.toUpperCase()}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.textTertiary,
                    fontSize: small,
                    height: 1.4,
                  ),
                ),
              ),
              if (canImport) ...[
                const SizedBox(height: 6),
                Text(
                  context.l.dropHasMetadata,
                  style: TextStyle(
                    color: t.accent,
                    fontSize: small,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ManyHeader extends StatelessWidget {
  final List<IncomingImage> images;

  const _ManyHeader({required this.images});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(context.l.dropTitleMany(images.length)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final image in images)
              Tooltip(
                message: image.name,
                excludeFromSemantics: true,
                child: _Thumbnail(image, size: 48, fit: BoxFit.cover),
              ),
          ],
        ),
      ],
    );
  }
}

/// One action. With [options] the tile itself is not a button, the options
/// are. [blocked] turns it off and says why in place of [detail].
class _ActionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String detail;
  final String? blocked;
  final bool highlighted;
  final VoidCallback? onTap;
  final List<({String label, VoidCallback onTap})> options;

  const _ActionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.detail,
    this.blocked,
    this.highlighted = false,
    this.onTap,
    this.options = const [],
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final mobile = isMobile(context);
    final off = blocked != null;
    final radius = BorderRadius.circular(4);
    final small = t.fontSize(mobile ? 11 : 9);

    final text = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          off ? Icons.block : icon,
          size: mobile ? 20 : 18,
          color: off ? t.textDisabled : color,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: off ? t.textDisabled : t.textPrimary,
                  fontSize: t.fontSize(mobile ? 13 : 11),
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                blocked ?? detail,
                style: TextStyle(
                  color: off ? t.textSecondary : t.textTertiary,
                  fontSize: small,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    Widget option(({String label, VoidCallback onTap}) o) => Semantics(
      button: true,
      label: '$title: ${o.label}',
      excludeSemantics: true,
      onTap: o.onTap,
      child: InkWell(
        onTap: o.onTap,
        borderRadius: radius,
        child: Container(
          constraints: BoxConstraints(minHeight: mobile ? 40 : 32),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: color.withValues(alpha: 0.6)),
            color: color.withValues(alpha: 0.1),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              o.label,
              style: TextStyle(
                color: color,
                fontSize: small,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
          ),
        ),
      ),
    );

    final buttons = !off && options.isNotEmpty;
    final body = Container(
      constraints: BoxConstraints(minHeight: mobile ? 48 : 40),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: highlighted ? color : t.borderSubtle),
        color: highlighted ? color.withValues(alpha: 0.12) : null,
      ),
      child: buttons
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text,
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: options.map(option).toList(),
                ),
              ],
            )
          : text,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: buttons
          ? body
          : MergeSemantics(
              child: Semantics(
                button: true,
                enabled: !off,
                child: InkWell(
                  onTap: off ? null : onTap,
                  borderRadius: radius,
                  child: body,
                ),
              ),
            ),
    );
  }
}
