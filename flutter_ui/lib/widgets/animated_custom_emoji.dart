import 'package:flutter/material.dart';

import '../state/chat_store.dart';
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
  });

  final ChatStore store;
  final int docId;
  final String fallbackEmoji;
  final double size;
  final bool animate;
  final TextStyle? fallbackStyle;

  @override
  State<AnimatedCustomEmoji> createState() => _AnimatedCustomEmojiState();
}

class _AnimatedCustomEmojiState extends State<AnimatedCustomEmoji> {
  bool _capturedStatic = false;

  void _onFrameTick() {
    if (!mounted) {
      return;
    }
    if (!widget.animate && _capturedStatic) {
      return;
    }
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    if (widget.docId > 0) {
      widget.store.customEmojiNotifier(widget.docId).addListener(_onFrameTick);
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedCustomEmoji oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.docId != widget.docId || oldWidget.store != widget.store) {
      if (oldWidget.docId > 0) {
        oldWidget.store
            .customEmojiNotifier(oldWidget.docId)
            .removeListener(_onFrameTick);
      }
      _capturedStatic = false;
      if (widget.docId > 0) {
        widget.store.customEmojiNotifier(widget.docId).addListener(_onFrameTick);
      }
    }
  }

  @override
  void dispose() {
    if (widget.docId > 0) {
      widget.store.customEmojiNotifier(widget.docId).removeListener(_onFrameTick);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.docId <= 0) {
      if (widget.fallbackEmoji.isEmpty) {
        return SizedBox(width: widget.size, height: widget.size);
      }
      return AppleEmojiGlyph(
        emoji: widget.fallbackEmoji,
        size: widget.size,
        style: widget.fallbackStyle,
      );
    }
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final targetPx = (widget.size * dpr).round().clamp(16, 128);
    final frame = widget.store.customEmojiFrameFor(
      widget.docId,
      sizePx: targetPx,
    );
    if (frame != null) {
      _capturedStatic = true;
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: RawImage(
          image: frame,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      );
    }
    final png = widget.store.customEmojiById(widget.docId, sizePx: targetPx);
    if (png != null) {
      _capturedStatic = true;
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: Image.memory(
          png,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        ),
      );
    }
    if (widget.fallbackEmoji.isEmpty) {
      return SizedBox(width: widget.size, height: widget.size);
    }
    return AppleEmojiGlyph(
      emoji: widget.fallbackEmoji,
      size: widget.size,
      style: widget.fallbackStyle,
    );
  }
}
