import 'package:flutter/material.dart';
import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/models/nai_model.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/widgets/editable_slider_value.dart';
import '../../../core/widgets/enabled_toggle.dart';
import '../../../core/widgets/vision_slider.dart';
import '../models/director_reference.dart';

String _localizedRefType(BuildContext context, DirectorReferenceType type) {
  final l = context.l;
  switch (type) {
    case DirectorReferenceType.character:
      return l.refTypeCharacter;
    case DirectorReferenceType.style:
      return l.refTypeStyle;
    case DirectorReferenceType.characterAndStyle:
      return l.refTypeCharAndStyle;
    case DirectorReferenceType.outfit:
      return l.refTypeOutfit;
  }
}

class DirectorRefEditorSheet extends StatefulWidget {
  final DirectorReference reference;
  final Function(DirectorReferenceType) onTypeChanged;
  final Function(double) onStrengthChanged;
  final Function(double) onFidelityChanged;
  final ValueChanged<bool>? onPreferSameOutfitChanged;
  final VoidCallback onToggleEnabled;
  final VoidCallback onRemove;

  /// Active model's capabilities: V5 shows the Outfit type and "Prefer same
  /// outfit", lets Strength run to 5 and hides Fidelity (V5 has none).
  final NaiCaps caps;

  const DirectorRefEditorSheet({
    super.key,
    required this.reference,
    required this.onTypeChanged,
    required this.onStrengthChanged,
    required this.onFidelityChanged,
    this.onPreferSameOutfitChanged,
    this.caps = NaiCaps.v45,
    required this.onToggleEnabled,
    required this.onRemove,
  });

  @override
  State<DirectorRefEditorSheet> createState() => _DirectorRefEditorSheetState();
}

class _DirectorRefEditorSheetState extends State<DirectorRefEditorSheet> {
  late DirectorReferenceType _type;
  late double _strength;
  late double _fidelity;
  late bool? _preferSameOutfit;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    _type = widget.reference.type;
    _strength = widget.reference.strength;
    _fidelity = widget.reference.fidelity;
    _preferSameOutfit = widget.reference.preferSameOutfit;
    _enabled = widget.reference.enabled;
  }

  Color _colorForType(BuildContext context, DirectorReferenceType type) {
    final t = context.t;
    switch (type) {
      case DirectorReferenceType.character:
        return t.accentRefCharacter;
      case DirectorReferenceType.style:
        return t.accentRefStyle;
      case DirectorReferenceType.characterAndStyle:
        return t.accentRefCharStyle;
      case DirectorReferenceType.outfit:
        return t.accentSuccess;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final v5 = widget.caps.preciseReferenceV5;
    // Outfit is V5 only, but a reference already set to it stays selectable
    // (and visibly unsent) on V4.5 rather than silently changing type.
    final types = DirectorReferenceType.values
        .where((ty) => v5 || !ty.isV5Only || ty == _type)
        .toList();
    final prefer = _preferSameOutfit ?? _type.defaultPreferSameOutfit;
    return Container(
      color: t.surfaceMid,
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            16,
        left: 24,
        right: 24,
        top: 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    context.l.refEditorTitle,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: t.fontSize(12),
                      letterSpacing: 4,
                      color: t.textPrimary,
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EnabledToggle(
                      enabled: _enabled,
                      accent: _colorForType(context, _type),
                      onTap: () {
                        setState(() => _enabled = !_enabled);
                        widget.onToggleEnabled();
                      },
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      onPressed: () {
                        widget.onRemove();
                        Navigator.pop(context);
                      },
                      icon: Icon(Icons.delete_outline, color: t.accentDanger, size: 18),
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Image preview
            Center(
              child: Container(
                height: 160,
                width: 160,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: _colorForType(context, _type), width: 1.5),
                  image: DecorationImage(
                    image: MemoryImage(widget.reference.originalImageBytes),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Type selector
            Text(
              context.l.refTypeLabel,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: t.fontSize(9),
                letterSpacing: 2,
                color: t.textDisabled,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: types.map((refType) {
                final isSelected = _type == refType;
                final color = _colorForType(context, refType);
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          if (_type != refType) _preferSameOutfit = null;
                          _type = refType;
                        });
                        widget.onTypeChanged(refType);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? color.withValues(alpha: 0.15) : t.borderSubtle,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: isSelected ? color : t.textMinimal,
                            width: isSelected ? 1.5 : 0.5,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            _localizedRefType(context, refType),
                            style: TextStyle(
                              fontSize: t.fontSize(8),
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                              color: isSelected ? color : t.textTertiary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            if (!v5 && _type.isV5Only) ...[
              const SizedBox(height: 8),
              Text(
                context.l.refOutfitV5Only,
                style: TextStyle(
                    fontSize: t.fontSize(9), color: t.accentDanger),
              ),
            ],
            if (v5 && _type.hasOutfitPreference) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l.refPreferSameOutfit,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: t.fontSize(9),
                        letterSpacing: 2,
                        color: t.textDisabled,
                      ),
                    ),
                  ),
                  Switch(
                    value: prefer,
                    activeThumbColor: _colorForType(context, _type),
                    onChanged: (v) {
                      setState(() => _preferSameOutfit = v);
                      widget.onPreferSameOutfitChanged?.call(v);
                    },
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),

            // Strength slider (0–1 on V4.5, 0–5 on V5)
            _buildSlider(
              label: context.l.refStrength,
              value: _strength,
              max: widget.caps.referenceStrengthMax,
              onChanged: (v) {
                setState(() => _strength = v);
                widget.onStrengthChanged(v);
              },
            ),
            const SizedBox(height: 16),

            // Fidelity slider — V4.5 only
            if (!v5) ...[
              _buildSlider(
                label: context.l.refFidelity,
                value: _fidelity,
                onChanged: (v) {
                  setState(() => _fidelity = v);
                  widget.onFidelityChanged(v);
                },
              ),
              const SizedBox(height: 24),
            ] else
              const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildSlider({
    required String label,
    required double value,
    required ValueChanged<double> onChanged,
    double max = 1.0,
  }) {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: t.fontSize(9),
                letterSpacing: 2,
                color: t.textDisabled,
              ),
            ),
            EditableSliderValue(
              value: value,
              softMin: 0.0,
              softMax: max,
              decimals: 2,
              onChanged: onChanged,
              style: TextStyle(
                fontSize: t.fontSize(10),
                color: t.textTertiary,
                fontFamily: 'JetBrains Mono',
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        VisionSlider.subtle(
          value: value.clamp(0.0, max),
          onChanged: onChanged,
          t: t,
          min: 0.0,
          max: max,
        ),
      ],
    );
  }
}
