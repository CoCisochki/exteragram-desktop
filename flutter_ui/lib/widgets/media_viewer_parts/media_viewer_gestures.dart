part of '../media_viewer_dialog.dart';

extension _MediaViewerGestures on _MediaViewerDialogState {
  void _zoomAt(double factor, Offset focalPoint) {
    final currentScale = _transformCtrl.value.getMaxScaleOnAxis();
    final targetScale = (currentScale * factor).clamp(0.8, 5.0);
    final appliedFactor = targetScale / currentScale;
    if ((appliedFactor - 1.0).abs() < 0.001) {
      return;
    }
    final toFocal = Matrix4.translationValues(
      focalPoint.dx,
      focalPoint.dy,
      0.0,
    );
    final scaleMat = Matrix4.diagonal3Values(appliedFactor, appliedFactor, 1.0);
    final fromFocal = Matrix4.translationValues(
      -focalPoint.dx,
      -focalPoint.dy,
      0.0,
    );
    _transformCtrl.value =
        toFocal * scaleMat * fromFocal * _transformCtrl.value;
  }

  void _zoomBy(double factor) {
    if (_viewportSize.isEmpty) {
      return;
    }
    final focalPoint =
        Offset(_viewportSize.width * 0.5, _viewportSize.height * 0.5);
    final currentScale = _transformCtrl.value.getMaxScaleOnAxis();
    final targetScale = (currentScale * factor).clamp(1.0, 5.0);
    final appliedFactor = targetScale / currentScale;
    if ((appliedFactor - 1.0).abs() < 0.001) {
      return;
    }
    if ((targetScale - 1.0).abs() < 0.02) {
      _animateTransformTo(Matrix4.identity());
      return;
    }
    final toFocal = Matrix4.translationValues(
      focalPoint.dx,
      focalPoint.dy,
      0.0,
    );
    final scaleMat = Matrix4.diagonal3Values(appliedFactor, appliedFactor, 1.0);
    final fromFocal = Matrix4.translationValues(
      -focalPoint.dx,
      -focalPoint.dy,
      0.0,
    );
    _animateTransformTo(toFocal * scaleMat * fromFocal * _transformCtrl.value);
  }

  void _animateTransformTo(Matrix4 target) {
    if (!ExteraMotion.animationsEnabled(context)) {
      _zoomCtrl.stop();
      _transformCtrl.value = target;
      return;
    }
    _zoomAnim = Matrix4Tween(
      begin: _transformCtrl.value.clone(),
      end: target,
    ).animate(
      CurvedAnimation(
        parent: _zoomCtrl,
        curve: ExteraSprings.snappy,
      ),
    );
    _zoomCtrl
      ..reset()
      ..forward();
  }

  int _videoSkipSec() =>
      widget.store.config.videoDoubleTapSkipSec.clamp(1, 60);

  void _seekVideoBySeconds(int deltaSec) {
    final vs = widget.store.videoViewerStateNotifier.value;
    final durMs = vs.durationMs > 0 ? vs.durationMs : _current.durationMs;
    final rawTarget = vs.positionMs + deltaSec * 1000;
    final target = durMs > 0
        ? rawTarget.clamp(0, durMs)
        : math.max(0, rawTarget);
    widget.store.videoViewerControl('seek_ms', target.toDouble());
    _seekFeedbackTimer?.cancel();
    if (mounted) {
      _setState(() => _seekFeedbackSec = deltaSec);
    }
    _seekFeedbackTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) {
        _setState(() => _seekFeedbackSec = null);
      }
    });
  }

  void _handleDoubleTap(BuildContext tapCtx, {required bool isVideo}) {
    if (!isVideo || _isZoomed) {
      _toggleDoubleTapZoom();
      return;
    }
    final box = tapCtx.findRenderObject() as RenderBox?;
    final w = box?.size.width ?? _viewportSize.width;
    final pos = _doubleTapPos;
    if (pos != null && w > 0) {
      if (pos.dx < w * 0.4) {
        _seekVideoBySeconds(-_videoSkipSec());
        return;
      }
      if (pos.dx > w * 0.6) {
        _seekVideoBySeconds(_videoSkipSec());
        return;
      }
    }
    _toggleDoubleTapZoom();
  }

  void _toggleDoubleTapZoom() {
    final currentScale = _transformCtrl.value.getMaxScaleOnAxis();
    if (currentScale > 1.05) {
      _animateTransformTo(Matrix4.identity());
      return;
    }
    final focal = _doubleTapPos ??
        Offset(_viewportSize.width * 0.5, _viewportSize.height * 0.5);
    const targetScale = 2.5;
    final factor = targetScale / currentScale;
    final toFocal = Matrix4.translationValues(
      focal.dx,
      focal.dy,
      0.0,
    );
    final scaleMat = Matrix4.diagonal3Values(factor, factor, 1.0);
    final fromFocal = Matrix4.translationValues(
      -focal.dx,
      -focal.dy,
      0.0,
    );
    _animateTransformTo(toFocal * scaleMat * fromFocal * _transformCtrl.value);
  }

  void _resetZoom() {
    _animateTransformTo(Matrix4.identity());
  }

  void _onVerticalSwipeStart() {
    _swipeReturnCtrl.stop();
  }

  void _onVerticalSwipeUpdate(DragUpdateDetails details) {
    if (_transformCtrl.value.getMaxScaleOnAxis() > 1.05) {
      return;
    }
    final raw = _dismissDragY + details.delta.dy;
    final absRaw = raw.abs();
    final resisted =
        raw.sign * 220.0 * (1.0 - math.exp(-absRaw / 220.0));
    _setState(() => _dismissDragY = resisted);
  }

  void _onVerticalSwipeEnd(DragEndDetails details) {
    if (_isZoomed) {
      return;
    }
    final velocityY = details.velocity.pixelsPerSecond.dy;
    if (_dismissDragY.abs() >= 110.0 || velocityY.abs() >= 650.0) {
      Navigator.of(context).pop();
      return;
    }
    if (!ExteraMotion.animationsEnabled(context)) {
      _setState(() => _dismissDragY = 0.0);
      return;
    }
    final sim = SpringSimulation(
      const SpringDescription(mass: 1.0, stiffness: 360.0, damping: 28.0),
      _dismissDragY,
      0.0,
      velocityY,
    );
    _swipeReturnCtrl.animateWith(sim);
  }

  double _nextSpeed(double speed) {
    if (speed < 1.25) return 1.5;
    if (speed < 1.75) return 2.0;
    return 1.0;
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) {
        Navigator.of(context).pop();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space &&
        event is KeyDownEvent &&
        _MediaViewerDialogState._isStreamingVideo(_current)) {
      widget.store.videoViewerControl('toggle');
      return KeyEventResult.handled;
    }
    if (_MediaViewerDialogState._isStreamingVideo(_current)) {
      final vs = widget.store.videoViewerStateNotifier.value;
      final durMs =
          vs.durationMs > 0 ? vs.durationMs : _current.durationMs;
      if (key == LogicalKeyboardKey.keyJ) {
        final target = math.max(0, vs.positionMs - 10000);
        widget.store.videoViewerControl('seek_ms', target.toDouble());
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyL) {
        final target = durMs > 0
            ? math.min(durMs, vs.positionMs + 10000)
            : vs.positionMs + 10000;
        widget.store.videoViewerControl('seek_ms', target.toDouble());
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        final nextVol = (vs.volume + 0.1).clamp(0.0, 1.0);
        if (nextVol > 0.05) _lastNonZeroVolume = nextVol;
        widget.store.videoViewerControl('volume', nextVol);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        final nextVol = (vs.volume - 0.1).clamp(0.0, 1.0);
        if (nextVol > 0.05) _lastNonZeroVolume = nextVol;
        widget.store.videoViewerControl('volume', nextVol);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyM && event is KeyDownEvent) {
        if (vs.volume <= 0.01) {
          widget.store.videoViewerControl(
            'volume',
            _lastNonZeroVolume > 0.05 ? _lastNonZeroVolume : 1.0,
          );
        } else {
          _lastNonZeroVolume = vs.volume;
          widget.store.videoViewerControl('volume', 0.0);
        }
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowLeft) {
        _seekVideoBySeconds(-_videoSkipSec());
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        _seekVideoBySeconds(_videoSkipSec());
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _step(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _step(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.numpadAdd ||
        key == LogicalKeyboardKey.equal ||
        event.character == '+') {
      _zoomBy(1.25);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract ||
        event.character == '-') {
      _zoomBy(0.8);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
      _resetZoom();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyR && event is KeyDownEvent) {
      _rotate90();
      return KeyEventResult.handled;
    }
    final isPrimaryModifier = HardwareKeyboard.instance.isControlPressed ||
        (Platform.isMacOS && HardwareKeyboard.instance.isMetaPressed);
    if (isPrimaryModifier &&
        key == LogicalKeyboardKey.keyC &&
        event is KeyDownEvent) {
      _copyCurrentImage();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  String _formatDateTime(int unixSec, bool withSeconds) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final timeStr = withSeconds
        ? '$hh:$mm:${dt.second.toString().padLeft(2, '0')}'
        : '$hh:$mm';
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return 'Today at $timeStr';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (dt.year == yesterday.year &&
        dt.month == yesterday.month &&
        dt.day == yesterday.day) {
      return 'Yesterday at $timeStr';
    }
    final month = _MediaViewerDialogState._months[dt.month - 1];
    if (dt.year == now.year) {
      return '${dt.day} $month at $timeStr';
    }
    return '${dt.day} $month ${dt.year} at $timeStr';
  }

  String _initialsFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return '?';
    }
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }
}
