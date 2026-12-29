part of '../bubble_media.dart';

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
