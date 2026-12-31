import '../../../core/widgets/model_gate.dart';
import '../../../core/models/nai_model.dart';
import '../../generation/providers/generation_notifier.dart';
import '../../../core/utils/file_picker_helper.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/providers/reference_library_notifier.dart';
import '../../../core/widgets/reference_library_widgets.dart';
import '../../../core/services/reference_library_service.dart';
import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/widgets/vision_slider.dart';
import '../../../core/utils/image_export.dart';
import '../../../core/utils/responsive.dart';
import '../models/director_reference.dart';
import '../providers/director_ref_notifier.dart';

class DirectorRefManager extends StatefulWidget {
  const DirectorRefManager({super.key});

  @override
  State<DirectorRefManager> createState() => _DirectorRefManagerState();
}

class _DirectorRefManagerState extends State<DirectorRefManager> {
  final LibraryFilter _filter = LibraryFilter();

  @override
  void initState() {
    super.initState();
    context.read<ReferenceLibraryNotifier>().ensureLoaded();
    _filter.addListener(_onFilterChanged);
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  void _onFilterChanged() => setState(() {});

  Future<void> _editSaved(SavedDirectorRef saved) async {
    final library = context.read<ReferenceLibraryNotifier>();
    final edit = await showLibraryEntryEditor(
      context,
      name: saved.name,
      tags: saved.tags,
      suggestions: tagsInUse([
        ...library.directorRefs.map((r) => r.tags),
        ...library.vibeTransfers.map((v) => v.tags),
      ]).map((e) => e.key).toList(),
      accent: context.tRead.accentRefCharacter,
      title: context.l.refEditSavedReference,
      types: [
        for (final type in DirectorReferenceType.values)
          (label: _localizedRefType(context, type), color: _colorForType(type))
      ],
      type: saved.reference.type.index,
    );
    if (edit == null || !mounted) return;
    final type = DirectorReferenceType.values[edit.type];
    final ok = await library.updateDirectorRef(saved.copyWith(
      name: edit.name,
      tags: edit.tags,
      // A new type starts from its own "Prefer same outfit" default.
      reference: type == saved.reference.type
          ? null
          : saved.reference.copyWith(type: type, clearPreferSameOutfit: true),
    ));
    if (!ok && mounted) showLibraryReadOnlySnackBar(context);
  }

  Future<void> _saveToLibrary(DirectorReference ref) async {
    final name = await _promptForName(context, context.l.refSaveReference);
    if (name == null || name.isEmpty || !mounted) return;

    final saved = SavedDirectorRef(
      name: name,
      reference: ref,
      savedAt: DateTime.now(),
    );
    final ok =
        await context.read<ReferenceLibraryNotifier>().addDirectorRef(saved);
    if (!ok && mounted) showLibraryReadOnlySnackBar(context);
  }

  Future<void> _deleteSaved(SavedDirectorRef saved) async {
    final ok = await context
        .read<ReferenceLibraryNotifier>()
        .removeDirectorRef(saved.id);
    if (!ok && mounted) showLibraryReadOnlySnackBar(context);
  }

  Future<void> _reorderSaved(
      List<SavedDirectorRef> shown, int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex--;
    final ids = shown.map((r) => r.id).toList();
    final id = ids.removeAt(oldIndex);
    final ok = await context.read<ReferenceLibraryNotifier>().moveDirectorRef(
        id,
        beforeId: newIndex < ids.length ? ids[newIndex] : null);
    if (!ok && mounted) showLibraryReadOnlySnackBar(context);
  }

  Future<void> _loadSaved(SavedDirectorRef saved) async {
    final notifier = context.read<DirectorRefNotifier>();
    await notifier.addSavedReference(saved.reference);
  }

  Future<String?> _promptForName(BuildContext context, String title) async {
    final controller = TextEditingController();
    final t = context.t;
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: t.surfaceHigh,
        title: Text(title,
            style: TextStyle(
                fontSize: t.fontSize(10),
                letterSpacing: 2,
                color: t.textSecondary)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: TextStyle(color: t.textPrimary, fontSize: t.fontSize(13)),
          decoration: InputDecoration(
            hintText: context.l.refNameHint,
            hintStyle:
                TextStyle(color: t.textMinimal, fontSize: t.fontSize(9)),
            enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: t.borderMedium)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.l.refDialogCancel,
                style: TextStyle(
                    color: t.textDisabled, fontSize: t.fontSize(9))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(context.l.refDialogSave,
                style: TextStyle(
                    color: t.textPrimary, fontSize: t.fontSize(9))),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndAdd(BuildContext context) async {
    final result = await pickImageFiles(allowMultiple: true);
    if (result != null && context.mounted) {
      final notifier = context.read<DirectorRefNotifier>();
      for (final file in result.files) {
        final bytes = await readPickedFileBytes(file);
        if (bytes != null) {
          if (context.mounted) {
            await notifier.addReference(bytes);
          }
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final library = context.watch<ReferenceLibraryNotifier>();
    return Consumer<DirectorRefNotifier>(
      builder: (context, notifier, _) {
        final refs = notifier.references;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ModelGateBanner(
              capability: (caps) => caps.characterReference,
              feature: 'Character Reference',
            ),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.l.refPreciseReferences,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: t.fontSize(12),
                      letterSpacing: 4,
                      color: t.textPrimary,
                    ),
                  ),
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (refs.isNotEmpty)
                          TextButton(
                            onPressed: notifier.clearAll,
                            child: Text(
                              context.l.refClearAll,
                              style: TextStyle(
                                color: t.accentDanger,
                                fontSize: t.fontSize(9),
                                letterSpacing: 1,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            context.l.refReferenceCount(refs.length),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: t.textDisabled,
                              fontSize: t.fontSize(9),
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Divider(height: 1, color: t.textMinimal),

            // Reference grid
            Expanded(
              child: refs.isEmpty && library.directorRefs.isEmpty
                  ? _buildEmptyState(context)
                  : _buildGrid(context, library.directorRefs, library, notifier, refs),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final t = context.t;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.photo_library_outlined, size: 48, color: t.textMinimal),
          const SizedBox(height: 16),
          Text(
            context.l.refNoReferencesAdded,
            style: TextStyle(
              color: t.textDisabled,
              fontSize: t.fontSize(10),
              letterSpacing: 2,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.l.refEmptyDescription,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: t.textMinimal, fontSize: t.fontSize(11), height: 1.5),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _pickAndAdd(context),
            icon: const Icon(Icons.add_photo_alternate, size: 14),
            label: Text(
              context.l.refAddReference,
              style: TextStyle(
                  fontSize: t.fontSize(9),
                  letterSpacing: 1,
                  fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: t.accent,
              foregroundColor: t.background,
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(BuildContext context, List<SavedDirectorRef> saved, ReferenceLibraryNotifier library, DirectorRefNotifier notifier,
      List<DirectorReference> refs) {
    final t = context.t;
    final caps = context.select<GenerationNotifier?, NaiCaps>(
        (n) => n?.state.model.caps ?? NaiCaps.v45);
    final available = tagsInUse(saved.map((e) => e.tags));
    final requiredTags = _filter.effectiveTags(available);
    final shown =
        saved.where((e) => e.matches(_filter.query, requiredTags)).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      // Slivers so the saved library is built lazily: only the visible cards
      // exist, however many hundreds are saved.
      child: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
          SliverList.list(children: [
            ...refs.map((ref) => _ReferenceCard(
                  reference: ref,
                  caps: caps,
                  onTypeChanged: (t) => notifier.updateType(ref.id, t),
                  onStrengthChanged: (v) => notifier.updateStrength(ref.id, v),
                  onFidelityChanged: (v) => notifier.updateFidelity(ref.id, v),
                  onPreferSameOutfitChanged: (v) =>
                      notifier.updatePreferSameOutfit(ref.id, v),
                  onRemove: () => notifier.removeReference(ref.id),
                  onSave: () => _saveToLibrary(ref),
                )),
            const SizedBox(height: 16),
            // Add button
            Center(
              child: ElevatedButton.icon(
                onPressed: () => _pickAndAdd(context),
                icon: const Icon(Icons.add_photo_alternate, size: 14),
                label: Text(
                  context.l.refAddReference,
                  style: TextStyle(
                      fontSize: t.fontSize(9),
                      letterSpacing: 1,
                      fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: t.textMinimal,
                  foregroundColor: t.textSecondary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4)),
                  elevation: 0,
                ),
              ),
            ),

            const SizedBox(height: 16),
            const ReferenceLibraryStatusBanner(),
          ]),
          if (library.isLoaded && saved.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  Divider(height: 1, color: t.textMinimal),
                  const SizedBox(height: 16),
                  Text(
                    context.l.refSavedSection,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: t.fontSize(10),
                      letterSpacing: 3,
                      color: t.textDisabled,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LibraryFilterBar(
                    filter: _filter,
                    availableTags: available,
                    shown: shown.length,
                    total: saved.length,
                    accent: t.accentRefCharacter,
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
            if (shown.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    context.l.refNoMatches,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: t.textDisabled, fontSize: t.fontSize(9)),
                  ),
                ),
              )
            else
              SliverReorderableList(
                itemCount: shown.length,
                onReorder: (o, n) => _reorderSaved(shown, o, n),
                proxyDecorator: (child, index, animation) => Material(
                  color: Colors.transparent,
                  elevation: 4,
                  child: child,
                ),
                itemBuilder: (context, idx) {
                  final entry = shown[idx];
                  return _SavedRefCard(
                    key: ValueKey(entry.id),
                    saved: entry,
                    index: idx,
                    onLoad: () => _loadSaved(entry),
                    onEdit: () => _editSaved(entry),
                    onDelete: () => _deleteSaved(entry),
                  );
                },
              ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }
}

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

Color _colorForType(DirectorReferenceType type) {
  switch (type) {
    case DirectorReferenceType.character:
      return Colors.cyanAccent;
    case DirectorReferenceType.style:
      return const Color(0xFFFF00FF);
    case DirectorReferenceType.characterAndStyle:
      return const Color(0xFFFFD700);
    case DirectorReferenceType.outfit:
      return Colors.lightGreenAccent;
  }
}

class _ReferenceCard extends StatelessWidget {
  final DirectorReference reference;
  final NaiCaps caps;
  final Function(DirectorReferenceType) onTypeChanged;
  final Function(double) onStrengthChanged;
  final Function(double) onFidelityChanged;
  final ValueChanged<bool> onPreferSameOutfitChanged;
  final VoidCallback onRemove;
  final VoidCallback onSave;

  const _ReferenceCard({
    required this.reference,
    required this.caps,
    required this.onTypeChanged,
    required this.onStrengthChanged,
    required this.onFidelityChanged,
    required this.onPreferSameOutfitChanged,
    required this.onRemove,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final color = _colorForType(reference.type);
    final mobile = isMobile(context);
    final thumbSize = mobile ? 64.0 : 80.0;
    final v5 = caps.preciseReferenceV5;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.borderSubtle,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 0.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Thumbnail
          Container(
            width: thumbSize,
            height: thumbSize,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: color, width: 1),
              image: DecorationImage(
                image: MemoryImage(reference.originalImageBytes),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
          const SizedBox(width: 16),

          // Controls
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Type selector + save + remove button
                Row(
                  children: [
                    ...DirectorReferenceType.values
                        .where((ty) =>
                            v5 || !ty.isV5Only || ty == reference.type)
                        .map((refType) {
                      final isSelected = reference.type == refType;
                      final c = _colorForType(refType);
                      return Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: GestureDetector(
                          onTap: () => onTypeChanged(refType),
                          child: Container(
                            padding: EdgeInsets.symmetric(
                                horizontal: mobile ? 6 : 8,
                                vertical: mobile ? 6 : 4),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? c.withValues(alpha: 0.15)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(
                                color: isSelected ? c : t.textMinimal,
                                width: isSelected ? 1 : 0.5,
                              ),
                            ),
                            child: Text(
                              _localizedRefType(context, refType),
                              style: TextStyle(
                                fontSize: t.fontSize(7),
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1,
                                color: isSelected ? c : t.textTertiary,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    const Spacer(),
                    GestureDetector(
                      onTap: onSave,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Icon(Icons.bookmark_border,
                            size: 14, color: t.textDisabled),
                      ),
                    ),
                    GestureDetector(
                      onTap: onRemove,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 1),
                        child:
                            Icon(Icons.close, size: 14, color: t.textDisabled),
                      ),
                    ),
                  ],
                ),
                if (!v5 && reference.type.isV5Only)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      context.l.refOutfitV5Only,
                      style: TextStyle(
                          fontSize: t.fontSize(8), color: t.accentDanger),
                    ),
                  ),
                if (v5 && reference.type.hasOutfitPreference)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.l.refPreferSameOutfit,
                          style: TextStyle(
                            fontSize: t.fontSize(mobile ? 9 : 7),
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                            color: t.textDisabled,
                          ),
                        ),
                      ),
                      Switch(
                        value: reference.effectivePreferSameOutfit,
                        activeThumbColor: color,
                        onChanged: onPreferSameOutfitChanged,
                      ),
                    ],
                  ),
                const SizedBox(height: 12),

                // Strength (0–1 on V4.5, 0–5 on V5)
                _InlineSlider(
                  label: context.l.refStrengthShort,
                  value: reference.strength,
                  max: caps.referenceStrengthMax,
                  color: color,
                  onChanged: onStrengthChanged,
                ),

                // Fidelity — V4.5 only
                if (!v5) ...[
                  const SizedBox(height: 6),
                  _InlineSlider(
                    label: context.l.refFidelityShort,
                    value: reference.fidelity,
                    color: color,
                    onChanged: onFidelityChanged,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SavedRefCard extends StatelessWidget {
  final SavedDirectorRef saved;
  final int index;
  final VoidCallback onLoad;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _SavedRefCard({
    super.key,
    required this.saved,
    required this.index,
    required this.onLoad,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final mobile = isMobile(context);
    final thumbSize = mobile ? 48.0 : 56.0;

    // Long-press anywhere on the card edits name, type and tags.
    return GestureDetector(
      onLongPress: onEdit,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: t.borderSubtle,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: t.textMinimal, width: 0.5),
        ),
        child: Row(
          children: [
            ReorderableDragStartListener(
              index: index,
              child: Icon(Icons.drag_handle, size: 14, color: t.textDisabled),
            ),
            const SizedBox(width: 8),
            Container(
              width: thumbSize,
              height: thumbSize,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: t.textMinimal, width: 0.5),
                image: DecorationImage(
                  // Decode at thumbnail size, not full resolution.
                  image: ResizeImage(
                      MemoryImage(saved.reference.originalImageBytes),
                      width: 160,
                      policy: ResizeImagePolicy.fit),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    saved.name,
                    style: TextStyle(
                      fontSize: t.fontSize(10),
                      fontWeight: FontWeight.bold,
                      color: t.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_localizedRefType(context, saved.reference.type)}  ${context.l.refStrengthShort} ${saved.reference.strength.toStringAsFixed(2)}  ${context.l.refFidelityShort} ${saved.reference.fidelity.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: t.fontSize(8),
                      color: t.textTertiary,
                      letterSpacing: 0.5,
                    ),
                  ),
                  if (saved.tags.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    LibraryTagLine(tags: saved.tags),
                  ],
                ],
              ),
            ),
            GestureDetector(
              onTap: onLoad,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Icon(Icons.add_circle_outline,
                    size: 18, color: t.accent),
              ),
            ),
            Tooltip(
              message: context.l.refEditSavedReference,
              child: GestureDetector(
                onTap: onEdit,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Icon(Icons.sell_outlined,
                      size: 15, color: t.textDisabled),
                ),
              ),
            ),
            Tooltip(
              message: context.l.refExportImage,
              child: GestureDetector(
                onTap: () => exportOriginalImage(
                    context, saved.reference.originalImageBytes, saved.name),
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Icon(Icons.file_download_outlined,
                      size: 16, color: t.textDisabled),
                ),
              ),
            ),
            GestureDetector(
              onTap: onDelete,
              child: Icon(Icons.delete_outline,
                  size: 16, color: t.accentDanger),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineSlider extends StatelessWidget {
  final String label;
  final double value;
  final double max;
  final Color color;
  final ValueChanged<double> onChanged;

  const _InlineSlider({
    required this.label,
    required this.value,
    this.max = 1.0,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final mobile = isMobile(context);
    return Row(
      children: [
        SizedBox(
          width: 28,
          child: Text(
            label,
            style: TextStyle(
              fontSize: t.fontSize(mobile ? 10 : 8),
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
              color: t.textDisabled,
            ),
          ),
        ),
        Expanded(
          child: VisionSlider(
            value: value.clamp(0.0, max),
            onChanged: onChanged,
            min: 0.0,
            max: max,
            activeColor: color.withValues(alpha: 0.5),
            inactiveColor: t.textMinimal,
            thumbColor: color,
            thumbRadius: mobile ? 8 : 5,
          ),
        ),
        SizedBox(
          width: 32,
          child: Text(
            value.toStringAsFixed(2),
            style: TextStyle(
              fontSize: t.fontSize(9),
              color: t.textTertiary,
              fontFamily: 'JetBrains Mono',
            ),
          ),
        ),
      ],
    );
  }
}
