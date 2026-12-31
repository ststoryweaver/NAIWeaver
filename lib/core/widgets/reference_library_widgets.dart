import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/l10n_extensions.dart';
import '../providers/reference_library_notifier.dart';
import '../services/reference_library_service.dart';
import '../theme/theme_extensions.dart';
import '../utils/app_snackbar.dart';

String _readOnlyMessage(BuildContext context, ReferenceLibraryNotifier lib) {
  final error = lib.loadError;
  if (error is ReferenceLibraryIndexMissingException) {
    return context.l.refLibraryIndexMissing(error.imagesDir);
  }
  final backup = error?.backupPath ?? '';
  return backup.isEmpty
      ? context.l.refLibraryUnreadableNoBackup
      : context.l.refLibraryUnreadable(backup);
}

/// Shown when a library change was refused because the stored library could
/// not be read (see [ReferenceLibraryNotifier.isReadOnly]).
void showLibraryReadOnlySnackBar(BuildContext context) {
  showErrorSnackBar(
      context, _readOnlyMessage(context, context.read<ReferenceLibraryNotifier>()));
}

/// A one-line warning above the saved library when it is read-only or the last
/// write failed. Renders nothing otherwise.
class ReferenceLibraryStatusBanner extends StatelessWidget {
  const ReferenceLibraryStatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<ReferenceLibraryNotifier>();
    final String? message;
    if (lib.isReadOnly) {
      message = _readOnlyMessage(context, lib);
    } else if (lib.saveError != null) {
      message = context.l.refLibrarySaveFailed(lib.saveError.toString());
    } else {
      message = null;
    }
    if (message == null) return const SizedBox.shrink();
    final t = context.t;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: t.accentDanger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: t.accentDanger.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 14, color: t.accentDanger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                  fontSize: t.fontSize(9), color: t.textSecondary, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Search state for one saved-library list: free-text [query] plus the tag
/// chips that are switched on. Each list (manager, picker) owns its own, so
/// filtering one never hides entries in another.
class LibraryFilter extends ChangeNotifier {
  String _query = '';
  final Set<String> _tags = {};

  String get query => _query;
  Set<String> get tags => Set.unmodifiable(_tags);
  bool get isActive => _query.trim().isNotEmpty || _tags.isNotEmpty;

  set query(String value) {
    if (value == _query) return;
    _query = value;
    notifyListeners();
  }

  bool isSelected(String tag) =>
      _tags.any((t) => t.toLowerCase() == tag.toLowerCase());

  void toggleTag(String tag) {
    final existing =
        _tags.where((t) => t.toLowerCase() == tag.toLowerCase()).toList();
    if (existing.isEmpty) {
      _tags.add(tag);
    } else {
      _tags.removeAll(existing);
    }
    notifyListeners();
  }

  /// The selected tags that some entry still carries. A chip whose last entry
  /// was edited or deleted away is ignored rather than leaving the list empty
  /// with no visible chip to switch it off.
  Set<String> effectiveTags(List<MapEntry<String, int>> available) {
    final lower = {for (final e in available) e.key.toLowerCase()};
    return {
      for (final t in _tags)
        if (lower.contains(t.toLowerCase())) t
    };
  }

  void clear() {
    if (!isActive) return;
    _query = '';
    _tags.clear();
    notifyListeners();
  }
}

/// Search field + tag chips above a saved-library list. Renders the chip row
/// only when some entry has tags.
class LibraryFilterBar extends StatefulWidget {
  final LibraryFilter filter;

  /// Tags in use with their entry counts, most used first (see `tagsInUse`).
  final List<MapEntry<String, int>> availableTags;
  final int shown;
  final int total;
  final Color accent;

  const LibraryFilterBar({
    super.key,
    required this.filter,
    required this.availableTags,
    required this.shown,
    required this.total,
    required this.accent,
  });

  @override
  State<LibraryFilterBar> createState() => _LibraryFilterBarState();
}

class _LibraryFilterBarState extends State<LibraryFilterBar> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.filter.query);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final filter = widget.filter;
    final textStyle = TextStyle(color: t.textPrimary, fontSize: t.fontSize(11));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                onChanged: (v) => filter.query = v,
                style: textStyle,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon:
                      Icon(Icons.search, size: 16, color: t.textDisabled),
                  prefixIconConstraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  hintText: context.l.refSearchHint,
                  hintStyle: TextStyle(
                      color: t.textMinimal, fontSize: t.fontSize(10)),
                  enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: t.borderMedium)),
                  focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: widget.accent)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              filter.isActive
                  ? '${widget.shown} / ${widget.total}'
                  : '${widget.total}',
              style: TextStyle(
                  color: t.textDisabled,
                  fontSize: t.fontSize(9),
                  fontFamily: 'JetBrains Mono'),
            ),
            if (filter.isActive)
              IconButton(
                tooltip: context.l.refClearFilters,
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 14, color: t.textDisabled),
                onPressed: () {
                  _controller.clear();
                  filter.clear();
                },
              ),
          ],
        ),
        if (widget.availableTags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final tag in widget.availableTags)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: _TagChip(
                        label: '${tag.key} ${tag.value}',
                        selected: filter.isSelected(tag.key),
                        accent: widget.accent,
                        onTap: () => filter.toggleTag(tag.key),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _TagChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback? onTap;
  final VoidCallback? onDeleted;

  const _TagChip({
    required this.label,
    required this.selected,
    required this.accent,
    this.onTap,
    this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: EdgeInsets.fromLTRB(8, 3, onDeleted != null ? 4 : 8, 3),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? accent : t.textMinimal,
              width: selected ? 1 : 0.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: t.fontSize(9),
                    color: selected ? accent : t.textTertiary)),
            if (onDeleted != null) ...[
              const SizedBox(width: 2),
              GestureDetector(
                onTap: onDeleted,
                child: Icon(Icons.close, size: 12, color: t.textDisabled),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A saved entry's tags, small and read-only, for list rows.
class LibraryTagLine extends StatelessWidget {
  final List<String> tags;
  const LibraryTagLine({super.key, required this.tags});

  @override
  Widget build(BuildContext context) {
    if (tags.isEmpty) return const SizedBox.shrink();
    final t = context.t;
    return Text(
      tags.map((tag) => '#$tag').join('  '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: t.fontSize(8), color: t.textDisabled),
    );
  }
}

/// Commas (ASCII, ideographic and full-width) end a tag as it is typed.
final RegExp _tagSeparators = RegExp('[,、，]');

/// Result of [showLibraryEntryEditor].
class LibraryEntryEdit {
  final String name;
  final List<String> tags;

  /// Index into the `types` the editor was given; 0 without any.
  final int type;
  const LibraryEntryEdit(this.name, this.tags, this.type);
}

/// Dialog to rename a saved entry and edit its tags. [suggestions] are tags
/// already used elsewhere in the library, offered as one-tap additions.
/// [types], for entries that have one, are offered as a choice that starts at
/// index [type].
Future<LibraryEntryEdit?> showLibraryEntryEditor(
  BuildContext context, {
  required String name,
  required List<String> tags,
  required List<String> suggestions,
  required Color accent,
  String? title,
  List<({String label, Color color})> types = const [],
  int type = 0,
}) {
  return showDialog<LibraryEntryEdit>(
    context: context,
    builder: (_) => _LibraryEntryEditor(
      name: name,
      tags: tags,
      suggestions: suggestions,
      accent: accent,
      title: title,
      types: types,
      type: type,
    ),
  );
}

class _LibraryEntryEditor extends StatefulWidget {
  final String name;
  final List<String> tags;
  final List<String> suggestions;
  final Color accent;
  final String? title;
  final List<({String label, Color color})> types;
  final int type;

  const _LibraryEntryEditor({
    required this.name,
    required this.tags,
    required this.suggestions,
    required this.accent,
    required this.title,
    required this.types,
    required this.type,
  });

  @override
  State<_LibraryEntryEditor> createState() => _LibraryEntryEditorState();
}

class _LibraryEntryEditorState extends State<_LibraryEntryEditor> {
  late final TextEditingController _name =
      TextEditingController(text: widget.name);
  final TextEditingController _tagInput = TextEditingController();
  final FocusNode _tagFocus = FocusNode();
  late List<String> _tags = List.of(widget.tags);
  late int _type = widget.type;

  @override
  void dispose() {
    _name.dispose();
    _tagInput.dispose();
    _tagFocus.dispose();
    super.dispose();
  }

  /// Adds every comma-separated tag in [text].
  void _addTags(String text) {
    setState(() {
      _tags = normalizeTags([..._tags, ...text.split(_tagSeparators)]);
      _tagInput.clear();
    });
    _tagFocus.requestFocus();
  }

  void _save() {
    // A tag still sitting in the input counts too.
    final tags =
        normalizeTags([..._tags, ..._tagInput.text.split(_tagSeparators)]);
    final name = _name.text.trim();
    Navigator.pop(
        context,
        LibraryEntryEdit(name.isEmpty ? widget.name : name, tags, _type));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final typed = _tagInput.text.trim().toLowerCase();
    final have = {for (final tag in _tags) tag.toLowerCase()};
    final suggestions = widget.suggestions
        .where((s) =>
            !have.contains(s.toLowerCase()) &&
            (typed.isEmpty || s.toLowerCase().contains(typed)))
        .take(16)
        .toList();
    final labelStyle = TextStyle(
        fontSize: t.fontSize(8),
        letterSpacing: 2,
        fontWeight: FontWeight.bold,
        color: t.textDisabled);

    return AlertDialog(
      backgroundColor: t.surfaceHigh,
      title: Text(widget.title ?? l.refEditSaved,
          style: TextStyle(
              fontSize: t.fontSize(10),
              letterSpacing: 2,
              color: t.textSecondary)),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                style:
                    TextStyle(color: t.textPrimary, fontSize: t.fontSize(13)),
                decoration: InputDecoration(
                  hintText: l.refNameHint,
                  hintStyle:
                      TextStyle(color: t.textMinimal, fontSize: t.fontSize(9)),
                  enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: t.borderMedium)),
                ),
              ),
              const SizedBox(height: 16),
              if (widget.types.isNotEmpty) ...[
                Text(l.refTypeLabel, style: labelStyle),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final (i, type) in widget.types.indexed)
                      _TagChip(
                        label: type.label,
                        selected: i == _type,
                        accent: type.color,
                        onTap: () => setState(() => _type = i),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              Text(l.refTagsLabel, style: labelStyle),
              const SizedBox(height: 6),
              if (_tags.isNotEmpty)
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final tag in _tags)
                      _TagChip(
                        label: tag,
                        selected: true,
                        accent: widget.accent,
                        onDeleted: () => setState(() => _tags.remove(tag)),
                      ),
                  ],
                ),
              TextField(
                controller: _tagInput,
                focusNode: _tagFocus,
                autofocus: true,
                onChanged: (v) {
                  if (v.contains(_tagSeparators)) {
                    _addTags(v);
                  } else {
                    setState(() {});
                  }
                },
                onSubmitted: (v) {
                  if (v.trim().isEmpty) {
                    _save();
                  } else {
                    _addTags(v);
                  }
                },
                style:
                    TextStyle(color: t.textPrimary, fontSize: t.fontSize(11)),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l.refAddTagHint,
                  hintStyle:
                      TextStyle(color: t.textMinimal, fontSize: t.fontSize(9)),
                  enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: t.borderMedium)),
                ),
              ),
              if (suggestions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final s in suggestions)
                      _TagChip(
                        label: '+ $s',
                        selected: false,
                        accent: widget.accent,
                        onTap: () => _addTags(s),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.refDialogCancel,
              style:
                  TextStyle(color: t.textDisabled, fontSize: t.fontSize(9))),
        ),
        TextButton(
          onPressed: _save,
          child: Text(l.refDialogSave,
              style:
                  TextStyle(color: t.textPrimary, fontSize: t.fontSize(9))),
        ),
      ],
    );
  }
}
