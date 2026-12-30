part of '../bubble_media.dart';

class BubbleVideoNoteCircle extends StatelessWidget {
  const BubbleVideoNoteCircle({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.forPreview,
    this.maxDiameter = 300.0,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final bool forPreview;
  final double maxDiameter;

  @override
  Widget build(BuildContext context) {
    final msg = message;
    final p = palette;
    final isOut = msg.isOut;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final animateRound = !forPreview &&
        msg.localFilePath.isNotEmpty &&
        store.coreSettings.isAnimationEnabled(PowerSavingBits.animations);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final maxDiam = maxDiameter.isFinite ? math.max(0.0, maxDiameter) : 300.0;
    final collapsedSize = math.min(200.0, maxDiam);

    return ValueListenableBuilder<AudioPlayerState>(
      valueListenable: store.audioPlayerStateNotifier,
      builder: (context, ap, _) {
        final isMatched = ap.active &&
            !ap.stopped &&
            ap.peerId == msg.peerId &&
            ap.msgId == msg.msgId;
        final isPlaying = isMatched && ap.playing && !ap.paused;
        final targetDiameter = (isMatched && !forPreview) ? maxDiam : collapsedSize;
        final cachePx = math.max(64, (targetDiameter * dpr).round());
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
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxDiam,
                maxHeight: maxDiam,
              ),
              child: AnimatedContainer(
                duration: ExteraMotion.duration(
                  context,
                  ExteraSprings.snappyDuration,
                ),
                curve: ExteraMotion.curve(context),
                width: targetDiameter,
                height: targetDiameter,
                child: Stack(
                  children: <Widget>[
                    Positioned.fill(
                      child: ClipOval(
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
                                      targetSize: targetDiameter.round(),
                                      loop: true,
                                      enabled: true,
                                      fallbackBytes: thumbBytes,
                                      fit: BoxFit.cover,
                                    );
                                  }
                                  if (thumbBytes != null) {
                                    return Image.memory(
                                      thumbBytes,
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
                                  return ValueListenableBuilder<TextureSlot?>(
                                    valueListenable: TextureRegistry.instance
                                        .slotFor('frame:$vnoteKey'),
                                    builder: (context, slot, _) {
                                      if (slot != null && slot.textureId > 0) {
                                        return FittedBox(
                                          fit: BoxFit.cover,
                                          clipBehavior: Clip.hardEdge,
                                          child: SizedBox(
                                            width: slot.width.toDouble(),
                                            height: slot.height.toDouble(),
                                            child: Texture(
                                              textureId: slot.textureId,
                                              filterQuality:
                                                  PerformanceController.instance
                                                          .policy.isPotato
                                                      ? FilterQuality.low
                                                      : FilterQuality.medium,
                                            ),
                                          ),
                                        );
                                      }
                                      return ValueListenableBuilder<int>(
                                        valueListenable:
                                            store.streamFrameNotifier(vnoteKey),
                                        builder: (context, _, __) {
                                          final frame =
                                              store.streamFrameFor(vnoteKey);
                                          if (frame != null) {
                                            return RawImage(
                                              image: frame,
                                              fit: BoxFit.cover,
                                              filterQuality: FilterQuality.medium,
                                            );
                                          }
                                          return buildIdle();
                                        },
                                      );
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
                    if (!forPreview)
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
