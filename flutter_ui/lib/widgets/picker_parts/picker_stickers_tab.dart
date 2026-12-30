part of '../emoji_sticker_picker.dart';

extension _EmojiStickerPickerStickersTab on _EmojiStickerPickerState {
  Widget _buildStickerPreviewOverlay(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final docId = _previewStickerDocId!;
    final bytes = widget.store.docThumbById(docId);
    final animatePanel = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.stickersPanel);
    return Positioned.fill(
      child: IgnorePointer(
        child: Center(
          child: GlassSurface(
            palette: p,
            baseColor: p.cardBg,
            surfaceStyle: GlassSurfaceStyle.frosted,
            outlineStyle: GlassOutlineStyle.glare,
            borderRadius: BorderRadius.circular(20),
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 156,
                  height: 156,
                  child: (animatePanel && _previewStickerAnimated)
                      ? AnimatedMediaFrame(
                          store: widget.store,
                          streamKey: 'sprev_ov:$docId',
                          docId: docId,
                          targetSize: 180,
                          loop: true,
                          enabled: true,
                          fallbackBytes: bytes,
                          fit: BoxFit.contain,
                        )
                      : (bytes != null
                          ? Image.memory(
                              bytes,
                              cacheWidth: 312,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              gaplessPlayback: true,
                            )
                          : Center(
                              child: ExteraM3Loader(
                                color: p.accent,
                                size: 24,
                                enabled: config.newLoadingStyle,
                              ),
                            )),
                ),
                if (_previewStickerEmoji.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  AppleEmojiGlyph(emoji: _previewStickerEmoji, size: 22),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openStickerPackPreview(
    BuildContext context,
    StickerSetSearchResultItem item,
  ) async {
    await showStickerPackPreviewModal(
      context,
      widget.store,
      setId: item.setId,
      accessHash: item.accessHash,
      shortName: item.shortName,
    );
  }

  Widget _buildStickerGridSliver(
    List<StickerEntry> stickers,
    Set<int> favedIds,
    ExteraPalette p,
    ExteraConfig config,
    bool animatePanel,
  ) {
    final validStickers = stickers
        .where((s) => s.docId != 0)
        .toList(growable: false);
    return SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        childAspectRatio: 1.0,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final st = validStickers[index];
          final isAnimated = st.isLottie || st.isWebm;
          final isFaved = st.docId != 0 && favedIds.contains(st.docId);
          return ValueListenableBuilder<int>(
            valueListenable: widget.store.docThumbByIdNotifier(st.docId),
            builder: (context, _, __) {
              final bytes = widget.store.docThumbById(st.docId);
              return _StickerTile(
                palette: p,
                config: config,
                bytes: bytes,
                isFaved: isFaved,
                onToggleFaved: st.docId != 0
                    ? () => widget.store.toggleFavedSticker(st.docId, !isFaved)
                    : null,
                onPreviewStart: () => _scheduleStickerPreview(st),
                onPreviewImmediate: () => _showStickerPreviewImmediate(st),
                onPreviewEnd: _hideStickerPreview,
                animatedChild: (animatePanel && isAnimated)
                    ? AnimatedMediaFrame(
                        store: widget.store,
                        streamKey: 'pst:${st.docId}',
                        docId: st.docId,
                        targetSize: 128,
                        loop: widget.store.coreSettings.loopAnimatedStickers,
                        enabled: true,
                        fallbackBytes: bytes,
                        fit: BoxFit.contain,
                        placeholder: Center(
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 16,
                            enabled: config.newLoadingStyle,
                          ),
                        ),
                      )
                    : null,
                onTap: () {
                  _hideStickerPreview();
                  widget.store.sendSticker(st.docId);
                  widget.onClose();
                },
              );
            },
          );
        },
        childCount: validStickers.length,
      ),
    );
  }

  Widget _buildStickersTab(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final sets = widget.store.stickerSets
        .where((s) => !s.isEmoji)
        .toList(growable: false);
    final faved = widget.store.favedStickers;
    final recent = widget.store.recentStickers;
    final favedIds = <int>{
      for (final s in faved)
        if (s.docId != 0) s.docId,
    };
    final observed = _observedStickers(widget.store.messages);
    final core = widget.store.coreSettings;
    final animatePanel =
        core.isAnimationEnabled(PowerSavingBits.stickersPanel);
    final normalized = _query.trim().toLowerCase();

    if (normalized.isNotEmpty) {
      final seenDocIds = <int>{};
      final matchingStickers = <StickerEntry>[];
      void collectFrom(Iterable<StickerEntry> list, {bool forceMatch = false}) {
        for (final st in list) {
          if (st.docId == 0) continue;
          if ((forceMatch || st.emoji.contains(normalized)) &&
              seenDocIds.add(st.docId)) {
            matchingStickers.add(st);
          }
        }
      }

      collectFrom(faved);
      collectFrom(recent);
      for (final s in sets) {
        final packHit = s.title.toLowerCase().contains(normalized);
        collectFrom(s.stickers, forceMatch: packHit);
      }

      final remotePacks = widget.store.stickerSearchResults;
      final remoteLoading = widget.store.stickerSearchLoading;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildSearchField(
            p,
            fontFamily,
            hintText: 'Search stickers & remote packs',
          ),
          const SizedBox(height: 8),
          Expanded(
            child: CustomScrollView(
              slivers: <Widget>[
                if (matchingStickers.isNotEmpty) ...<Widget>[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _SectionLabel(
                        title: 'Matches (${matchingStickers.length})',
                        palette: p,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                  _buildStickerGridSliver(
                    matchingStickers,
                    favedIds,
                    p,
                    config,
                    animatePanel,
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),
                ],
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: _SectionLabel(
                            title: 'Remote Sticker Packs',
                            palette: p,
                            fontFamily: fontFamily,
                          ),
                        ),
                        if (remoteLoading)
                          ExteraM3Loader(
                            color: p.accent,
                            size: 14,
                            enabled: config.newLoadingStyle,
                          ),
                      ],
                    ),
                  ),
                ),
                if (remotePacks.isEmpty && !remoteLoading)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: Text(
                          matchingStickers.isEmpty
                              ? 'No matching stickers or packs'
                              : 'No remote packs found',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, idx) {
                        final pack = remotePacks[idx];
                        return _StickerSearchResultRow(
                          store: widget.store,
                          item: pack,
                          palette: p,
                          fontFamily: fontFamily,
                          onPreview: () =>
                              _openStickerPackPreview(context, pack),
                          onToggleInstall: () =>
                              widget.store.toggleStickerSetInstalled(
                            pack.setId,
                            pack.accessHash,
                            !pack.isInstalled,
                          ),
                        );
                      },
                      childCount: remotePacks.length,
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 6)),
              ],
            ),
          ),
        ],
      );
    }

    final hasAnyGridContent =
        sets.isNotEmpty || faved.isNotEmpty || recent.isNotEmpty;

    if (hasAnyGridContent) {
      final safeIdx =
          sets.isNotEmpty ? _selectedSetIndex.clamp(0, sets.length - 1) : 0;

      return LayoutBuilder(
        builder: (context, constraints) {
          const double kStickerHeaderH = 26.0;
          const double kStickerSectionGap = 10.0;
          final gridWidth = constraints.maxWidth.isFinite &&
                  constraints.maxWidth > 0
              ? constraints.maxWidth
              : 320.0;
          final cellExtent = math.max(1.0, (gridWidth - 4 * 4.0) / 5.0);
          double stickerGridHeight(int count) {
            if (count <= 0) {
              return 0.0;
            }
            final rows = (count + 4) ~/ 5;
            return rows * cellExtent + math.max(0, rows - 1) * 4.0;
          }

          final validFavedCount = faved.where((s) => s.docId != 0).length;
          final validRecentCount = recent.where((s) => s.docId != 0).length;
          var runningOffset = 0.0;
          if (faved.isNotEmpty) {
            runningOffset += kStickerHeaderH +
                stickerGridHeight(validFavedCount) +
                kStickerSectionGap;
          }
          if (recent.isNotEmpty) {
            runningOffset += kStickerHeaderH +
                stickerGridHeight(validRecentCount) +
                kStickerSectionGap;
          }
          final packOffsets = <int, double>{};
          final stops = <({int idx, double offset})>[];
          for (var i = 0; i < sets.length; i++) {
            packOffsets[i] = runningOffset;
            stops.add((idx: i, offset: runningOffset));
            final validCount =
                sets[i].stickers.where((s) => s.docId != 0).length;
            runningOffset += kStickerHeaderH +
                (validCount > 0 ? stickerGridHeight(validCount) : 44.0) +
                kStickerSectionGap;
          }
          _stickerSectionStops = stops;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildSearchField(
                p,
                fontFamily,
                hintText: 'Search stickers & remote packs',
              ),
              const SizedBox(height: 8),
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    _handleStickerScroll(n);
                    return false;
                  },
                  child: CustomScrollView(
                    controller: _stickerScrollController,
                    slivers: <Widget>[
                      if (faved.isNotEmpty) ...<Widget>[
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: kStickerHeaderH,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: <Widget>[
                                  SolarIcon('star', size: 12.5, color: p.accent),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: _SectionLabel(
                                      title: 'Favorites',
                                      palette: p,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                  Text(
                                    '${faved.length}',
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        _buildStickerGridSliver(
                          faved,
                          favedIds,
                          p,
                          config,
                          animatePanel,
                        ),
                        const SliverToBoxAdapter(
                          child: SizedBox(height: kStickerSectionGap),
                        ),
                      ],
                      if (recent.isNotEmpty) ...<Widget>[
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: kStickerHeaderH,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: <Widget>[
                                  SolarIcon(
                                    'history',
                                    size: 12.5,
                                    color: p.textSecondary,
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: _SectionLabel(
                                      title: 'Recent',
                                      palette: p,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                  Text(
                                    '${recent.length}',
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        _buildStickerGridSliver(
                          recent,
                          favedIds,
                          p,
                          config,
                          animatePanel,
                        ),
                        const SliverToBoxAdapter(
                          child: SizedBox(height: kStickerSectionGap),
                        ),
                      ],
                      for (var i = 0; i < sets.length; i++) ...<Widget>[
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: kStickerHeaderH,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      sets[i].title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${sets[i].stickers.length}',
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (sets[i].stickers.isNotEmpty)
                          _buildStickerGridSliver(
                            sets[i].stickers,
                            favedIds,
                            p,
                            config,
                            animatePanel,
                          )
                        else
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: 44,
                              child: Center(
                                child: ExteraM3Loader(
                                  color: p.accent,
                                  size: 18,
                                  enabled: config.newLoadingStyle,
                                ),
                              ),
                            ),
                          ),
                        const SliverToBoxAdapter(
                          child: SizedBox(height: kStickerSectionGap),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (sets.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                ColoredBox(
                  color: p.divider.withValues(alpha: 0.45),
                  child: const SizedBox(height: 0.75),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    controller: _packRailController,
                    scrollDirection: Axis.horizontal,
                    itemCount: sets.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (context, idx) {
                      final s = sets[idx];
                      final thumbDocId = s.thumbDocId != 0
                          ? s.thumbDocId
                          : (s.stickers.isNotEmpty
                              ? s.stickers.first.docId
                              : 0);
                      return ValueListenableBuilder<int>(
                        valueListenable:
                            widget.store.docThumbByIdNotifier(thumbDocId),
                        builder: (context, _, __) {
                          final thumb = widget.store.docThumbById(thumbDocId);
                          return _PackRailTile(
                            palette: p,
                            title: s.title,
                            selected: idx == safeIdx,
                            thumbBytes: thumb,
                            onTap: () {
                              _setState(() => _selectedSetIndex = idx);
                              final targetOffset = packOffsets[idx] ?? 0.0;
                              if (!_stickerScrollController.hasClients) {
                                return;
                              }
                              final target = targetOffset.clamp(
                                0.0,
                                _stickerScrollController
                                    .position.maxScrollExtent,
                              );
                              _stickerScrollController.animateTo(
                                target,
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ],
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _buildSearchField(
          p,
          fontFamily,
          hintText: 'Search stickers & remote packs',
        ),
        const SizedBox(height: 8),
        Text(
          observed.isEmpty
              ? 'Installed Packs'
              : 'Chat Stickers (${observed.length})',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: observed.isEmpty
              ? _EmptyMediaTab(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'sticker',
                  loading: true,
                  newLoadingStyle: config.newLoadingStyle,
                  title: 'Loading installed sticker packs…',
                  subtitle:
                      'Your Telegram sticker packs appear here automatically once synced.',
                  actionLabel: 'Reload Packs',
                  onAction: widget.store.loadStickers,
                )
              : GridView.builder(
                  padding: const EdgeInsets.only(bottom: 4),
                  itemCount: observed.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                  ),
                  itemBuilder: (context, index) {
                    final st = observed[index];
                    final emojiHint = st.mediaLabel.startsWith('Sticker ')
                        ? st.mediaLabel.substring(8).trim()
                        : st.text.trim();
                    return ValueListenableBuilder<int>(
                      valueListenable:
                          widget.store.docThumbNotifier(st.peerId, st.msgId),
                      builder: (context, _, __) {
                        final bytes =
                            widget.store.docThumbFor(st.peerId, st.msgId);
                        return _StickerTile(
                          palette: p,
                          config: config,
                          bytes: bytes,
                          onTap: () {
                            int matchedDocId = 0;
                            if (emojiHint.isNotEmpty) {
                              for (final s in sets) {
                                for (final entry in s.stickers) {
                                  if (entry.emoji == emojiHint &&
                                      entry.docId != 0) {
                                    matchedDocId = entry.docId;
                                    break;
                                  }
                                }
                                if (matchedDocId != 0) break;
                              }
                            }
                            if (matchedDocId != 0) {
                              widget.store.sendSticker(matchedDocId);
                              widget.onClose();
                            } else {
                              widget.store.loadStickers();
                              widget.store.showToast(
                                'Loading sticker packs…',
                              );
                            }
                          },
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}
