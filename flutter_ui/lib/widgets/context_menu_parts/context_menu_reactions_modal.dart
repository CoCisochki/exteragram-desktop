part of '../message_context_menu.dart';

Future<void> showMessageReactionsModal(
  BuildContext context,
  ChatStore store,
  ChatMessage message, {
  String initialEmoji = '',
  int initialDocId = 0,
}) {
  if (!message.canViewReactions) {
    return Future<void>.value();
  }
  store.loadMessageReactionsList(
    message.peerId,
    message.msgId,
    reactionEmoji: initialEmoji,
    reactionDocId: initialDocId,
  );
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => _MessageReactionsModal(
      store: store,
      message: message,
      initialEmoji: initialEmoji,
      initialDocId: initialDocId,
    ),
  );
}

class _MessageReactionsModal extends StatefulWidget {
  const _MessageReactionsModal({
    required this.store,
    required this.message,
    required this.initialEmoji,
    required this.initialDocId,
  });

  final ChatStore store;
  final ChatMessage message;
  final String initialEmoji;
  final int initialDocId;

  @override
  State<_MessageReactionsModal> createState() => _MessageReactionsModalState();
}

class _MessageReactionsModalState extends State<_MessageReactionsModal> {
  final ScrollController _scrollCtrl = ScrollController();
  late String _filterEmoji = widget.initialEmoji;
  late int _filterDocId = widget.initialDocId;
  String _requestedNextOffset = '';

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients || _scrollCtrl.position.extentAfter >= 160.0) {
      return;
    }
    final store = widget.store;
    final listState = store.reactionsList;
    if (store.reactionsListLoading ||
        listState.peerId != widget.message.peerId ||
        listState.msgId != widget.message.msgId ||
        !listState.hasMore ||
        listState.nextOffset.isEmpty ||
        _requestedNextOffset == listState.nextOffset) {
      return;
    }
    _requestedNextOffset = listState.nextOffset;
    store.loadMessageReactionsList(
      widget.message.peerId,
      widget.message.msgId,
      reactionEmoji: _filterEmoji,
      reactionDocId: _filterDocId,
      offset: listState.nextOffset,
    );
  }

  void _selectFilter(String emoji, int docId) {
    if (_filterEmoji == emoji && _filterDocId == docId) {
      return;
    }
    setState(() {
      _filterEmoji = emoji;
      _filterDocId = docId;
      _requestedNextOffset = '';
    });
    widget.store.loadMessageReactionsList(
      widget.message.peerId,
      widget.message.msgId,
      reactionEmoji: emoji,
      reactionDocId: docId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final listState = store.reactionsList;
        final loading = store.reactionsListLoading;
        final isMatchingList = listState.peerId == widget.message.peerId &&
            listState.msgId == widget.message.msgId;
        final items =
            isMatchingList ? listState.items : const <MessagePeerReactionItem>[];
        final hasMore = isMatchingList &&
            listState.hasMore &&
            listState.nextOffset.isNotEmpty;
        final totalCount = isMatchingList && listState.totalCount > 0
            ? listState.totalCount
            : widget.message.reactions.fold<int>(0, (sum, r) => sum + r.count);
        final surfaceStyle =
            config.glassSurfaceStyle == GlassSurfaceStyle.solid
                ? GlassSurfaceStyle.frosted
                : config.glassSurfaceStyle;
        final animateCe =
            store.coreSettings.isAnimationEnabled(PowerSavingBits.emojiChat);

        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(24),
          child: GlassSurface(
            palette: p,
            baseColor: p.settingsCanvas,
            surfaceStyle: surfaceStyle,
            outlineStyle: config.glassOutlineStyle,
            borderRadius: BorderRadius.circular(24),
            width: 430,
            height: 520,
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 14, 10),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        alignment: Alignment.center,
                        child: SolarIcon(
                          'reactions',
                          size: 18,
                          color: p.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Reactions',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            Text(
                              '$totalCount ${totalCount == 1 ? 'person reacted' : 'reactions'}',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ExteraSpringTap(
                        pressScale: 0.92,
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: p.hoverRow,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: SolarIcon(
                            'close',
                            size: 16,
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.message.reactions.isNotEmpty)
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      children: <Widget>[
                        _ReactionFilterPill(
                          palette: p,
                          fontFamily: fontFamily,
                          selected: _filterEmoji.isEmpty && _filterDocId == 0,
                          label: 'All',
                          count: widget.message.reactions
                              .fold<int>(0, (s, r) => s + r.count),
                          onTap: () => _selectFilter('', 0),
                        ),
                        for (final r in widget.message.reactions) ...<Widget>[
                          const SizedBox(width: 6),
                          _ReactionFilterPill(
                            palette: p,
                            fontFamily: fontFamily,
                            selected: (r.customId != 0 &&
                                    _filterDocId == r.customId) ||
                                (r.customId == 0 &&
                                    _filterDocId == 0 &&
                                    _filterEmoji == r.emoji &&
                                    r.emoji.isNotEmpty),
                            glyph: r.customId != 0
                                ? AnimatedCustomEmoji(
                                    store: store,
                                    docId: r.customId,
                                    fallbackEmoji: r.emoji,
                                    size: 16,
                                    animate: animateCe,
                                  )
                                : (r.emoji == '*' || r.emoji.isEmpty
                                    ? const SolarIcon(
                                        'star',
                                        size: 14,
                                        color: Color(0xFFF5A623),
                                      )
                                    : AppleEmojiGlyph(
                                        emoji: r.emoji,
                                        size: 16,
                                      )),
                            count: r.count,
                            onTap: () => _selectFilter(
                              r.customId != 0 ? '' : r.emoji,
                              r.customId,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                SizedBox(
                  height: 1,
                  child: ColoredBox(color: p.divider),
                ),
                Expanded(
                  child: loading && items.isEmpty
                      ? Center(
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 28,
                            enabled: config.newLoadingStyle,
                          ),
                        )
                      : items.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  isMatchingList && listState.error.isNotEmpty
                                      ? listState.error
                                      : 'No reactions loaded',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 13.5,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            )
                          : SmoothWheelScroll(
                              controller: _scrollCtrl,
                              child: ListView.separated(
                                controller: _scrollCtrl,
                                padding: const EdgeInsets.all(14),
                                itemCount:
                                    items.length + (hasMore && loading ? 1 : 0),
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 6),
                                itemBuilder: (context, idx) {
                                  if (idx >= items.length) {
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Center(
                                        child: ExteraM3Loader(
                                          color: p.accent,
                                          size: 22,
                                          enabled: config.newLoadingStyle,
                                        ),
                                      ),
                                    );
                                  }
                                final item = items[idx];
                                final displayName = config.ayuStreamerMode
                                    ? store.redactForStreamer(
                                        item.title,
                                        fallback: 'User ${idx + 1}',
                                      )
                                    : (item.title.isNotEmpty
                                        ? item.title
                                        : 'User ${item.peerId}');
                                final timeStr = item.date > 0
                                    ? formatBubbleTime(
                                        item.date,
                                        config.formatTimeWithSeconds,
                                      )
                                    : '';
                                final subParts = <String>[
                                  if (item.username.isNotEmpty)
                                    (config.ayuStreamerMode
                                        ? store.redactForStreamer(
                                            '@${item.username}',
                                          )
                                        : '@${item.username}'),
                                  if (timeStr.isNotEmpty) timeStr,
                                ];

                                return ExteraSpringTap(
                                  pressScale: 0.985,
                                  onTap: item.peerId != 0
                                      ? () {
                                          final hostContext =
                                              Navigator.of(context).context;
                                          Navigator.of(context).pop();
                                          showPeerProfileModal(
                                            hostContext,
                                            store,
                                            peerId: item.peerId,
                                          );
                                        }
                                      : null,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.settingsCard,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        PeerAvatar(
                                          size: 36,
                                          colorIndex: item.colorIndex,
                                          initials: item.initials,
                                          store: store,
                                          peerId: item.peerId,
                                          hasAvatar: item.hasAvatar,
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
                                                displayName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textPrimary,
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  fontFamily: fontFamily,
                                                  fontFamilyFallback:
                                                      ExteraTypography
                                                          .fallbackChain,
                                                ),
                                              ),
                                              if (subParts
                                                  .isNotEmpty) ...<Widget>[
                                                const SizedBox(height: 2),
                                                Text(
                                                  subParts.join(' · '),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: p.textSecondary,
                                                    fontSize: 11.8,
                                                    fontFamily: fontFamily,
                                                    fontFamilyFallback:
                                                        ExteraTypography
                                                            .fallbackChain,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        if (item.reactionDocId != 0)
                                          AnimatedCustomEmoji(
                                            store: store,
                                            docId: item.reactionDocId,
                                            fallbackEmoji: item.reactionEmoji,
                                            size: 20,
                                            animate: animateCe,
                                          )
                                        else if (item.reactionEmoji == '*' ||
                                            item.reactionEmoji.isEmpty)
                                          const SolarIcon(
                                            'star',
                                            size: 16,
                                            color: Color(0xFFF5A623),
                                          )
                                        else
                                          AppleEmojiGlyph(
                                            emoji: item.reactionEmoji,
                                            size: 20,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                            ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ReactionFilterPill extends StatelessWidget {
  const _ReactionFilterPill({
    required this.palette,
    required this.fontFamily,
    required this.selected,
    required this.count,
    required this.onTap,
    this.label,
    this.glyph,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final bool selected;
  final int count;
  final VoidCallback onTap;
  final String? label;
  final Widget? glyph;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return ExteraSpringTap(
      pressScale: 0.94,
      onTap: onTap,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : p.hoverRow,
          borderRadius: BorderRadius.circular(999),
          border: selected
              ? Border.all(color: p.accent.withValues(alpha: 0.45), width: 1)
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (glyph != null) ...<Widget>[
              glyph!,
              const SizedBox(width: 5),
            ] else if (label != null) ...<Widget>[
              Text(
                label!,
                style: TextStyle(
                  color: selected ? p.accent : p.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              '$count',
              style: TextStyle(
                color: selected ? p.accent : p.textSecondary,
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
