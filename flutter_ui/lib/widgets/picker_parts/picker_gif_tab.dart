part of '../emoji_sticker_picker.dart';

extension _EmojiStickerPickerGifTab on _EmojiStickerPickerState {
  Widget _buildGifTab(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final saved = widget.store.savedGifs;
    final observed = _observedGifs(widget.store.messages);
    final trending = widget.store.gifTrendingEmojis;
    final searchQuery = _query.trim();
    final searchResults = widget.store.gifSearchResults;
    final searching = searchQuery.isNotEmpty;
    final animatePanel = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.animations);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildSearchField(p, fontFamily, hintText: 'Search GIFs (@gif)'),
        const SizedBox(height: 6),
        if (trending.isNotEmpty) ...<Widget>[
          SizedBox(
            height: 30,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: trending.length,
              separatorBuilder: (_, __) => const SizedBox(width: 5),
              itemBuilder: (context, idx) {
                final chipEmoji = trending[idx];
                final active = searchQuery == chipEmoji;
                return MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _gifDebounce?.cancel();
                      _searchController.text = chipEmoji;
                      _setState(() => _query = chipEmoji);
                      widget.store.searchGifs(chipEmoji);
                    },
                    child: Container(
                      width: 32,
                      height: 30,
                      decoration: BoxDecoration(
                        color: active
                            ? p.accentSoft
                            : p.searchBg.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      alignment: Alignment.center,
                      child: AppleEmojiGlyph(emoji: chipEmoji, size: 18),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
        ],
        Expanded(
          child: searching
              ? _buildInlineGifGrid(
                  p,
                  config,
                  fontFamily,
                  searchResults,
                  animatePanel,
                )
              : _buildSavedOrChatGifs(
                  p,
                  config,
                  fontFamily,
                  saved,
                  observed,
                  animatePanel,
                ),
        ),
      ],
    );
  }

  Widget _buildInlineGifGrid(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    List<InlineGifResultItem> results,
    bool animatePanel,
  ) {
    if (widget.store.gifSearchLoading && results.isEmpty) {
      return Center(
        child: ExteraM3Loader(
          color: p.accent,
          size: 28,
          enabled: config.newLoadingStyle,
        ),
      );
    }
    if (results.isEmpty) {
      return _EmptyMediaTab(
        palette: p,
        fontFamily: fontFamily,
        icon: 'gif',
        title: 'No GIFs found',
        subtitle: 'Try a different keyword or pick a trending reaction above.',
      );
    }
    final nextOffset = widget.store.gifSearchNextOffset;
    return Column(
      children: <Widget>[
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.only(bottom: 4),
            itemCount: results.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.32,
            ),
            itemBuilder: (context, index) {
              final item = results[index];
              final isSaved = widget.store.savedGifs
                  .any((g) => g.docId != 0 && g.docId == item.docId);
              return ValueListenableBuilder<int>(
                valueListenable: widget.store.docThumbByIdNotifier(item.docId),
                builder: (context, _, __) {
                  final bytes = widget.store.docThumbById(item.docId);
                  return _GifTile(
                    palette: p,
                    config: config,
                    fontFamily: fontFamily,
                    bytes: bytes,
                    isSaved: isSaved,
                    onToggleSaved: item.docId != 0
                        ? () {
                            widget.store.saveGif(item.docId, !isSaved);
                            widget.store.showToast(
                              isSaved ? 'GIF removed' : 'GIF saved',
                            );
                          }
                        : null,
                    animatedChild: animatePanel
                        ? AnimatedMediaFrame(
                            store: widget.store,
                            streamKey: 'igif:${item.docId}',
                            docId: item.docId,
                            targetSize: 180,
                            loop: true,
                            enabled: true,
                            fallbackBytes: bytes,
                            fit: BoxFit.cover,
                          )
                        : null,
                    onTap: () {
                      widget.store.sendInlineGif(item.queryId, item.id);
                      widget.onClose();
                    },
                  );
                },
              );
            },
          ),
        ),
        if (nextOffset.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _ActionPill(
              palette: p,
              fontFamily: fontFamily,
              icon: 'gif',
              label: widget.store.gifSearchLoading ? 'Loading…' : 'Load more GIFs',
              onTap: () {
                if (!widget.store.gifSearchLoading) {
                  widget.store.searchGifs(
                    widget.store.gifSearchQuery,
                    offset: nextOffset,
                  );
                }
              },
            ),
          ),
      ],
    );
  }

  Widget _buildSavedOrChatGifs(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    List<SavedGifItem> saved,
    List<ChatMessage> observed,
    bool animatePanel,
  ) {
    if (saved.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _SectionLabel(
            title: 'Saved GIFs (${saved.length})',
            palette: p,
            fontFamily: fontFamily,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.only(bottom: 4),
              itemCount: saved.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.32,
              ),
              itemBuilder: (context, index) {
                final gif = saved[index];
                return ValueListenableBuilder<int>(
                  valueListenable: widget.store.docThumbByIdNotifier(gif.docId),
                  builder: (context, _, __) {
                    final bytes = widget.store.docThumbById(gif.docId);
                    return _GifTile(
                      palette: p,
                      config: config,
                      fontFamily: fontFamily,
                      bytes: bytes,
                      isSaved: true,
                      onToggleSaved: gif.docId != 0
                          ? () {
                              widget.store.saveGif(gif.docId, false);
                              widget.store.showToast('GIF removed');
                            }
                          : null,
                      animatedChild: animatePanel
                          ? AnimatedMediaFrame(
                              store: widget.store,
                              streamKey: 'pgif:${gif.docId}',
                              docId: gif.docId,
                              targetSize: 180,
                              loop: true,
                              enabled: true,
                              fallbackBytes: bytes,
                              fit: BoxFit.cover,
                            )
                          : null,
                      onTap: () {
                        widget.store.sendGif(gif.docId);
                        widget.onClose();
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

    if (observed.isEmpty) {
      return _EmptyMediaTab(
        palette: p,
        fontFamily: fontFamily,
        icon: 'gif',
        title: 'No saved GIFs yet',
        subtitle: 'Search @gif above or save GIFs from any chat.',
        actionLabel: 'Reload GIFs',
        onAction: widget.store.loadStickers,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _SectionLabel(
          title: 'Chat GIFs (${observed.length})',
          palette: p,
          fontFamily: fontFamily,
        ),
        const SizedBox(height: 6),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.only(bottom: 4),
            itemCount: observed.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.32,
            ),
            itemBuilder: (context, index) {
              final gif = observed[index];
              return ValueListenableBuilder<int>(
                valueListenable:
                    widget.store.docThumbNotifier(gif.peerId, gif.msgId),
                builder: (context, _, __) {
                  return ValueListenableBuilder<int>(
                    valueListenable:
                        widget.store.photoNotifier(gif.peerId, gif.msgId),
                    builder: (context, _, __) {
                      final bytes =
                          widget.store.docThumbFor(gif.peerId, gif.msgId) ??
                              widget.store.photoFor(gif.peerId, gif.msgId);
                      return _GifTile(
                        palette: p,
                        config: config,
                        fontFamily: fontFamily,
                        bytes: bytes,
                        onTap: () => widget.store.downloadMedia(gif),
                      );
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
