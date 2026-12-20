import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../state/chat_store.dart';

class AnimatedMediaFrame extends StatefulWidget {
  const AnimatedMediaFrame({
    super.key,
    required this.store,
    required this.streamKey,
    this.peerId = 0,
    this.msgId = 0,
    this.docId = 0,
    this.targetSize = 240,
    this.loop = true,
    this.enabled = true,
    this.fallbackBytes,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.placeholder,
  });

  final ChatStore store;
  final String streamKey;
  final int peerId;
  final int msgId;
  final int docId;
  final int targetSize;
  final bool loop;
  final bool enabled;
  final Uint8List? fallbackBytes;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;

  @override
  State<AnimatedMediaFrame> createState() => _AnimatedMediaFrameState();
}

class _AnimatedMediaFrameState extends State<AnimatedMediaFrame> {
  String? _acquiredKey;

  @override
  void initState() {
    super.initState();
    _syncStream();
  }

  @override
  void didUpdateWidget(covariant AnimatedMediaFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streamKey != widget.streamKey ||
        oldWidget.enabled != widget.enabled ||
        oldWidget.loop != widget.loop ||
        oldWidget.targetSize != widget.targetSize) {
      _syncStream();
    }
  }

  void _syncStream() {
    if (_acquiredKey != null &&
        (!widget.enabled || _acquiredKey != widget.streamKey)) {
      widget.store.releaseMediaStream(_acquiredKey!);
      _acquiredKey = null;
    }
    if (widget.enabled &&
        _acquiredKey == null &&
        widget.streamKey.isNotEmpty) {
      _acquiredKey = widget.streamKey;
      widget.store.acquireMediaStream(
        widget.streamKey,
        peerId: widget.peerId,
        msgId: widget.msgId,
        docId: widget.docId,
        targetSize: widget.targetSize,
        loop: widget.loop,
      );
    }
  }

  @override
  void dispose() {
    if (_acquiredKey != null) {
      widget.store.releaseMediaStream(_acquiredKey!);
      _acquiredKey = null;
    }
    super.dispose();
  }

  Widget _buildFallback(BuildContext context) {
    final bytes = widget.fallbackBytes;
    if (bytes != null) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final cw = widget.width != null ? (widget.width! * dpr).round() : null;
      final ch = widget.height != null ? (widget.height! * dpr).round() : null;
      return Image.memory(
        bytes,
        width: widget.width,
        height: widget.height,
        cacheWidth: cw,
        cacheHeight: ch,
        fit: widget.fit,
        gaplessPlayback: true,
      );
    }
    return widget.placeholder ??
        SizedBox(width: widget.width, height: widget.height);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.enabled && widget.streamKey.isNotEmpty) {
      return ValueListenableBuilder<int>(
        valueListenable: widget.store.streamFrameNotifier(widget.streamKey),
        builder: (context, _, __) {
          final frame = widget.store.streamFrameFor(widget.streamKey);
          if (frame != null) {
            return RawImage(
              image: frame,
              width: widget.width,
              height: widget.height,
              fit: widget.fit,
              filterQuality: FilterQuality.medium,
            );
          }
          return _buildFallback(context);
        },
      );
    }
    return _buildFallback(context);
  }
}
