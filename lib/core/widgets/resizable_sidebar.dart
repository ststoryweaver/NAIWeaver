import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/theme_extensions.dart';

/// [sidebar] on the left and [content] filling the rest, with a grab strip on
/// the edge between them. Drag it to change the sidebar's width, double-click
/// it to go back to the preset width.
///
/// The width follows the mouse here; [onResized] is called once, when the drag
/// ends, which is the moment to persist it.
class ResizableSidebar extends StatefulWidget {
  static const double minWidth = 300;

  /// The most of the window the sidebar may take.
  static const double maxFraction = 0.6;

  static double clampWidth(double width, double available) =>
      width.clamp(minWidth, max(minWidth, available * maxFraction));

  /// The stored width; limited to what fits the window.
  final double width;
  final ValueChanged<double> onResized;
  final VoidCallback onReset;
  final Widget sidebar;
  final Widget content;

  const ResizableSidebar({
    super.key,
    required this.width,
    required this.onResized,
    required this.onReset,
    required this.sidebar,
    required this.content,
  });

  @override
  State<ResizableSidebar> createState() => _ResizableSidebarState();
}

class _ResizableSidebarState extends State<ResizableSidebar> {
  static const double _handleWidth = 8;

  /// Set while dragging. Not limited, so the edge stays under the mouse when
  /// it comes back from beyond a limit.
  double? _dragWidth;
  bool _hovered = false;

  void _endDrag(double available) {
    final width = _dragWidth;
    if (width == null) return;
    setState(() => _dragWidth = null);
    widget.onResized(ResizableSidebar.clampWidth(width, available));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return LayoutBuilder(builder: (context, constraints) {
      final available = constraints.maxWidth;
      final width =
          ResizableSidebar.clampWidth(_dragWidth ?? widget.width, available);
      return Stack(
        fit: StackFit.expand,
        children: [
          Row(
            children: [
              SizedBox(width: width, child: widget.sidebar),
              Expanded(child: widget.content),
            ],
          ),
          // On the content's side of the edge, clear of the sidebar's
          // scrollbar.
          Positioned(
            left: width - 1,
            top: 0,
            bottom: 0,
            width: _handleWidth,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) =>
                    setState(() => _dragWidth = width),
                onHorizontalDragUpdate: (details) => setState(
                    () => _dragWidth = (_dragWidth ?? width) + details.delta.dx),
                onHorizontalDragEnd: (_) => _endDrag(available),
                onHorizontalDragCancel: () => _endDrag(available),
                onDoubleTap: widget.onReset,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 2,
                    color: _hovered || _dragWidth != null
                        ? t.accent
                        : Colors.transparent,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }
}
