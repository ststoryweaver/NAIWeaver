import 'dart:io';
import '../../../core/widgets/model_gate.dart';
import '../../../core/utils/file_picker_helper.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/providers/reference_library_notifier.dart';
import '../../../core/services/reference_library_service.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/widgets/reference_library_widgets.dart';
import '../../../core/utils/responsive.dart';
import '../models/director_reference.dart';
import '../providers/director_ref_notifier.dart';
import 'director_ref_chip.dart';
import 'director_ref_editor_sheet.dart';

class DirectorRefShelf extends StatelessWidget {
  const DirectorRefShelf({super.key});

  Future<void> _pickAndAdd(BuildContext context, {bool useFileBrowser = false}) async {
    final result = await pickImageFiles(useFileBrowser: useFileBrowser);
    final bytes = result == null
        ? null
        : await readPickedFileBytes(result.files.single);
    if (bytes != null) {
      if (context.mounted) {
        context.read<DirectorRefNotifier>().addReference(bytes);
      }
    }
  }

  void _openEditor(BuildContext context, DirectorRefNotifier notifier, DirectorReference ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DirectorRefEditorSheet(
        reference: ref,
        onTypeChanged: (t) => notifier.updateType(ref.id, t),
        onStrengthChanged: (v) => notifier.updateStrength(ref.id, v),
        onFidelityChanged: (v) => notifier.updateFidelity(ref.id, v),
        onPreferSameOutfitChanged: (v) =>
            notifier.updatePreferSameOutfit(ref.id, v),
        caps: ModelGate.activeCaps(context),
        onToggleEnabled: () => notifier.toggleEnabled(ref.id),
        onRemove: () => notifier.removeReference(ref.id),
      ),
    );
  }

  Future<void> _showRefMenu(BuildContext context) async {
    final t = context.t;
    final l = context.l;
    final RenderBox button = context.findRenderObject() as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(Offset.zero, ancestor: overlay),
        button.localToGlobal(button.size.bottomRight(Offset.zero), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );

    final value = await showMenu<String>(
      context: context,
      position: position,
      color: t.surfaceHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      items: [
        PopupMenuItem(
          value: 'library',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bookmark_outline, size: 14, color: t.accentRefCharacter),
              const SizedBox(width: 8),
              Text(l.refLoadSaved, style: TextStyle(
                fontSize: t.fontSize(9),
                letterSpacing: 1,
                fontWeight: FontWeight.bold,
                color: t.textPrimary,
              )),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'pick',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_photo_alternate_outlined, size: 14, color: t.accentRefCharacter),
              const SizedBox(width: 8),
              Text(l.refPickImage, style: TextStyle(
                fontSize: t.fontSize(9),
                letterSpacing: 1,
                fontWeight: FontWeight.bold,
                color: t.textPrimary,
              )),
            ],
          ),
        ),
        if (!kIsWeb && Platform.isAndroid)
          PopupMenuItem(
            value: 'browse',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.folder_open, size: 14, color: t.accentRefCharacter),
                const SizedBox(width: 8),
                Text(l.refBrowseFiles, style: TextStyle(
                  fontSize: t.fontSize(9),
                  letterSpacing: 1,
                  fontWeight: FontWeight.bold,
                  color: t.textPrimary,
                )),
              ],
            ),
          ),
      ],
    );
    if (!context.mounted) return;
    if (value == 'library') {
      _showSavedRefsSheet(context);
    } else if (value == 'pick') {
      _pickAndAdd(context);
    } else if (value == 'browse') {
      _pickAndAdd(context, useFileBrowser: true);
    }
  }

  void _showSavedRefsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SavedRefsSheet(
        onLoad: (saved) async {
          final notifier = context.read<DirectorRefNotifier>();
          await notifier.addSavedReference(saved.reference);
        },
        onPickImage: () => _pickAndAdd(context),
        onBrowseFiles: !kIsWeb && Platform.isAndroid
            ? () => _pickAndAdd(context, useFileBrowser: true)
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<DirectorRefNotifier>(
      builder: (context, notifier, _) {
        final refs = notifier.references;

        final mobile = isMobile(context);
        return AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: ModelGate(
            capability: (caps) => caps.characterReference,
            feature: 'Character Reference',
            child: Container(
              height: mobile ? 52 : 44,
              margin: const EdgeInsets.only(top: 2, bottom: 2),
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ...refs.map((ref) => DirectorRefChip(
                    reference: ref,
                    onTap: () => _openEditor(context, notifier, ref),
                    onLongPress: () => notifier.removeReference(ref.id),
                  )),
                  _AddRefButton(
                    isProcessing: notifier.isProcessing,
                    onTap: () => _showSavedRefsSheet(context),
                    onLongPress: () => _showRefMenu(context),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AddRefButton extends StatelessWidget {
  final bool isProcessing;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _AddRefButton({
    required this.isProcessing,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final mobile = isMobile(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: GestureDetector(
        onTap: isProcessing ? null : onTap,
        onLongPress: isProcessing ? null : onLongPress,
        child: Container(
          height: mobile ? 44 : 36,
          width: mobile ? 52 : 42,
          decoration: BoxDecoration(
            color: t.accentRefCharacter.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(4),
          ),
          alignment: Alignment.center,
          child: Text('REF', style: TextStyle(
            fontSize: t.fontSize(mobile ? 9 : 7),
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
            color: t.accentRefCharacter,
          )),
        ),
      ),
    );
  }
}

class SavedRefsSheet extends StatefulWidget {
  final Future<void> Function(SavedDirectorRef) onLoad;

  /// Optional: when provided, the sheet shows a "Pick image" action at the top
  /// that opens the standard file picker. Used so the Ref button can deep-link
  /// straight into this sheet without losing the file-picker entry point.
  final Future<void> Function()? onPickImage;

  /// Optional: Android-only "Browse files" action.
  final Future<void> Function()? onBrowseFiles;

  const SavedRefsSheet({
    super.key,
    required this.onLoad,
    this.onPickImage,
    this.onBrowseFiles,
  });

  @override
  State<SavedRefsSheet> createState() => _SavedRefsSheetState();
}

class _SavedRefsSheetState extends State<SavedRefsSheet> {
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

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final mobile = isMobile(context);
    final library = context.watch<ReferenceLibraryNotifier>();
    final allRefs = library.directorRefs;
    final available = tagsInUse(allRefs.map((r) => r.tags));
    final requiredTags = _filter.effectiveTags(available);
    final savedRefs =
        allRefs.where((r) => r.matches(_filter.query, requiredTags)).toList();
    final media = MediaQuery.of(context);

    return Padding(
      // Lift the sheet above the keyboard while searching.
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(
          // Taller once there is a library worth searching.
          maxHeight: media.size.height * (allRefs.length > 8 ? 0.6 : 0.4),
        ),
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
        decoration: BoxDecoration(
          color: t.surfaceHigh,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Container(
                width: 32,
                height: 3,
                decoration: BoxDecoration(
                  color: t.borderMedium,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Title
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                l.refSavedSection,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: t.fontSize(mobile ? 10 : 8),
                  letterSpacing: 2,
                  color: t.textPrimary,
                ),
              ),
            ),
            // Picker actions (when caller wired them up)
            if (widget.onPickImage != null || widget.onBrowseFiles != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                child: Column(
                  children: [
                    if (widget.onPickImage != null)
                      _SavedRefActionTile(
                        icon: Icons.add_photo_alternate_outlined,
                        label: l.refPickImage,
                        onTap: () async {
                          Navigator.pop(context);
                          await widget.onPickImage!();
                        },
                      ),
                    if (widget.onBrowseFiles != null)
                      _SavedRefActionTile(
                        icon: Icons.folder_open,
                        label: l.refBrowseFiles,
                        onTap: () async {
                          Navigator.pop(context);
                          await widget.onBrowseFiles!();
                        },
                      ),
                    if (allRefs.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Divider(color: t.borderSubtle, height: 1),
                      ),
                  ],
                ),
              ),
            if (allRefs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: LibraryFilterBar(
                  filter: _filter,
                  availableTags: available,
                  shown: savedRefs.length,
                  total: allRefs.length,
                  accent: t.accentRefCharacter,
                ),
              ),
            // Content
            if (!library.isLoaded)
              Padding(
                padding: const EdgeInsets.all(24),
                child: CircularProgressIndicator(strokeWidth: 2, color: t.textMinimal),
              )
            else if (savedRefs.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  allRefs.isEmpty ? l.refNoSavedRefs : l.refNoMatches,
                  style: TextStyle(
                    color: t.textDisabled,
                    fontSize: t.fontSize(9),
                    letterSpacing: 1,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  itemCount: savedRefs.length,
                  itemBuilder: (context, index) {
                    final saved = savedRefs[index];
                    return _SavedRefTile(
                      saved: saved,
                      onTap: () {
                        widget.onLoad(saved);
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
            SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
          ],
        ),
      ),
    );
  }
}

class _SavedRefTile extends StatelessWidget {
  final SavedDirectorRef saved;
  final VoidCallback onTap;

  const _SavedRefTile({required this.saved, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final mobile = isMobile(context);
    final ref = saved.reference;

    // Saved references never carry processedBase64 (it is re-derived when
    // loaded), so the old preview was always the placeholder icon. Show the
    // original, decoded at thumbnail size.
    final preview = Image(
      image: ResizeImage(MemoryImage(ref.originalImageBytes),
          width: 96, policy: ResizeImagePolicy.fit),
      width: mobile ? 36 : 28,
      height: mobile ? 36 : 28,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) =>
          Icon(Icons.image, size: 14, color: t.accentRefCharacter),
    );

    final typeLabel = switch (ref.type) {
      DirectorReferenceType.character => 'CHAR',
      DirectorReferenceType.style => 'STYLE',
      DirectorReferenceType.characterAndStyle => 'C&S',
      DirectorReferenceType.outfit => 'OUTFIT',
    };

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: mobile ? 36 : 28,
              height: mobile ? 36 : 28,
              decoration: BoxDecoration(
                color: t.accentRefCharacter.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(3),
              ),
              clipBehavior: Clip.antiAlias,
              child: preview,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    saved.name.toUpperCase(),
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: t.fontSize(mobile ? 10 : 8),
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    typeLabel,
                    style: TextStyle(
                      color: t.textDisabled,
                      fontSize: t.fontSize(mobile ? 8 : 6),
                      letterSpacing: 1,
                    ),
                  ),
                  LibraryTagLine(tags: saved.tags),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedRefActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SavedRefActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final mobile = isMobile(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: mobile ? 36 : 28,
              height: mobile ? 36 : 28,
              decoration: BoxDecoration(
                color: t.accentRefCharacter.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Icon(icon, size: 14, color: t.accentRefCharacter),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label.toUpperCase(),
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: t.fontSize(mobile ? 10 : 8),
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
            ),
            Icon(Icons.chevron_right, size: 14, color: t.textDisabled),
          ],
        ),
      ),
    );
  }
}
