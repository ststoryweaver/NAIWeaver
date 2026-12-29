import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../core/l10n/l10n_extensions.dart';
import '../../../../core/services/preferences_service.dart';
import '../../../../core/theme/theme_extensions.dart';
import '../../../../core/utils/app_snackbar.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../gallery/providers/gallery_notifier.dart';
import '../../../generation/providers/generation_notifier.dart';
import '../../canvas/providers/canvas_notifier.dart';
import '../../canvas/services/canvas_gallery_service.dart';
import '../../canvas/widgets/canvas_editor.dart';
import '../providers/img2img_notifier.dart';
import '../models/img2img_session.dart';
import '../services/img2img_request_builder.dart';
import '../../../../core/ml/ml_notifier.dart';
import '../../ml/widgets/segmentation_overlay.dart';
import 'mask_canvas.dart';
import 'mask_toolbar.dart';
import 'img2img_settings_panel.dart';
import 'inpaint_result_viewer.dart';
import 'source_image_picker.dart';

/// Top-level img2img editor.
/// No session -> shows source image picker.
/// Active session -> shows canvas + toolbar + settings + generate button.
class Img2ImgEditor extends StatefulWidget {
  const Img2ImgEditor({super.key});

  @override
  State<Img2ImgEditor> createState() => _Img2ImgEditorState();
}

class _Img2ImgEditorState extends State<Img2ImgEditor> {
  final TextEditingController _promptController = TextEditingController();
  final TextEditingController _negativePromptController = TextEditingController(
    text: 'lowres, {bad}, error, fewer, extra, missing, worst quality, jpeg artifacts, bad quality, watermark, unfinished, displeasing, chromatic aberration, signature, extra digits, artistic error, username, scan, [abstract]',
  );

  final FocusNode _img2imgFocusNode = FocusNode(skipTraversal: true);
  bool _showResult = false;
  // The result viewer is flicking to the source (A/B compare) right now.
  bool _resultViewerShowsSource = false;
  bool _hadSession = false;
  Object? _lastSourceImage;

  @override
  void dispose() {
    _img2imgFocusNode.dispose();
    _promptController.dispose();
    _negativePromptController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final img2imgNotifier = context.watch<Img2ImgNotifier>();
    final genNotifier = context.watch<GenerationNotifier>();

    // Sync controllers when a new session loads or source image changes
    final hasSession = img2imgNotifier.hasSession;
    final currentSource = hasSession ? img2imgNotifier.session!.sourceImageBytes : null;
    final isNewLoad = (hasSession && !_hadSession) || (hasSession && !identical(currentSource, _lastSourceImage));
    if (isNewLoad) {
      final session = img2imgNotifier.session!;
      if (session.prompt.isNotEmpty) {
        _promptController.text = session.prompt;
      } else {
        // Sync from main generation when session has empty prompt
        _promptController.text = genNotifier.promptController.text;
        img2imgNotifier.setPrompt(_promptController.text);
      }
      if (session.negativePrompt.isNotEmpty) {
        _negativePromptController.text = session.negativePrompt;
      } else {
        // Sync from main generation UC
        final mainUC = genNotifier.negativePromptController.text;
        if (mainUC.isNotEmpty) {
          _negativePromptController.text = mainUC;
          img2imgNotifier.setNegativePrompt(mainUC);
        }
      }
    }
    _hadSession = hasSession;
    _lastSourceImage = currentSource;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: img2imgNotifier.hasSession
          ? _buildWorkspace(context, img2imgNotifier, genNotifier)
          : const SourceImagePicker(),
    );
  }

  Widget _buildWorkspace(
    BuildContext context,
    Img2ImgNotifier img2imgNotifier,
    GenerationNotifier genNotifier,
  ) {
    final t = context.t;
    final l = context.l;
    final isLoading = genNotifier.state.isLoading;
    final session = img2imgNotifier.session!;
    final hasResult = session.resultImageBytes != null;

    // If we're showing result but it was cleared, switch back
    if (_showResult && !hasResult) {
      _showResult = false;
    }
    // A cleared result unmounts the viewer; a later one starts on the result.
    if (!hasResult) _resultViewerShowsSource = false;

    final mobile = isMobile(context);

    final showingResult = _showResult && hasResult;

    Widget canvasArea = Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              // Keep MaskCanvas alive using IndexedStack so its raster
              // caches survive result/canvas toggles.
              IndexedStack(
                index: showingResult ? 1 : 0,
                children: [
                  const MaskCanvas(),
                  if (hasResult)
                    _buildResultView(session, img2imgNotifier)
                  else
                    const SizedBox.shrink(),
                ],
              ),

              // Source / Result label badge
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: showingResult && !_resultViewerShowsSource
                        ? const Color(0xCC00CC66)
                        : const Color(0xCC000000),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    showingResult && !_resultViewerShowsSource
                        ? l.img2imgResult
                        : l.img2imgSource,
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: t.fontSize(9),
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!showingResult) const MaskToolbar(),
      ],
    );

    return Focus(
      focusNode: _img2imgFocusNode,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.enter &&
            HardwareKeyboard.instance.isControlPressed) {
          if (!genNotifier.state.isLoading) {
            _generate(img2imgNotifier, genNotifier);
          }
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Column(
        children: [
          _buildHeader(context, img2imgNotifier, genNotifier, isLoading),
          Expanded(
            child: mobile
                ? canvasArea
                : Row(
                    children: [
                      Expanded(flex: 3, child: canvasArea),
                      SizedBox(
                        width: 280,
                        child: Img2ImgSettingsPanel(
                          promptController: _promptController,
                          negativePromptController: _negativePromptController,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// Mobile only: the settings panel lives in a bottom sheet. It is opened
  /// from the header rather than a floating button, because a button pinned
  /// over the canvas covered the mask toolbar's Load mask button and was hit
  /// by accident while inpainting.
  void _openSettingsSheet(BuildContext context) {
    final t = context.tRead;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: t.surfaceHigh,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.3,
        expand: false,
        builder: (_, scrollController) => SingleChildScrollView(
          controller: scrollController,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Img2ImgSettingsPanel(
              promptController: _promptController,
              negativePromptController: _negativePromptController,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResultView(Img2ImgSession session, Img2ImgNotifier img2imgNotifier) {
    final t = context.t;
    final l = context.l;

    return Container(
      color: t.background,
      child: Column(
        children: [
          // Result image — zoomable, with source A/B flicker and slider
          Expanded(
            child: InpaintResultViewer(
              resultBytes: session.resultImageBytes!,
              sourceBytes: session.sourceImageBytes,
              fallbackResultSize: Size(
                session.effectiveOutputWidth.toDouble(),
                session.effectiveOutputHeight.toDouble(),
              ),
              onShowingSourceChanged: (showing) {
                if (mounted && showing != _resultViewerShowsSource) {
                  setState(() => _resultViewerShowsSource = showing);
                }
              },
            ),
          ),

          // Action bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: t.surfaceHigh,
              border: Border(top: BorderSide(color: t.borderSubtle)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Back to canvas
                TextButton.icon(
                  onPressed: () => setState(() => _showResult = false),
                  icon: const Icon(Icons.brush, size: 14),
                  label: Text(l.img2imgCanvas),
                  style: TextButton.styleFrom(
                    foregroundColor: t.textTertiary,
                    textStyle: TextStyle(fontSize: t.fontSize(10), fontWeight: FontWeight.bold, letterSpacing: 1),
                  ),
                ),
                const SizedBox(width: 16),
                // Use as source
                ElevatedButton.icon(
                  onPressed: () async {
                    await img2imgNotifier.useResultAsSource();
                    setState(() => _showResult = false);
                  },
                  icon: const Icon(Icons.refresh, size: 14),
                  label: Text(l.img2imgUseAsSource),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: t.accentEdit,
                    foregroundColor: t.textPrimary,
                    textStyle: TextStyle(fontSize: t.fontSize(10), fontWeight: FontWeight.bold, letterSpacing: 1),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    Img2ImgNotifier img2imgNotifier,
    GenerationNotifier genNotifier,
    bool isLoading,
  ) {
    final t = context.t;
    final l = context.l;
    final session = img2imgNotifier.session;
    final hasResult = session?.resultImageBytes != null;
    final ml = context.watch<MLNotifier>();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: t.surfaceHigh,
        border: Border(bottom: BorderSide(color: t.borderSubtle)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back, size: 16, color: t.textDisabled),
            onPressed: () => _confirmLeave(context, img2imgNotifier),
            tooltip: l.img2imgBackToPicker,
          ),
          const Spacer(),

          // Edit in Canvas button (only when session exists)
          if (session != null) ...[
            SizedBox(
              height: 36,
              child: isMobile(context)
                  ? IconButton(
                      onPressed: () => _openCanvasEditor(context, img2imgNotifier),
                      icon: const Icon(Icons.palette, size: 14),
                      tooltip: l.canvasEditInCanvas,
                      style: IconButton.styleFrom(foregroundColor: t.accentEdit),
                    )
                  : TextButton.icon(
                      onPressed: () => _openCanvasEditor(context, img2imgNotifier),
                      icon: Icon(Icons.palette, size: 14),
                      label: Text(l.canvasEditInCanvas),
                      style: TextButton.styleFrom(
                        foregroundColor: t.accentEdit,
                        textStyle: TextStyle(fontSize: t.fontSize(10), fontWeight: FontWeight.bold, letterSpacing: 1),
                      ),
                    ),
            ),
            const SizedBox(width: 4),
          ],

          // ML: Remove BG button
          if (session != null && ml.hasBgRemovalModel) ...[
            SizedBox(
              height: 36,
              child: ml.isProcessing
                  ? const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : TextButton.icon(
                      onPressed: () => _handleMLRemoveBg(img2imgNotifier),
                      icon: Icon(Icons.content_cut, size: 14),
                      label: isMobile(context) ? const SizedBox.shrink() : Text(context.l.mlRemoveBg.toUpperCase()),
                      style: TextButton.styleFrom(
                        foregroundColor: t.accent,
                        textStyle: TextStyle(fontSize: t.fontSize(10), fontWeight: FontWeight.bold, letterSpacing: 1),
                      ),
                    ),
            ),
            const SizedBox(width: 4),
          ],

          // ML: Upscale button (only when result exists)
          if (hasResult && ml.hasUpscaleModel) ...[
            SizedBox(
              height: 36,
              child: ml.isProcessing
                  ? const SizedBox.shrink()
                  : TextButton.icon(
                      onPressed: () => _handleMLUpscale(img2imgNotifier),
                      icon: Icon(Icons.zoom_out_map, size: 14),
                      label: isMobile(context) ? const SizedBox.shrink() : Text(context.l.mlUpscale.toUpperCase()),
                      style: TextButton.styleFrom(
                        foregroundColor: t.accent,
                        textStyle: TextStyle(fontSize: t.fontSize(10), fontWeight: FontWeight.bold, letterSpacing: 1),
                      ),
                    ),
            ),
            const SizedBox(width: 4),
          ],

          // ML: Segment button
          if (session != null && ml.selectedSegmentationModelId != null) ...[
            SizedBox(
              height: 36,
              child: ml.isProcessing
                  ? const SizedBox.shrink()
                  : TextButton.icon(
                      onPressed: () => _handleMLSegment(img2imgNotifier),
                      icon: const Icon(Icons.auto_awesome, size: 14),
                      label: isMobile(context) ? const SizedBox.shrink() : Text(context.l.mlSegment.toUpperCase()),
                      style: TextButton.styleFrom(
                        foregroundColor: t.accent,
                        textStyle: TextStyle(fontSize: t.fontSize(10), fontWeight: FontWeight.bold, letterSpacing: 1),
                      ),
                    ),
            ),
            const SizedBox(width: 4),
          ],

          // Result / Canvas toggle (only when result exists)
          if (hasResult) ...[
            SizedBox(
              height: 36,
              child: IconButton(
                onPressed: () => setState(() => _showResult = !_showResult),
                icon: Icon(Icons.swap_horiz, size: 18),
                tooltip: _showResult ? l.img2imgCanvas : l.img2imgResult,
                style: IconButton.styleFrom(
                  foregroundColor: t.textTertiary,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],

          // Settings sheet (mobile only; desktop shows the side panel)
          if (isMobile(context)) ...[
            SizedBox(
              height: 36,
              child: IconButton(
                key: const ValueKey('img2img-settings-button'),
                onPressed: () => _openSettingsSheet(context),
                icon: const Icon(Icons.tune, size: 16),
                tooltip: l.img2imgSettings,
                style: IconButton.styleFrom(foregroundColor: t.accentEdit),
              ),
            ),
            const SizedBox(width: 4),
          ],

          // Generate button — icon-only on mobile
          if (isMobile(context))
            SizedBox(
              height: 36,
              child: IconButton(
                onPressed: isLoading ? null : () => _generate(img2imgNotifier, genNotifier),
                icon: isLoading
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: t.background),
                      )
                    : const Icon(Icons.auto_awesome, size: 14),
                tooltip: isLoading ? l.img2imgGenerating : l.img2imgGenerate,
                style: IconButton.styleFrom(
                  backgroundColor: t.accent,
                  foregroundColor: t.background,
                ),
              ),
            )
          else
            SizedBox(
              height: 36,
              child: ElevatedButton.icon(
                onPressed: isLoading ? null : () => _generate(img2imgNotifier, genNotifier),
                icon: isLoading
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: t.background),
                      )
                    : const Icon(Icons.auto_awesome, size: 14),
                label: Text(isLoading ? l.img2imgGenerating : l.img2imgGenerate),
                style: ElevatedButton.styleFrom(
                  backgroundColor: t.accent,
                  foregroundColor: t.background,
                  textStyle: TextStyle(fontSize: t.fontSize(10), fontWeight: FontWeight.bold, letterSpacing: 1),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  elevation: 0,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Back to the source picker. Leaving drops the mask and any result, so
  /// ask first when there is something to lose.
  Future<void> _confirmLeave(BuildContext context, Img2ImgNotifier img2imgNotifier) async {
    final session = img2imgNotifier.session;
    final hasWork = session != null &&
        (session.hasMask || session.resultImageBytes != null);
    if (hasWork) {
      final l = context.l;
      final confirm = await showConfirmDialog(
        context,
        title: l.img2imgLeaveTitle,
        message: l.img2imgLeaveMessage,
        confirmLabel: l.img2imgLeaveConfirm,
        cancelLabel: l.commonCancel,
      );
      if (confirm != true) return;
    }
    img2imgNotifier.clearSession();
  }

  void _openCanvasEditor(BuildContext context, Img2ImgNotifier img2imgNotifier) async {
    final session = img2imgNotifier.session;
    if (session == null) return;

    final canvasNotifier = context.read<CanvasNotifier>();

    // Check for sidecar canvas state from a previous flatten
    if (session.sourceFilePath != null) {
      final restored =
          await CanvasGalleryService.loadSession(session.sourceFilePath!);
      if (restored != null) {
        canvasNotifier.restoreSession(restored);
        if (!context.mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CanvasEditor()),
        );
        return;
      }
    }

    // No sidecar — fresh session
    canvasNotifier.startSession(
      session.sourceImageBytes,
      session.sourceWidth,
      session.sourceHeight,
    );

    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CanvasEditor()),
    );
  }

  Future<void> _handleMLRemoveBg(Img2ImgNotifier img2imgNotifier) async {
    final session = img2imgNotifier.session;
    if (session == null) return;

    final ml = context.read<MLNotifier>();
    // Process whichever image is currently displayed
    final imageBytes = (_showResult && session.resultImageBytes != null)
        ? session.resultImageBytes!
        : session.sourceImageBytes;

    final switches = GalleryNotifier.guestSwitches;
    final result = await ml.removeBackground(imageBytes);
    // Switching Guest Mode closes this page: the result still goes to the
    // session it was made for, as long as that has not changed.
    final switched = switches != GalleryNotifier.guestSwitches &&
        identical(img2imgNotifier.session, session);
    if (result != null && (mounted || switched)) {
      await img2imgNotifier.replaceSourceImage(result);
      if (mounted) setState(() => _showResult = false);
    }
  }

  Future<void> _handleMLUpscale(Img2ImgNotifier img2imgNotifier) async {
    final session = img2imgNotifier.session;
    if (session == null || session.resultImageBytes == null) return;

    final ml = context.read<MLNotifier>();
    final switches = GalleryNotifier.guestSwitches;
    final result = await ml.upscaleImage(session.resultImageBytes!);
    // Switching Guest Mode closes this page: the result still goes to the
    // session it was made for, as long as that has not changed.
    final switched = switches != GalleryNotifier.guestSwitches &&
        identical(img2imgNotifier.session, session);
    if (result != null && (mounted || switched)) {
      await img2imgNotifier.replaceSourceImage(result);
      if (mounted) setState(() => _showResult = false);
    }
  }

  void _handleMLSegment(Img2ImgNotifier img2imgNotifier) {
    final session = img2imgNotifier.session;
    if (session == null) return;

    final imageBytes = (_showResult && session.resultImageBytes != null)
        ? session.resultImageBytes!
        : session.sourceImageBytes;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => ChangeNotifierProvider.value(
          value: context.read<MLNotifier>(),
          child: Scaffold(
            backgroundColor: ctx.tRead.background,
            body: SafeArea(
              child: SegmentationOverlay(
                sourceImage: imageBytes,
                onSave: (resultBytes) async {
                  await img2imgNotifier.replaceSourceImage(resultBytes);
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    setState(() => _showResult = false);
                  }
                },
                onDiscard: () => Navigator.pop(ctx),
                onSendToCanvas: (resultBytes) {
                  Navigator.pop(ctx);
                  final canvasNotifier = context.read<CanvasNotifier>();
                  canvasNotifier.addImageLayer(resultBytes, name: 'Segmented');
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _generate(
    Img2ImgNotifier img2imgNotifier,
    GenerationNotifier genNotifier,
  ) async {
    final session = img2imgNotifier.session;
    if (session == null) return;

    genNotifier.setLoading(true);

    // Sync prompt text to session
    img2imgNotifier.setPrompt(_promptController.text);
    img2imgNotifier.setNegativePrompt(_negativePromptController.text);

    try {
      // Build the request using current generation settings for resolution
      final genState = genNotifier.state;
      final prefs = context.read<PreferencesService>();

      final styleResult = GenerationNotifier.resolveStyles(
        isStyleEnabled: genState.isStyleEnabled,
        activeStyleNames: genState.activeStyleNames,
        styles: genState.styles,
        furryMode: genState.furryMode,
      );

      final request = await Img2ImgRequestBuilder.build(
        session: session.copyWith(
          prompt: _promptController.text,
          negativePrompt: _negativePromptController.text,
        ),
        targetWidth: session.effectiveOutputWidth,
        targetHeight: session.effectiveOutputHeight,
        scale: genState.scale,
        steps: genState.steps.toInt(),
        sampler: genState.sampler,
        promptPrefix: styleResult.prefix,
        promptSuffix: styleResult.suffix,
        styleNegativeContent: styleResult.negative,
        characters: genState.characters,
        interactions: genState.interactions,
        useCoords: genState.characters.any((c) => c.enabled) ? !genState.autoPositioning : false,
        focusedInpaint: prefs.focusedInpaint,
        focusContext: prefs.focusedInpaintContext,
      );

      final resultBytes = await genNotifier.generateImg2Img(
        request,
        sourceImageBytes: session.sourceImageBytes,
      );

      // Show the result, unless its source was replaced or cleared meanwhile
      if (resultBytes != null &&
          identical(
            img2imgNotifier.session?.sourceImageBytes,
            session.sourceImageBytes,
          )) {
        img2imgNotifier.setResultImage(resultBytes);
        if (mounted) setState(() => _showResult = true);
      }
    } catch (e) {
      genNotifier.setLoading(false);
      debugPrint('Img2Img generate error: $e');
      if (mounted) {
        showErrorSnackBar(context, context.l.img2imgGenerationFailed(e.toString()));
      }
    }
  }
}
