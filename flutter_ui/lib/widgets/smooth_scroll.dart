import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme/extera_motion.dart';

/// Desktop scroll behavior removing mobile stretch/glow overscroll indicators
/// and enabling mouse/trackpad/stylus dragging across all scrollables.
class ExteraScrollBehavior extends MaterialScrollBehavior {
  const ExteraScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const <PointerDeviceKind>{
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const ClampingScrollPhysics();
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

/// Lightweight Ticker-damped wheel scroller for desktop lists.
///
/// Intercepts vertical [PointerScrollEvent]s ahead of the inner [Scrollable]
/// via [GestureBinding.instance.pointerSignalResolver], applies smooth sub-pixel
/// exponential damping, and boosts scroll velocity by [ctrlMultiplier] (2.8x)
/// when Ctrl is held to match tdesktop behavior.
class SmoothWheelScroll extends StatefulWidget {
  const SmoothWheelScroll({
    super.key,
    required this.controller,
    required this.child,
    this.enabled = true,
    this.ctrlMultiplier = 2.8,
    this.normalMultiplier = 1.0,
  });

  final ScrollController controller;
  final Widget child;
  final bool enabled;
  final double ctrlMultiplier;
  final double normalMultiplier;

  @override
  State<SmoothWheelScroll> createState() => _SmoothWheelScrollState();
}

class _SmoothWheelScrollState extends State<SmoothWheelScroll>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _currentOffset = 0.0;
  double _targetOffset = 0.0;
  double _lastWrittenOffset = 0.0;
  Duration _lastElapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void didUpdateWidget(covariant SmoothWheelScroll oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        (!widget.enabled && oldWidget.enabled)) {
      _stopAnimation();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _stopAnimation() {
    if (_ticker.isActive) {
      _ticker.stop();
    }
    _lastElapsed = Duration.zero;
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (!widget.enabled ||
        event is! PointerScrollEvent ||
        event.scrollDelta.dy == 0.0 ||
        !widget.controller.hasClients) {
      return;
    }
    final pos = widget.controller.position;
    if (pos.axis != Axis.vertical ||
        pos.maxScrollExtent <= pos.minScrollExtent) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      _handleResolvedScroll,
    );
  }

  void _handleResolvedScroll(PointerSignalEvent rawEvent) {
    if (!mounted ||
        !widget.enabled ||
        rawEvent is! PointerScrollEvent ||
        !widget.controller.hasClients) {
      return;
    }
    final pos = widget.controller.position;
    if (pos.axis != Axis.vertical ||
        pos.maxScrollExtent <= pos.minScrollExtent) {
      return;
    }
    final isReversed = pos.axisDirection == AxisDirection.up;
    final rawDelta = isReversed ? -rawEvent.scrollDelta.dy : rawEvent.scrollDelta.dy;
    final isCtrl = HardwareKeyboard.instance.isControlPressed;
    final step =
        rawDelta * (isCtrl ? widget.ctrlMultiplier : widget.normalMultiplier);
    if (step == 0.0) {
      return;
    }

    if (!ExteraMotion.animationsEnabled(context)) {
      _stopAnimation();
      final next = (pos.pixels + step).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      if ((next - pos.pixels).abs() > 0.01) {
        pos.jumpTo(next);
      }
      return;
    }

    if (!_ticker.isActive || (pos.pixels - _lastWrittenOffset).abs() > 1.5) {
      _currentOffset = pos.pixels;
      _targetOffset = pos.pixels;
      _lastWrittenOffset = pos.pixels;
    }

    _targetOffset = (_targetOffset + step).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );

    if ((_targetOffset - _currentOffset).abs() < 0.25) {
      _stopAnimation();
      return;
    }

    if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    if (!mounted || !widget.controller.hasClients) {
      _stopAnimation();
      return;
    }
    final pos = widget.controller.position;
    if ((pos.pixels - _lastWrittenOffset).abs() > 1.5) {
      _stopAnimation();
      return;
    }

    final dt = _lastElapsed == Duration.zero
        ? (1.0 / 60.0)
        : ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.001, 0.05);
    _lastElapsed = elapsed;

    _targetOffset = _targetOffset.clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    final diff = _targetOffset - _currentOffset;
    if (diff.abs() < 0.35) {
      _currentOffset = _targetOffset;
      _lastWrittenOffset = _currentOffset;
      _stopAnimation();
      if ((pos.pixels - _currentOffset).abs() > 0.01) {
        pos.jumpTo(_currentOffset);
      }
      return;
    }

    final alpha = 1.0 - math.exp(-dt * 16.0);
    _currentOffset = (_currentOffset + diff * alpha).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    _lastWrittenOffset = _currentOffset;
    pos.jumpTo(_currentOffset);
  }

  @override
  Widget build(BuildContext context) {
    return _PreemptivePointerSignalWidget(
      onPointerSignal: _onPointerSignal,
      child: widget.child,
    );
  }
}

class _PreemptivePointerSignalWidget extends SingleChildRenderObjectWidget {
  const _PreemptivePointerSignalWidget({
    required this.onPointerSignal,
    required super.child,
  });

  final void Function(PointerSignalEvent event) onPointerSignal;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _PreemptivePointerSignalRenderBox(onPointerSignal: onPointerSignal);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _PreemptivePointerSignalRenderBox renderObject,
  ) {
    renderObject.onPointerSignal = onPointerSignal;
  }
}

class _PreemptivePointerSignalRenderBox extends RenderProxyBox {
  _PreemptivePointerSignalRenderBox({
    required this.onPointerSignal,
  });

  void Function(PointerSignalEvent event) onPointerSignal;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) {
      return false;
    }
    // Register before child Scrollable so PointerSignalResolver favors us.
    result.add(BoxHitTestEntry(this, position));
    hitTestChildren(result, position: position);
    return true;
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry entry) {
    if (event is PointerScrollEvent) {
      onPointerSignal(event);
    }
  }
}
