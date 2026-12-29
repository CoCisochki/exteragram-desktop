part of '../star_gift_detail_modal.dart';

class _UniqueGiftValueDialogBody extends StatefulWidget {
  const _UniqueGiftValueDialogBody({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.gift,
    required this.effectivePeerId,
    required this.onOpenTelegramResale,
    required this.onClose,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final StarGiftItem gift;
  final int effectivePeerId;
  final VoidCallback onOpenTelegramResale;
  final VoidCallback onClose;

  @override
  State<_UniqueGiftValueDialogBody> createState() =>
      _UniqueGiftValueDialogBodyState();
}

class _UniqueGiftValueDialogBodyState
    extends State<_UniqueGiftValueDialogBody> {
  String? _activeHelpKey;

  String _formatPercentDelta(int initialPrice, int lastPrice) {
    if (initialPrice <= 0 || lastPrice <= 0) {
      return '';
    }
    final pct = ((lastPrice - initialPrice) * 100.0) / initialPrice;
    final rounded = pct.abs() >= 10
        ? '${pct.round()}'
        : pct.toStringAsFixed(pct.truncateToDouble() == pct ? 0 : 1);
    return pct > 0 ? '+$rounded%' : '$rounded%';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final gift = widget.gift;
    final animateGift = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.stickersPanel);

    return ValueListenableBuilder<int>(
      valueListenable: widget.store.uniqueGiftValueTick,
      builder: (context, _, __) {
        final info = gift.slug.isNotEmpty
            ? widget.store.uniqueGiftValueFor(gift.slug)
            : null;
        final currency = (info != null && info.currency.isNotEmpty)
            ? info.currency
            : gift.valueCurrency;
        final pillAmount = (info != null && info.valuePrice > 0)
            ? info.valuePrice
            : ((info != null && info.averagePrice > 0)
                ? info.averagePrice
                : (gift.valueAmount > 0
                    ? gift.valueAmount
                    : gift.valueAverageAmount));
        final pillText = pillAmount > 0
            ? formatGiftCurrencyValue(pillAmount, currency)
            : (gift.stars > 0
                ? '${_StarGiftDetailDialogState._formatCount(gift.stars)} Stars'
                : 'N/A');

        final minAmount = (info != null && info.minimumPrice > 0)
            ? info.minimumPrice
            : gift.valueFloorAmount;
        final avgAmount = (info != null && info.averagePrice > 0)
            ? info.averagePrice
            : gift.valueAverageAmount;
        final minStr = minAmount > 0
            ? formatGiftCurrencyValue(minAmount, currency)
            : '';
        final avgStr = avgAmount > 0
            ? formatGiftCurrencyValue(avgAmount, currency)
            : '';

        final initialSaleStr = info != null && info.initialSaleDate > 0
            ? _StarGiftDetailDialogState._formatDateTime(info.initialSaleDate)
            : '';
        final lastSaleStr = info != null && info.lastSaleDate > 0
            ? _StarGiftDetailDialogState._formatDateTime(info.lastSaleDate)
            : '';
        final initialFiatStr = info != null && info.initialSalePrice > 0
            ? formatGiftCurrencyValue(info.initialSalePrice, currency)
            : '';
        final lastFiatStr = info != null && info.lastSalePrice > 0
            ? formatGiftCurrencyValue(info.lastSalePrice, currency)
            : '';
        final lastDeltaStr = info != null
            ? _formatPercentDelta(info.initialSalePrice, info.lastSalePrice)
            : '';

        final rows = <Widget>[
          if (initialSaleStr.isNotEmpty)
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Initial Sale',
              value: initialSaleStr,
            ),
          if (info != null &&
              (info.initialPriceStars > 0 || initialFiatStr.isNotEmpty))
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Initial Price',
              leadingWidget: info.initialPriceStars > 0
                  ? const Padding(
                      padding: EdgeInsets.only(right: 5),
                      child: SolarIcon('star', size: 15, color: _kStarGold),
                    )
                  : null,
              value: info.initialPriceStars > 0
                  ? (initialFiatStr.isNotEmpty
                      ? '${_StarGiftDetailDialogState._formatCount(info.initialPriceStars)} (~$initialFiatStr)'
                      : _StarGiftDetailDialogState._formatCount(
                          info.initialPriceStars,
                        ))
                  : initialFiatStr,
            ),
          if (lastSaleStr.isNotEmpty)
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Last Sale',
              value: lastSaleStr,
            ),
          if (lastFiatStr.isNotEmpty)
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Last Price',
              value: lastFiatStr,
              rarityText: lastDeltaStr,
              rarityColor: lastDeltaStr.startsWith('-')
                  ? p.danger
                  : const Color(0xFF2EA44F),
            ),
          if (minStr.isNotEmpty)
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Minimum Price',
              value: minStr,
              trailingHelpTap: () => setState(() {
                _activeHelpKey = _activeHelpKey == 'min' ? null : 'min';
              }),
            ),
          if (avgStr.isNotEmpty)
            _TraitRow(
              palette: p,
              fontFamily: ff,
              label: 'Average Price',
              value: avgStr,
              trailingHelpTap: () => setState(() {
                _activeHelpKey = _activeHelpKey == 'avg' ? null : 'avg';
              }),
            ),
        ];

        final helpText = switch (_activeHelpKey) {
          'min' =>
            '$minStr is the floor price for ${gift.title} gifts listed on Telegram and Fragment.',
          'avg' =>
            '$avgStr is the average sale price of ${gift.title} gifts on Telegram and Fragment over the past month.',
          _ => '',
        };

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: SizedBox(
                  width: 116,
                  height: 116,
                  child: _GiftArtPreview(
                    store: widget.store,
                    streamKey: 'gift_value_info:${gift.slug}:${gift.docId}',
                    docId: gift.docId,
                    size: 116,
                    animate: animateGift,
                    fallbackColor: _kStarGold,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2A82F0),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    pillText,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17.0,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text.rich(
                TextSpan(
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.0,
                    height: 1.38,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                  children: <InlineSpan>[
                    const TextSpan(text: 'The average sale price of '),
                    TextSpan(
                      text: gift.title,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const TextSpan(
                      text:
                          ' gifts on Telegram and Fragment over the past month.',
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
              if (rows.isNotEmpty) ...<Widget>[
                const SizedBox(height: 16),
                Container(
                  decoration: BoxDecoration(
                    color: p.settingsCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: p.divider.withValues(alpha: 0.72),
                      width: 1.0,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: <Widget>[
                      for (var i = 0; i < rows.length; i++) ...<Widget>[
                        if (i > 0)
                          Container(
                            height: 1.0,
                            color: p.divider.withValues(alpha: 0.65),
                          ),
                        rows[i],
                      ],
                    ],
                  ),
                ),
              ] else if (info == null && gift.slug.isNotEmpty) ...<Widget>[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: p.settingsCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: p.divider.withValues(alpha: 0.72),
                      width: 1.0,
                    ),
                  ),
                  child: Text(
                    'Loading market breakdown...',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.8,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
              if (helpText.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    helpText,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 12.2,
                      height: 1.35,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
              if (info != null && info.hasError) ...<Widget>[
                const SizedBox(height: 10),
                _ErrorBanner(
                  palette: p,
                  fontFamily: ff,
                  text: info.error,
                ),
              ],
              if (info != null &&
                  (info.forSaleOnTelegram > 0 ||
                      info.forSaleOnFragment > 0)) ...<Widget>[
                const SizedBox(height: 14),
                if (info.forSaleOnTelegram > 0)
                  _buildAvailabilityLink(
                    p,
                    ff,
                    gift,
                    count: info.forSaleOnTelegram,
                    platform: 'Telegram',
                    onTap: widget.onOpenTelegramResale,
                  ),
                if (info.forSaleOnFragment > 0) ...<Widget>[
                  if (info.forSaleOnTelegram > 0) const SizedBox(height: 6),
                  _buildAvailabilityLink(
                    p,
                    ff,
                    gift,
                    count: info.forSaleOnFragment,
                    platform: 'Fragment',
                    onTap: () {
                      final url = info.fragmentUrl.isNotEmpty
                          ? info.fragmentUrl
                          : 'https://fragment.com/gifts';
                      unawaited(openExternalUrl(url));
                    },
                  ),
                ],
              ],
              const SizedBox(height: 16),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: ff,
                radius: 24,
                height: 44,
                label: 'OK',
                onTap: widget.onClose,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAvailabilityLink(
    ExteraPalette p,
    String fontFamily,
    StarGiftItem gift, {
    required int count,
    required String platform,
    required VoidCallback onTap,
  }) {
    final countStr = _StarGiftDetailDialogState._formatCount(count);
    return Center(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Text(
                  '$countStr ',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                TelegramGiftStickerThumb(
                  store: widget.store,
                  docId: gift.docId,
                  size: 20,
                  animate: false,
                  streamKey: 'value_thumb_${gift.docId}_$platform',
                ),
                Text(
                  ' for sale on $platform >',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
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

class _CraftGiftGridTile extends StatefulWidget {
  const _CraftGiftGridTile({
    required this.store,
    required this.palette,
    required this.gift,
    required this.selected,
    required this.disabled,
    required this.animate,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftItem gift;
  final bool selected;
  final bool disabled;
  final bool animate;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_CraftGiftGridTile> createState() => _CraftGiftGridTileState();
}

class _CraftGiftGridTileState extends State<_CraftGiftGridTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final g = widget.gift;
    final numVal = g.num > 0 ? g.num : g.number;
    final hasBackdrop = g.isUnique &&
        (g.backdropCenterColor != 0 ||
            g.backdropEdgeColor != 0 ||
            g.backdropCenter != 0 ||
            g.backdropEdge != 0);
    final centerColor = hasBackdrop
        ? _StarGiftDetailDialogState._resolveColor(
            g.backdropCenterColor != 0
                ? g.backdropCenterColor
                : (g.backdropCenter != 0 ? g.backdropCenter : g.backdropEdge),
          )
        : p.settingsCard;
    final edgeColor = hasBackdrop
        ? _StarGiftDetailDialogState._resolveColor(
            g.backdropEdgeColor != 0
                ? g.backdropEdgeColor
                : (g.backdropEdge != 0 ? g.backdropEdge : g.backdropCenter),
          )
        : p.settingsCard;
    final patternColor = g.backdropPattern != 0
        ? _StarGiftDetailDialogState._resolveColor(g.backdropPattern)
        : Colors.white;

    return RepaintBoundary(
      child: MouseRegion(
        cursor: widget.disabled
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.disabled ? null : widget.onTap,
          child: Opacity(
            opacity: widget.disabled ? 0.50 : 1.0,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: hasBackdrop
                      ? RadialGradient(
                          center: Alignment.center,
                          radius: 0.95,
                          colors: <Color>[centerColor, edgeColor],
                        )
                      : null,
                  color: hasBackdrop ? null : p.settingsCard,
                  border: widget.selected
                      ? Border.all(color: p.accent, width: 2.0)
                      : null,
                ),
                child: Stack(
                  children: <Widget>[
                    if (g.patternDocId != 0)
                      Positioned.fill(
                        child: TelegramGiftPatternOverlay(
                          store: widget.store,
                          patternDocId: g.patternDocId,
                          patternColor: patternColor,
                          small: true,
                          opacityScale: 0.90,
                        ),
                      ),
                    if (hasBackdrop && _hovered && widget.animate)
                      const Positioned.fill(
                        child: GiftSheenOverlay(enabled: true, opacity: 0.14),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Expanded(
                            child: Center(
                              child: TelegramGiftStickerThumb(
                                store: widget.store,
                                docId: g.docId,
                                size: 60,
                                animate: widget.animate && _hovered,
                                streamKey:
                                    'craft_tile:${g.savedId.isNotEmpty ? g.savedId : g.docId}',
                                fallbackColor: hasBackdrop
                                    ? Colors.white
                                    : _kStarGold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            numVal > 0
                                ? '${g.title} #$numVal'
                                : g.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: hasBackdrop ? Colors.white : p.textPrimary,
                              fontSize: 10.6,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          if (g.craftChancePermille > 0) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              '+${(g.craftChancePermille / 10.0).toStringAsFixed(1)}%',
                              style: TextStyle(
                                color: _kStarGold,
                                fontSize: 10.0,
                                fontWeight: FontWeight.w700,
                                fontFamily: widget.fontFamily,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (widget.selected)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: p.accent,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const SolarIcon(
                            'check',
                            size: 12,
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
      ),
    );
  }
}
