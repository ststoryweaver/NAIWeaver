import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/utils/resizable_lines.dart';
import '../../../core/widgets/line_resize_handle.dart';
import '../../../core/widgets/syntax_highlight_controller.dart';
import '../../../core/widgets/tag_suggestion_overlay.dart';
import '../../../core/widgets/touch_scroll_wrap.dart';
import '../../../core/services/tag_service.dart';
import '../../../core/services/wildcard_service.dart';
import '../../../core/utils/tag_suggestion_helper.dart';
import '../providers/generation_notifier.dart';
import '../../characters/providers/character_library_notifier.dart';
import '../models/nai_character.dart';
import 'character_toggle.dart';
import 'effort_controls.dart';
import 'nai_grid_selector.dart';

class CharacterEditorSheet extends StatefulWidget {
  final int index;
  final NaiCharacter character;
  final Function(NaiCharacter) onSave;
  final VoidCallback onDelete;

  const CharacterEditorSheet({
    super.key,
    required this.index,
    required this.character,
    required this.onSave,
    required this.onDelete,
  });

  @override
  State<CharacterEditorSheet> createState() => _CharacterEditorSheetState();
}

class _CharacterEditorSheetState extends State<CharacterEditorSheet> {
  late TextEditingController _nameController;
  late TextEditingController _promptController;
  late TextEditingController _ucController;
  late FocusNode _promptFocusNode;
  late FocusNode _ucFocusNode;
  late NaiCoordinate _coordinate;
  late bool _enabled;

  List<DanbooruTag> _promptSuggestions = [];
  List<DanbooruTag> _ucSuggestions = [];
  bool _saved = false;
  bool _deleted = false;
  TagService? _tagService;
  WildcardService? _wildcardService;
  CharacterLibraryNotifier? _characterLibrary;
  Timer? _promptSuggestDebounce;
  Timer? _ucSuggestDebounce;
  static const _suggestDelay = Duration(milliseconds: 150);
  int _promptLines = kCharPromptDefaultLines;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.character.name);
    _promptController = SyntaxHighlightController(text: widget.character.prompt);
    _ucController = SyntaxHighlightController(text: widget.character.uc);
    _promptFocusNode = FocusNode();
    _ucFocusNode = FocusNode();
    _coordinate = widget.character.center;
    _enabled = widget.character.enabled;
    _promptController.addListener(_updatePromptSuggestions);
    _ucController.addListener(_updateUcSuggestions);
    _promptLines =
        Provider.of<PreferencesService>(context, listen: false).uiCharPromptLines;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final generation = context.read<GenerationNotifier>();
    _tagService ??= generation.tagService;
    _wildcardService ??= generation.wildcardService;
    _characterLibrary ??= context.read<CharacterLibraryNotifier>();
  }

  void _updatePromptSuggestions() {
    _promptSuggestDebounce?.cancel();
    _promptSuggestDebounce = Timer(_suggestDelay, () {
      if (!mounted) return;
      final suggestions = _suggestionsFor(_promptController, withCharacters: true);
      setState(() => _promptSuggestions = suggestions);
    });
  }

  void _updateUcSuggestions() {
    _ucSuggestDebounce?.cancel();
    _ucSuggestDebounce = Timer(_suggestDelay, () {
      if (!mounted) return;
      final suggestions = _suggestionsFor(_ucController, withCharacters: false);
      setState(() => _ucSuggestions = suggestions);
    });
  }

  /// Suggestions for the tag under [controller]'s cursor — the same lookup as
  /// the main prompt (favourites `/f…`, wildcards `__…`, saved characters).
  List<DanbooruTag> _suggestionsFor(
    TextEditingController controller, {
    required bool withCharacters,
  }) {
    final tagService = _tagService;
    if (tagService == null) return const [];
    final characterLibrary = _characterLibrary;
    return TagSuggestionHelper.getSuggestions(
      text: controller.text,
      selection: controller.selection,
      tagService: tagService,
      supportFavorites: true,
      wildcardService: _wildcardService,
      characterSuggestionsFor: withCharacters && characterLibrary != null
          ? (q) => characterLibrary.suggestionTags(q)
          : null,
    ).suggestions;
  }

  void _onTagSelected(
    TextEditingController controller,
    DanbooruTag tag, {
    TextEditingController? negativeTarget,
  }) {
    TagSuggestionHelper.applyTag(controller, tag);
    // A saved character inserted into this character's PROMPT routes its
    // negative tags to this character's own UC, as in the inline editor.
    if (tag.typeName == 'saved_character' && negativeTarget != null) {
      TagSuggestionHelper.appendNegatives(negativeTarget, tag.negativeExpansion);
    }
    _promptSuggestDebounce?.cancel();
    _ucSuggestDebounce?.cancel();
    setState(() {
      _promptSuggestions = [];
      _ucSuggestions = [];
    });
  }

  void _saveChanges() {
    if (_saved || _deleted) return;
    _saved = true;
    widget.onSave(widget.character.copyWith(
      name: _nameController.text,
      prompt: _promptController.text,
      uc: _ucController.text,
      center: _coordinate,
      enabled: _enabled,
    ));
  }

  void _save() {
    _saveChanges();
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _saveChanges();
    _promptSuggestDebounce?.cancel();
    _ucSuggestDebounce?.cancel();
    _promptController.removeListener(_updatePromptSuggestions);
    _ucController.removeListener(_updateUcSuggestions);
    _nameController.dispose();
    _promptController.dispose();
    _ucController.dispose();
    _promptFocusNode.dispose();
    _ucFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final genNotifier = context.read<GenerationNotifier>();
    final autoPositioning = genNotifier.state.autoPositioning;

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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'CHARACTER ${widget.index + 1} EDITOR',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: t.fontSize(12),
                    letterSpacing: 4,
                    color: t.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              CharacterToggle(
                enabled: _enabled,
                onChanged: (on) => setState(() => _enabled = on),
                name: _nameController.text.isNotEmpty
                    ? _nameController.text
                    : context.l.charEditorCharacterN(widget.index + 1),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () {
                  _deleted = true;
                  widget.onDelete();
                  Navigator.pop(context);
                },
                icon: Icon(Icons.delete_outline, color: t.accentDanger, size: 18),
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          if (!_enabled) EffortNote(context.l.charEditorOffNote),
          const SizedBox(height: 24),
          Text(
            'CHARACTER NAME',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: t.fontSize(9),
              letterSpacing: 2,
              color: t.textDisabled,
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _nameController,
            style: TextStyle(fontSize: t.fontSize(13), color: t.textSecondary, height: 1.4),
            decoration: InputDecoration(
              hintText: 'NAME (OPTIONAL)',
              hintStyle: TextStyle(fontSize: t.fontSize(9), color: t.textMinimal, letterSpacing: 2),
              fillColor: t.borderSubtle,
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: t.textMinimal)),
              contentPadding: const EdgeInsets.all(16),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'CHARACTER PROMPT',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: t.fontSize(9),
              letterSpacing: 2,
              color: t.textDisabled,
            ),
          ),
          const SizedBox(height: 12),
          TouchScrollWrap(
            child: TextFormField(
              controller: _promptController,
              focusNode: _promptFocusNode,
              style: TextStyle(fontSize: t.fontSize(13), color: t.textSecondary, height: 1.4),
              decoration: InputDecoration(
                hintText: 'ENTER TAGS',
                hintStyle: TextStyle(fontSize: t.fontSize(9), color: t.textMinimal, letterSpacing: 2),
                fillColor: t.borderSubtle,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: t.textMinimal)),
                contentPadding: const EdgeInsets.all(16),
              ),
              // Drag-resizable via the handle below; shares the persisted
              // size with the inline character cards (issue #15).
              maxLines: _promptLines,
              minLines: 1,
            ),
          ),
          LineResizeHandle(
            lines: _promptLines,
            lineHeightPx: t.fontSize(13) * 1.4,
            onLines: (lines) => setState(() => _promptLines = lines),
            onDone: (lines) =>
                context.read<PreferencesService>().setUiCharPromptLines(lines),
          ),
          TagSuggestionOverlay(
            suggestions: _promptSuggestions,
            onTagSelected: (tag) => _onTagSelected(
              _promptController,
              tag,
              negativeTarget: _ucController,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'CHARACTER UC',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: t.fontSize(9),
              letterSpacing: 2,
              color: t.textDisabled,
            ),
          ),
          const SizedBox(height: 12),
          TouchScrollWrap(
            child: TextFormField(
              controller: _ucController,
              focusNode: _ucFocusNode,
              style: TextStyle(fontSize: t.fontSize(13), color: t.textSecondary, height: 1.4),
              decoration: InputDecoration(
                hintText: 'ENTER TAGS',
                hintStyle: TextStyle(fontSize: t.fontSize(9), color: t.textMinimal, letterSpacing: 2),
                fillColor: t.borderSubtle,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: t.textMinimal)),
                contentPadding: const EdgeInsets.all(16),
              ),
              maxLines: 3,
              minLines: 1,
            ),
          ),
          const NegativeNotSentNote(forCharacter: true),
          TagSuggestionOverlay(
            suggestions: _ucSuggestions,
            onTagSelected: (tag) => _onTagSelected(_ucController, tag),
          ),
          const SizedBox(height: 24),
          if (autoPositioning)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24),
              alignment: Alignment.center,
              child: Text(
                'AI DECIDES POSITION',
                style: TextStyle(
                  color: Colors.orange,
                  fontSize: t.fontSize(10),
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                ),
              ),
            )
          else ...[
            Text(
              'POSITION (5x5 GRID)',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: t.fontSize(9),
                letterSpacing: 2,
                color: t.textDisabled,
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: Container(
                height: 180,
                width: 180,
                decoration: BoxDecoration(
                  border: Border.all(color: t.borderSubtle),
                  borderRadius: BorderRadius.circular(4),
                ),
                padding: const EdgeInsets.all(8),
                child: Builder(builder: (context) {
                  final gen = context.watch<GenerationNotifier?>()?.state;
                  return NaiGridSelector(
                    freeform: gen?.model.caps.freeformPosition ?? false,
                    aspectRatio: gen != null && gen.height > 0 ? gen.width / gen.height : 1,
                    selectedCoordinate: _coordinate,
                    active: _enabled,
                    onCoordinateSelected: (coord) {
                      setState(() => _coordinate = coord);
                    },
                  );
                }),
              ),
            ),
          ],
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: _save,
            style: ElevatedButton.styleFrom(
              backgroundColor: t.accent,
              foregroundColor: t.background,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
            ),
            child: Text(
              'SAVE CHARACTER',
              style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2, fontSize: t.fontSize(10)),
            ),
          ),
        ],
        ),
      ),
    );
  }
}
