import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../animated_custom_emoji.dart';
import '../animated_media_frame.dart';
import '../apple_emoji_atlas.dart';
import '../extera_m3_controls.dart';
import '../media_viewer_dialog.dart';
import '../solar_icon.dart';
import 'bubble_meta.dart';
import 'inline_meta_layout.dart';

String formatMediaDurationMs(int durationMs) {
  final totalSeconds = math.max(0, (durationMs / 1000).round());
  final mins = totalSeconds ~/ 60;
  final secs = totalSeconds % 60;
  return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
}

String formatMediaFileSize(int bytes) {
  if (bytes <= 0) {
    return '';
  }
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kb = bytes / 1024.0;
  if (kb < 1024.0) {
    return '${kb.toStringAsFixed(kb >= 100 ? 0 : 1)} KB';
  }
  final mb = kb / 1024.0;
  if (mb < 1024.0) {
    return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
  }
  final gb = mb / 1024.0;
  return '${gb.toStringAsFixed(2)} GB';
}

Size computeVisualMediaSize(
  int mediaWidth,
  int mediaHeight, {
  double maxWidth = 430.0,
}) {
  final safeMaxW = maxWidth.clamp(210.0, 430.0);
  final ratio = (mediaWidth > 0 && mediaHeight > 0)
      ? (mediaWidth / mediaHeight).clamp(0.45, 3.0)
      : 1.35;
  if (ratio >= 1.0) {
    final w = safeMaxW;
    final h = (w / ratio).clamp(120.0, 400.0);
    return Size(w, h);
  }
  const h = 400.0;
  final w = (h * ratio).clamp(math.min(210.0, safeMaxW), safeMaxW).toDouble();
  return Size(w, h);
}

BorderRadius computePhotoBorderRadius(
  ExteraConfig config,
  BorderRadius bubbleRadius, {
  required bool hasHeaderAbove,
  required bool hasFooterBelow,
}) {
  if (!config.photoBorder) {
    return BorderRadius.only(
      topLeft: hasHeaderAbove ? Radius.zero : bubbleRadius.topLeft,
      topRight: hasHeaderAbove ? Radius.zero : bubbleRadius.topRight,
      bottomLeft: hasFooterBelow ? Radius.zero : bubbleRadius.bottomLeft,
      bottomRight: hasFooterBelow ? Radius.zero : bubbleRadius.bottomRight,
    );
  }

  const innerTouch = Radius.circular(4.0);
  Radius inset(Radius r) => r == Radius.zero
      ? const Radius.circular(2.0)
      : Radius.circular(math.max(2.0, r.x - 2.0));

  return BorderRadius.only(
    topLeft: hasHeaderAbove ? innerTouch : inset(bubbleRadius.topLeft),
    topRight: hasHeaderAbove ? innerTouch : inset(bubbleRadius.topRight),
    bottomLeft: hasFooterBelow ? innerTouch : inset(bubbleRadius.bottomLeft),
    bottomRight: hasFooterBelow ? innerTouch : inset(bubbleRadius.bottomRight),
  );
}

Widget _buildDownloadIndicator({
  required double progress,
  required ExteraConfig config,
  double size = 24.0,
}) {
  if (progress <= 0.01 && config.newLoadingStyle) {
    return ExteraM3Loader(color: Colors.white, size: size);
  }
  return SizedBox(
    width: size,
    height: size,
    child: CircularProgressIndicator(
      value: progress > 0.01 ? progress.clamp(0.0, 1.0) : null,
      strokeWidth: 2.3,
      color: Colors.white,
    ),
  );
}

class BubbleVisualMediaFrame extends StatefulWidget {
  const BubbleVisualMediaFrame({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.visualSize,
    required this.photoPad,
    required this.bubbleRadius,
    required this.hasHeaderAbove,
    required this.hasFooterBelow,
    required this.showTimePill,
    required this.forPreview,
    required this.onOpenPhoto,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final Size visualSize;
  final double photoPad;
  final BorderRadius bubbleRadius;
  final bool hasHeaderAbove;
  final bool hasFooterBelow;
  final bool showTimePill;
  final bool forPreview;
  final VoidCallback onOpenPhoto;

  @override
  State<BubbleVisualMediaFrame> createState() =>
      _BubbleVisualMediaFrameState();
}

class _BubbleVisualMediaFrameState extends State<BubbleVisualMediaFrame> {
  bool _spoilerRevealed = false;

  @override
  void didUpdateWidget(covariant BubbleVisualMediaFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.peerId != widget.message.peerId ||
        oldWidget.message.msgId != widget.message.msgId) {
      _spoilerRevealed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final config = widget.config;
    final store = widget.store;
    final textColor = widget.textColor;
    final visualSize = widget.visualSize;
    final photoPad = widget.photoPad;
    final bubbleRadius = widget.bubbleRadius;
    final hasHeaderAbove = widget.hasHeaderAbove;
    final hasFooterBelow = widget.hasFooterBelow;
    final showTimePill = widget.showTimePill;
    final forPreview = widget.forPreview;

    final isPhoto = msg.mediaType == 'photo';
    final isGif = msg.mediaType == 'gif';
    final isVideo = msg.mediaType == 'video';
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final showSpoiler = msg.mediaSpoiler && !_spoilerRevealed;
    final animateVisual = !forPreview &&
        !showSpoiler &&
        store.coreSettings.isAnimationEnabled(PowerSavingBits.animations) &&
        (isGif || (isVideo && msg.localFilePath.isNotEmpty));

    final badgeLabel = isGif
        ? 'GIF'
        : (msg.durationMs > 0 ? formatMediaDurationMs(msg.durationMs) : 'Video');

    final mediaListenable = isPhoto
        ? store.photoNotifier(msg.peerId, msg.msgId)
        : store.docThumbNotifier(msg.peerId, msg.msgId);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheW = math.max(64, (visualSize.width * dpr).round());

    final p = widget.palette;
    final frameBg = Color.alphaBlend(
      Colors.black.withValues(alpha: p.isDark ? 0.30 : 0.08),
      widget.isOut ? p.outBubble : p.inBubble,
    );

    return SelectionContainer.disabled(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          photoPad,
          hasHeaderAbove ? 0.0 : photoPad,
          photoPad,
          hasFooterBelow ? 0.0 : photoPad,
        ),
        child: MouseRegion(
          cursor: forPreview ? MouseCursor.defer : SystemMouseCursors.click,
          child: GestureDetector(
            onTap: forPreview
                ? null
                : () {
                    if (showSpoiler) {
                      setState(() => _spoilerRevealed = true);
                      return;
                    }
                    if (isPhoto || isVideo) {
                      widget.onOpenPhoto();
                    } else {
                      final groupedGallery = msg.groupedId != 0
                          ? (store.visibleMessages
                              .where((m) =>
                                  !m.isService &&
                                  m.groupedId == msg.groupedId &&
                                  (m.mediaType == 'photo' ||
                                      m.mediaType == 'video' ||
                                      m.mediaType == 'gif'))
                              .toList()
                            ..sort((a, b) => a.msgId.compareTo(b.msgId)))
                          : null;
                      showMediaViewerDialog(
                        context,
                        store,
                        initialMessage: msg,
                        galleryMessages:
                            (groupedGallery != null && groupedGallery.length > 1)
                                ? groupedGallery
                                : null,
                      );
                    }
                  },
            child: ClipRRect(
              borderRadius: computePhotoBorderRadius(
                config,
                bubbleRadius,
                hasHeaderAbove: hasHeaderAbove,
                hasFooterBelow: hasFooterBelow,
              ),
              child: ColoredBox(
                color: frameBg,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    SizedBox(
                      width: visualSize.width,
                      height: visualSize.height,
                      child: ValueListenableBuilder<int>(
                        valueListenable: mediaListenable,
                        builder: (context, _, __) {
                          final mediaBytes = isPhoto
                              ? store.photoFor(msg.peerId, msg.msgId)
                              : store.docThumbFor(msg.peerId, msg.msgId);
                          if (animateVisual) {
                            return AnimatedMediaFrame(
                              store: store,
                              streamKey: 'msg:${msg.peerId}:${msg.msgId}',
                              peerId: msg.peerId,
                              msgId: msg.msgId,
                              targetSize: math.max(
                                visualSize.width.round(),
                                visualSize.height.round(),
                              ),
                              loop: true,
                              enabled: true,
                              fallbackBytes: mediaBytes,
                              width: visualSize.width,
                              height: visualSize.height,
                              fit: BoxFit.cover,
                              placeholder: ColoredBox(
                                color: textColor.withValues(alpha: 0.1),
                                child: Center(
                                  child: SolarIcon(
                                    isGif ? 'gif' : 'video',
                                    size: 30,
                                    color: textColor.withValues(alpha: 0.65),
                                  ),
                                ),
                              ),
                            );
                          }
                          if (mediaBytes != null) {
                            return Image.memory(
                              mediaBytes,
                              width: visualSize.width,
                              height: visualSize.height,
                              cacheWidth: cacheW,
                              fit: isPhoto ? BoxFit.contain : BoxFit.cover,
                              gaplessPlayback: true,
                              errorBuilder: (_, __, ___) => ColoredBox(
                                color: textColor.withValues(alpha: 0.1),
                                child: Center(
                                  child: SolarIcon(
                                    isPhoto
                                        ? 'photo'
                                        : (isGif ? 'gif' : 'video'),
                                    size: 30,
                                    color: textColor.withValues(alpha: 0.35),
                                  ),
                                ),
                              ),
                            );
                          }
                          return ColoredBox(
                            color: textColor.withValues(alpha: 0.1),
                            child: Center(
                              child: SolarIcon(
                                isPhoto ? 'photo' : (isGif ? 'gif' : 'video'),
                                size: 30,
                                color: textColor.withValues(alpha: 0.65),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    if (isGif || isVideo) ...<Widget>[
                    Positioned(
                      left: 7,
                      top: 7,
                      child: BubbleFrostedBadge(
                        child: Text(
                          badgeLabel,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                    if (msg.isDownloading || msg.localFilePath.isEmpty)
                      Positioned.fill(
                        child: Center(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: (forPreview || msg.isDownloading)
                                ? null
                                : () => store.downloadMedia(msg),
                            child: BubbleFrostedCircleOverlay(
                              size: 46,
                              child: msg.isDownloading
                                  ? _buildDownloadIndicator(
                                      progress: msg.downloadProgress,
                                      config: config,
                                    )
                                  : const SolarIcon(
                                      'download',
                                      size: 22,
                                      color: Colors.white,
                                    ),
                            ),
                          ),
                        ),
                      )
                    else ...<Widget>[
                      if (isVideo)
                        const Positioned.fill(
                          child: Center(
                            child: BubbleFrostedCircleOverlay(
                              size: 46,
                              child: SolarIcon(
                                'play',
                                size: 22,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        right: 7,
                        top: 7,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: forPreview
                              ? null
                              : () => store.saveMediaToDownloads(msg),
                          child: const BubbleFrostedCircleOverlay(
                            size: 28,
                            child: SolarIcon(
                              'save',
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                  if (showTimePill)
                    Positioned(
                      right: 7,
                      bottom: 7,
                      child: BubbleMediaTimePill(
                        message: msg,
                        config: config,
                        store: store,
                        forPreview: forPreview,
                      ),
                    ),
                  if (msg.mediaSpoiler)
                    Positioned.fill(
                      child: BubbleAnimatedSpoilerOverlay(
                        revealed: _spoilerRevealed,
                        animate: !forPreview &&
                            store.coreSettings.isAnimationEnabled(
                              PowerSavingBits.chatSpoiler,
                            ),
                        seed: msg.msgId ^ msg.peerId,
                        fontFamily: fontFamily,
                      ),
                    ),
                  if (msg.mediaSpoiler && _spoilerRevealed && !forPreview)
                    Positioned(
                      right: 7,
                      bottom: showTimePill ? 32 : 7,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _spoilerRevealed = false),
                        child: const BubbleFrostedCircleOverlay(
                          size: 26,
                          child: SolarIcon(
                            'eye_off',
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BubbleVideoNoteCircle extends StatelessWidget {
  const BubbleVideoNoteCircle({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final msg = message;
    final p = palette;
    final isOut = msg.isOut;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final animateRound = !forPreview &&
        msg.localFilePath.isNotEmpty &&
        store.coreSettings.isAnimationEnabled(PowerSavingBits.animations);
    final cachePx = math.max(
      64,
      (200.0 * MediaQuery.devicePixelRatioOf(context)).round(),
    );

    return ValueListenableBuilder<AudioPlayerState>(
      valueListenable: store.audioPlayerStateNotifier,
      builder: (context, ap, _) {
        final isMatched = ap.active &&
            !ap.stopped &&
            ap.peerId == msg.peerId &&
            ap.msgId == msg.msgId;
        final isPlaying = isMatched && ap.playing && !ap.paused;
        final totalMs =
            (isMatched && ap.durationMs > 0) ? ap.durationMs : msg.durationMs;
        final posMs = isMatched && totalMs > 0
            ? ap.positionMs.clamp(0, totalMs)
            : 0;
        final progress01 =
            (isMatched && totalMs > 0) ? (posMs / totalMs).clamp(0.0, 1.0) : 0.0;
        final durationLabel = isMatched && totalMs > 0
            ? formatMediaDurationMs(posMs)
            : (totalMs > 0 ? formatMediaDurationMs(totalMs) : '00:00');

        return MouseRegion(
          cursor: forPreview ? MouseCursor.defer : SystemMouseCursors.click,
          child: GestureDetector(
            onTap: forPreview
                ? null
                : () {
                    if (msg.localFilePath.isEmpty && !msg.isDownloading) {
                      store.downloadMedia(msg);
                    } else if (!msg.isDownloading) {
                      store.toggleVoicePlayPause(msg);
                    }
                  },
            child: SizedBox(
              width: 200,
              height: 200,
              child: Stack(
                children: <Widget>[
                  ClipOval(
                    child: SizedBox(
                      width: 200,
                      height: 200,
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          ValueListenableBuilder<int>(
                            valueListenable:
                                store.docThumbNotifier(msg.peerId, msg.msgId),
                            builder: (context, _, __) {
                              final thumbBytes =
                                  store.docThumbFor(msg.peerId, msg.msgId);
                              Widget buildIdle() {
                                if (animateRound) {
                                  return AnimatedMediaFrame(
                                    store: store,
                                    streamKey: 'msg:${msg.peerId}:${msg.msgId}',
                                    peerId: msg.peerId,
                                    msgId: msg.msgId,
                                    targetSize: 200,
                                    loop: true,
                                    enabled: true,
                                    fallbackBytes: thumbBytes,
                                    width: 200,
                                    height: 200,
                                    fit: BoxFit.cover,
                                  );
                                }
                                if (thumbBytes != null) {
                                  return Image.memory(
                                    thumbBytes,
                                    width: 200,
                                    height: 200,
                                    cacheWidth: cachePx,
                                    cacheHeight: cachePx,
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                    errorBuilder: (_, __, ___) => ColoredBox(
                                      color: (isOut ? p.outBubble : p.elevatedBg)
                                          .withValues(alpha: 0.72),
                                      child: Center(
                                        child: SolarIcon(
                                          'video',
                                          size: 38,
                                          color: p.iconSecondary
                                              .withValues(alpha: 0.78),
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                return ColoredBox(
                                  color: (isOut ? p.outBubble : p.elevatedBg)
                                      .withValues(alpha: 0.72),
                                  child: Center(
                                    child: SolarIcon(
                                      'video',
                                      size: 38,
                                      color: p.iconSecondary
                                          .withValues(alpha: 0.78),
                                    ),
                                  ),
                                );
                              }

                              if (isPlaying) {
                                final vnoteKey =
                                    'vnote:${msg.peerId}:${msg.msgId}';
                                return ValueListenableBuilder<int>(
                                  valueListenable:
                                      store.streamFrameNotifier(vnoteKey),
                                  builder: (context, _, __) {
                                    final frame =
                                        store.streamFrameFor(vnoteKey);
                                    if (frame != null) {
                                      return RawImage(
                                        image: frame,
                                        width: 200,
                                        height: 200,
                                        fit: BoxFit.cover,
                                        filterQuality: FilterQuality.medium,
                                      );
                                    }
                                    return buildIdle();
                                  },
                                );
                              }
                              return buildIdle();
                            },
                          ),
                          if (msg.isDownloading)
                            Center(
                              child: BubbleFrostedCircleOverlay(
                                size: 46,
                                child: _buildDownloadIndicator(
                                  progress: msg.downloadProgress,
                                  config: config,
                                ),
                              ),
                            )
                          else if (!isPlaying)
                            const Center(
                              child: BubbleFrostedCircleOverlay(
                                size: 46,
                                child: SolarIcon(
                                  'play',
                                  size: 22,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (isMatched)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _CircularProgressRingPainter(
                            progress01: progress01,
                            color: isOut ? Colors.white : p.accent,
                            trackColor: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 2,
                    bottom: 2,
                    child: BubbleFrostedBadge(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SolarIcon(
                            isPlaying ? 'unmute' : 'mute',
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            durationLabel,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                              fontFamily: fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!forPreview && msg.localFilePath.isNotEmpty)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => showMediaViewerDialog(
                          context,
                          store,
                          initialMessage: msg,
                        ),
                        child: const BubbleFrostedCircleOverlay(
                          size: 28,
                          child: SolarIcon(
                            'maximize',
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class BubbleVoiceMessage extends StatefulWidget {
  const BubbleVoiceMessage({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.reserveBottomRightMeta,
    required this.metaReserveWidth,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool reserveBottomRightMeta;
  final double metaReserveWidth;
  final bool forPreview;

  @override
  State<BubbleVoiceMessage> createState() => _BubbleVoiceMessageState();
}

class _BubbleVoiceMessageState extends State<BubbleVoiceMessage> {
  bool _transcriptExpanded = true;

  double _nextSpeed(double speed) {
    if (speed < 1.25) return 1.5;
    if (speed < 1.75) return 2.0;
    return 1.0;
  }

  String _speedLabel(double speed) {
    if ((speed - 1.5).abs() < 0.1) return '1.5x';
    if ((speed - 2.0).abs() < 0.1) return '2x';
    return '1x';
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final p = widget.palette;
    final config = widget.config;
    final store = widget.store;
    final textColor = widget.textColor;
    final isOut = widget.isOut;
    final forPreview = widget.forPreview;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final buttonBg = isOut ? Colors.white.withValues(alpha: 0.24) : p.accent;
    final playedColor = isOut ? Colors.white : p.accent;
    final unplayedColor = isOut
        ? Colors.white.withValues(alpha: 0.34)
        : p.textSecondary.withValues(alpha: 0.34);

    void seekAt(double dx, double width) {
      if (forPreview || width <= 0) {
        return;
      }
      store.seekVoice(msg, (dx / width).clamp(0.0, 1.0));
    }

    return ValueListenableBuilder<AudioPlayerState>(
      valueListenable: store.audioPlayerStateNotifier,
      builder: (context, ap, _) {
        final vp = store.voicePlaybackNotifier.value;
        final apMatched =
            ap.active && ap.peerId == msg.peerId && ap.msgId == msg.msgId;
        final vpMatched =
            vp != null && vp.peerId == msg.peerId && vp.msgId == msg.msgId;
        final isActive =
            apMatched ? !ap.stopped : (vpMatched && !vp.stopped);
        final isPlaying = apMatched
            ? (isActive && ap.playing && !ap.paused)
            : (vpMatched && isActive && vp.playing && !vp.paused);
        final totalMs = apMatched && ap.durationMs > 0
            ? ap.durationMs
            : (vpMatched && vp.durationMs > 0 ? vp.durationMs : msg.durationMs);
        final rawPos = apMatched ? ap.positionMs : (vpMatched ? vp.positionMs : 0);
        final positionMs = isActive
            ? rawPos.clamp(0, totalMs > 0 ? totalMs : rawPos)
            : 0;
        final progress01 = (isActive && totalMs > 0)
            ? (positionMs / totalMs).clamp(0.0, 1.0)
            : 0.0;
        final speed = apMatched ? ap.speed : 1.0;

        final durationText = isActive && totalMs > 0
            ? '${formatMediaDurationMs(positionMs)} / ${formatMediaDurationMs(totalMs)}'
            : formatMediaDurationMs(totalMs);

        final hasTranscript = msg.transcribedText.isNotEmpty;
        final pillBg = isOut
            ? Colors.white.withValues(alpha: 0.18)
            : p.accentSoft;
        final pillFg = isOut ? Colors.white : p.accent;

        return SelectionContainer.disabled(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 244, maxWidth: 312),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    MouseRegion(
                      cursor: forPreview
                          ? MouseCursor.defer
                          : SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: forPreview
                            ? null
                            : () => store.toggleVoicePlayPause(msg),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: buttonBg,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: SolarIcon(
                            isPlaying ? 'pause' : 'play',
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          SizedBox(
                            height: 24,
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                return MouseRegion(
                                  cursor: forPreview
                                      ? MouseCursor.defer
                                      : SystemMouseCursors.click,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTapDown: forPreview
                                        ? null
                                        : (details) => seekAt(
                                              details.localPosition.dx,
                                              constraints.maxWidth,
                                            ),
                                    onHorizontalDragUpdate: forPreview
                                        ? null
                                        : (details) => seekAt(
                                              details.localPosition.dx,
                                              constraints.maxWidth,
                                            ),
                                    child: CustomPaint(
                                      size: Size(constraints.maxWidth, 24),
                                      painter: BubbleVoiceWaveformPainter(
                                        waveform: msg.waveform,
                                        progress01: progress01,
                                        playedColor: playedColor,
                                        unplayedColor: unplayedColor,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 4),
                          Padding(
                            padding: EdgeInsets.only(
                              right: widget.reserveBottomRightMeta &&
                                      !(hasTranscript && _transcriptExpanded)
                                  ? widget.metaReserveWidth + 4
                                  : 0,
                            ),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    durationText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: textColor.withValues(alpha: 0.78),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      fontFeatures: const <FontFeature>[
                                        FontFeature.tabularFigures(),
                                      ],
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                                if (!forPreview && isActive) ...<Widget>[
                                  const SizedBox(width: 6),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => store.playerSetSpeed(
                                      _nextSpeed(speed),
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: pillBg,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        _speedLabel(speed),
                                        style: TextStyle(
                                          color: pillFg,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: const <FontFeature>[
                                            FontFeature.tabularFigures(),
                                          ],
                                          fontFamily: fontFamily,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                                if (!forPreview) ...<Widget>[
                                  const SizedBox(width: 5),
                                  Tooltip(
                                    message: hasTranscript
                                        ? (_transcriptExpanded
                                            ? 'Hide transcript'
                                            : 'Show transcript')
                                        : 'Transcribe voice',
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        if (hasTranscript) {
                                          setState(
                                            () => _transcriptExpanded =
                                                !_transcriptExpanded,
                                          );
                                        } else if (!msg.transcribePending) {
                                          store.transcribeVoice(
                                            msg.peerId,
                                            msg.msgId,
                                          );
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: pillBg,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: msg.transcribePending
                                            ? SizedBox(
                                                width: 12,
                                                height: 12,
                                                child: ExteraM3Loader(
                                                  color: pillFg,
                                                  size: 12,
                                                  enabled:
                                                      config.newLoadingStyle,
                                                ),
                                              )
                                            : Text(
                                                'A→',
                                                style: TextStyle(
                                                  color: pillFg,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  fontFamily: fontFamily,
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (hasTranscript && _transcriptExpanded) ...<Widget>[
                  const SizedBox(height: 6),
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      9,
                      6,
                      widget.reserveBottomRightMeta
                          ? widget.metaReserveWidth + 8
                          : 9,
                      6,
                    ),
                    decoration: BoxDecoration(
                      color: isOut
                          ? Colors.white.withValues(alpha: 0.12)
                          : p.searchBg.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      msg.transcribedText,
                      style: TextStyle(
                        color: textColor.withValues(alpha: 0.92),
                        fontSize: 12.6,
                        height: 1.32,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class BubbleAudioCard extends StatelessWidget {
  const BubbleAudioCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.reserveBottomRightMeta,
    required this.metaReserveWidth,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool reserveBottomRightMeta;
  final double metaReserveWidth;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final msg = message;
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final title = msg.audioTitle.trim().isNotEmpty
        ? msg.audioTitle.trim()
        : (msg.fileName.trim().isNotEmpty ? msg.fileName.trim() : 'Audio');
    final performer = msg.audioPerformer.trim().isNotEmpty
        ? msg.audioPerformer.trim()
        : formatMediaFileSize(msg.fileSize);
    final buttonBg = isOut ? Colors.white.withValues(alpha: 0.22) : p.accent;

    return ValueListenableBuilder<AudioPlayerState>(
      valueListenable: store.audioPlayerStateNotifier,
      builder: (context, ap, _) {
        final isMatched = ap.active &&
            !ap.stopped &&
            ap.peerId == msg.peerId &&
            ap.msgId == msg.msgId;
        final isPlaying = isMatched && ap.playing && !ap.paused;
        final totalMs =
            (isMatched && ap.durationMs > 0) ? ap.durationMs : msg.durationMs;
        final posMs =
            isMatched && totalMs > 0 ? ap.positionMs.clamp(0, totalMs) : 0;
        final progress01 =
            (isMatched && totalMs > 0) ? (posMs / totalMs).clamp(0.0, 1.0) : 0.0;
        final durText = isMatched && totalMs > 0
            ? '${formatMediaDurationMs(posMs)} / ${formatMediaDurationMs(totalMs)}'
            : (totalMs > 0 ? formatMediaDurationMs(totalMs) : '');
        final subtitle = <String>[
          if (performer.isNotEmpty) performer,
          if (durText.isNotEmpty) durText,
        ].join(' · ');

        return SelectionContainer.disabled(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 230, maxWidth: 312),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    MouseRegion(
                      cursor: forPreview
                          ? MouseCursor.defer
                          : SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: forPreview
                            ? null
                            : () => store.toggleVoicePlayPause(msg),
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Stack(
                            alignment: Alignment.center,
                            children: <Widget>[
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: buttonBg,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: SolarIcon(
                                  isPlaying ? 'pause' : 'play',
                                  size: 18,
                                  color: Colors.white,
                                ),
                              ),
                              if (msg.isDownloading)
                                _buildDownloadIndicator(
                                  progress: msg.downloadProgress,
                                  config: config,
                                  size: 38,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Padding(
                            padding: EdgeInsets.only(
                              right: reserveBottomRightMeta && !isMatched
                                  ? metaReserveWidth + 4
                                  : 0,
                            ),
                            child: Text(
                              subtitle.isNotEmpty ? subtitle : 'Audio track',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: textColor.withValues(alpha: 0.74),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (isMatched && totalMs > 0) ...<Widget>[
                  const SizedBox(height: 7),
                  Padding(
                    padding: EdgeInsets.only(
                      right: reserveBottomRightMeta ? metaReserveWidth + 4 : 0,
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        void seekAt(double dx) {
                          if (forPreview || w <= 0) return;
                          store.seekVoice(msg, (dx / w).clamp(0.0, 1.0));
                        }

                        return MouseRegion(
                          cursor: forPreview
                              ? MouseCursor.defer
                              : SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (d) => seekAt(d.localPosition.dx),
                            onHorizontalDragUpdate: (d) =>
                                seekAt(d.localPosition.dx),
                            child: SizedBox(
                              height: 14,
                              child: Center(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: Container(
                                    height: 3.5,
                                    color: isOut
                                        ? Colors.white.withValues(alpha: 0.28)
                                        : p.textSecondary.withValues(alpha: 0.24),
                                    alignment: Alignment.centerLeft,
                                    child: FractionallySizedBox(
                                      widthFactor: progress01,
                                      heightFactor: 1.0,
                                      child: ColoredBox(
                                        color: isOut ? Colors.white : p.accent,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class BubbleDocumentCard extends StatelessWidget {
  const BubbleDocumentCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.reserveBottomRightMeta,
    required this.metaReserveWidth,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool reserveBottomRightMeta;
  final double metaReserveWidth;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final msg = message;
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final isCached = msg.localFilePath.isNotEmpty;
    final title = msg.fileName.isNotEmpty
        ? msg.fileName
        : (msg.mediaLabel.isNotEmpty ? msg.mediaLabel : 'Document');
    final sizeStr = formatMediaFileSize(msg.fileSize);
    final statusStr = msg.isDownloading
        ? (msg.downloadProgress > 0
            ? '${(msg.downloadProgress * 100).round()}%'
            : 'Downloading')
        : (isCached ? 'Saved' : '');
    final subtitleParts = <String>[
      if (sizeStr.isNotEmpty) sizeStr,
      if (statusStr.isNotEmpty) statusStr,
    ];
    final subtitle = subtitleParts.isNotEmpty
        ? subtitleParts.join(' · ')
        : (msg.mimeType.isNotEmpty ? msg.mimeType : 'File');

    final badgeBg = isOut ? Colors.white.withValues(alpha: 0.22) : p.accent;
    final String iconName;
    if (msg.isDownloading) {
      iconName = 'download';
    } else if (isCached) {
      iconName = 'save';
    } else if (msg.fileSize > 0) {
      iconName = 'download';
    } else {
      iconName = 'file';
    }

    return SelectionContainer.disabled(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 210, maxWidth: 310),
        child: MouseRegion(
          cursor: forPreview ? MouseCursor.defer : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: forPreview
                ? null
                : () {
                    if (isCached) {
                      store.saveMediaToDownloads(msg);
                    } else {
                      store.downloadMedia(msg);
                    }
                  },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                SizedBox(
                  width: 40,
                  height: 40,
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: badgeBg,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: SolarIcon(
                          iconName,
                          size: 19,
                          color: Colors.white,
                        ),
                      ),
                      if (msg.isDownloading)
                        _buildDownloadIndicator(
                          progress: msg.downloadProgress,
                          config: config,
                          size: 38,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Padding(
                        padding: EdgeInsets.only(
                          right:
                              reserveBottomRightMeta ? metaReserveWidth + 4 : 0,
                        ),
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor.withValues(alpha: 0.72),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BubbleMediaChip extends StatelessWidget {
  const BubbleMediaChip({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.textColor,
    required this.isOut,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final Color textColor;
  final bool isOut;

  @override
  Widget build(BuildContext context) {
    final msg = message;
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final iconName = switch (msg.mediaType) {
      'video' || 'round' => 'video',
      'voice' => 'mic',
      'photo' || 'sticker' => 'photo',
      _ => 'file',
    };
    final label = msg.mediaLabel.isNotEmpty
        ? msg.mediaLabel
        : switch (msg.mediaType) {
            'video' => 'Video',
            'round' => 'Video message',
            'voice' => 'Voice message',
            'sticker' => 'Sticker',
            'document' => 'File',
            _ => msg.mediaType,
          };

    return SelectionContainer.disabled(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: (isOut ? Colors.white : p.accent).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SolarIcon(
              iconName,
              size: 16,
              color: isOut ? Colors.white : p.accent,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BubbleDiceSticker extends StatefulWidget {
  const BubbleDiceSticker({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final bool forPreview;

  @override
  State<BubbleDiceSticker> createState() => _BubbleDiceStickerState();
}

class _BubbleDiceStickerState extends State<BubbleDiceSticker>
    with SingleTickerProviderStateMixin {
  int _replayCount = 0;
  late final AnimationController _confettiCtrl;
  int _lastCelebratedValue = 0;

  @override
  void initState() {
    super.initState();
    _confettiCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (!widget.forPreview &&
        _isMaxRoll(_emoji, widget.message.diceValue)) {
      _lastCelebratedValue = widget.message.diceValue;
    }
  }

  @override
  void didUpdateWidget(covariant BubbleDiceSticker oldWidget) {
    super.didUpdateWidget(oldWidget);
    final prevVal = oldWidget.message.diceValue;
    final nextVal = widget.message.diceValue;
    if (!widget.forPreview &&
        prevVal == 0 &&
        nextVal > 0 &&
        _isMaxRoll(_emoji, nextVal) &&
        _lastCelebratedValue != nextVal &&
        ExteraMotion.animationsEnabled(context)) {
      _lastCelebratedValue = nextVal;
      _confettiCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _confettiCtrl.dispose();
    super.dispose();
  }

  String get _emoji =>
      widget.message.diceEmoji.isNotEmpty ? widget.message.diceEmoji : '🎲';

  static bool _isMaxRoll(String emoji, int value) {
    if (value <= 0) {
      return false;
    }
    switch (emoji) {
      case '🎰':
        return value == 64;
      case '🏀':
      case '⚽':
        return value == 5;
      default:
        return value == 6;
    }
  }

  static String _describeSlot(int value) {
    // Telegram encodes 3 reels as (value - 1) in base 4: bar, grape, lemon, 7.
    if (value < 1 || value > 64) {
      return 'Slot result: $value';
    }
    if (value == 64) {
      return 'Jackpot! 7-7-7';
    }
    const labels = <String>['BAR', 'Grape', 'Lemon', '7'];
    final v = value - 1;
    final r1 = labels[v & 3];
    final r2 = labels[(v >> 2) & 3];
    final r3 = labels[(v >> 4) & 3];
    return 'Slots: $r1 · $r2 · $r3';
  }

  static String _describeRoll(String emoji, int value) {
    if (value <= 0) {
      return 'Rolling…';
    }
    switch (emoji) {
      case '🎰':
        return _describeSlot(value);
      case '🎯':
        return value == 6 ? 'Bullseye! (6/6)' : 'Dart landed: $value/6';
      case '🎳':
        return value == 6 ? 'Strike! (6/6)' : 'Bowling pins: $value/6';
      case '🏀':
        return value == 5
            ? 'Swish! (5/5)'
            : (value == 4 ? 'Scored! (4/5)' : 'Shot missed ($value/5)');
      case '⚽':
        return value == 5
            ? 'Top corner goal! (5/5)'
            : (value >= 3 ? 'Goal! ($value/5)' : 'Shot missed ($value/5)');
      default:
        return value == 6 ? 'Rolled 6 of 6!' : 'Rolled $value of 6';
    }
  }

  Widget _buildDocThumbFallback(int docId, Widget innerFallback) {
    if (docId == 0) {
      return innerFallback;
    }
    widget.store.ensureDocThumbById(docId);
    return ValueListenableBuilder<int>(
      valueListenable: widget.store.docThumbByIdNotifier(docId),
      builder: (context, _, __) {
        final bytes = widget.store.docThumbById(docId);
        if (bytes == null || bytes.isEmpty) {
          return innerFallback;
        }
        return Image.memory(
          bytes,
          width: 156,
          height: 156,
          fit: BoxFit.contain,
          gaplessPlayback: true,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final emoji = _emoji;
    final isRolling = msg.diceValue == 0;

    final multiDocIds = msg.diceDocIds
        .map(parseUint64Id)
        .where((id) => id != 0)
        .toList(growable: false);
    final singleDocId = parseUint64Id(msg.diceDocId);

    final fallback = Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppleEmojiGlyph(emoji: emoji, size: 72),
          if (msg.diceValue > 0) ...<Widget>[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: p.elevatedBg.withValues(alpha: 0.84),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: p.divider.withValues(alpha: 0.5),
                  width: 0.75,
                ),
              ),
              child: Text(
                '${msg.diceValue}',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    final syncKey = isRolling ? 'roll' : 'v${msg.diceValue}:r$_replayCount';
    Widget stickerVisual;
    if (widget.forPreview) {
      stickerVisual = singleDocId != 0
          ? _buildDocThumbFallback(singleDocId, fallback)
          : fallback;
    } else if (multiDocIds.length > 1) {
      stickerVisual = Stack(
        alignment: Alignment.center,
        children: <Widget>[
          for (var i = 0; i < multiDocIds.length; i++)
            Positioned.fill(
              child: AnimatedMediaFrame(
                key: ValueKey<String>(
                  'slot_layer:${msg.peerId}:${msg.msgId}:$i:$syncKey',
                ),
                store: widget.store,
                streamKey:
                    'dice:${msg.peerId}:${msg.msgId}:$i:${multiDocIds[i]}:$syncKey',
                docId: multiDocIds[i],
                targetSize: 156,
                loop: isRolling,
                enabled: true,
                width: 156,
                height: 156,
                fit: BoxFit.contain,
                placeholder: _buildDocThumbFallback(
                  multiDocIds[i],
                  i == 0 ? fallback : const SizedBox.shrink(),
                ),
              ),
            ),
        ],
      );
    } else if (singleDocId != 0) {
      stickerVisual = AnimatedMediaFrame(
        key: ValueKey<String>(
          'dice_layer:${msg.peerId}:${msg.msgId}:$syncKey',
        ),
        store: widget.store,
        streamKey: 'dice:${msg.peerId}:${msg.msgId}:$singleDocId:$syncKey',
        docId: singleDocId,
        targetSize: 156,
        loop: isRolling,
        enabled: true,
        width: 156,
        height: 156,
        fit: BoxFit.contain,
        placeholder: _buildDocThumbFallback(singleDocId, fallback),
      );
    } else if (!widget.forPreview) {
      final resKey = switch (_emoji) {
        '🎯' => 'dart_idle',
        '🏀' => 'bball_idle',
        '⚽' => 'fball_idle',
        '🎰' => 'slot_pull',
        _ => 'dice_idle',
      };
      stickerVisual = AnimatedMediaFrame(
        key: ValueKey<String>(
          'dice_res:${msg.peerId}:${msg.msgId}:$resKey:$_replayCount',
        ),
        store: widget.store,
        streamKey: 'dice_res:$resKey:r$_replayCount',
        docId: 0,
        targetSize: 156,
        loop: isRolling,
        enabled: true,
        width: 156,
        height: 156,
        fit: BoxFit.contain,
        placeholder: fallback,
      );
    } else {
      stickerVisual = fallback;
    }

    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: widget.forPreview ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.forPreview
              ? null
              : () {
                  setState(() => _replayCount++);
                  if (!isRolling &&
                      _isMaxRoll(emoji, msg.diceValue) &&
                      ExteraMotion.animationsEnabled(context)) {
                    _confettiCtrl.forward(from: 0.0);
                  }
                  widget.store.showToast(_describeRoll(emoji, msg.diceValue));
                },
          child: SizedBox(
            width: 156,
            height: 156,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned.fill(child: stickerVisual),
                if (!widget.forPreview)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _confettiCtrl,
                        builder: (context, _) {
                          if (_confettiCtrl.value <= 0.0 ||
                              _confettiCtrl.value >= 1.0) {
                            return const SizedBox.shrink();
                          }
                          return CustomPaint(
                            painter: _DiceConfettiPainter(
                              progress: _confettiCtrl.value,
                              accent: p.accent,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: BubbleMediaTimePill(
                    message: msg,
                    config: config,
                    store: widget.store,
                    forPreview: widget.forPreview,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DiceConfettiPainter extends CustomPainter {
  const _DiceConfettiPainter({
    required this.progress,
    required this.accent,
  });

  final double progress;
  final Color accent;

  static const List<Color> _palette = <Color>[
    Color(0xFFFFC107),
    Color(0xFFFF5252),
    Color(0xFF4CAF50),
    Color(0xFF448AFF),
    Color(0xFFE040FB),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final eased = Curves.easeOutCubic.transform(progress);
    final alpha = (1.0 - Curves.easeIn.transform(progress)).clamp(0.0, 1.0);
    if (alpha <= 0.01) {
      return;
    }
    const count = 18;
    for (var i = 0; i < count; i++) {
      final angle = (i / count) * math.pi * 2 + (i.isEven ? 0.14 : -0.11);
      final speed = 56.0 + (i % 4) * 14.0;
      final dist = eased * speed;
      final gravity = progress * progress * 34.0;
      final pos = Offset(
        center.dx + math.cos(angle) * dist,
        center.dy + math.sin(angle) * dist - 14.0 * eased + gravity,
      );
      final color = (i % 6 == 0 ? accent : _palette[i % _palette.length])
          .withValues(alpha: alpha * 0.9);
      final paint = Paint()..color = color;
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(angle + progress * (i.isEven ? 4.2 : -3.8));
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 2.8, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-3.5, -1.8, 7.0, 3.6),
            const Radius.circular(1.2),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _DiceConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.accent != accent;
}

class BubbleReactionsRow extends StatelessWidget {
  const BubbleReactionsRow({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.isVisualOnly,
    required this.metaReserveWidth,
    required this.forPreview,
    this.padding,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool isVisualOnly;
  final double metaReserveWidth;
  final bool forPreview;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final animateCe = !forPreview &&
        store.coreSettings.isAnimationEnabled(PowerSavingBits.emojiChat);

    return SelectionContainer.disabled(
      child: Padding(
        padding: padding ??
            EdgeInsets.fromLTRB(
              10,
              isVisualOnly ? 6 : 4,
              isVisualOnly ? 10 : metaReserveWidth + 10,
              6,
            ),
        child: Wrap(
          spacing: 5,
          runSpacing: 4,
          children: <Widget>[
            for (final r in message.reactions)
              MouseRegion(
                cursor: forPreview
                    ? MouseCursor.defer
                    : SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: forPreview
                      ? null
                      : () => store.toggleReaction(
                            message,
                            r.customId != 0 ? 'custom:${r.customId}' : r.emoji,
                          ),
                  child: Container(
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: r.chosen
                          ? (isOut
                              ? Colors.white.withValues(alpha: 0.25)
                              : p.accentSoft)
                          : textColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (r.customId != 0) ...<Widget>[
                          AnimatedCustomEmoji(
                            store: store,
                            docId: r.customId,
                            fallbackEmoji:
                                (r.emoji.isNotEmpty && r.emoji != '*')
                                    ? r.emoji
                                    : '',
                            size: 18,
                            animate: animateCe,
                            fallbackStyle: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ] else if (r.emoji == '*' || r.emoji.isEmpty) ...<Widget>[
                          SolarIcon(
                            'star',
                            size: 14.5,
                            color: r.chosen
                                ? (isOut ? Colors.white : const Color(0xFFFFB74D))
                                : const Color(0xFFFFB74D),
                          ),
                          const SizedBox(width: 3.5),
                        ] else ...<Widget>[
                          AppleEmojiGlyph(
                            emoji: r.emoji,
                            size: 18,
                            style: TextStyle(
                              color: textColor,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          '${r.count}',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CircularProgressRingPainter extends CustomPainter {
  const _CircularProgressRingPainter({
    required this.progress01,
    required this.color,
    required this.trackColor,
  });

  final double progress01;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = 3.0;
    final rect = Rect.fromLTWH(
      stroke * 0.5 + 1.5,
      stroke * 0.5 + 1.5,
      size.width - stroke - 3.0,
      size.height - stroke - 3.0,
    );
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (progress01 > 0.002) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress01.clamp(0.0, 1.0),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CircularProgressRingPainter oldDelegate) {
    return oldDelegate.progress01 != progress01 ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor;
  }
}

class BubbleAnimatedSpoilerOverlay extends StatefulWidget {
  const BubbleAnimatedSpoilerOverlay({
    super.key,
    required this.revealed,
    required this.animate,
    required this.seed,
    required this.fontFamily,
    this.showLabel = true,
  });

  final bool revealed;
  final bool animate;
  final int seed;
  final String fontFamily;
  final bool showLabel;

  @override
  State<BubbleAnimatedSpoilerOverlay> createState() =>
      _BubbleAnimatedSpoilerOverlayState();
}

class _BubbleAnimatedSpoilerOverlayState
    extends State<BubbleAnimatedSpoilerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant BubbleAnimatedSpoilerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate ||
        oldWidget.revealed != widget.revealed) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    final shouldRun = widget.animate && !widget.revealed;
    if (shouldRun && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!shouldRun && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fadeDuration = ExteraMotion.duration(
      context,
      ExteraSprings.smoothDuration,
    );
    return IgnorePointer(
      ignoring: widget.revealed,
      child: AnimatedOpacity(
        opacity: widget.revealed ? 0.0 : 1.0,
        duration: fadeDuration,
        curve: Curves.easeOutCubic,
        child: ClipRect(
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              color: Colors.black.withValues(alpha: 0.30),
              child: CustomPaint(
                painter: _AnimatedSpoilerPainter(
                  progress: _ctrl,
                  seed: widget.seed,
                ),
                child: widget.showLabel
                    ? Center(
                        child: BubbleFrostedBadge(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const SolarIcon(
                                'eye',
                                size: 13,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Tap to reveal',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnimatedSpoilerPainter extends CustomPainter {
  _AnimatedSpoilerPainter({
    required this.progress,
    required this.seed,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final dotPaint = Paint()..style = PaintingStyle.fill;
    final starPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..strokeCap = StrokeCap.round;
    final count = ((size.width * size.height) / 520).round().clamp(36, 150);
    final t = progress.value * math.pi * 2;
    var state = seed == 0 ? 7919 : seed;

    for (var i = 0; i < count; i++) {
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final fx = (state % 1000) / 1000.0;
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final fy = (state % 1000) / 1000.0;
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final speedMult = 1 + (state % 3);
      final phase = (i * 0.6180339887) * math.pi * 2;

      final twinkle = 0.5 + 0.5 * math.sin(t * speedMult + phase);
      final alpha = (0.14 + 0.72 * twinkle * twinkle).clamp(0.0, 1.0);
      final driftX = math.sin(t + phase * 0.7) * 3.5;
      final driftY = math.cos(t + phase * 1.1) * 3.5;
      final x = ((fx * size.width) + driftX).clamp(0.0, size.width);
      final y = ((fy * size.height) + driftY).clamp(0.0, size.height);
      final r = 0.75 + (i % 4) * 0.38;

      if (i % 9 == 0) {
        final arm = r * (1.8 + 0.9 * twinkle);
        starPaint.color = Colors.white.withValues(alpha: alpha * 0.9);
        canvas.drawLine(Offset(x - arm, y), Offset(x + arm, y), starPaint);
        canvas.drawLine(Offset(x, y - arm), Offset(x, y + arm), starPaint);
      } else {
        dotPaint.color = Colors.white.withValues(alpha: alpha);
        canvas.drawCircle(Offset(x, y), r, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AnimatedSpoilerPainter oldDelegate) =>
      oldDelegate.seed != seed;
}

