import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../bridge/native_bridge.dart';
import '../theme/extera_theme.dart';

class CsdWindowFrame extends StatelessWidget {
  const CsdWindowFrame({
    super.key,
    required this.bridge,
    required this.palette,
    required this.child,
    this.isMaximized = false,
    this.cornerRadius = 10.0,
  });

  final NativeBridge bridge;
  final ExteraPalette palette;
  final Widget child;
  final bool isMaximized;
  final double cornerRadius;

  static const double _edgeThickness = 6.0;
  static const double _cornerSize = 12.0;

  Widget _buildResizeZone({
    required int edge,
    required MouseCursor cursor,
    double? top,
    double? bottom,
    double? left,
    double? right,
    double? width,
    double? height,
  }) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      width: width,
      height: height,
      child: MouseRegion(
        cursor: cursor,
        opaque: false,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            if ((event.buttons & kPrimaryButton) != 0) {
              bridge.startWindowResize(edge);
            }
          },
          child: const SizedBox.expand(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final radius = (isMaximized || Platform.isWindows) ? 0.0 : cornerRadius;
    final content = ColoredBox(
      color: palette.windowBg,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          child,
          if (!isMaximized) ...<Widget>[
            _buildResizeZone(
              edge: 1,
              cursor: SystemMouseCursors.resizeUp,
              top: 0,
              left: _cornerSize,
              right: _cornerSize,
              height: _edgeThickness,
            ),
            _buildResizeZone(
              edge: 6,
              cursor: SystemMouseCursors.resizeDown,
              bottom: 0,
              left: _cornerSize,
              right: _cornerSize,
              height: _edgeThickness,
            ),
            _buildResizeZone(
              edge: 3,
              cursor: SystemMouseCursors.resizeLeft,
              top: _cornerSize,
              bottom: _cornerSize,
              left: 0,
              width: _edgeThickness,
            ),
            _buildResizeZone(
              edge: 4,
              cursor: SystemMouseCursors.resizeRight,
              top: _cornerSize,
              bottom: _cornerSize,
              right: 0,
              width: _edgeThickness,
            ),
            _buildResizeZone(
              edge: 0,
              cursor: SystemMouseCursors.resizeUpLeft,
              top: 0,
              left: 0,
              width: _cornerSize,
              height: _cornerSize,
            ),
            _buildResizeZone(
              edge: 2,
              cursor: SystemMouseCursors.resizeUpRight,
              top: 0,
              right: 0,
              width: _cornerSize,
              height: _cornerSize,
            ),
            _buildResizeZone(
              edge: 5,
              cursor: SystemMouseCursors.resizeDownLeft,
              bottom: 0,
              left: 0,
              width: _cornerSize,
              height: _cornerSize,
            ),
            _buildResizeZone(
              edge: 7,
              cursor: SystemMouseCursors.resizeDownRight,
              bottom: 0,
              right: 0,
              width: _cornerSize,
              height: _cornerSize,
            ),
          ],
        ],
      ),
    );
    if (radius <= 0.0) {
      return content;
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: content,
    );
  }
}

class WindowDragArea extends StatefulWidget {
  const WindowDragArea({
    super.key,
    required this.bridge,
    required this.child,
  });

  final NativeBridge bridge;
  final Widget child;

  @override
  State<WindowDragArea> createState() => _WindowDragAreaState();
}

class _WindowDragAreaState extends State<WindowDragArea> {
  Offset? _dragStartGlobal;

  void _onPointerDown(PointerDownEvent event) {
    if ((event.buttons & kPrimaryButton) == 0) {
      return;
    }
    _dragStartGlobal = event.position;
  }

  void _onPointerMove(PointerMoveEvent event) {
    final start = _dragStartGlobal;
    if (start == null || (event.buttons & kPrimaryButton) == 0) {
      return;
    }
    if ((event.position - start).distance > 7.0) {
      _dragStartGlobal = null;
      widget.bridge.startWindowDrag();
    }
  }

  void _onPointerEnd(PointerEvent _) {
    _dragStartGlobal = null;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerEnd,
      onPointerCancel: _onPointerEnd,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onDoubleTap: widget.bridge.toggleMaximizeWindow,
        child: widget.child,
      ),
    );
  }
}
