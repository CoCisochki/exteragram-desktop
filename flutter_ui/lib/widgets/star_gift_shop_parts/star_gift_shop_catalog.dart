part of '../star_gift_shop_modal.dart';

extension _StarGiftShopCatalog on _StarGiftShopModalState {
  Widget _buildCatalogView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required List<StarGiftCatalogItem> catalog,
    required bool animateStickers,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 62),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.metrics.axis == Axis.vertical) {
            final t = ((notification.metrics.pixels - 4.0) / 32.0)
                .clamp(0.0, 1.0);
            if ((t - _catalogScrimProgress.value).abs() > 0.01 ||
                (t == 0.0 && _catalogScrimProgress.value != 0.0) ||
                (t == 1.0 && _catalogScrimProgress.value != 1.0)) {
              _catalogScrimProgress.value = t;
            }
          }
          return false;
        },
        child: CustomScrollView(
          key: const ValueKey<String>('catalog'),
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: _buildShopHeroAndTabs(p, config, fontFamily),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _ShopTabBarHeaderDelegate(
                palette: p,
                fontFamily: fontFamily,
                activeTab: _tab,
                onChanged: _onTabChanged,
              ),
            ),
            if (catalog.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  ExteraM3Loader(
                    color: p.accent,
                    size: 32,
                    enabled: config.newLoadingStyle,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Loading Star Gifts...',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.0,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 0.88,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final item = catalog[index];
                  return _GiftCatalogTile(
                    store: widget.store,
                    palette: p,
                    item: item,
                    animate: animateStickers,
                    fontFamily: fontFamily,
                    onTap: () => _selectGift(item),
                  );
                },
                childCount: catalog.length,
              ),
            ),
          ),
      ],
        ),
      ),
    );
  }

  Widget _buildSendSheet({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required StarGiftCatalogItem gift,
    required int starsBalance,
    required bool animateStickers,
  }) {
    final totalStars = gift.stars +
        (_includeUpgrade && gift.upgradeStars > 0 ? gift.upgradeStars : 0);

    return ListView(
      key: ValueKey<int>(gift.id),
      padding: const EdgeInsets.fromLTRB(16, 62, 16, 20),
      children: <Widget>[
        Center(
          child: Container(
            width: 124,
            height: 124,
            decoration: BoxDecoration(
              color: p.settingsCard,
              borderRadius: BorderRadius.circular(24),
            ),
            alignment: Alignment.center,
            child: _CatalogStickerPreview(
              store: widget.store,
              docId: gift.docId,
              size: 92,
              animate: animateStickers,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          gift.title.trim().isNotEmpty ? gift.title.trim() : 'Star Gift',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 18.0,
            fontWeight: FontWeight.w700,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        if (gift.limited && gift.availabilityTotal > 0) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            '${_StarGiftShopModalState._formatCount(gift.availabilityRemains)} of ${_StarGiftShopModalState._formatCount(gift.availabilityTotal)} left',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.2,
              fontFamily: fontFamily,
            ),
          ),
        ],
        const SizedBox(height: 14),
        _buildRecipientRow(p, config, fontFamily),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _captionCtrl,
          palette: p,
          fontFamily: fontFamily,
          hintText: 'Add a message',
          borderless: true,
          maxLines: 3,
        ),
        const SizedBox(height: 10),
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: 20,
          showDividers: config.dividerStyle == DividerStyle.line,
          children: <Widget>[
            _SwitchOptionRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'eye_off',
              title: 'Hide my name',
              subtitle: 'Show sender as Anonymous on profile',
              value: _hideName,
              md3: config.md3Controls,
              transitionMode: config.transitionMode,
              onChanged: (val) => _setState(() => _hideName = val),
            ),
            if (gift.upgradeStars > 0)
              _SwitchOptionRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'settings_premium',
                title: 'Make it Unique',
                subtitle: 'Upgrade to collectible (+${_StarGiftShopModalState._formatCount(gift.upgradeStars)} Stars)',
                value: _includeUpgrade,
                md3: config.md3Controls,
                transitionMode: config.transitionMode,
                onChanged: (val) => _setState(() => _includeUpgrade = val),
              ),
          ],
        ),
        if (_sendError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _ErrorBox(palette: p, fontFamily: fontFamily, text: _sendError),
        ] else if (widget.store.premiumStars.loaded &&
            totalStars > starsBalance) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _kStarGold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Requires ${_StarGiftShopModalState._formatCount(totalStars)} Stars (balance: ${_StarGiftShopModalState._formatCount(starsBalance)})',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _kStarGold,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          height: 46,
          radius: 999,
          icon: _sending ? null : 'gift',
          label: _sending
              ? 'Sending Gift...'
              : 'Send Gift · ${_StarGiftShopModalState._formatCount(totalStars)} Stars',
          onTap: _sending ? null : _submitSend,
        ),
      ],
    );
  }
}

class _CatalogStickerPreview extends StatefulWidget {
  const _CatalogStickerPreview({
    required this.store,
    required this.docId,
    required this.size,
    required this.animate,
  });

  final ChatStore store;
  final int docId;
  final double size;
  final bool animate;

  @override
  State<_CatalogStickerPreview> createState() => _CatalogStickerPreviewState();
}

class _CatalogStickerPreviewState extends State<_CatalogStickerPreview> {
  @override
  void initState() {
    super.initState();
    if (widget.docId != 0) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  void didUpdateWidget(covariant _CatalogStickerPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.docId != 0 &&
        (oldWidget.store != widget.store || oldWidget.docId != widget.docId)) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final docId = widget.docId;
    final size = widget.size;
    final store = widget.store;
    if (docId == 0) {
      return SolarIcon('gift', size: size * 0.48, color: _kStarGold);
    }
    return ValueListenableBuilder<int>(
      valueListenable: store.docThumbByIdNotifier(docId),
      builder: (context, _, __) {
        final thumb = store.docThumbById(docId);
        final fallback = thumb != null
            ? Image.memory(
                thumb,
                width: size,
                height: size,
                cacheWidth: (size * 2).round(),
                cacheHeight: (size * 2).round(),
                fit: BoxFit.contain,
                gaplessPlayback: true,
              )
            : SolarIcon('gift', size: size * 0.46, color: _kStarGold);
        if (!widget.animate) {
          return fallback;
        }
        return AnimatedMediaFrame(
          store: store,
          streamKey: 'gift_cat:$docId',
          docId: docId,
          targetSize: (size * 2).round(),
          width: size,
          height: size,
          fit: BoxFit.contain,
          fallbackBytes: thumb,
          placeholder: fallback,
        );
      },
    );
  }
}

class _GiftCatalogTile extends StatefulWidget {
  const _GiftCatalogTile({
    required this.store,
    required this.palette,
    required this.item,
    required this.animate,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftCatalogItem item;
  final bool animate;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_GiftCatalogTile> createState() => _GiftCatalogTileState();
}

class _GiftCatalogTileState extends State<_GiftCatalogTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final soldOut = item.soldOut;

    String? ribbonText;
    Color? ribbonColor;
    if (item.isAuction) {
      ribbonText = 'auction';
      ribbonColor = const Color(0xFFF59E0B);
    } else if (soldOut && item.resellCount > 0) {
      ribbonText = 'resale';
      ribbonColor = const Color(0xFF34C759);
    } else if (soldOut) {
      ribbonText = 'sold out';
      ribbonColor = const Color(0xFFD9383A);
    } else if (item.limited && item.availabilityTotal > 0) {
      ribbonText =
          '${_StarGiftShopModalState._compactCount(item.availabilityRemains)} of ${_StarGiftShopModalState._compactCount(item.availabilityTotal)}';
      ribbonColor = const Color(0xFF5E5CE6);
    } else if (item.resellCount > 0) {
      ribbonText = 'resale';
      ribbonColor = const Color(0xFF34C759);
    }

    final clickable = !soldOut || item.resellCount > 0 || item.isAuction;

    return RepaintBoundary(
      child: ExteraSpringTap(
        enabled: clickable,
        onTap: clickable ? widget.onTap : null,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: (clickable && _hovered) ? 1.03 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              decoration: BoxDecoration(
                color: _hovered && clickable
                    ? (Color.lerp(
                          p.settingsCard,
                          p.isDark ? Colors.white : Colors.black,
                          0.04,
                        ) ??
                        p.settingsCard)
                    : p.settingsCard,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Stack(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Expanded(
                          child: Center(
                            child: Opacity(
                              opacity: soldOut && item.resellCount == 0
                                  ? 0.55
                                  : 1.0,
                              child: TelegramGiftStickerThumb(
                                store: widget.store,
                                docId: item.docId,
                                size: 72,
                                animate: widget.animate &&
                                    _hovered &&
                                    clickable &&
                                    !soldOut,
                                streamKey: 'cat_tile:${item.id}:${item.docId}',
                                fallbackColor: _kStarGold,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: soldOut && item.resellCount == 0
                              ? p.textMuted.withValues(alpha: 0.16)
                              : (p.isDark
                                  ? _kStarPillDark
                                  : _kStarGold.withValues(alpha: 0.16)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: soldOut && item.resellCount == 0
                            ? Text(
                                'Sold out',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11.2,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: widget.fontFamily,
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const SolarIcon(
                                    'star',
                                    size: 12.5,
                                    color: _kStarGold,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _StarGiftShopModalState._formatCount(
                                      item.stars,
                                    ),
                                    style: TextStyle(
                                      color: _kStarGold,
                                      fontSize: 12.0,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: widget.fontFamily,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
                if (ribbonText != null && ribbonColor != null)
                  TelegramDiagonalRibbon(
                    label: ribbonText,
                    gradientColors: <Color>[
                      ribbonColor,
                      Color.lerp(ribbonColor, Colors.black, 0.16) ?? ribbonColor,
                    ],
                    topOffset: 10,
                    fontSize: 9.5,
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
