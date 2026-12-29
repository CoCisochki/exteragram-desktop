part of '../bubble_media.dart';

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
