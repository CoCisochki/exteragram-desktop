import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/controllers/texture_registry.dart';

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
  ChatStore? _acquiredStore;
  String? _acquiredKey;
  int _acquiredPeerId = 0;
  int _acquiredMsgId = 0;
  int _acquiredDocId = 0;
  int _acquiredTargetSize = 0;
  bool _acquiredLoop = true;

  @override
  void initState() {
    super.initState();
    _syncStream();
  }

  @override
  void didUpdateWidget(covariant AnimatedMediaFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store ||
        oldWidget.streamKey != widget.streamKey ||
        oldWidget.enabled != widget.enabled ||
        oldWidget.peerId != widget.peerId ||
        oldWidget.msgId != widget.msgId ||
        oldWidget.docId != widget.docId ||
        oldWidget.loop != widget.loop ||
        oldWidget.targetSize != widget.targetSize) {
      _syncStream();
    }
  }

  void _releaseAcquired() {
    if (_acquiredKey != null && _acquiredStore != null) {
      _acquiredStore!.releaseMediaStream(_acquiredKey!);
    }
    _acquiredStore = null;
    _acquiredKey = null;
    _acquiredPeerId = 0;
    _acquiredMsgId = 0;
    _acquiredDocId = 0;
    _acquiredTargetSize = 0;
    _acquiredLoop = true;
  }

  void _syncStream() {
    final needsRelease = _acquiredKey != null &&
        (!widget.enabled ||
            _acquiredStore != widget.store ||
            _acquiredKey != widget.streamKey ||
            _acquiredPeerId != widget.peerId ||
            _acquiredMsgId != widget.msgId ||
            _acquiredDocId != widget.docId ||
            _acquiredLoop != widget.loop ||
            _acquiredTargetSize != widget.targetSize);
    if (needsRelease) {
      _releaseAcquired();
    }
    final canAcquire = widget.enabled &&
        _acquiredKey == null &&
        widget.streamKey.isNotEmpty &&
        (widget.docId != 0 ||
            widget.streamKey.startsWith('dice_res:') ||
            (widget.peerId != 0 && widget.msgId != 0));
    if (canAcquire) {
      _acquiredStore = widget.store;
      _acquiredKey = widget.streamKey;
      _acquiredPeerId = widget.peerId;
      _acquiredMsgId = widget.msgId;
      _acquiredDocId = widget.docId;
      _acquiredTargetSize = widget.targetSize;
      _acquiredLoop = widget.loop;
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
    _releaseAcquired();
    super.dispose();
  }

  Widget _buildFallback(BuildContext context) {
    final bytes = widget.fallbackBytes;
    if (bytes != null) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final w = widget.width;
      final h = widget.height;
      final hasW = w != null && w.isFinite && w > 0;
      final hasH = h != null && h.isFinite && h > 0;
      final fallbackSize = (widget.targetSize * dpr).round().clamp(1, 2048);
      final int? cw;
      final int? ch;
      if (hasW && hasH) {
        if (w >= h) {
          cw = (w * dpr).round().clamp(1, 4096);
          ch = null;
        } else {
          cw = null;
          ch = (h * dpr).round().clamp(1, 4096);
        }
      } else if (hasW) {
        cw = (w * dpr).round().clamp(1, 4096);
        ch = null;
      } else if (hasH) {
        cw = null;
        ch = (h * dpr).round().clamp(1, 4096);
      } else {
        cw = fallbackSize;
        ch = null;
      }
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
      return ValueListenableBuilder<TextureSlot?>(
        valueListenable:
            TextureRegistry.instance.slotFor('frame:${widget.streamKey}'),
        builder: (context, slot, _) {
          if (slot != null && slot.textureId > 0) {
            final tex = FittedBox(
              fit: widget.fit,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: slot.width.toDouble(),
                height: slot.height.toDouble(),
                child: Texture(
                  textureId: slot.textureId,
                  filterQuality: PerformanceController.instance.policy.isPotato
                      ? FilterQuality.low
                      : FilterQuality.medium,
                ),
              ),
            );
            if (widget.width != null || widget.height != null) {
              return SizedBox(
                width: widget.width,
                height: widget.height,
                child: tex,
              );
            }
            return tex;
          }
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
        },
      );
    }
    return _buildFallback(context);
  }
}
