import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/utils/app_snackbar.dart';
import '../../../core/utils/responsive.dart';
import '../services/image_clipboard.dart';
import '../services/incoming_image_service.dart';

/// Lets a text field also take a pasted image (desktop only). Text always
/// wins, and is pasted by the field's own code, so undo, the selection and
/// everything else about it stay as they were.
///
/// Both ways to paste are covered: the shortcut, which arrives as a
/// [PasteTextIntent], and the right-click menu, which calls the field
/// directly and leaves Paste out when the clipboard holds no text.
class ImagePasteRegion extends StatelessWidget {
  final void Function(List<IncomingFile> files) onImages;

  /// Builds the field, which must use the given `contextMenuBuilder`.
  final Widget Function(EditableTextContextMenuBuilder contextMenuBuilder)
  builder;

  const ImagePasteRegion({
    super.key,
    required this.onImages,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform()) return builder(_defaultMenu);
    final name = context.l.dropPastedName;
    return Actions(
      actions: {
        PasteTextIntent: _PasteAction((pasteText) => _paste(pasteText, name)),
      },
      child: builder((_, field) => _menu(context, field)),
    );
  }

  /// Pastes text with [pasteText], or hands over a copied image. False when
  /// the clipboard has neither. A picture has no name: [pictureName] is used.
  Future<bool> _paste(VoidCallback pasteText, String pictureName) async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      // Leave it to the field.
      pasteText();
      return true;
    }
    final hasText = text != null && text.isNotEmpty;
    if (hasText && !_mayBeCopiedFiles(text)) {
      pasteText();
      return true;
    }
    final paths = await ImageClipboard.instance.filePaths();
    if (paths.isNotEmpty) {
      onImages([for (final path in paths) IncomingFile.file(path)]);
      return true;
    }
    if (hasText) {
      pasteText();
      return true;
    }
    final picture = await ImageClipboard.instance.picture();
    if (picture == null) return false;
    onImages([IncomingFile.memory(picture, name: pictureName)]);
    return true;
  }

  static final _imageName = RegExp(
    r'\.(png|jpe?g|webp|gif|bmp)$',
    caseSensitive: false,
  );

  /// Copying files in Finder and some Linux file managers also puts their
  /// names on the clipboard as text. Only text that could be such a list is
  /// worth asking the native clipboard about.
  static bool _mayBeCopiedFiles(String text) {
    final lines = text.trim().split(RegExp(r'[\r\n]+'));
    return lines.every((line) => _imageName.hasMatch(line.trim()));
  }

  static Widget _defaultMenu(BuildContext context, EditableTextState field) =>
      SystemContextMenu.isSupportedByField(field)
      ? SystemContextMenu.editableText(editableTextState: field)
      : AdaptiveTextSelectionToolbar.editableText(editableTextState: field);

  Widget _menu(BuildContext context, EditableTextState field) {
    final paste = ContextMenuButtonItem(
      type: ContextMenuButtonType.paste,
      onPressed: () async {
        field.hideToolbar();
        final pasted = await _paste(
          () => field.pasteText(SelectionChangedCause.toolbar),
          context.l.dropPastedName,
        );
        if (!pasted && context.mounted) {
          showAppSnackBar(context, context.l.dropNothingToPaste);
        }
      },
    );
    final items = [...field.contextMenuButtonItems];
    final existing = items.indexWhere(
      (item) => item.type == ContextMenuButtonType.paste,
    );
    if (existing >= 0) {
      items[existing] = paste;
    } else {
      final after = items.lastIndexWhere(
        (item) =>
            item.type == ContextMenuButtonType.cut ||
            item.type == ContextMenuButtonType.copy,
      );
      items.insert(after + 1, paste);
    }
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: field.contextMenuAnchors,
      buttonItems: items,
    );
  }
}

class _PasteAction extends Action<PasteTextIntent> {
  final Future<bool> Function(VoidCallback pasteText) paste;

  _PasteAction(this.paste);

  @override
  Object? invoke(PasteTextIntent intent) {
    // The field's own action. Only set while this call runs.
    final field = callingAction;
    paste(() => field?.invoke(intent));
    return null;
  }
}
