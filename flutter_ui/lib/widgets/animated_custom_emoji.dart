import 'package:flutter/material.dart';

import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import 'apple_emoji_atlas.dart';

class AnimatedCustomEmoji extends StatefulWidget {
  const AnimatedCustomEmoji({
    super.key,
    required this.store,
    required this.docId,
    this.fallbackEmoji = '',
    this.size = 20.0,
    this.animate = true,
    this.fallbackStyle,
    this.fallbackWidget,
    this.color,
  });

  final ChatStore store;
  final int docId;
  final String fallbackEmoji;
  final double size;
  final bool animate;
  final TextStyle? fallbackStyle;
  final Widget? fallbackWidget;
  final Color? color;

  @override
  State<AnimatedCustomEmoji> createState() => _AnimatedCustomEmojiState();
}

class _AnimatedCustomEmojiState extends State<AnimatedCustomEmoji> {
  final ValueNotifier<int> _frameVersion = ValueNotifier<int>(0);
  bool _capturedStatic = false;
  bool _tickerEnabled = true;
  int _lastTickMs = 0;

  void _onFrameTick() {
    if (!mounted) {
      return;
    }
    final policy = PerformanceController.instance.policy;
    final active =
        widget.animate && _tickerEnabled && policy.allowCustomEmojiAnimation;
    if (!active && _capturedStatic) {
      return;
    }
    if (active) {
      final minIntervalMs =
          policy.maxStickerFps > 0 ? (1000 ~/ policy.maxStickerFps) : 1000;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (_lastTickMs != 0 && nowMs - _lastTickMs < minIntervalMs) {
        return;
      }
      _lastTickMs = nowMs;
    }
    _frameVersion.value = _frameVersion.value + 1;
  }

  int _targetPx(double size) {
    final scale = PerformanceController.instance.policy.decodeScaleFactor;
    return (size * scale).round().clamp(24, 128);
  }

  @override
  void initState() {
    super.initState();
    if (widget.docId != 0) {
      widget.store.customEmojiNotifier(widget.docId).addListener(_onFrameTick);
      widget.store.acquireCustomEmoji(
        widget.docId,
        sizePx: _targetPx(widget.size),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.of(context);
    final resumed = !_tickerEnabled && enabled;
    _tickerEnabled = enabled;
    if (resumed) {
      _capturedStatic = false;
      _lastTickMs = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _frameVersion.value = _frameVersion.value + 1;
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedCustomEmoji oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.docId != widget.docId || oldWidget.store != widget.store) {
      if (oldWidget.docId != 0) {
        oldWidget.store
            .customEmojiNotifier(oldWidget.docId)
            .removeListener(_onFrameTick);
        oldWidget.store.releaseCustomEmoji(oldWidget.docId);
      }
      _capturedStatic = false;
      _lastTickMs = 0;
      if (widget.docId != 0) {
        widget.store.customEmojiNotifier(widget.docId).addListener(_onFrameTick);
        widget.store.acquireCustomEmoji(
          widget.docId,
          sizePx: _targetPx(widget.size),
        );
      }
    } else if (oldWidget.animate != widget.animate ||
        oldWidget.size != widget.size) {
      _capturedStatic = false;
      _lastTickMs = 0;
    }
  }

  @override
  void dispose() {
    if (widget.docId != 0) {
      widget.store.customEmojiNotifier(widget.docId).removeListener(_onFrameTick);
      widget.store.releaseCustomEmoji(widget.docId);
    }
    _frameVersion.dispose();
    super.dispose();
  }

  Widget _buildFallback() {
    if (widget.fallbackEmoji.isNotEmpty) {
      return AppleEmojiGlyph(
        emoji: widget.fallbackEmoji,
        size: widget.size,
        style: widget.fallbackStyle,
      );
    }
    if (widget.fallbackWidget != null) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: Center(child: widget.fallbackWidget),
      );
    }
    return SizedBox(width: widget.size, height: widget.size);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.docId == 0) {
      return _buildFallback();
    }
    final targetPx = _targetPx(widget.size);
    final fallback = _buildFallback();
    return ValueListenableBuilder<int>(
      valueListenable: _frameVersion,
      child: fallback,
      builder: (context, _, fallbackChild) {
        final frame = widget.store.customEmojiFrameFor(
          widget.docId,
          sizePx: targetPx,
        );
        if (frame == null) {
          return fallbackChild!;
        }
        _capturedStatic = true;
        Widget image = RawImage(
          image: frame,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        );
        if (widget.color != null &&
            widget.store.customEmojiIsColored(widget.docId)) {
          image = ColorFiltered(
            colorFilter: ColorFilter.mode(widget.color!, BlendMode.srcIn),
            child: image,
          );
        }
        return RepaintBoundary(
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: image,
          ),
        );
      },
    );
  }
}
