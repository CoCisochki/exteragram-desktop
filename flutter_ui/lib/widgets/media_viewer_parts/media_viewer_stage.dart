part of '../media_viewer_dialog.dart';

extension _MediaViewerStage on _MediaViewerDialogState {
  Widget _buildStage({
    required ChatStore store,
    required ExteraPalette p,
    required String? fontFamily,
    required GlassSurfaceStyle glassSurfaceStyle,
    required GlassOutlineStyle outlineStyle,
    required BoxConstraints constraints,
    required double bottomPadding,
    required double dragScale,
  }) {
    final config = store.config;
    return Positioned.fill(
      child: Listener(
        onPointerSignal: (signal) {
          if (signal is PointerScrollEvent &&
              signal.scrollDelta.dy != 0) {
            final factor =
                signal.scrollDelta.dy < 0 ? 1.15 : 0.87;
            _zoomAt(factor, signal.localPosition);
          }
        },
        child: PageView.builder(
          controller: _pageCtrl,
          physics: _isZoomed || _items.length <= 1
              ? const NeverScrollableScrollPhysics()
              : const PageScrollPhysics(),
          itemCount: _items.length,
          onPageChanged: (page) =>
              _selectIndex(page, fromPageView: true),
          itemBuilder: (context, pageIdx) {
            final item = _items[pageIdx];
            final maxW = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : MediaQuery.sizeOf(context).width;
            final viewerCacheWidth =
                (maxW * MediaQuery.devicePixelRatioOf(context))
                    .round()
                    .clamp(1, 4096);
            final isCurrentPage = pageIdx == _index;
            final itemIsVideo = _MediaViewerDialogState._isStreamingVideo(item);
            final itemMediaKey = item.mediaType != 'photo'
                ? store.docThumbNotifier(
                    item.peerId,
                    item.msgId,
                  )
                : store.photoNotifier(item.peerId, item.msgId);

            Widget pageMedia = ValueListenableBuilder<int>(
              valueListenable: itemMediaKey,
              builder: (context, _, __) {
                final latestFull = item.mediaType == 'photo'
                    ? store.photoFor(
                        item.peerId,
                        item.msgId,
                        fullSize: true,
                      )
                    : null;
                final latestThumb = item.mediaType != 'photo'
                    ? store.docThumbFor(item.peerId, item.msgId)
                    : store.photoFor(
                        item.peerId,
                        item.msgId,
                        fullSize: false,
                      );
                final displayBytes = latestFull ?? latestThumb;
                final isFullPhotoLoading =
                    item.mediaType == 'photo' &&
                        latestFull == null;

                if (itemIsVideo) {
                  final isRound =
                      item.mediaType == 'video_note' ||
                          item.mediaType == 'round';
                  if (!isCurrentPage) {
                    final previewMedia = displayBytes != null
                        ? Image.memory(
                            displayBytes,
                            cacheWidth: 1280,
                            fit: isRound ? BoxFit.cover : BoxFit.contain,
                            gaplessPlayback: true,
                          )
                        : SizedBox(
                            width: 320,
                            height: isRound ? 320 : 220,
                            child: ColoredBox(
                              color: Colors.black
                                  .withValues(alpha: 0.4),
                            ),
                          );
                    final clippedPreview = ClipRRect(
                      borderRadius: BorderRadius.circular(
                        isRound ? 999 : 14,
                      ),
                      child: previewMedia,
                    );
                    return ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 960,
                        maxHeight: 680,
                      ),
                      child: isRound
                          ? AspectRatio(
                              aspectRatio: 1,
                              child: clippedPreview,
                            )
                          : clippedPreview,
                    );
                  }
                  final viewerContent =
                      ValueListenableBuilder<TextureSlot?>(
                        valueListenable: TextureRegistry
                            .instance
                            .slotFor('frame:vview'),
                        builder: (context, slot, _) {
                          final hasTex = slot != null &&
                              slot.textureId > 0;
                          Widget buildViewer(ui.Image? frame) {
                            return ValueListenableBuilder<
                                VideoViewerState>(
                              valueListenable: store
                                  .videoViewerStateNotifier,
                              builder: (context, vs, _) {
                                Widget mediaBody;
                                if (hasTex) {
                                  mediaBody = FittedBox(
                                    fit: isRound
                                        ? BoxFit.cover
                                        : BoxFit.contain,
                                    clipBehavior: Clip.hardEdge,
                                    child: SizedBox(
                                      width:
                                          slot.width.toDouble(),
                                      height: slot.height
                                          .toDouble(),
                                      child: Texture(
                                        textureId:
                                            slot.textureId,
                                        filterQuality:
                                            PerformanceController
                                                    .instance
                                                    .policy
                                                    .isPotato
                                                ? FilterQuality
                                                    .low
                                                : FilterQuality
                                                    .medium,
                                      ),
                                    ),
                                  );
                                } else if (frame != null) {
                                  mediaBody = RawImage(
                                    image: frame,
                                    fit: isRound
                                        ? BoxFit.cover
                                        : BoxFit.contain,
                                    filterQuality:
                                        FilterQuality.medium,
                                  );
                                } else if (displayBytes !=
                                    null) {
                                  mediaBody = Image.memory(
                                    displayBytes,
                                    cacheWidth: viewerCacheWidth,
                                    fit: isRound
                                        ? BoxFit.cover
                                        : BoxFit.contain,
                                    gaplessPlayback: true,
                                    errorBuilder: (_, __, ___) => SizedBox(
                                      width: 320,
                                      height: isRound ? 320 : 220,
                                      child: ColoredBox(
                                        color: Colors.black
                                            .withValues(alpha: 0.4),
                                      ),
                                    ),
                                  );
                                } else {
                                  mediaBody = SizedBox(
                                    width: 320,
                                    height: isRound ? 320 : 220,
                                    child: ColoredBox(
                                      color: Colors.black
                                          .withValues(
                                        alpha: 0.4,
                                      ),
                                    ),
                                  );
                                }
                                return Stack(
                                  alignment: Alignment.center,
                                  children: <Widget>[
                                    if (isRound)
                                      SizedBox.expand(child: mediaBody)
                                    else
                                      mediaBody,
                                    if ((!hasTex &&
                                            frame == null) ||
                                        vs.buffering)
                                      GlassSurface(
                                        palette: p,
                                        surfaceStyle:
                                            glassSurfaceStyle,
                                        outlineStyle:
                                            outlineStyle,
                                        borderRadius:
                                            BorderRadius
                                                .circular(
                                          999,
                                        ),
                                        padding:
                                            const EdgeInsets
                                                .all(
                                          10,
                                        ),
                                        child: ExteraM3Loader(
                                          color: p.accent,
                                          size: 26,
                                          enabled: config
                                              .newLoadingStyle,
                                        ),
                                      ),
                                    if (vs.error.isNotEmpty)
                                      Positioned(
                                        bottom: 12,
                                        child: GlassSurface(
                                          palette: p,
                                          surfaceStyle:
                                              glassSurfaceStyle,
                                          outlineStyle:
                                              outlineStyle,
                                          borderRadius:
                                              BorderRadius
                                                  .circular(
                                            12,
                                          ),
                                          padding:
                                              const EdgeInsets
                                                  .symmetric(
                                            horizontal: 12,
                                            vertical: 6,
                                          ),
                                          child: Text(
                                            vs.error,
                                            style: TextStyle(
                                              color: p.danger,
                                              fontSize: 12,
                                              fontFamily:
                                                  fontFamily,
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (_seekFeedbackSec != null)
                                      Positioned(
                                        left:
                                            _seekFeedbackSec! <
                                                    0
                                                ? 24
                                                : null,
                                        right:
                                            _seekFeedbackSec! >
                                                    0
                                                ? 24
                                                : null,
                                        child: IgnorePointer(
                                          child: GlassSurface(
                                            palette: p,
                                            surfaceStyle:
                                                glassSurfaceStyle,
                                            outlineStyle:
                                                outlineStyle,
                                            borderRadius:
                                                BorderRadius
                                                    .circular(
                                              999,
                                            ),
                                            padding:
                                                const EdgeInsets
                                                    .symmetric(
                                              horizontal: 14,
                                              vertical: 8,
                                            ),
                                            child: Row(
                                              mainAxisSize:
                                                  MainAxisSize
                                                      .min,
                                              children: <Widget>[
                                                if (_seekFeedbackSec! <
                                                    0)
                                                  SolarIcon(
                                                    'back',
                                                    size: 16,
                                                    color: p
                                                        .textPrimary,
                                                  ),
                                                Text(
                                                  _seekFeedbackSec! >
                                                          0
                                                      ? '+${_seekFeedbackSec}s'
                                                      : '${_seekFeedbackSec}s',
                                                  style:
                                                      TextStyle(
                                                    color: p
                                                        .textPrimary,
                                                    fontSize:
                                                        13.5,
                                                    fontWeight:
                                                        FontWeight
                                                            .w600,
                                                    fontFeatures:
                                                        const <FontFeature>[
                                                      FontFeature
                                                          .tabularFigures(),
                                                    ],
                                                    fontFamily:
                                                        fontFamily,
                                                  ),
                                                ),
                                                if (_seekFeedbackSec! >
                                                    0)
                                                  SolarIcon(
                                                    'chevron_right',
                                                    size: 16,
                                                    color: p
                                                        .textPrimary,
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            );
                          }
                          if (hasTex) {
                            return buildViewer(null);
                          }
                          return ValueListenableBuilder<int>(
                            valueListenable: store
                                .streamFrameNotifier('vview'),
                            builder: (context, _, __) =>
                                buildViewer(
                              store.streamFrameFor('vview'),
                            ),
                          );
                        },
                      );
                  final clippedViewer = ClipRRect(
                    borderRadius: BorderRadius.circular(
                      isRound ? 999 : 14,
                    ),
                    child: viewerContent,
                  );
                  return ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 960,
                      maxHeight: 680,
                    ),
                    child: isRound
                        ? AspectRatio(
                            aspectRatio: 1,
                            child: clippedViewer,
                          )
                        : clippedViewer,
                  );
                }

                if (item.mediaType == 'gif' ||
                    item.mediaType == 'sticker_tgs' ||
                    item.mediaType == 'sticker_webm') {
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 640,
                        maxHeight: 640,
                      ),
                      child: AnimatedMediaFrame(
                        store: store,
                        streamKey:
                            'lb:${item.peerId}:${item.msgId}',
                        peerId: item.peerId,
                        msgId: item.msgId,
                        targetSize: 640,
                        loop: true,
                        enabled: isCurrentPage,
                        fallbackBytes: displayBytes,
                        fit: BoxFit.contain,
                      ),
                    ),
                  );
                }
                if (displayBytes != null) {
                  return Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.memory(
                          displayBytes,
                          cacheWidth: (isCurrentPage &&
                                  _isZoomed &&
                                  !isFullPhotoLoading)
                              ? null
                              : viewerCacheWidth,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                          gaplessPlayback: true,
                        ),
                      ),
                      if (isFullPhotoLoading)
                        GlassSurface(
                          palette: p,
                          surfaceStyle: glassSurfaceStyle,
                          outlineStyle: outlineStyle,
                          borderRadius: BorderRadius.circular(
                            999,
                          ),
                          padding: const EdgeInsets.all(10),
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 24,
                            enabled: config.newLoadingStyle,
                          ),
                        ),
                    ],
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ExteraM3Loader(
                      color: p.accent,
                      size: 40,
                      enabled: config.newLoadingStyle,
                    ),
                    if (item.mediaLabel.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        item.mediaLabel,
                        style: TextStyle(
                          color: Colors.white
                              .withValues(alpha: 0.82),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback:
                              ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                );
              },
            );

            if (isCurrentPage && _quarterTurns != 0) {
              pageMedia = RotatedBox(
                quarterTurns: _quarterTurns,
                child: pageMedia,
              );
            }

            return InteractiveViewer(
              transformationController:
                  isCurrentPage ? _transformCtrl : null,
              minScale: 0.8,
              maxScale: 5.0,
              panEnabled: isCurrentPage && _isZoomed,
              scaleEnabled: isCurrentPage,
              boundaryMargin: const EdgeInsets.all(240),
              onInteractionEnd: (_) {
                if (isCurrentPage &&
                    _transformCtrl.value.getMaxScaleOnAxis() <
                        0.99) {
                  _animateTransformTo(Matrix4.identity());
                }
              },
              child: SizedBox(
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(context).pop(),
                        child: const SizedBox.expand(),
                      ),
                    ),
                    Center(
                      child: Transform.translate(
                        offset: isCurrentPage
                            ? Offset(0, _dismissDragY)
                            : Offset.zero,
                        child: Transform.scale(
                          scale: isCurrentPage ? dragScale : 1.0,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              76,
                              80,
                              76,
                              math.max(
                                84.0,
                                28.0 + bottomPadding,
                              ),
                            ),
                            child: Builder(
                              builder: (tapCtx) =>
                                  GestureDetector(
                                behavior:
                                    HitTestBehavior.opaque,
                                onTap: itemIsVideo &&
                                        isCurrentPage
                                    ? () => store
                                        .videoViewerControl(
                                          'toggle',
                                        )
                                    : () {},
                                onDoubleTapDown: isCurrentPage
                                    ? (d) => _doubleTapPos =
                                        d.localPosition
                                    : null,
                                onDoubleTap: isCurrentPage
                                    ? () => _handleDoubleTap(
                                          tapCtx,
                                          isVideo: itemIsVideo,
                                        )
                                    : null,
                                onVerticalDragStart: (!isCurrentPage ||
                                        _isZoomed)
                                    ? null
                                    : (_) =>
                                        _onVerticalSwipeStart(),
                                onVerticalDragUpdate:
                                    (!isCurrentPage ||
                                            _isZoomed)
                                        ? null
                                        : _onVerticalSwipeUpdate,
                                onVerticalDragEnd:
                                    (!isCurrentPage ||
                                            _isZoomed)
                                        ? null
                                        : _onVerticalSwipeEnd,
                                onVerticalDragCancel:
                                    (!isCurrentPage ||
                                            _isZoomed)
                                        ? null
                                        : () {
                                            if (mounted) {
                                              _setState(() =>
                                                  _dismissDragY =
                                                      0.0);
                                            }
                                          },
                                child: pageMedia,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
