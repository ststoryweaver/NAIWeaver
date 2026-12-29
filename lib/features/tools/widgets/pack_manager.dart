import 'dart:io';
import 'package:file_picker/file_picker.dart';
import '../../../core/utils/file_picker_helper.dart';
import '../../../core/utils/image_utils.dart';
import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import '../../../core/guest/guest_gate.dart';
import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/services/pack_service.dart';
import '../../../core/services/reference_library_service.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/providers/reference_library_notifier.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/theme/vision_tokens.dart';
import '../../../core/utils/app_snackbar.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/services/presets.dart';
import '../../../core/services/styles.dart';
import '../../../core/services/tag_source_service.dart';
import '../../../core/theme/app_theme_config.dart';
import '../../../core/theme/theme_notifier.dart';
import '../../gallery/models/gallery_album.dart';
import '../../gallery/providers/gallery_notifier.dart';
import '../../generation/models/character_preset.dart';
import '../../generation/providers/generation_notifier.dart';
import '../providers/tag_library_notifier.dart';
import '../providers/wildcard_notifier.dart';

class PackManager extends StatefulWidget {
  const PackManager({super.key});

  @override
  State<PackManager> createState() => _PackManagerState();
}

class _PackManagerState extends State<PackManager> {
  bool _reading = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final mobile = isMobile(context);
    final guest =
        context.select<GalleryNotifier?, bool>((g) => g?.demoMode ?? false);

    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.packTitle,
            style: TextStyle(
              color: t.textSecondary,
              fontSize: t.fontSize(mobile ? 14 : 11),
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l.packDesc,
            style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(mobile ? 12 : 9)),
          ),
          const SizedBox(height: 24),
          // A pack holds the user's prompts, references and settings.
          if (guest) const GuestHiddenNotice() else
          Row(
            children: [
              Expanded(
                child: _PackActionCard(
                  icon: Icons.file_upload_outlined,
                  label: l.packExportLabel,
                  description: l.packExportDesc,
                  color: t.accent,
                  onTap: () => _showExportDialog(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _PackActionCard(
                  icon: Icons.file_download_outlined,
                  label: l.packImportLabel,
                  description: l.packImportDesc,
                  color: t.accentSuccess,
                  onTap: () => _importPack(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
          Divider(color: t.borderSubtle),
          const SizedBox(height: 16),
          Text(
            l.packGalleryExport,
            style: TextStyle(
              color: t.textSecondary,
              fontSize: t.fontSize(mobile ? 14 : 11),
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l.packGalleryExportDesc,
            style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(mobile ? 12 : 9)),
          ),
          const SizedBox(height: 16),
          _PackActionCard(
            icon: Icons.photo_library_outlined,
            label: l.packExportGalleryZip,
            description: l.packExportGalleryZipDesc,
            color: t.accentEdit,
            onTap: () => _showGalleryExportDialog(context),
          ),
        ],
      ),
    );
  }

  Future<void> _showExportDialog(BuildContext context) async {
    final gen = context.read<GenerationNotifier>();
    final wildcard = context.read<WildcardNotifier>();
    final referenceLibrary = context.read<ReferenceLibraryNotifier>();

    // Portable backup data sourced from in-memory providers / prefs.
    final characterPresets = gen.state.characterPresets;
    final userThemes = context.read<ThemeNotifier>().userThemes;
    final galleryAlbums = context.read<GalleryNotifier>().albums;
    final settings = context.read<PreferencesService>().exportableSettings();
    final tagSourceService = context.read<TagSourceService>();
    final tagSources = tagSourceService.sources.map((s) => tagSourceService.bundle(s.id)).toList();

    // Load current data
    final presets = await PresetStorage.loadPresets(gen.presetsFilePath);
    final styles = await StyleStorage.loadStyles(gen.stylesFilePath);
    await referenceLibrary.ensureLoaded();
    final library = referenceLibrary.snapshot;

    // Load wildcard files
    final wcDir = Directory(wildcard.wildcardDir);
    final wcFiles = <File>[];
    if (await wcDir.exists()) {
      await for (final entity in wcDir.list()) {
        if (entity is File && p.extension(entity.path).toLowerCase() == '.txt') {
          wcFiles.add(entity);
        }
      }
    }

    if (!context.mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => _ExportDialog(
        presets: presets,
        styles: styles,
        wildcardFiles: wcFiles,
        savedRefs: library.directorRefs,
        savedVibes: library.vibeTransfers,
        characterPresets: characterPresets,
        userThemes: userThemes,
        galleryAlbums: galleryAlbums,
        tagSources: tagSources,
        settings: settings,
      ),
    );
  }

  void _showGalleryExportDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => const _GalleryExportDialog(),
    );
  }

  Future<void> _importPack(BuildContext context) async {
    if (_reading) return;
    _reading = true;

    // Null while the size of the job is unknown (Android copying the file).
    final progress = ValueNotifier<double?>(null);
    final navigator = Navigator.of(context, rootNavigator: true);
    DialogRoute<void>? progressRoute;
    void showReading() {
      // The picker keeps the last loading callback, so later picks anywhere in
      // the app still call this one; _reading keeps those from showing it.
      if (!_reading || progressRoute != null || !context.mounted) return;
      progressRoute = DialogRoute<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PackReadingDialog(progress: progress),
      );
      navigator.push(progressRoute!);
    }

    String? path;
    PackContents? contents;
    String? error;
    try {
      // No withData: on Android that loads the whole file onto the Java heap,
      // and a pack of a few hundred MB kills the app there.
      final result = await pickCustomFiles(
        allowedExtensions: ['vpack'],
        onRejected: (files) {
          if (context.mounted) error = context.l.packWrongType(files.first.name);
        },
        onFileLoading: (status) {
          if (status == FilePickerStatus.picking) showReading();
        },
      );
      if (result != null && result.files.isNotEmpty && context.mounted) {
        final file = result.files.single;
        final bytes = file.bytes;
        path = kIsWeb ? null : file.path;
        final unreadable = context.l.packUnreadable(file.name);
        showReading();
        try {
          if (path != null) {
            contents = await PackService.importPackFile(path,
                onProgress: (value) => progress.value = value);
          } else if (bytes != null) {
            // Web: parsing blocks, so let the dialog paint first.
            await Future<void>.delayed(const Duration(milliseconds: 50));
            contents = PackService.importPack(bytes);
          } else {
            error = unreadable;
          }
        } on PackFormatException catch (e) {
          debugPrint('Pack import: $e');
          error = unreadable;
        }
      }
    } catch (e) {
      if (context.mounted) error = context.l.packFailedRead(e.toString());
    } finally {
      _reading = false;
      final route = progressRoute;
      if (route != null && route.isActive) navigator.removeRoute(route);
      if (path != null) await _discardPickerCopy(path);
    }

    if (!context.mounted) return;
    final loaded = contents;
    if (error != null) {
      showErrorSnackBar(context, error!);
    } else if (loaded != null) {
      showDialog(
        context: context,
        builder: (ctx) => _ImportDialog(contents: loaded),
      );
    }
  }

  /// Android hands over a copy in the app's cache, which would otherwise keep
  /// a pack's worth of storage in use until the cache is cleared.
  Future<void> _discardPickerCopy(String path) async {
    if (!Platform.isAndroid || !path.contains('/cache/file_picker/')) return;
    try {
      await File(path).delete();
    } catch (_) {
      // Only a cache file; Android clears it when space runs low.
    }
  }
}

/// Shown while a pack is copied and read. Closed by the import, not the user.
@visibleForTesting
class PackReadingDialog extends StatelessWidget {
  /// 0-1, or null while indeterminate.
  final ValueListenable<double?> progress;

  const PackReadingDialog({super.key, required this.progress});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final mobile = isMobile(context);
    return PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: t.surfaceHigh,
        title: Text(l.packReadingTitle, style: TextStyle(fontSize: t.fontSize(mobile ? 14 : 10), letterSpacing: 2, color: t.textSecondary, fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: mobile ? double.maxFinite : 320,
          child: ValueListenableBuilder<double?>(
            valueListenable: progress,
            builder: (_, value, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: value,
                  semanticsLabel: l.packReadingTitle,
                  backgroundColor: t.borderSubtle,
                  color: t.accentSuccess,
                ),
                const SizedBox(height: 12),
                Text(
                  value == null ? l.packReadingHint : '${(value * 100).floor()}%',
                  style: TextStyle(color: t.textSecondary, fontSize: t.fontSize(mobile ? 12 : 10)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PackActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String description;
  final Color color;
  final VoidCallback onTap;

  const _PackActionCard({
    required this.icon,
    required this.label,
    required this.description,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final mobile = isMobile(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: EdgeInsets.all(mobile ? 20 : 16),
        decoration: BoxDecoration(
          color: t.surfaceHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: mobile ? 28 : 24),
            const SizedBox(height: 12),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: t.fontSize(mobile ? 12 : 10),
                fontWeight: FontWeight.w900,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(mobile ? 10 : 8)),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Export Dialog ───────────────────────────────────────────

class _ExportDialog extends StatefulWidget {
  final List<GenerationPreset> presets;
  final List<PromptStyle> styles;
  final List<File> wildcardFiles;
  final List<SavedDirectorRef> savedRefs;
  final List<SavedVibeTransfer> savedVibes;
  final List<CharacterPreset> characterPresets;
  final List<AppThemeConfig> userThemes;
  final List<GalleryAlbum> galleryAlbums;
  final List<TagSourceBundle> tagSources;
  final Map<String, Object> settings;

  const _ExportDialog({
    required this.presets,
    required this.styles,
    required this.wildcardFiles,
    this.savedRefs = const [],
    this.savedVibes = const [],
    this.characterPresets = const [],
    this.userThemes = const [],
    this.galleryAlbums = const [],
    this.tagSources = const [],
    this.settings = const {},
  });

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  final _nameController = TextEditingController(text: 'My Pack');
  final _descController = TextEditingController();
  late Set<int> _selectedPresets;
  late Set<int> _selectedStyles;
  late Set<int> _selectedWildcards;
  late Set<int> _selectedSavedRefs;
  late Set<int> _selectedSavedVibes;
  late Set<int> _selectedCharacterPresets;
  late Set<int> _selectedThemes;
  late Set<int> _selectedAlbums;
  late Set<int> _selectedTagSources;
  late bool _includeSettings;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _selectedTagSources = Set.from(List.generate(widget.tagSources.length, (i) => i));
    _selectedPresets = Set.from(List.generate(widget.presets.length, (i) => i));
    _selectedStyles = Set.from(List.generate(widget.styles.length, (i) => i));
    _selectedWildcards = Set.from(List.generate(widget.wildcardFiles.length, (i) => i));
    _selectedSavedRefs = Set.from(List.generate(widget.savedRefs.length, (i) => i));
    _selectedSavedVibes = Set.from(List.generate(widget.savedVibes.length, (i) => i));
    _selectedCharacterPresets = Set.from(List.generate(widget.characterPresets.length, (i) => i));
    _selectedThemes = Set.from(List.generate(widget.userThemes.length, (i) => i));
    _selectedAlbums = Set.from(List.generate(widget.galleryAlbums.length, (i) => i));
    _includeSettings = widget.settings.isNotEmpty;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final mobile = isMobile(context);

    return AlertDialog(
      backgroundColor: t.surfaceHigh,
      title: Text(l.packExportDialogTitle, style: TextStyle(fontSize: t.fontSize(mobile ? 14 : 10), letterSpacing: 2, color: t.textSecondary, fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: mobile ? double.maxFinite : 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameController,
                style: TextStyle(color: t.textPrimary, fontSize: t.fontSize(mobile ? 14 : 12)),
                decoration: InputDecoration(
                  labelText: l.packName,
                  labelStyle: TextStyle(color: t.textDisabled, fontSize: t.fontSize(9), letterSpacing: 1),
                  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: t.borderMedium)),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _descController,
                style: TextStyle(color: t.textSecondary, fontSize: t.fontSize(mobile ? 13 : 11)),
                decoration: InputDecoration(
                  labelText: l.packDescriptionOptional,
                  labelStyle: TextStyle(color: t.textDisabled, fontSize: t.fontSize(9), letterSpacing: 1),
                  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: t.borderMedium)),
                ),
              ),
              const SizedBox(height: 20),
              if (widget.presets.isNotEmpty) ...[
                _sectionHeader(l.packPresetsSection(_selectedPresets.length, widget.presets.length), t,
                  allSelected: _selectedPresets.length == widget.presets.length,
                  onToggle: () => setState(() {
                    if (_selectedPresets.length == widget.presets.length) { _selectedPresets.clear(); }
                    else { _selectedPresets = Set.from(List.generate(widget.presets.length, (i) => i)); }
                  }),
                ),
                for (int i = 0; i < widget.presets.length; i++)
                  _checkTile(widget.presets[i].name, _selectedPresets.contains(i), (v) {
                    setState(() => v! ? _selectedPresets.add(i) : _selectedPresets.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.styles.isNotEmpty) ...[
                _sectionHeader(l.packStylesSection(_selectedStyles.length, widget.styles.length), t,
                  allSelected: _selectedStyles.length == widget.styles.length,
                  onToggle: () => setState(() {
                    if (_selectedStyles.length == widget.styles.length) { _selectedStyles.clear(); }
                    else { _selectedStyles = Set.from(List.generate(widget.styles.length, (i) => i)); }
                  }),
                ),
                for (int i = 0; i < widget.styles.length; i++)
                  _checkTile(widget.styles[i].name, _selectedStyles.contains(i), (v) {
                    setState(() => v! ? _selectedStyles.add(i) : _selectedStyles.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.wildcardFiles.isNotEmpty) ...[
                _sectionHeader(l.packWildcardsSection(_selectedWildcards.length, widget.wildcardFiles.length), t,
                  allSelected: _selectedWildcards.length == widget.wildcardFiles.length,
                  onToggle: () => setState(() {
                    if (_selectedWildcards.length == widget.wildcardFiles.length) { _selectedWildcards.clear(); }
                    else { _selectedWildcards = Set.from(List.generate(widget.wildcardFiles.length, (i) => i)); }
                  }),
                ),
                for (int i = 0; i < widget.wildcardFiles.length; i++)
                  _checkTile(p.basenameWithoutExtension(widget.wildcardFiles[i].path), _selectedWildcards.contains(i), (v) {
                    setState(() => v! ? _selectedWildcards.add(i) : _selectedWildcards.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.savedRefs.isNotEmpty) ...[
                _sectionHeader(l.packSavedRefsSection(_selectedSavedRefs.length, widget.savedRefs.length), t,
                  allSelected: _selectedSavedRefs.length == widget.savedRefs.length,
                  onToggle: () => setState(() {
                    if (_selectedSavedRefs.length == widget.savedRefs.length) { _selectedSavedRefs.clear(); }
                    else { _selectedSavedRefs = Set.from(List.generate(widget.savedRefs.length, (i) => i)); }
                  }),
                ),
                for (int i = 0; i < widget.savedRefs.length; i++)
                  _checkTile(widget.savedRefs[i].name, _selectedSavedRefs.contains(i), (v) {
                    setState(() => v! ? _selectedSavedRefs.add(i) : _selectedSavedRefs.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.savedVibes.isNotEmpty) ...[
                _sectionHeader(l.packSavedVibesSection(_selectedSavedVibes.length, widget.savedVibes.length), t,
                  allSelected: _selectedSavedVibes.length == widget.savedVibes.length,
                  onToggle: () => setState(() {
                    if (_selectedSavedVibes.length == widget.savedVibes.length) { _selectedSavedVibes.clear(); }
                    else { _selectedSavedVibes = Set.from(List.generate(widget.savedVibes.length, (i) => i)); }
                  }),
                ),
                for (int i = 0; i < widget.savedVibes.length; i++)
                  _checkTile(widget.savedVibes[i].name, _selectedSavedVibes.contains(i), (v) {
                    setState(() => v! ? _selectedSavedVibes.add(i) : _selectedSavedVibes.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.characterPresets.isNotEmpty) ...[
                _sectionHeader(l.packCharacterPresetsSection(_selectedCharacterPresets.length, widget.characterPresets.length), t,
                  allSelected: _selectedCharacterPresets.length == widget.characterPresets.length,
                  onToggle: () => setState(() {
                    if (_selectedCharacterPresets.length == widget.characterPresets.length) { _selectedCharacterPresets.clear(); }
                    else { _selectedCharacterPresets = Set.from(List.generate(widget.characterPresets.length, (i) => i)); }
                  }),
                ),
                for (int i = 0; i < widget.characterPresets.length; i++)
                  _checkTile(widget.characterPresets[i].name, _selectedCharacterPresets.contains(i), (v) {
                    setState(() => v! ? _selectedCharacterPresets.add(i) : _selectedCharacterPresets.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.userThemes.isNotEmpty) ...[
                _sectionHeader(l.packThemesSection(_selectedThemes.length, widget.userThemes.length), t,
                  allSelected: _selectedThemes.length == widget.userThemes.length,
                  onToggle: () => setState(() {
                    if (_selectedThemes.length == widget.userThemes.length) { _selectedThemes.clear(); }
                    else { _selectedThemes = Set.from(List.generate(widget.userThemes.length, (i) => i)); }
                  }),
                ),
                for (int i = 0; i < widget.userThemes.length; i++)
                  _checkTile(widget.userThemes[i].name, _selectedThemes.contains(i), (v) {
                    setState(() => v! ? _selectedThemes.add(i) : _selectedThemes.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.galleryAlbums.isNotEmpty) ...[
                _sectionHeader(l.packAlbumsSection(_selectedAlbums.length, widget.galleryAlbums.length), t,
                  allSelected: _selectedAlbums.length == widget.galleryAlbums.length,
                  onToggle: () => setState(() {
                    if (_selectedAlbums.length == widget.galleryAlbums.length) { _selectedAlbums.clear(); }
                    else { _selectedAlbums = Set.from(List.generate(widget.galleryAlbums.length, (i) => i)); }
                  }),
                ),
                for (int i = 0; i < widget.galleryAlbums.length; i++)
                  _checkTile(widget.galleryAlbums[i].name, _selectedAlbums.contains(i), (v) {
                    setState(() => v! ? _selectedAlbums.add(i) : _selectedAlbums.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.tagSources.isNotEmpty) ...[
                _sectionHeader(l.packTagSourcesSection(_selectedTagSources.length, widget.tagSources.length), t,
                  allSelected: _selectedTagSources.length == widget.tagSources.length,
                  onToggle: () => setState(() {
                    if (_selectedTagSources.length == widget.tagSources.length) { _selectedTagSources.clear(); }
                    else { _selectedTagSources = Set.from(List.generate(widget.tagSources.length, (i) => i)); }
                  }),
                ),
                for (int i = 0; i < widget.tagSources.length; i++)
                  _checkTile('${widget.tagSources[i].source.name} (${widget.tagSources[i].tags.length})', _selectedTagSources.contains(i), (v) {
                    setState(() => v! ? _selectedTagSources.add(i) : _selectedTagSources.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.settings.isNotEmpty) ...[
                _sectionHeader(l.packSettingsSection, t),
                _checkTile(l.packSettingsItem, _includeSettings, (v) {
                  setState(() => _includeSettings = v ?? false);
                }, t, mobile),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.commonCancel, style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(9))),
        ),
        TextButton(
          onPressed: _exporting ? null : _export,
          child: _exporting
              ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: t.accent))
              : Text(l.commonExport, style: TextStyle(color: t.accent, fontSize: t.fontSize(9), fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _sectionHeader(String text, VisionTokens t, {VoidCallback? onToggle, bool allSelected = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text(text, style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(8), letterSpacing: 2, fontWeight: FontWeight.bold)),
          const Spacer(),
          if (onToggle != null)
            GestureDetector(
              onTap: onToggle,
              child: Text(
                allSelected ? 'NONE' : 'ALL',
                style: TextStyle(color: t.accent, fontSize: t.fontSize(8), letterSpacing: 1),
              ),
            ),
        ],
      ),
    );
  }

  Widget _checkTile(String name, bool checked, ValueChanged<bool?> onChanged, VisionTokens t, bool mobile) {
    return SizedBox(
      height: mobile ? 36 : 28,
      child: CheckboxListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: checked,
        onChanged: onChanged,
        activeColor: t.accent,
        title: Text(name, style: TextStyle(color: t.textSecondary, fontSize: t.fontSize(mobile ? 12 : 10))),
      ),
    );
  }

  Future<void> _export() async {
    if (_nameController.text.trim().isEmpty) return;

    final saveDialogTitle = context.l.packSaveDialogTitle;

    setState(() => _exporting = true);

    try {
      final selectedPresets = _selectedPresets.map((i) => widget.presets[i]).toList();
      final selectedStyles = _selectedStyles.map((i) => widget.styles[i]).toList();

      final wildcards = <String, String>{};
      for (final i in _selectedWildcards) {
        final file = widget.wildcardFiles[i];
        wildcards[p.basename(file.path)] = await file.readAsString();
      }

      final selectedSavedRefs = _selectedSavedRefs.map((i) => widget.savedRefs[i]).toList();
      final selectedSavedVibes = _selectedSavedVibes.map((i) => widget.savedVibes[i]).toList();
      final selectedCharacterPresets = _selectedCharacterPresets.map((i) => widget.characterPresets[i]).toList();
      final selectedThemes = _selectedThemes.map((i) => widget.userThemes[i]).toList();
      final selectedAlbums = _selectedAlbums.map((i) => widget.galleryAlbums[i]).toList();
      final selectedTagSources = _selectedTagSources.map((i) => widget.tagSources[i]).toList();

      final packBytes = PackService.exportPack(
        name: _nameController.text.trim(),
        description: _descController.text.trim(),
        presets: selectedPresets,
        styles: selectedStyles,
        wildcards: wildcards,
        savedRefs: selectedSavedRefs,
        savedVibes: selectedSavedVibes,
        characterPresets: selectedCharacterPresets,
        userThemes: selectedThemes,
        galleryAlbums: selectedAlbums,
        tagSources: selectedTagSources,
        settings: _includeSettings ? widget.settings : const {},
      );

      final savePath = await FilePicker.platform.saveFile(
        dialogTitle: saveDialogTitle,
        fileName: '${_nameController.text.trim()}.vpack',
        bytes: packBytes,
      );

      if (savePath != null) {
        if (kIsWeb || !Platform.isAndroid) {
          await File(savePath).writeAsBytes(packBytes);
        }
        if (mounted) {
          Navigator.pop(context);
          showAppSnackBar(context, context.l.packExportSuccess);
        }
      }
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, context.l.packExportFailed(e.toString()));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

// ─── Import Dialog ───────────────────────────────────────────

class _ImportDialog extends StatefulWidget {
  final PackContents contents;

  const _ImportDialog({required this.contents});

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  late Set<int> _selectedPresets;
  late Set<int> _selectedStyles;
  late Set<String> _selectedWildcards;
  late Set<int> _selectedSavedRefs;
  late Set<int> _selectedSavedVibes;
  late Set<int> _selectedCharacterPresets;
  late Set<int> _selectedThemes;
  late Set<int> _selectedAlbums;
  late Set<int> _selectedTagSources;
  late bool _includeSettings;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _selectedTagSources = Set.from(List.generate(widget.contents.tagSources.length, (i) => i));
    _selectedPresets = Set.from(List.generate(widget.contents.presets.length, (i) => i));
    _selectedStyles = Set.from(List.generate(widget.contents.styles.length, (i) => i));
    _selectedWildcards = Set.from(widget.contents.wildcards.keys);
    _selectedSavedRefs = Set.from(List.generate(widget.contents.savedRefs.length, (i) => i));
    _selectedSavedVibes = Set.from(List.generate(widget.contents.savedVibes.length, (i) => i));
    _selectedCharacterPresets = Set.from(List.generate(widget.contents.characterPresets.length, (i) => i));
    _selectedThemes = Set.from(List.generate(widget.contents.userThemes.length, (i) => i));
    _selectedAlbums = Set.from(List.generate(widget.contents.galleryAlbums.length, (i) => i));
    _includeSettings = widget.contents.settings.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final mobile = isMobile(context);
    final m = widget.contents.manifest;
    final total = _selectedPresets.length + _selectedStyles.length + _selectedWildcards.length + _selectedSavedRefs.length + _selectedSavedVibes.length + _selectedCharacterPresets.length + _selectedThemes.length + _selectedAlbums.length + _selectedTagSources.length + (_includeSettings ? 1 : 0);

    return AlertDialog(
      backgroundColor: t.surfaceHigh,
      title: Text(l.packImportDialogTitle2, style: TextStyle(fontSize: t.fontSize(mobile ? 14 : 10), letterSpacing: 2, color: t.textSecondary, fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: mobile ? double.maxFinite : 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(m.name, style: TextStyle(color: t.accent, fontSize: t.fontSize(mobile ? 16 : 13), fontWeight: FontWeight.bold)),
              if (m.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(m.description, style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(mobile ? 12 : 10))),
                ),
              const SizedBox(height: 16),
              if (widget.contents.presets.isNotEmpty) ...[
                _sectionHeader(l.packPresetsSection(_selectedPresets.length, widget.contents.presets.length), t),
                for (int i = 0; i < widget.contents.presets.length; i++)
                  _checkTile(widget.contents.presets[i].name, _selectedPresets.contains(i), (v) {
                    setState(() => v! ? _selectedPresets.add(i) : _selectedPresets.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.contents.styles.isNotEmpty) ...[
                _sectionHeader(l.packStylesSection(_selectedStyles.length, widget.contents.styles.length), t),
                for (int i = 0; i < widget.contents.styles.length; i++)
                  _checkTile(widget.contents.styles[i].name, _selectedStyles.contains(i), (v) {
                    setState(() => v! ? _selectedStyles.add(i) : _selectedStyles.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.contents.wildcards.isNotEmpty) ...[
                _sectionHeader(l.packWildcardsSection(_selectedWildcards.length, widget.contents.wildcards.length), t),
                for (final key in widget.contents.wildcards.keys)
                  _checkTile(p.basenameWithoutExtension(key), _selectedWildcards.contains(key), (v) {
                    setState(() => v! ? _selectedWildcards.add(key) : _selectedWildcards.remove(key));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.contents.savedRefs.isNotEmpty) ...[
                _sectionHeader(l.packSavedRefsSection(_selectedSavedRefs.length, widget.contents.savedRefs.length), t),
                for (int i = 0; i < widget.contents.savedRefs.length; i++)
                  _checkTile(widget.contents.savedRefs[i].name, _selectedSavedRefs.contains(i), (v) {
                    setState(() => v! ? _selectedSavedRefs.add(i) : _selectedSavedRefs.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.contents.savedVibes.isNotEmpty) ...[
                _sectionHeader(l.packSavedVibesSection(_selectedSavedVibes.length, widget.contents.savedVibes.length), t),
                for (int i = 0; i < widget.contents.savedVibes.length; i++)
                  _checkTile(widget.contents.savedVibes[i].name, _selectedSavedVibes.contains(i), (v) {
                    setState(() => v! ? _selectedSavedVibes.add(i) : _selectedSavedVibes.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.contents.characterPresets.isNotEmpty) ...[
                _sectionHeader(l.packCharacterPresetsSection(_selectedCharacterPresets.length, widget.contents.characterPresets.length), t),
                for (int i = 0; i < widget.contents.characterPresets.length; i++)
                  _checkTile(widget.contents.characterPresets[i].name, _selectedCharacterPresets.contains(i), (v) {
                    setState(() => v! ? _selectedCharacterPresets.add(i) : _selectedCharacterPresets.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.contents.userThemes.isNotEmpty) ...[
                _sectionHeader(l.packThemesSection(_selectedThemes.length, widget.contents.userThemes.length), t),
                for (int i = 0; i < widget.contents.userThemes.length; i++)
                  _checkTile(widget.contents.userThemes[i].name, _selectedThemes.contains(i), (v) {
                    setState(() => v! ? _selectedThemes.add(i) : _selectedThemes.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.contents.galleryAlbums.isNotEmpty) ...[
                _sectionHeader(l.packAlbumsSection(_selectedAlbums.length, widget.contents.galleryAlbums.length), t),
                for (int i = 0; i < widget.contents.galleryAlbums.length; i++)
                  _checkTile(widget.contents.galleryAlbums[i].name, _selectedAlbums.contains(i), (v) {
                    setState(() => v! ? _selectedAlbums.add(i) : _selectedAlbums.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.contents.tagSources.isNotEmpty) ...[
                _sectionHeader(l.packTagSourcesSection(_selectedTagSources.length, widget.contents.tagSources.length), t),
                for (int i = 0; i < widget.contents.tagSources.length; i++)
                  _checkTile('${widget.contents.tagSources[i].source.name} (${widget.contents.tagSources[i].tags.length})', _selectedTagSources.contains(i), (v) {
                    setState(() => v! ? _selectedTagSources.add(i) : _selectedTagSources.remove(i));
                  }, t, mobile),
                const SizedBox(height: 12),
              ],
              if (widget.contents.settings.isNotEmpty) ...[
                _sectionHeader(l.packSettingsSection, t),
                _checkTile(l.packSettingsItem, _includeSettings, (v) {
                  setState(() => _includeSettings = v ?? false);
                }, t, mobile),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.commonCancel, style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(9))),
        ),
        TextButton(
          onPressed: _importing || total == 0 ? null : _import,
          child: _importing
              ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: t.accentSuccess))
              : Text(l.packImportCount(total), style: TextStyle(color: t.accentSuccess, fontSize: t.fontSize(9), fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _sectionHeader(String text, VisionTokens t) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(text, style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(8), letterSpacing: 2, fontWeight: FontWeight.bold)),
    );
  }

  Widget _checkTile(String name, bool checked, ValueChanged<bool?> onChanged, VisionTokens t, bool mobile) {
    return SizedBox(
      height: mobile ? 36 : 28,
      child: CheckboxListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: checked,
        onChanged: onChanged,
        activeColor: t.accent,
        title: Text(name, style: TextStyle(color: t.textSecondary, fontSize: t.fontSize(mobile ? 12 : 10))),
      ),
    );
  }

  Future<void> _import() async {
    setState(() => _importing = true);
    final l = context.l;

    try {
      final gen = context.read<GenerationNotifier>();
      final wildcard = context.read<WildcardNotifier>();
      final referenceLibrary = context.read<ReferenceLibraryNotifier>();
      // Capture remaining notifiers before any await to avoid using
      // BuildContext across async gaps.
      final themeNotifier = context.read<ThemeNotifier>();
      final galleryNotifier = context.read<GalleryNotifier>();
      final prefs = context.read<PreferencesService>();
      final tagLibrary = context.read<TagLibraryNotifier>();

      // A part that can't be stored doesn't stop the others; it is named in the
      // final message instead.
      final notImported = <String>[];
      var anyImported = false;
      Future<bool> stored(String what, Future<bool> Function() store) async {
        var ok = false;
        try {
          ok = await store();
        } catch (e) {
          debugPrint('Pack import: $what: $e');
        }
        anyImported |= ok;
        return ok;
      }

      Future<bool> part(String notStored, Future<bool> Function() store) async {
        final ok = await stored(notStored, store);
        if (!ok) notImported.add(notStored);
        return ok;
      }

      /// Entries stored one by one: names those that failed.
      Future<void> entries(String Function(int done, int total) label,
          List<(String, Future<bool> Function())> stores) async {
        final failed = [
          for (final (name, store) in stores)
            if (!await stored(name, store)) name
        ];
        if (failed.isEmpty) return;
        notImported.add('${label(stores.length - failed.length, stores.length)}'
            ': ${failed.join(', ')}');
      }

      // Import presets (replace existing by name)
      if (_selectedPresets.isNotEmpty) {
        await part(l.packPresetsSection(0, _selectedPresets.length), () async {
          final existing = await PresetStorage.loadPresets(gen.presetsFilePath);
          for (final i in _selectedPresets) {
            final preset = widget.contents.presets[i];
            final existingIndex = existing.indexWhere((p) => p.name == preset.name);
            if (existingIndex >= 0) {
              existing[existingIndex] = preset;
            } else {
              existing.add(preset);
            }
          }
          return PresetStorage.savePresets(gen.presetsFilePath, existing);
        });
      }

      // Import styles (replace existing by name)
      if (_selectedStyles.isNotEmpty) {
        await part(l.packStylesSection(0, _selectedStyles.length), () async {
          final existing = await StyleStorage.loadStyles(gen.stylesFilePath);
          for (final i in _selectedStyles) {
            final style = widget.contents.styles[i];
            final existingIndex = existing.indexWhere((s) => s.name == style.name);
            if (existingIndex >= 0) {
              existing[existingIndex] = style;
            } else {
              existing.add(style);
            }
          }
          return StyleStorage.saveStyles(gen.stylesFilePath, existing);
        });
      }

      // Import wildcards (overwrite existing files)
      if (_selectedWildcards.isNotEmpty) {
        await entries(l.packWildcardsSection, [
          for (final key in _selectedWildcards)
            (
              p.basenameWithoutExtension(key),
              () async {
                await File(p.join(wildcard.wildcardDir, key))
                    .writeAsString(widget.contents.wildcards[key]!);
                return true;
              }
            ),
        ]);
        try {
          await wildcard.wildcardService.refresh();
          await wildcard.refreshFiles();
        } catch (e) {
          debugPrint('Pack import: refreshing wildcards: $e');
        }
      }

      // Import saved references (replace existing by name)
      if (_selectedSavedRefs.isNotEmpty || _selectedSavedVibes.isNotEmpty) {
        final names = [
          if (_selectedSavedRefs.isNotEmpty)
            l.packSavedRefsSection(0, _selectedSavedRefs.length),
          if (_selectedSavedVibes.isNotEmpty)
            l.packSavedVibesSection(0, _selectedSavedVibes.length),
        ];
        await part(names.join(', '), () async {
          // Refused when the stored library is unreadable.
          final accepted = await referenceLibrary.importEntries(
            refs: [for (final i in _selectedSavedRefs) widget.contents.savedRefs[i]],
            vibes: [
              for (final i in _selectedSavedVibes) widget.contents.savedVibes[i]
            ],
          );
          if (!accepted) return false;
          // The library writes in the background.
          await referenceLibrary.flush();
          return referenceLibrary.saveError == null;
        });
      }

      // Import character presets (merge by id)
      if (_selectedCharacterPresets.isNotEmpty) {
        final selected = _selectedCharacterPresets
            .map((i) => widget.contents.characterPresets[i])
            .toList();
        await part(l.packCharacterPresetsSection(0, selected.length),
            () => gen.importCharacterPresets(selected));
      }

      // Import user themes (merge by id)
      if (_selectedThemes.isNotEmpty) {
        final selected =
            _selectedThemes.map((i) => widget.contents.userThemes[i]).toList();
        await part(l.packThemesSection(0, selected.length),
            () => themeNotifier.addOrReplaceUserThemes(selected));
      }

      // Import gallery albums (merge by id, union membership)
      if (_selectedAlbums.isNotEmpty) {
        final selected =
            _selectedAlbums.map((i) => widget.contents.galleryAlbums[i]).toList();
        await part(l.packAlbumsSection(0, selected.length),
            () => galleryNotifier.importAlbums(selected));
      }

      // Import tag lists (replace by id — a re-imported pack updates in place)
      await entries(l.packTagSourcesSection, [
        for (final i in _selectedTagSources)
          (
            widget.contents.tagSources[i].source.name,
            () => tagLibrary.importBundle(widget.contents.tagSources[i])
          ),
      ]);

      // Import allowlisted app/jukebox settings blob
      var needsRestart = false;
      if (_includeSettings && widget.contents.settings.isNotEmpty) {
        needsRestart = await part(l.packSettingsItem,
            () => prefs.importSettings(widget.contents.settings));
      }

      // Refresh generation notifier to pick up new presets/styles
      gen.reloadPresetsAndStyles();

      if (!mounted) return;
      // Settings and themes are snapshotted into notifiers at startup, so
      // those categories fully apply on next launch — tell the user.
      if (notImported.isEmpty) {
        Navigator.pop(context);
        showAppSnackBar(context,
            needsRestart ? l.packImportRestartHint : l.packImportSuccess);
      } else {
        // The dialog stays open for another try.
        final parts = notImported.join('; ');
        showErrorSnackBar(
            context,
            [
              anyImported ? l.packImportPartial(parts) : l.packImportFailed(parts),
              if (needsRestart) l.packImportRestartHint,
            ].join('\n'));
      }
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, context.l.packImportFailed(e.toString()));
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }
}

// ─── Gallery Export Dialog ──────────────────────────────────

class _GalleryExportDialog extends StatefulWidget {
  const _GalleryExportDialog();

  @override
  State<_GalleryExportDialog> createState() => _GalleryExportDialogState();
}

class _GalleryExportDialogState extends State<_GalleryExportDialog> {
  late Set<String> _selectedAlbumIds;
  bool _includeUnsorted = true;
  bool _stripMetadata = false;
  bool _favoritesOnly = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    final gallery = context.read<GalleryNotifier>();
    _selectedAlbumIds = gallery.visibleAlbums.map((a) => a.id).toSet();
    _stripMetadata = context.read<PreferencesService>().stripMetadataOnExport;
  }

  int _countImages(GalleryNotifier gallery) {
    var items = gallery.visibleItems;
    if (_favoritesOnly) {
      items = items.where((i) => i.isFavorite).toList();
    }

    final counted = <String>{};

    // Count album images
    for (final album in gallery.visibleAlbums) {
      if (!_selectedAlbumIds.contains(album.id)) continue;
      for (final item in items) {
        if (album.imageBasenames.contains(item.basename)) {
          counted.add(item.file.path);
        }
      }
    }

    // Count unsorted
    if (_includeUnsorted) {
      final allAlbumBasenames = <String>{};
      for (final album in gallery.visibleAlbums) {
        allAlbumBasenames.addAll(album.imageBasenames);
      }
      for (final item in items) {
        if (!allAlbumBasenames.contains(item.basename)) {
          counted.add(item.file.path);
        }
      }
    }

    return counted.length;
  }

  int _albumImageCount(GalleryNotifier gallery, String albumId) {
    final album = gallery.visibleAlbums.where((a) => a.id == albumId).firstOrNull;
    if (album == null) return 0;
    var items = gallery.visibleItems;
    if (_favoritesOnly) {
      items = items.where((i) => i.isFavorite).toList();
    }
    return items.where((i) => album.imageBasenames.contains(i.basename)).length;
  }

  int _unsortedCount(GalleryNotifier gallery) {
    final allAlbumBasenames = <String>{};
    for (final album in gallery.visibleAlbums) {
      allAlbumBasenames.addAll(album.imageBasenames);
    }
    var items = gallery.visibleItems;
    if (_favoritesOnly) {
      items = items.where((i) => i.isFavorite).toList();
    }
    return items.where((i) => !allAlbumBasenames.contains(i.basename)).length;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final mobile = isMobile(context);
    final gallery = context.watch<GalleryNotifier>();
    final totalCount = _countImages(gallery);

    return AlertDialog(
      backgroundColor: t.surfaceHigh,
      title: Text(l.packExportGalleryTitle, style: TextStyle(fontSize: t.fontSize(mobile ? 14 : 10), letterSpacing: 2, color: t.textSecondary, fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: mobile ? double.maxFinite : 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Albums
              if (gallery.visibleAlbums.isNotEmpty) ...[
                _sectionHeader(l.packAlbums, t),
                for (final album in gallery.visibleAlbums)
                  _checkTile(
                    '${album.name} (${_albumImageCount(gallery, album.id)})',
                    _selectedAlbumIds.contains(album.id),
                    (v) => setState(() => v! ? _selectedAlbumIds.add(album.id) : _selectedAlbumIds.remove(album.id)),
                    t,
                    mobile,
                  ),
                const SizedBox(height: 12),
              ],

              // Unsorted
              _checkTile(
                l.packUnsortedCount(_unsortedCount(gallery)),
                _includeUnsorted,
                (v) => setState(() => _includeUnsorted = v!),
                t,
                mobile,
              ),
              const SizedBox(height: 16),

              // Toggles
              _sectionHeader(l.packOptions, t),
              _checkTile(
                l.packStripMetadata,
                _stripMetadata,
                (v) => setState(() => _stripMetadata = v!),
                t,
                mobile,
              ),
              _checkTile(
                l.packFavoritesOnly,
                _favoritesOnly,
                (v) => setState(() => _favoritesOnly = v!),
                t,
                mobile,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.commonCancel, style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(9))),
        ),
        TextButton(
          onPressed: _exporting || totalCount == 0 ? null : _export,
          child: _exporting
              ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: t.accentEdit))
              : Text(l.packExportCount(totalCount), style: TextStyle(color: t.accentEdit, fontSize: t.fontSize(9), fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _sectionHeader(String text, VisionTokens t) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(text, style: TextStyle(color: t.textDisabled, fontSize: t.fontSize(8), letterSpacing: 2, fontWeight: FontWeight.bold)),
    );
  }

  Widget _checkTile(String name, bool checked, ValueChanged<bool?> onChanged, VisionTokens t, bool mobile) {
    return SizedBox(
      height: mobile ? 36 : 28,
      child: CheckboxListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: checked,
        onChanged: onChanged,
        activeColor: t.accent,
        title: Text(name, style: TextStyle(color: t.textSecondary, fontSize: t.fontSize(mobile ? 12 : 10))),
      ),
    );
  }

  Future<void> _export() async {
    final exportDialogTitle = context.l.packExportGalleryZipDialog;

    setState(() => _exporting = true);

    try {
      final gallery = context.read<GalleryNotifier>();

      final zip = await PackService.exportGalleryZip(
        albums: gallery.visibleAlbums,
        allItems: gallery.visibleItems,
        selectedAlbumIds: _selectedAlbumIds,
        includeUnsorted: _includeUnsorted,
        stripMeta: _stripMetadata,
        favoritesOnly: _favoritesOnly,
      );
      final notStripped =
          '${const MetadataStripException()}: ${zip.notStripped.join(', ')}';
      if (zip.imageCount == 0 && zip.notStripped.isNotEmpty) {
        if (mounted) {
          showErrorSnackBar(context, context.l.packExportFailed(notStripped));
        }
        return;
      }

      final savePath = await FilePicker.platform.saveFile(
        dialogTitle: exportDialogTitle,
        fileName: 'gallery_export.zip',
        bytes: zip.bytes,
      );

      if (savePath != null) {
        if (kIsWeb || !Platform.isAndroid) {
          await File(savePath).writeAsBytes(zip.bytes);
        }
        if (mounted) {
          Navigator.pop(context);
          showAppSnackBar(context, context.l.packExportedToZip(zip.imageCount));
          if (zip.notStripped.isNotEmpty) {
            showErrorSnackBar(context, context.l.packExportFailed(notStripped));
          }
        }
      }
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, context.l.packExportFailed(e.toString()));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}
