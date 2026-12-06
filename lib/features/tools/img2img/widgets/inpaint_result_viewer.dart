import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/l10n/l10n_extensions.dart';
import '../../../../core/theme/theme_extensions.dart';
import '../../../../core/utils/canvas_zoom_math.dart';
import '../../../../core/utils/image_utils.dart';
import '../../../../core/widgets/comparison_slider.dart';

/// Press duration that separates a quick tap (latch the source on/off) from a
/// press-and-hold (peek at the source only while held).
const Duration kSourcePeekHoldThreshold = Duration(milliseconds: 300);

/// Zoomable img2img / inpaint result with a NAI-style before/after flicker.
///
/// The result and the source share one [TransformationController] and are
/// laid out in the *same* rect — the result's aspect-fitted box — so flipping
/// between them keeps the zoomed-in region exactly in place. The source is
/// stretched to that box on purpose: the request builder resizes the source to
/// the output resolution with a plain (non-aspect-preserving) resize, so this
/// is the pixel mapping NovelAI actually inpainted against.
///
/// Input:
/// * Desktop: mouse wheel zooms around the cursor, drag pans, trackpad pinch
///   zooms; hold Space to peek at the source.
/// * Mobile: pinch zooms, one-finger drag pans.
/// * Both: double-tap toggles fit / 2.5x at the tap point; the overlay's
///   source button latches on a quick tap and peeks while held; the slider
///   button swaps to a [ComparisonSlider].
class InpaintResultViewer extends StatefulWidget {
  final Uint8List resultBytes;
  final Uint8List sourceBytes;

  /// Fallback aspect source when the result isn't a PNG (NAI returns PNGs).
  final Size? fallbackResultSize;

  /// Fires whenever the viewer flips between showing the result and the
  /// source, so the host can relabel its RESULT / SOURCE badge.
  final ValueChanged<bool>? onShowingSourceChanged;

  const InpaintResultViewer({
    super.key,
    required this.resultBytes,
    required this.sourceBytes,
    this.fallbackResultSize,
    this.onShowingSourceChanged,
  });

  @override
  State<InpaintResultViewer> createState() => InpaintResultViewerState();
}

@visibleForTesting
class InpaintResultViewerState extends State<InpaintResultViewer>
    with SingleTickerProviderStateMixin {
  final TransformationController _zoom = TransformationController();
  final FocusNode _focusNode = FocusNode(debugLabel: 'InpaintResultViewer');
  late final AnimationController _zoomAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  Animation<Matrix4>? _zoomTween;

  Size _viewportSize = Size.zero;
  Offset? _lastDoubleTapLocal;

  /// Source shown because of a tap on the source button (persists).
  bool _sourceLatched = false;

  /// Source visibility flipped because a press / Space is currently held.
  bool _peeking = false;
  DateTime? _pressStart;

  bool _sliderMode = false;

  bool get showingSource => !_sliderMode && (_sourceLatched != _peeking);
  bool get sliderMode => _sliderMode;
  TransformationController get transformationController => _zoom;

  @override
  void initState() {
    super.initState();
    _zoom.addListener(_onZoomChanged);
    _zoomAnim.addListener(() {
      final tween = _zoomTween;
      if (tween != null) _zoom.value = tween.value;
    });
  }

  @override
  void didUpdateWidget(InpaintResultViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A fresh generation should be seen first, not hidden behind a latched
    // source. Zoom is kept on purpose so successive tries can be compared at
    // the same spot.
    if (!identical(oldWidget.resultBytes, widget.resultBytes) &&
        (_sourceLatched || _peeking)) {
      final wasShowingSource = showingSource;
      _sourceLatched = false;
      _peeking = false;
      _pressStart = null;
      if (wasShowingSource) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onShowingSourceChanged?.call(false);
        });
      }
    }
  }

  @override
  void dispose() {
    _zoom.removeListener(_onZoomChanged);
    _zoom.dispose();
    _zoomAnim.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  bool _wasZoomed = false;
  void _onZoomChanged() {
    // Only rebuild when the reset button needs to appear or disappear.
    final zoomed = _isZoomed;
    if (zoomed != _wasZoomed) setState(() => _wasZoomed = zoomed);
  }

  bool get _isZoomed => _zoom.value.getMaxScaleOnAxis() > 1.01;

  void _setSourceState({bool? latched, bool? peeking}) {
    final before = showingSource;
    setState(() {
      if (latched != null) _sourceLatched = latched;
      if (peeking != null) _peeking = peeking;
    });
    if (showingSource != before) {
      widget.onShowingSourceChanged?.call(showingSource);
    }
  }

  // ── Source button: quick tap latches, press-and-hold peeks ──────────────

  void _onSourcePressDown(PointerDownEvent _) {
    _pressStart = DateTime.now();
    // Flip immediately so the flicker has no latency.
    _setSourceState(peeking: true);
  }

  void _onSourcePressUp(PointerUpEvent _) {
    final start = _pressStart;
    _pressStart = null;
    if (start == null) return;
    final held = DateTime.now().difference(start);
    if (held < kSourcePeekHoldThreshold) {
      // Quick tap: keep the flipped view by toggling the latch.
      _setSourceState(latched: !_sourceLatched, peeking: false);
    } else {
      _setSourceState(peeking: false);
    }
  }

  void _onSourcePressCancel(PointerCancelEvent _) {
    _pressStart = null;
    _setSourceState(peeking: false);
  }

  void toggleSource() => _setSourceState(latched: !_sourceLatched);

  // ── Keyboard: hold Space to peek ────────────────────────────────────────

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.space || _sliderMode) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      _setSourceState(peeking: true);
    } else if (event is KeyUpEvent) {
      _setSourceState(peeking: false);
    }
    // Swallow repeats too, so a held Space doesn't reach anything else.
    return KeyEventResult.handled;
  }

  // ── Zoom ────────────────────────────────────────────────────────────────

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || _viewportSize.isEmpty) return;
    if (event.scrollDelta.dy == 0) return;
    _zoomAnim.stop();
    _zoom.value = wheelZoomMatrix(
      current: _zoom.value,
      focalViewport: event.localPosition,
      zoomIn: event.scrollDelta.dy < 0,
      viewportSize: _viewportSize,
    );
  }

  void _animateTo(Matrix4 target) {
    _zoomTween = Matrix4Tween(begin: _zoom.value.clone(), end: target).animate(
      CurvedAnimation(parent: _zoomAnim, curve: Curves.easeOutCubic),
    );
    _zoomAnim.forward(from: 0);
  }

  void resetZoom() => _animateTo(Matrix4.identity());

  void _onDoubleTap() {
    if (_isZoomed) {
      resetZoom();
      return;
    }
    final focal = _lastDoubleTapLocal ??
        Offset(_viewportSize.width / 2, _viewportSize.height / 2);
    _animateTo(
      zoomAtPoint(ZoomState.identity, focal, 2.5, _viewportSize).toMatrix(),
    );
  }

  double? get _resultAspect {
    final size = pngSize(widget.resultBytes);
    if (size != null) return size.width / size.height;
    final fallback = widget.fallbackResultSize;
    if (fallback != null && !fallback.isEmpty) {
      return fallback.width / fallback.height;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final l = context.l;

    final body = _sliderMode
        ? ComparisonSlider(
            key: const ValueKey('inpaint-compare-slider'),
            beforeBytes: widget.sourceBytes,
            afterBytes: widget.resultBytes,
            beforeLabel: l.img2imgSource,
            afterLabel: l.img2imgResult,
          )
        : _buildZoomView();

    return Container(
      color: t.background,
      child: Stack(
        children: [
          Positioned.fill(child: ClipRect(child: body)),
          Positioned(
            top: 8,
            right: 8,
            child: _buildControls(context),
          ),
        ],
      ),
    );
  }

  Widget _buildZoomView() {
    final aspect = _resultAspect;
    final showSource = showingSource;

    Widget layer(Uint8List bytes, String key) => Image.memory(
          bytes,
          key: ValueKey(key),
          // Both layers fill the result's box, so the shared transform lines
          // them up even when the source resolution differs from the output.
          fit: BoxFit.fill,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        );

    // IndexedStack keeps both images laid out and decoded, so the flip is a
    // repaint rather than a decode; it also paints only one, so a transparent
    // result never shows the source through it.
    Widget images = IndexedStack(
      index: showSource ? 1 : 0,
      sizing: StackFit.expand,
      children: [
        layer(widget.resultBytes, 'inpaint-result-image'),
        layer(widget.sourceBytes, 'inpaint-source-image'),
      ],
    );
    images = aspect == null
        ? images
        : Center(child: AspectRatio(aspectRatio: aspect, child: images));

    return LayoutBuilder(
      builder: (context, constraints) {
        _viewportSize = constraints.biggest;
        return Focus(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Listener(
            // Clicking the image focuses the viewer so Space-to-peek works
            // after typing in the prompt fields.
            onPointerDown: (_) {
              if (!_focusNode.hasFocus) _focusNode.requestFocus();
            },
            onPointerSignal: _onPointerSignal,
            child: GestureDetector(
              // The whole viewport takes pointers, not just the aspect-fitted
              // image, so a pinch finger landing in the letterbox still
              // reaches the viewer's scale recognizer.
              behavior: HitTestBehavior.opaque,
              onDoubleTapDown: (d) => _lastDoubleTapLocal = d.localPosition,
              onDoubleTap: _onDoubleTap,
              child: InteractiveViewer(
                transformationController: _zoom,
                minScale: kCanvasMinScale,
                maxScale: kCanvasMaxScale,
                boundaryMargin: EdgeInsets.zero,
                // The Listener above owns wheel zoom (same cursor-anchored,
                // clamped steps as the mask canvas). Without this the viewer
                // would apply a second zoom per tick. Pinch is unaffected.
                scaleFactor: double.infinity,
                onInteractionStart: (_) => _zoomAnim.stop(),
                child: SizedBox(
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  child: images,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildControls(BuildContext context) {
    final t = context.t;
    final l = context.l;
    final showSource = showingSource;

    Widget chip({
      required Key key,
      required IconData icon,
      required String tooltip,
      required bool active,
      Widget Function(Widget child)? wrap,
      VoidCallback? onTap,
    }) {
      final face = Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: active ? t.accentEdit : const Color(0xCC000000),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Icon(icon, size: 18, color: t.textPrimary),
      );
      final interactive = onTap != null
          ? Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(4),
                child: face,
              ),
            )
          : face;
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Tooltip(
          key: key,
          message: tooltip,
          // Long-press belongs to press-and-hold peeking on touch screens;
          // hover still shows the tooltip with a mouse.
          triggerMode: TooltipTriggerMode.manual,
          child: wrap != null ? wrap(interactive) : interactive,
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_sliderMode && _isZoomed)
          chip(
            key: const ValueKey('inpaint-reset-zoom'),
            icon: Icons.fit_screen,
            tooltip: l.img2imgResetZoom,
            active: false,
            onTap: resetZoom,
          ),
        if (!_sliderMode)
          chip(
            key: const ValueKey('inpaint-source-toggle'),
            icon: Icons.flip,
            tooltip: l.img2imgShowSource,
            active: showSource,
            // Raw pointer events, not a tap recognizer: the flip must happen
            // on press (no arena delay) and survive past the hold threshold.
            wrap: (child) => Semantics(
              button: true,
              toggled: showSource,
              label: l.img2imgShowSource,
              onTap: toggleSource,
              excludeSemantics: true,
              child: Listener(
                onPointerDown: _onSourcePressDown,
                onPointerUp: _onSourcePressUp,
                onPointerCancel: _onSourcePressCancel,
                behavior: HitTestBehavior.opaque,
                child: child,
              ),
            ),
          ),
        chip(
          key: const ValueKey('inpaint-slider-toggle'),
          icon: _sliderMode ? Icons.close : Icons.compare,
          tooltip:
              _sliderMode ? l.img2imgExitCompareSlider : l.img2imgCompareSlider,
          active: _sliderMode,
          onTap: () {
            final before = showingSource;
            setState(() {
              _sliderMode = !_sliderMode;
              _sourceLatched = false;
              _peeking = false;
              _pressStart = null;
            });
            if (before != showingSource) {
              widget.onShowingSourceChanged?.call(showingSource);
            }
          },
        ),
      ],
    );
  }
}
