part of '../star_gift_shop_modal.dart';

extension _StarGiftShopMarketplace on _StarGiftShopModalState {
  Widget _buildMarketplaceView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required List<StarGiftCatalogItem> catalog,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final withResell =
        catalog.where((g) => g.resellCount > 0).toList(growable: false);
    final candidates = catalog
        .where((g) => g.resellCount > 0 || g.resellMinStars > 0 || g.limited)
        .toList(growable: false);
    final models = withResell.isNotEmpty
        ? withResell
        : (candidates.isNotEmpty ? candidates : catalog);
    final resale =
        _resaleFetching ? const <StarGiftItem>[] : store.resaleStarGifts;

    return Column(
      key: const ValueKey<String>('marketplace'),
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
        if (models.isNotEmpty)
          SizedBox(
            height: 62,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              itemCount: models.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final m = models[idx];
                final selected = m.id == _resaleModelGiftId;
                return GestureDetector(
                  onTap: () {
                    _setState(() => _resaleModelGiftId = m.id);
                    _loadResaleForCurrentModel();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? p.accent.withValues(alpha: 0.20)
                          : p.settingsCard,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _CatalogStickerPreview(
                          store: store,
                          docId: m.docId,
                          size: 30,
                          animate: false,
                        ),
                        const SizedBox(width: 6),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              m.title.isNotEmpty ? m.title : 'Model',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                            if (m.resellCount > 0)
                              Text(
                                '${_StarGiftShopModalState._formatCount(m.resellCount)} listed',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 10.0,
                                  fontFamily: fontFamily,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final sortPill = ExteraPillSelector<_ResaleSort>(
                palette: p,
                fontFamily: fontFamily,
                value: _resaleSort,
                options: const <({_ResaleSort value, String label})>[
                  (value: _ResaleSort.price, label: 'Price'),
                  (value: _ResaleSort.num, label: 'Number'),
                ],
                onChanged: (next) {
                  _setState(() => _resaleSort = next);
                  _loadResaleForCurrentModel();
                },
              );
              final currencyPill = ExteraPillSelector<_ResaleCurrency>(
                palette: p,
                fontFamily: fontFamily,
                value: _resaleCurrency,
                options: const <({_ResaleCurrency value, String label})>[
                  (value: _ResaleCurrency.all, label: 'All'),
                  (value: _ResaleCurrency.stars, label: 'Stars'),
                  (value: _ResaleCurrency.ton, label: 'TON'),
                ],
                onChanged: (next) {
                  _setState(() => _resaleCurrency = next);
                  _loadResaleForCurrentModel();
                },
              );
              if (constraints.maxWidth < 360) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    sortPill,
                    const SizedBox(height: 8),
                    currencyPill,
                  ],
                );
              }
              return Row(
                children: <Widget>[
                  Expanded(flex: 2, child: sortPill),
                  const SizedBox(width: 8),
                  Expanded(flex: 3, child: currencyPill),
                ],
              );
            },
          ),
        ),
        Expanded(
          child: resale.isEmpty
              ? Center(
                  child: _resaleFetching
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
                              'Loading resale listings…',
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
                            SolarIcon(
                              'filter_trade',
                              size: 32,
                              color: p.textMuted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No resale listings for this model',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        ),
                )
              : CustomScrollView(
                  slivers: <Widget>[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 0.76,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (_, idx) {
                            final item = resale[idx];
                            return _ResaleGiftTile(
                              store: store,
                              palette: p,
                              item: item,
                              animate: animateStickers,
                              fontFamily: fontFamily,
                              onTap: () => _setState(() {
                                _selectedResaleGift = item;
                                _resalePayTon = item.resaleTonOnly ||
                                    (item.resaleStars <= 0 &&
                                        item.resaleNanoTon > 0);
                                _resaleShowName = true;
                                _resaleMsgCtrl.clear();
                                _actionError = '';
                              }),
                            );
                          },
                          childCount: resale.length,
                        ),
                      ),
                    ),
                    if (store.resaleStarGiftsHasMore)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: ExteraTonalButton(
                            palette: p,
                            fontFamily: fontFamily,
                            label: 'Load More Listings',
                            onTap: () => _loadResaleForCurrentModel(
                              offset: store.resaleStarGiftsNextOffset,
                            ),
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

  Widget _buildBuyResaleSheet({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required StarGiftItem gift,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final hasStars = gift.resaleStars > 0 && !gift.resaleTonOnly;
    final hasTon = gift.resaleNanoTon > 0;
    final effectiveTon =
        gift.resaleTonOnly || (!hasStars && hasTon) || _resalePayTon;

    return ListView(
      key: ValueKey<String>('resale_${gift.slug}'),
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
                    _CatalogStickerPreview(
                      store: store,
                      docId: gift.docId,
                      size: 96,
                      animate: animateStickers,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      gift.num > 0 ? '${gift.title} #${gift.num}' : gift.title,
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
        if (hasStars && hasTon) ...<Widget>[
          ExteraPillSelector<bool>(
            palette: p,
            fontFamily: fontFamily,
            value: _resalePayTon,
            options: <({bool value, String label})>[
              (
                value: false,
                label: '${_StarGiftShopModalState._formatCount(gift.resaleStars)} Stars',
              ),
              (
                value: true,
                label: '${_StarGiftShopModalState._formatTon(gift.resaleNanoTon)} TON',
              ),
            ],
            onChanged: (v) => _setState(() => _resalePayTon = v),
          ),
          const SizedBox(height: 10),
        ],
        _buildRecipientRow(p, config, fontFamily),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _resaleMsgCtrl,
          palette: p,
          fontFamily: fontFamily,
          hintText: 'Gift message (optional)',
          maxLines: 2,
        ),
        const SizedBox(height: 10),
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'eye',
              title: 'Show my name',
              subtitle: 'Display your profile as sender',
              switchValue: _resaleShowName,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) => _setState(() => _resaleShowName = v),
            ),
          ],
        ),
        if (_actionError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _ErrorBox(palette: p, fontFamily: fontFamily, text: _actionError),
        ],
        const SizedBox(height: 12),
        ExteraTonalButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'info',
          label: 'Inspect Traits & Make Offer',
          onTap: () => StarGiftDetailModal.show(
            context,
            store,
            gift,
            peerId: gift.ownerPeerId,
            isOwner: false,
          ),
        ),
        const SizedBox(height: 8),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: effectiveTon ? 'filter_money' : 'star',
          label: _actionBusy
              ? 'Purchasing...'
              : effectiveTon
                  ? 'Buy for ${_StarGiftShopModalState._formatTon(gift.resaleNanoTon)} TON'
                  : 'Buy for ${_StarGiftShopModalState._formatCount(gift.resaleStars)} Stars',
          onTap: _actionBusy || gift.slug.isEmpty
              ? null
              : () {
                  _setState(() {
                    _actionBusy = true;
                    _actionError = '';
                  });
                  store.buyResaleStarGift(
                    gift.slug,
                    toPeerId: _recipientPeerId,
                    payTon: effectiveTon,
                    message: _resaleMsgCtrl.text.trim(),
                    showName: _resaleShowName,
                  );
                },
        ),
      ],
    );
  }
}

class _ResaleGiftTile extends StatefulWidget {
  const _ResaleGiftTile({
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
  State<_ResaleGiftTile> createState() => _ResaleGiftTileState();
}

class _ResaleGiftTileState extends State<_ResaleGiftTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final numVal = item.num > 0 ? item.num : item.number;
    final hasBackdrop = item.isUnique &&
        (item.backdropCenterColor != 0 || item.backdropCenter != 0);
    final isTonPrice = item.resaleTonOnly ||
        (item.resaleStars <= 0 && item.resaleNanoTon > 0);
    final priceText = isTonPrice
        ? _StarGiftShopModalState._formatTon(item.resaleNanoTon)
        : _StarGiftShopModalState._formatCount(item.resaleStars);
    final patternColor = item.backdropPattern != 0
        ? _resolveBgColor(item.backdropPattern)
        : Colors.white;
    final edgeColor = item.backdropEdgeColor != 0
        ? _resolveBgColor(item.backdropEdgeColor)
        : (item.backdropEdge != 0
            ? _resolveBgColor(item.backdropEdge)
            : p.accent);
    final ribbonLabel = numVal > 0
        ? '#$numVal'
        : (item.resaleStars > 0 || item.resaleNanoTon > 0
            ? 'resale'
            : '');
    final ribbonColors = numVal > 0
        ? <Color>[
            edgeColor,
            Color.lerp(edgeColor, patternColor, 0.35) ?? patternColor,
          ]
        : const <Color>[Color(0xFF2ECC71), Color(0xFF1F9D55)];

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
                                  'resale_tile:${item.slug.isNotEmpty ? item.slug : item.docId}',
                              fallbackColor:
                                  hasBackdrop ? Colors.white : _kStarGold,
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: hasBackdrop
                              ? Colors.black.withValues(alpha: 0.34)
                              : (isTonPrice
                                  ? _kTonBlue.withValues(alpha: 0.16)
                                  : _kStarGold.withValues(alpha: 0.16)),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (isTonPrice)
                              TonDiamondIcon(
                                size: 11.5,
                                color: hasBackdrop
                                    ? Colors.white
                                    : _kTonBlue,
                              )
                            else
                              const SolarIcon(
                                'star',
                                size: 11.5,
                                color: _kStarGold,
                              ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                priceText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: hasBackdrop
                                      ? Colors.white
                                      : (isTonPrice ? _kTonBlue : _kStarGold),
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: widget.fontFamily,
                                ),
                              ),
                            ),
                          ],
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
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}
