part of '../star_gift_detail_modal.dart';

extension _StarGiftDetailHeroAndRegular on _StarGiftDetailDialogState {
  Widget _buildHeroHeader(
    BuildContext context,
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily, {
    required bool canManage,
    required bool canOffer,
    required bool canUpgrade,
    required List<({String icon, String label, bool destructive, VoidCallback onTap})> overflowItems,
  }) {
    final animateGift =
        store.coreSettings.isAnimationEnabled(PowerSavingBits.stickersPanel);
    final hasBackdrop = gift.isUnique &&
        (gift.backdropCenterColor != 0 ||
            gift.backdropEdgeColor != 0 ||
            gift.backdropCenter != 0 ||
            gift.backdropEdge != 0);
    final centerColor = hasBackdrop
        ? _StarGiftDetailDialogState._resolveColor(gift.backdropCenterColor != 0
            ? gift.backdropCenterColor
            : (gift.backdropCenter != 0
                ? gift.backdropCenter
                : gift.backdropEdge))
        : (p.isDark
            ? Color.lerp(p.settingsCard, Colors.white, 0.08)!
            : Color.lerp(p.settingsCard, p.accent, 0.14)!);
    final edgeColor = hasBackdrop
        ? _StarGiftDetailDialogState._resolveColor(gift.backdropEdgeColor != 0
            ? gift.backdropEdgeColor
            : (gift.backdropEdge != 0
                ? gift.backdropEdge
                : gift.backdropCenter))
        : (p.isDark
            ? Color.lerp(p.settingsCard, Colors.black, 0.25)!
            : Color.lerp(p.settingsCard, p.accent, 0.24)!);

    final numVal = gift.num > 0 ? gift.num : gift.number;
    final fgColor = hasBackdrop || p.isDark ? Colors.white : p.textPrimary;
    final subColor = fgColor.withValues(alpha: 0.80);
    final patternColor = gift.backdropPattern != 0
        ? _StarGiftDetailDialogState._resolveColor(gift.backdropPattern)
        : fgColor;
    final pillBackdrop = (Color.lerp(edgeColor, Colors.black, 0.22) ?? edgeColor)
        .withValues(alpha: hasBackdrop ? 0.60 : 0.22);

    void shareGift() {
      if (gift.slug.isNotEmpty) {
        final url = 'https://t.me/nft/${gift.slug}';
        Clipboard.setData(ClipboardData(text: url));
        store.showToast('Link copied: t.me/nft/${gift.slug}');
      } else {
        final copyTitle = numVal > 0 ? '${gift.title} #$numVal' : gift.title;
        Clipboard.setData(ClipboardData(text: copyTitle));
        store.showToast('Gift name copied');
      }
    }

    final isTonNft = gift.ownerAddress.isNotEmpty;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final canTransfer = !isTonNft &&
        (gift.canTransferAt == 0 || gift.canTransferAt <= nowSec);

    final heroActions =
        <({String icon, String label, bool locked, VoidCallback onTap})>[];
    if (canManage && gift.isUnique) {
      heroActions.add((
        icon: 'forward',
        label: 'Transfer',
        locked: !canTransfer,
        onTap: () {
          _dismissOverflowMenu();
          if (!canTransfer) {
            store.showToast(
              isTonNft
                  ? 'TON Blockchain gifts must be transferred via TON'
                  : 'Transfer available ${_StarGiftDetailDialogState._formatExportCountdown(gift.canTransferAt).toLowerCase()}',
            );
            return;
          }
          _setState(() {
            _errorText = '';
            _panel = _DetailPanel.transfer;
          });
        },
      ));
      if (!isTonNft) {
        heroActions.add((
          icon: 'filter_money',
          label: (gift.resaleStars > 0 || gift.resaleNanoTon > 0)
              ? 'Manage Sale'
              : 'Sell',
          locked: false,
          onTap: () => _openResalePanel(gift),
        ));
      }
      heroActions.add((
        icon: 'emoji_custom',
        label: gift.worn ? 'Take Off' : 'Wear',
        locked: false,
        onTap: () {
          _dismissOverflowMenu();
          if (gift.uniqueId != 0) {
            store.wearStarGift(gift.worn ? 0 : gift.uniqueId, 'status');
            store.showToast(
              gift.worn ? 'Emoji status cleared' : 'Applied as emoji status',
            );
          } else {
            store.showToast('Collectible status unavailable');
          }
        },
      ));
      heroActions.add((
        icon: 'share',
        label: 'Share',
        locked: false,
        onTap: shareGift,
      ));
    } else if (canManage) {
      if (canUpgrade) {
        heroActions.add((
          icon: 'settings_premium',
          label: 'Upgrade',
          locked: false,
          onTap: () {
            _dismissOverflowMenu();
            store.loadStarGiftUpgradePreview(gift.id);
            _setState(() {
              _errorText = '';
              _panel = _DetailPanel.upgrade;
            });
          },
        ));
      }
      if (!gift.hidden) {
        heroActions.add((
          icon: gift.pinned ? 'unpin' : 'pin',
          label: gift.pinned ? 'Unpin' : 'Pin',
          locked: false,
          onTap: () {
            _dismissOverflowMenu();
            store.manageStarGift(
              _effectivePeerId,
              gift.savedId,
              gift.pinned ? 'unpin' : 'pin',
            );
            store.showToast(gift.pinned ? 'Gift unpinned' : 'Gift pinned');
            Navigator.of(context).pop();
          },
        ));
      }
      heroActions.add((
        icon: 'share',
        label: 'Share',
        locked: false,
        onTap: shareGift,
      ));
    } else {
      if (canOffer) {
        heroActions.add((
          icon: 'filter_trade',
          label: 'Offer',
          locked: false,
          onTap: () {
            _dismissOverflowMenu();
            _setState(() {
              _errorText = '';
              _panel = _DetailPanel.offer;
            });
          },
        ));
      }
      if (gift.slug.isNotEmpty) {
        heroActions.add((
          icon: 'external',
          label: 'Open',
          locked: false,
          onTap: () =>
              unawaited(openExternalUrl('https://t.me/nft/${gift.slug}')),
        ));
      }
      heroActions.add((
        icon: 'share',
        label: 'Share',
        locked: false,
        onTap: shareGift,
      ));
    }

    final subtitleBadgeText = gift.modelName.isNotEmpty
        ? gift.modelName
        : (gift.availabilityTotal > 0
            ? 'Issued ${_StarGiftDetailDialogState._formatCount(gift.availabilityIssued > 0 ? gift.availabilityIssued : gift.availabilityTotal - gift.limitedLeft)} of ${_StarGiftDetailDialogState._formatCount(gift.availabilityTotal)}'
            : (gift.isUnique ? 'Collectible' : 'Star Gift'));

    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.25),
          radius: 1.15,
          colors: <Color>[centerColor, edgeColor],
        ),
      ),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: TelegramGiftPatternOverlay(
              store: store,
              patternDocId: gift.patternDocId,
              patternColor: patternColor,
              small: false,
              opacityScale: gift.patternDocId != 0 ? 1.0 : 0.45,
              showFallbackWhenEmpty: gift.isUnique,
            ),
          ),
          if (gift.isUnique && animateGift)
            const Positioned.fill(
              child: GiftSheenOverlay(
                enabled: true,
                opacity: 0.14,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              children: <Widget>[
                const SizedBox(height: 10),
                SizedBox(
                  width: 114,
                  height: 114,
                  child: _GiftArtPreview(
                    store: store,
                    streamKey:
                        'gift_detail_hero:${gift.savedId.isNotEmpty ? gift.savedId : gift.slug}:${gift.docId}',
                    docId: gift.docId,
                    size: 114,
                    animate: animateGift,
                    fallbackColor: hasBackdrop ? Colors.white : _kStarGold,
                  ),
                ),
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(text: gift.title),
                      if (numVal > 0)
                        TextSpan(
                          text: '  #$numVal',
                          style: TextStyle(
                            color: fgColor.withValues(alpha: 0.72),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: fgColor,
                    fontSize: 20.5,
                    fontWeight: FontWeight.w700,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        gift.isUnique && gift.ownerName.isNotEmpty && gift.modelName.isEmpty
                            ? 'Released by ${gift.ownerName}'
                            : subtitleBadgeText,
                        style: TextStyle(
                          color: subColor,
                          fontSize: 11.6,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    if (gift.resaleStars > 0 || gift.resaleNanoTon > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1F9D55).withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          [
                            'On Sale',
                            if (gift.resaleStars > 0)
                              '${_StarGiftDetailDialogState._formatCount(gift.resaleStars)} Stars',
                            if (gift.resaleNanoTon > 0)
                              '${_StarGiftDetailDialogState._formatTon(gift.resaleNanoTon)} TON',
                          ].join(' · '),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.4,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                  ],
                ),
                if (heroActions.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      for (var i = 0; i < heroActions.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: _HeroGlassPillButton(
                            icon: heroActions[i].icon,
                            label: heroActions[i].label,
                            locked: heroActions[i].locked,
                            fgColor: fgColor,
                            bgColor: pillBackdrop,
                            fontFamily: fontFamily,
                            onTap: heroActions[i].onTap,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            top: 12,
            right: 14,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (overflowItems.isNotEmpty) ...<Widget>[
                  _CircleFloatingBtn(
                    key: _moreBtnKey,
                    icon: 'more',
                    tooltip: 'More actions',
                    bg: Colors.black.withValues(alpha: 0.26),
                    fg: Colors.white,
                    onTap: () => _toggleOverflowMenu(
                      context,
                      p,
                      config,
                      fontFamily,
                      overflowItems,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                _CircleFloatingBtn(
                  icon: 'close',
                  tooltip: 'Close',
                  bg: Colors.black.withValues(alpha: 0.26),
                  fg: Colors.white,
                  onTap: () {
                    _dismissOverflowMenu();
                    Navigator.of(context).pop();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRegularMainView(
    BuildContext context,
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily, {
    required int pid,
    required String sender,
    required bool canManage,
    required bool canUpgrade,
    required List<({String icon, String label, bool destructive, VoidCallback onTap})>
        overflowItems,
  }) {
    final animateGift =
        store.coreSettings.isAnimationEnabled(PowerSavingBits.stickersPanel);
    final isVisibleOnProfile = gift.saved && !gift.hidden;
    final dateText = _StarGiftDetailDialogState._formatDateTime(gift.date);
    final hasSenderPeer = !gift.anonymous && gift.fromPeerId != 0;
    final resolvedSender = sender.isNotEmpty
        ? sender
        : (hasSenderPeer ? _resolvePeerTitle(store, gift.fromPeerId) : '');
    final senderLabel = gift.anonymous
        ? 'Anonymous'
        : (resolvedSender.isNotEmpty
            ? resolvedSender
            : (hasSenderPeer
                ? 'Peer ${ExteraBadgesService.peerIdToBareId(gift.fromPeerId)}'
                : ''));
    final canSellForStars = widget.isOwner &&
        gift.convertStars > 0 &&
        !gift.isUnique &&
        !gift.converted &&
        !gift.refunded &&
        gift.savedId.isNotEmpty;

    final rows = <Widget>[
      if (senderLabel.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'From',
          value: senderLabel,
          ownerPeerId: hasSenderPeer ? gift.fromPeerId : 0,
          avatarSize: 22,
          valueAccent: hasSenderPeer,
          store: store,
          onTap: hasSenderPeer
              ? () {
                  final targetId = gift.fromPeerId;
                  final navCtx = Navigator.of(context).context;
                  Navigator.of(context).pop();
                  showPeerProfileModal(navCtx, store, peerId: targetId);
                }
              : null,
          actionPillLabel: hasSenderPeer ? 'send a gift' : '',
          onActionPillTap: hasSenderPeer
              ? () {
                  final targetId = gift.fromPeerId;
                  final targetTitle = resolvedSender;
                  final navCtx = Navigator.of(context).context;
                  Navigator.of(context).pop();
                  showSendStarGiftModal(
                    navCtx,
                    store,
                    peerId: targetId,
                    peerTitle: targetTitle.isNotEmpty ? targetTitle : null,
                  );
                }
              : null,
        ),
      if (dateText.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Date',
          value: dateText,
        ),
      if (gift.stars > 0)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Value',
          value: _StarGiftDetailDialogState._formatCount(gift.stars),
          leadingWidget: const Padding(
            padding: EdgeInsets.only(right: 5),
            child: SolarIcon('star', size: 15, color: _kStarGold),
          ),
          actionPillLabel: canSellForStars
              ? 'sell for ${_StarGiftDetailDialogState._formatCount(gift.convertStars)} Stars'
              : '',
          onActionPillTap: canSellForStars
              ? () => _showConvertGiftConfirmDialog(
                    context,
                    store,
                    p,
                    config,
                    fontFamily,
                    gift,
                    pid,
                    gift.convertStars,
                  )
              : null,
        ),
      if (gift.message.trim().isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Message',
          value: gift.message.trim(),
          maxLines: 4,
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Flexible(
          child: Stack(
            children: <Widget>[
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const SizedBox(height: 10),
                    Center(
                      child: SizedBox(
                        width: 124,
                        height: 124,
                        child: _GiftArtPreview(
                          store: store,
                          streamKey:
                              'gift_detail_regular:${gift.savedId.isNotEmpty ? gift.savedId : gift.id}:${gift.docId}',
                          docId: gift.docId,
                          size: 124,
                          animate: animateGift,
                          fallbackColor: _kStarGold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Received Gift',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 21.0,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text.rich(
                        TextSpan(
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.0,
                            height: 1.38,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                          children: <InlineSpan>[
                            TextSpan(
                              text: gift.convertStars > 0
                                  ? 'You can add this gift to your profile or convert it to ${_StarGiftDetailDialogState._formatCount(gift.convertStars)} Stars. '
                                  : 'You received this gift on Telegram. ',
                            ),
                            WidgetSpan(
                              alignment: PlaceholderAlignment.baseline,
                              baseline: TextBaseline.alphabetic,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _showAboutStarsDialog(
                                    context,
                                    p,
                                    config,
                                    fontFamily,
                                  ),
                                  child: Text(
                                    'More about Stars >',
                                    style: TextStyle(
                                      color: p.accent,
                                      fontSize: 13.0,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (canUpgrade) ...<Widget>[
                      const SizedBox(height: 12),
                      Center(
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              store.loadStarGiftUpgradePreview(gift.id);
                              _setState(() {
                                _errorText = '';
                                _panel = _DetailPanel.upgrade;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: p.accentSoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  SolarIcon(
                                    'settings_premium',
                                    size: 14,
                                    color: p.accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    gift.upgradeStars > 0
                                        ? 'Upgrade to Collectible (${_StarGiftDetailDialogState._formatCount(gift.upgradeStars)} Stars)'
                                        : 'Upgrade to Collectible',
                                    style: TextStyle(
                                      color: p.accent,
                                      fontSize: 12.2,
                                      fontWeight: FontWeight.w600,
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
                      ),
                    ],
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
                    ],
                    if (_errorText.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      _ErrorBanner(
                        palette: p,
                        fontFamily: fontFamily,
                        text: _errorText,
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                top: 12,
                right: 14,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (overflowItems.isNotEmpty) ...<Widget>[
                      _CircleFloatingBtn(
                        key: _moreBtnKey,
                        icon: 'more',
                        tooltip: 'More actions',
                        bg: p.settingsCard,
                        fg: p.textPrimary,
                        onTap: () => _toggleOverflowMenu(
                          context,
                          p,
                          config,
                          fontFamily,
                          overflowItems,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    _CircleFloatingBtn(
                      icon: 'close',
                      tooltip: 'Close',
                      bg: p.settingsCard,
                      fg: p.textPrimary,
                      onTap: () {
                        _dismissOverflowMenu();
                        Navigator.of(context).pop();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          decoration: BoxDecoration(
            color: p.settingsCanvas,
            border: Border(
              top: BorderSide(
                color: p.divider.withValues(alpha: 0.45),
                width: 0.8,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (widget.isOwner && gift.savedId.isNotEmpty) ...<Widget>[
                Center(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        store.manageStarGift(
                          pid,
                          gift.savedId,
                          isVisibleOnProfile ? 'unsave' : 'save',
                        );
                        store.showToast(
                          isVisibleOnProfile
                              ? 'Gift hidden from profile'
                              : 'Gift displayed on profile',
                        );
                        Navigator.of(context).pop();
                      },
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text.rich(
                          TextSpan(
                            style: TextStyle(
                              fontSize: 12.4,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                            children: <InlineSpan>[
                              TextSpan(
                                text: isVisibleOnProfile
                                    ? 'This gift is visible. '
                                    : 'This gift is hidden. ',
                                style: TextStyle(color: p.textSecondary),
                              ),
                              TextSpan(
                                text: isVisibleOnProfile
                                    ? 'Hide from profile >'
                                    : 'Show on profile >',
                                style: TextStyle(
                                  color: p.accent,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              ExteraPrimaryButton(
                palette: p,
                fontFamily: fontFamily,
                radius: 24,
                height: 44,
                label: 'OK',
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
