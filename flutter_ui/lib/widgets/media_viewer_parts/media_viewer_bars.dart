part of '../media_viewer_dialog.dart';

extension _MediaViewerBars on _MediaViewerDialogState {
  Widget _buildTopBar(
    BuildContext context, {
    required ChatStore store,
    required ExteraPalette p,
    required ChatMessage msg,
    required String? fontFamily,
    required GlassSurfaceStyle glassSurfaceStyle,
    required GlassOutlineStyle outlineStyle,
    required String senderName,
    required String dateLabel,
    required String counterLabel,
  }) {
    final config = store.config;
    return Positioned(
      top: 16,
      left: 20,
      right: 20,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: GlassSurface(
            palette: p,
            surfaceStyle: glassSurfaceStyle,
            outlineStyle: outlineStyle,
            borderRadius: BorderRadius.circular(20),
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 8,
            ),
            child: Row(
              children: <Widget>[
                PeerAvatar(
                  size: 34,
                  colorIndex: msg.fromColorIndex,
                  initials: _initialsFor(senderName),
                  store: store,
                  peerId: msg.fromId,
                  hasAvatar: msg.fromHasAvatar,
                  avatarCorners: config.avatarCorners,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        senderName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback:
                              ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Row(
                        children: <Widget>[
                          if (dateLabel.isNotEmpty)
                            Flexible(
                              child: Text(
                                dateLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography
                                          .fallbackChain,
                                ),
                              ),
                            ),
                          if (dateLabel.isNotEmpty &&
                              counterLabel.isNotEmpty)
                            Text(
                              '  ·  ',
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 12,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography
                                        .fallbackChain,
                              ),
                            ),
                          if (counterLabel.isNotEmpty)
                            Text(
                              counterLabel,
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography
                                        .fallbackChain,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 0,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _ViewerIconButton(
                          palette: p,
                          icon: 'zoom_out',
                          tooltip: 'Zoom out (-)',
                          onTap: () => _zoomBy(0.8),
                        ),
                        const SizedBox(width: 4),
                        _ViewerIconButton(
                          palette: p,
                          icon: 'zoom_in',
                          tooltip: 'Zoom in (+)',
                          onTap: () => _zoomBy(1.25),
                        ),
                        const SizedBox(width: 4),
                        _ViewerIconButton(
                          palette: p,
                          customIcon: _RotateIcon(
                            size: 18,
                            color: p.textSecondary,
                          ),
                          hoverCustomIcon: _RotateIcon(
                            size: 18,
                            color: p.textPrimary,
                          ),
                          tooltip: 'Rotate 90° (R)',
                          onTap: _rotate90,
                        ),
                        const SizedBox(width: 4),
                        _ViewerIconButton(
                          palette: p,
                          icon: 'chat_bubble',
                          tooltip: 'Show in chat',
                          onTap: () {
                            Navigator.of(context).pop();
                            if (msg.peerId != 0 &&
                                msg.msgId != 0) {
                              store.jumpToMessage(
                                msg.peerId,
                                msg.msgId,
                              );
                            }
                          },
                        ),
                        if (msg.mediaType == 'photo') ...<Widget>[
                          const SizedBox(width: 4),
                          _ViewerIconButton(
                            palette: p,
                            icon: 'copy',
                            tooltip: 'Copy image (Ctrl+C)',
                            onTap: _copyCurrentImage,
                          ),
                        ],
                        const SizedBox(width: 4),
                        _ViewerIconButton(
                          palette: p,
                          icon: 'forward',
                          tooltip: 'Forward',
                          onTap: () => showForwardPickerDialog(
                            context,
                            store,
                            msg,
                          ),
                        ),
                        const SizedBox(width: 4),
                        _ViewerIconButton(
                          palette: p,
                          icon: 'download',
                          tooltip: config.preferOriginalQuality
                              ? 'Save / Download original'
                              : 'Save / Download',
                          onTap: () {
                            if (msg.localFilePath.isNotEmpty) {
                              store.saveMediaToDownloads(msg);
                            } else {
                              store.downloadMedia(msg);
                            }
                          },
                        ),
                        if (_items.length > 1) ...<Widget>[
                          const SizedBox(width: 4),
                          _SaveAllPillButton(
                            palette: p,
                            fontFamily: fontFamily,
                            count: _items.length,
                            onTap: _saveAllMedia,
                          ),
                        ],
                        const SizedBox(width: 4),
                        Builder(
                          key: _deleteBtnKey,
                          builder: (btnCtx) => _ViewerIconButton(
                            palette: p,
                            icon: 'delete',
                            tooltip: 'Delete',
                            onTap: () =>
                                _confirmDeleteCurrent(btnCtx),
                          ),
                        ),
                        const SizedBox(width: 4),
                        _ViewerIconButton(
                          palette: p,
                          icon: 'close',
                          tooltip: 'Close (Esc)',
                          onTap: () =>
                              Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomDock({
    required ChatStore store,
    required ExteraPalette p,
    required ChatMessage msg,
    required String? fontFamily,
    required GlassSurfaceStyle glassSurfaceStyle,
    required GlassOutlineStyle outlineStyle,
    required bool isVideoMsg,
    required bool hasStrip,
  }) {
    return Positioned(
      bottom: 16,
      left: 20,
      right: 20,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (msg.text.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 640,
                maxHeight: 112,
              ),
              child: GlassSurface(
                palette: p,
                surfaceStyle: glassSurfaceStyle,
                outlineStyle: outlineStyle,
                borderRadius: BorderRadius.circular(16),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: SingleChildScrollView(
                  child: SelectableText.rich(
                    _buildCaptionForMessage(
                      msg,
                      p,
                      fontFamily,
                    ),
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13.5,
                      height: 1.38,
                      fontFamily: fontFamily,
                      fontFamilyFallback:
                          ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ),
            ),
          if (isVideoMsg) ...<Widget>[
            if (msg.text.isNotEmpty)
              const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 640,
              ),
              child: ValueListenableBuilder<VideoViewerState>(
                valueListenable:
                    store.videoViewerStateNotifier,
                builder: (context, vs, _) {
                  return _VideoControlsBar(
                    palette: p,
                    surfaceStyle: glassSurfaceStyle,
                    outlineStyle: outlineStyle,
                    fontFamily: fontFamily,
                    state: vs,
                    fallbackDurationMs: msg.durationMs,
                    onTogglePlay: () =>
                        store.videoViewerControl('toggle'),
                    onSeekMs: (ms) =>
                        store.videoViewerControl(
                      'seek_ms',
                      ms.toDouble(),
                    ),
                    onToggleMute: () {
                      if (vs.volume <= 0.01) {
                        final target = _lastNonZeroVolume >
                                0.05
                            ? _lastNonZeroVolume
                            : 1.0;
                        store.videoViewerControl(
                          'volume',
                          target,
                        );
                      } else {
                        _lastNonZeroVolume = vs.volume;
                        store.videoViewerControl(
                          'volume',
                          0.0,
                        );
                      }
                    },
                    onVolumeChanged: (v) {
                      if (v > 0.05) {
                        _lastNonZeroVolume = v;
                      }
                      store.videoViewerControl('volume', v);
                    },
                    onCycleSpeed: () =>
                        store.videoViewerControl(
                      'speed',
                      _nextSpeed(vs.speed),
                    ),
                  );
                },
              ),
            ),
          ],
          if (hasStrip) ...<Widget>[
            if (msg.text.isNotEmpty || isVideoMsg)
              const SizedBox(height: 8),
            _ViewerThumbStrip(
              store: store,
              palette: p,
              surfaceStyle: glassSurfaceStyle,
              outlineStyle: outlineStyle,
              items: _items,
              activeIndex: _index,
              onSelect: _selectIndex,
            ),
          ],
        ],
      ),
    );
  }
}
