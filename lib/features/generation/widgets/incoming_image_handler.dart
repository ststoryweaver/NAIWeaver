import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/services/novel_ai_service.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/utils/app_snackbar.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../director_ref/models/director_reference.dart';
import '../../director_ref/providers/director_ref_notifier.dart';
import '../../gallery/ui/import_metadata_dialog.dart';
import '../../tools/director_tools/providers/director_tools_notifier.dart';
import '../../tools/img2img/providers/img2img_notifier.dart';
import '../../tools/tools_hub_screen.dart';
import '../../vibe_transfer/providers/vibe_transfer_notifier.dart';
import '../providers/generation_notifier.dart';
import '../services/incoming_image_service.dart';
import 'incoming_image_menu.dart';

/// Takes dropped and pasted images through the menu and carries out the
/// choice. Nothing in the app changes before the user picks something.
class IncomingImageHandler {
  final IncomingImageService service;

  IncomingImageHandler({this.service = const IncomingImageService()});

  bool _busy = false;

  /// True when no screen, dialog or menu covers the one [context] is on.
  static bool isUncovered(BuildContext context) =>
      ModalRoute.of(context)?.isCurrent ?? true;

  /// Reads [files] and shows the menu. Does nothing while an earlier call is
  /// still reading or its menu is open, or when [context]'s screen is covered.
  Future<void> open(BuildContext context, List<IncomingFile> files) async {
    if (_busy || files.isEmpty || !isUncovered(context)) return;
    if (files.length > IncomingImageService.maxFiles) {
      showErrorSnackBar(
        context,
        context.l.dropTooMany(IncomingImageService.maxFiles),
      );
      return;
    }
    _busy = true;
    try {
      final results = await _read(context, files);
      // The user may have gone elsewhere while a big file was being read.
      if (!context.mounted || !isUncovered(context)) return;

      final images = [
        for (final r in results)
          if (r.image != null) r.image!,
      ];
      if (images.isEmpty) {
        showErrorSnackBar(
          context,
          results.length == 1
              ? _problemText(context, results.single)
              : context.l.dropNoneUsable,
        );
        return;
      }
      await _choose(context, images, [
        for (final r in results)
          if (r.image == null) r.name,
      ]);
    } finally {
      _busy = false;
    }
  }

  Future<List<IncomingResult>> _read(
    BuildContext context,
    List<IncomingFile> files,
  ) async {
    final slow = Timer(const Duration(milliseconds: 400), () {
      if (context.mounted) {
        showTopToast(
          context,
          context.l.dropReading,
          icon: Icons.hourglass_empty,
        );
      }
    });
    try {
      // One at a time: each decode holds a whole picture in memory.
      return [for (final file in files) await service.read(file)];
    } finally {
      slow.cancel();
    }
  }

  String _problemText(BuildContext context, IncomingResult result) {
    final l = context.l;
    return switch (result.problem!) {
      IncomingProblem.notImage => l.dropNotImage(result.name),
      IncomingProblem.damaged => l.dropDamaged(result.name),
      IncomingProblem.tooLarge => l.dropTooLarge(
        result.name,
        IncomingImageService.maxMegabytes,
        IncomingImageService.maxMegapixels,
      ),
      IncomingProblem.unreadable => l.dropUnreadable(result.name),
    };
  }

  /// Shows the menu until something is carried out or it is dismissed.
  /// Backing out of a follow-up question leads back to the menu.
  Future<void> _choose(
    BuildContext context,
    List<IncomingImage> images,
    List<String> skipped,
  ) async {
    final gen = context.read<GenerationNotifier>();
    final settings = images.length == 1
        ? gen.importableMetadata(images.first.bytes, images.first.metadata)
        : null;

    while (true) {
      if (!context.mounted) return;
      final choice = await showIncomingImageMenu(
        context,
        images: images,
        model: gen.state.model,
        canImport: settings != null,
        vibeConflict: context.read<DirectorRefNotifier>().hasActiveFor(),
        skipped: skipped,
      );
      if (choice == null || !context.mounted) return;

      switch (choice.action) {
        case IncomingAction.importSettings:
          final categories = await showImportMetadataDialog(
            context,
            result: settings!,
          );
          if (!context.mounted) return;
          if (categories == null) continue;
          gen.applyImportedMetadata(settings, categories);
          showAppSnackBar(context, context.l.dropSettingsImported);
        case IncomingAction.img2img:
          if (!await _confirmReplaceImg2Img(context)) continue;
          if (!context.mounted) return;
          await _openImg2Img(context, images.single);
        case IncomingAction.directorTools:
          if (!await _confirmReplaceDirectorTools(context)) continue;
          if (!context.mounted) return;
          await _openDirectorTools(context, images.single);
        case IncomingAction.reference:
          await _addReferences(context, images, choice.referenceType!);
        case IncomingAction.vibe:
          // Encoding waits on the network. Not awaited, so the next drop
          // doesn't have to.
          unawaited(_addVibes(context, images));
      }
      return;
    }
  }

  /// Asks first when the img2img editor holds a mask or a result.
  Future<bool> _confirmReplaceImg2Img(BuildContext context) async {
    final session = context.read<Img2ImgNotifier>().session;
    if (session == null ||
        !(session.hasMask || session.resultImageBytes != null)) {
      return true;
    }
    return _confirmReplace(
      context,
      title: context.l.dropReplaceTitle,
      message: context.l.img2imgLeaveMessage,
    );
  }

  /// Asks first when Director Tools holds a result.
  Future<bool> _confirmReplaceDirectorTools(BuildContext context) async {
    if (!context.read<DirectorToolsNotifier>().hasResult) return true;
    return _confirmReplace(
      context,
      title: context.l.dropReplaceToolsTitle,
      message: context.l.dropReplaceToolsMessage,
    );
  }

  Future<bool> _confirmReplace(
    BuildContext context, {
    required String title,
    required String message,
  }) async {
    final l = context.l;
    final confirmed = await showConfirmDialog(
      context,
      title: title,
      message: message,
      confirmLabel: l.dropReplaceConfirm,
      cancelLabel: l.commonCancel,
    );
    return confirmed == true;
  }

  Future<void> _openImg2Img(BuildContext context, IncomingImage image) async {
    final notifier = context.read<Img2ImgNotifier>();
    final recorded = context.read<PreferencesService>().img2imgImportPrompt
        ? image.recordedPrompt
        : (prompt: null, negative: null);
    // Without a prompt of its own, the editor starts from the main page's.
    await notifier.loadSourceImage(
      image.bytes,
      prompt: recorded.prompt,
      negativePrompt: recorded.negative,
    );
    if (!context.mounted) return;
    _openTool(context, 'img2img');
  }

  Future<void> _openDirectorTools(
    BuildContext context,
    IncomingImage image,
  ) async {
    await context.read<DirectorToolsNotifier>().setSourceImage(image.bytes);
    if (!context.mounted) return;
    _openTool(context, 'director_tools');
  }

  void _openTool(BuildContext context, String id) {
    if (!isUncovered(context)) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ToolsHubScreen(initialToolId: id),
      ),
    );
  }

  Future<void> _addReferences(
    BuildContext context,
    List<IncomingImage> images,
    DirectorReferenceType type,
  ) async {
    final notifier = context.read<DirectorRefNotifier>();
    final failed = <String>[];
    for (final image in images) {
      if (!await notifier.addReference(image.bytes, type: type)) {
        failed.add(image.name);
      }
    }
    if (!context.mounted) return;
    final l = context.l;
    final added = images.length - failed.length;
    final label = referenceTypeLabel(context, type);
    if (added > 0) {
      showAppSnackBar(
        context,
        added == 1
            ? l.dropReferenceAdded(label)
            : l.dropReferencesAdded(added, label),
      );
    }
    if (failed.isNotEmpty) {
      showErrorSnackBar(context, l.dropReferenceFailed(failed.join(', ')));
    }
  }

  Future<void> _addVibes(
    BuildContext context,
    List<IncomingImage> images,
  ) async {
    final notifier = context.read<VibeTransferNotifier>();
    final messenger = ScaffoldMessenger.of(context);
    showAppSnackBar(context, context.l.dropVibeEncoding);
    var done = 0;
    Object? error;
    for (final image in images) {
      try {
        await notifier.addVibe(image.bytes);
        done++;
      } catch (e) {
        // Stop here: the next one would most likely fail, or cost, the same.
        error = e;
        break;
      }
    }
    if (!context.mounted) return;
    messenger.hideCurrentSnackBar();
    final l = context.l;
    if (error == null) {
      showAppSnackBar(
        context,
        done == 1 ? l.galleryAddedAsVibe : l.dropVibesAdded(done),
      );
      return;
    }
    final reason = error is UnauthorizedException
        ? l.refApiKeyMissing
        : error.toString();
    showErrorSnackBar(
      context,
      images.length > 1
          ? l.dropVibesPartial(done, images.length, reason)
          : error is UnauthorizedException
          ? reason
          : l.refVibeEncodeFailed(reason),
      mayBeCharged: mayHaveBeenCharged(error),
    );
  }
}

/// Lets files be dropped on the main screen (desktop only). The plugin
/// reports drops to every target in the app, covered or not, so each event is
/// checked against the screen on top.
class IncomingImageDropTarget extends StatelessWidget {
  final IncomingImageHandler handler;
  final Widget child;

  const IncomingImageDropTarget({
    super.key,
    required this.handler,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform()) return child;
    final notifier = context.read<GenerationNotifier>();
    return DropTarget(
      onDragEntered: (_) {
        if (IncomingImageHandler.isUncovered(context)) {
          notifier.setDragging(true);
        }
      },
      onDragExited: (_) => notifier.setDragging(false),
      onDragDone: (details) {
        notifier.setDragging(false);
        handler.open(context, [
          for (final file in details.files) IncomingFile.file(file.path),
        ]);
      },
      child: child,
    );
  }
}
