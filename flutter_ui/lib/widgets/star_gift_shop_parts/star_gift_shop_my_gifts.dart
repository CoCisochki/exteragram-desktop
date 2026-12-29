part of '../star_gift_shop_modal.dart';

extension _StarGiftShopMyGifts on _StarGiftShopModalState {
  Widget _buildMyGiftsView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final selfId = store.session.selfId;
    final owned = store
        .starGiftsFor(selfId)
        .where(
          (g) => g.isUnique && !g.refunded && !g.burned && g.savedId.isNotEmpty,
        )
        .toList(growable: false);

    return Column(
      key: const ValueKey<String>('myGifts'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 58),
        Center(
          child: _ShopSegmentedPillBar(
            palette: p,
            fontFamily: fontFamily,
            activeTab: _tab,
            onChanged: _onTabChanged,
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: <Widget>[
              Text(
                'Your Collectible Gifts',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => _startMyGiftsFetch(selfId),
                child: Text(
                  'Refresh',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: owned.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: _myGiftsFetching
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              ExteraM3Loader(
                                color: p.accent,
                                size: 30,
                                enabled: config.newLoadingStyle,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Loading your collectibles…',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13.0,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              SolarIcon('gift', size: 34, color: p.textMuted),
                              const SizedBox(height: 10),
                              Text(
                                'No collectible gifts to send',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 14.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Upgrade a limited gift or buy a collectible to transfer it to friends.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.4,
                                  height: 1.35,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ],
                          ),
                  ),
                )
              : CustomScrollView(
                  slivers: <Widget>[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 0.78,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (_, idx) {
                            final g = owned[idx];
                            return _MyGiftTile(
                              store: store,
                              palette: p,
                              item: g,
                              animate: animateStickers,
                              fontFamily: fontFamily,
                              onTap: () => _setState(() {
                                _selectedOwnedGift = g;
                                _transferPayStars = true;
                                _actionError = '';
                              }),
                            );
                          },
                          childCount: owned.length,
                        ),
                      ),
                    ),
                    if (selfId != 0 && store.hasMoreStarGiftsFor(selfId))
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: store.starGiftsLoadingMoreFor(selfId)
                              ? Center(
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    child: ExteraM3Loader(
                                      color: p.accent,
                                      size: 24,
                                      enabled: config.newLoadingStyle,
                                    ),
                                  ),
                                )
                              : ExteraTonalButton(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  label: 'Load More Gifts',
                                  onTap: () => store.loadMoreStarGifts(selfId),
                                ),
                        ),
                      )
                    else
                      const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildSendOwnedGiftSheet({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required StarGiftItem gift,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final selfId = store.session.selfId;
    final isTonNft = gift.ownerAddress.isNotEmpty;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final canTransfer =
        !isTonNft && (gift.canTransferAt == 0 || gift.canTransferAt <= nowSec);
    final needPickRecipient =
        _recipientPeerId == 0 || _recipientPeerId == selfId;
    final numVal = gift.num > 0 ? gift.num : gift.number;
    final transferStars = gift.transferStars;
    final remSec = gift.canTransferAt > nowSec ? gift.canTransferAt - nowSec : 0;
    final remDays = remSec ~/ 86400;
    final remHours = (remSec % 86400) ~/ 3600;
    final cooldownLabel = remDays > 0
        ? (remHours > 0 ? 'in ${remDays}d ${remHours}h' : 'in ${remDays}d')
        : 'in ${math.max(1, remSec ~/ 60)}m';

    return ListView(
      key: ValueKey<String>('owned_${gift.savedId}_${gift.docId}'),
      padding: const EdgeInsets.fromLTRB(16, 62, 16, 20),
      children: <Widget>[
        Container(
          decoration: _uniqueDecoration(gift, p, radius: 20),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: <Widget>[
              if (gift.patternDocId != 0)
                Positioned.fill(
                  child: GiftBackdropPatternOverlay(
                    store: store,
                    patternDocId: gift.patternDocId,
                    color: gift.backdropPattern != 0
                        ? _resolveBgColor(gift.backdropPattern)
                        : Colors.white,
                    opacity: 0.24,
                    scatter: true,
                    fallbackSparkles: false,
                  ),
                ),
              if (animateStickers)
                const Positioned.fill(
                  child: GiftSheenOverlay(enabled: true, opacity: 0.14),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: <Widget>[
                    TelegramGiftStickerThumb(
                      store: store,
                      docId: gift.docId,
                      size: 96,
                      animate: animateStickers,
                      streamKey: 'owned_sheet:${gift.savedId}:${gift.docId}',
                      fallbackColor: Colors.white,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      numVal > 0
                          ? '${gift.title} #${formatGroupedInt(numVal)}'
                          : gift.title,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        fontFamily: fontFamily,
                      ),
                    ),
                    if (gift.modelName.isNotEmpty ||
                        gift.backdropName.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (gift.modelName.isNotEmpty) gift.modelName,
                          if (gift.patternName.isNotEmpty) gift.patternName,
                          if (gift.backdropName.isNotEmpty) gift.backdropName,
                        ].join(' · '),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 11.8,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildRecipientRow(p, config, fontFamily),
        if (isTonNft) ...<Widget>[
          const SizedBox(height: 10),
          _ErrorBox(
            palette: p,
            fontFamily: fontFamily,
            text: 'TON Blockchain gifts must be transferred via TON.',
          ),
        ] else if (!canTransfer) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _kStarGold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Transfer available $cooldownLabel',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _kStarGold,
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ] else if (needPickRecipient) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: p.accentSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Choose a recipient above to send this collectible.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.accent,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ],
        if (_actionError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _ErrorBox(palette: p, fontFamily: fontFamily, text: _actionError),
        ],
        const SizedBox(height: 12),
        ExteraTonalButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'info',
          label: 'View Details & Manage',
          onTap: () => StarGiftDetailModal.show(
            context,
            store,
            gift,
            peerId: selfId,
            isOwner: true,
          ),
        ),
        const SizedBox(height: 8),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'forward',
          label: _actionBusy
              ? 'Sending Gift...'
              : (needPickRecipient
                  ? 'Choose Recipient'
                  : (transferStars > 0
                      ? 'Send to ${_recipientLabel()} · ${formatGroupedInt(transferStars)} Stars'
                      : 'Send to ${_recipientLabel()}')),
          onTap: _actionBusy || !canTransfer
              ? null
              : () {
                  if (needPickRecipient) {
                    store.loadContacts();
                    _setState(() => _pickingRecipient = true);
                    return;
                  }
                  _setState(() {
                    _actionBusy = true;
                    _actionError = '';
                  });
                  store.transferStarGift(
                    gift.savedId,
                    _recipientPeerId,
                    payStars: _transferPayStars,
                  );
                },
        ),
      ],
    );
  }
}

class _MyGiftTile extends StatefulWidget {
  const _MyGiftTile({
    required this.store,
    required this.palette,
    required this.item,
    required this.animate,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftItem item;
  final bool animate;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_MyGiftTile> createState() => _MyGiftTileState();
}

class _MyGiftTileState extends State<_MyGiftTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final numVal = item.num > 0 ? item.num : item.number;
    final hasBackdrop = item.isUnique &&
        (item.backdropCenterColor != 0 || item.backdropCenter != 0);
    final patternColor = item.backdropPattern != 0
        ? _resolveBgColor(item.backdropPattern)
        : Colors.white;
    final edgeColor = item.backdropEdgeColor != 0
        ? _resolveBgColor(item.backdropEdgeColor)
        : (item.backdropEdge != 0
            ? _resolveBgColor(item.backdropEdge)
            : p.accent);
    final ribbonLabel = numVal > 0 ? '#${formatGroupedInt(numVal)}' : '';
    final ribbonColors = <Color>[
      edgeColor,
      Color.lerp(edgeColor, patternColor, 0.35) ?? patternColor,
    ];
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final isLocked = item.ownerAddress.isNotEmpty ||
        (item.canTransferAt > nowSec);

    return RepaintBoundary(
      child: ExteraSpringTap(
        onTap: widget.onTap,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: _hovered ? 1.03 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              decoration: _uniqueDecoration(item, p, radius: 12),
              child: Stack(
                children: <Widget>[
                  if (item.patternDocId != 0)
                    Positioned.fill(
                      child: TelegramGiftPatternOverlay(
                        store: widget.store,
                        patternDocId: item.patternDocId,
                        patternColor: patternColor,
                        small: true,
                        opacityScale: 0.92,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 9),
                    child: Column(
                      children: <Widget>[
                        Expanded(
                          child: Center(
                            child: TelegramGiftStickerThumb(
                              store: widget.store,
                              docId: item.docId,
                              size: 70,
                              animate: widget.animate && _hovered,
                              streamKey:
                                  'my_gift_tile:${item.savedId}:${item.docId}',
                              fallbackColor:
                                  hasBackdrop ? Colors.white : _kStarGold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.title.isNotEmpty ? item.title : 'Collectible',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: hasBackdrop ? Colors.white : p.textPrimary,
                            fontSize: 10.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (ribbonLabel.isNotEmpty)
                    TelegramDiagonalRibbon(
                      label: ribbonLabel,
                      gradientColors: ribbonColors,
                      topOffset: 10,
                      fontSize: 9.2,
                      fontFamily: widget.fontFamily,
                    ),
                  if (isLocked)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const SolarIcon(
                          'history',
                          size: 10.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
