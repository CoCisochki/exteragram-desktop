part of '../star_gift_detail_modal.dart';

extension _StarGiftDetailMainView on _StarGiftDetailDialogState {
  String _resolvePeerTitle(
    ChatStore store,
    int peerId, {
    String explicitName = '',
  }) {
    final explicit = explicitName.trim();
    if (explicit.isNotEmpty) {
      return explicit;
    }
    if (peerId == 0) {
      return '';
    }
    final info = store.profileFor(peerId) ??
        (store.peerInfo?.peerId == peerId ? store.peerInfo : null);
    if (info != null && info.title.trim().isNotEmpty) {
      return info.title.trim();
    }
    for (final d in store.dialogs) {
      if (d.peerId == peerId && d.title.trim().isNotEmpty) {
        return d.title.trim();
      }
    }
    if (peerId == store.session.selfId &&
        store.session.selfName.trim().isNotEmpty) {
      return store.session.selfName.trim();
    }
    return '';
  }

  Widget _buildMainView(
    BuildContext context,
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final sender = gift.anonymous
        ? 'Anonymous'
        : _resolvePeerTitle(
            store,
            gift.fromPeerId,
            explicitName: gift.fromName,
          );
    final dateText = _StarGiftDetailDialogState._formatDate(gift.date);
    final pid = _effectivePeerId;
    final canManage = widget.isOwner && gift.savedId.isNotEmpty;
    final canOffer = !widget.isOwner &&
        gift.slug.isNotEmpty &&
        (gift.ownerPeerId != 0 || pid != 0);
    final canUpgrade =
        canManage && !gift.isUnique && (gift.canUpgrade || gift.upgradable);
    final collections = store.starGiftCollectionsFor(pid);
    final giftCollectionTitles = collections
        .where((c) => gift.collectionIds.contains(c.collectionId))
        .map((c) => c.title)
        .toList(growable: false);
    final issuedCount = gift.availabilityIssued > 0
        ? gift.availabilityIssued
        : (gift.availabilityTotal > 0
            ? gift.availabilityTotal - gift.limitedLeft
            : 0);

    final modelRarity = _StarGiftDetailDialogState._formatTraitRarity(
      gift.modelRarityLabel,
      gift.modelRarity,
    );
    final backdropRarity = _StarGiftDetailDialogState._formatTraitRarity(
      gift.backdropRarityLabel,
      gift.backdropRarity,
    );
    final patternRarity = _StarGiftDetailDialogState._formatTraitRarity(
      gift.patternRarityLabel,
      gift.patternRarity,
    );
    final isTonNft = gift.ownerAddress.isNotEmpty;
    final hasTonNotice = isTonNft || gift.giftAddress.isNotEmpty;
    final tonViewerId =
        gift.giftAddress.isNotEmpty ? gift.giftAddress : gift.giftAddress.isEmpty && isTonNft ? gift.ownerAddress : '';
    final tgPeerId =
        gift.ownerPeerId != 0 ? gift.ownerPeerId : (widget.isOwner ? pid : 0);
    final resolvedTgOwner = _resolvePeerTitle(
      store,
      tgPeerId,
      explicitName: gift.ownerName,
    );
    final tgOwnerName = resolvedTgOwner.isNotEmpty
        ? resolvedTgOwner
        : (tgPeerId != 0
            ? 'Peer ${ExteraBadgesService.peerIdToBareId(tgPeerId)}'
            : '');
    final resolvedOwner = _resolvePeerTitle(
      store,
      gift.ownerPeerId,
      explicitName: gift.ownerName,
    );
    final ownerLabel = isTonNft
        ? _StarGiftDetailDialogState._shortAddress(gift.ownerAddress)
        : (resolvedOwner.isNotEmpty
            ? resolvedOwner
            : (gift.ownerPeerId != 0
                ? 'Peer ${ExteraBadgesService.peerIdToBareId(gift.ownerPeerId)}'
                : ''));
    final valueText = gift.valueAmount > 0
        ? '~${formatGiftCurrencyValue(gift.valueAmount, gift.valueCurrency)}'
        : (gift.stars > 0 ? '${_StarGiftDetailDialogState._formatCount(gift.stars)} Stars' : '');
    final valueSubParts = <String>[
      if (gift.valueFloorAmount > 0)
        'Floor ${formatGiftCurrencyValue(gift.valueFloorAmount, gift.valueCurrency)}',
      if (gift.valueAverageAmount > 0)
        'Avg ${formatGiftCurrencyValue(gift.valueAverageAmount, gift.valueCurrency)}',
    ];
    final exportCountdown = _StarGiftDetailDialogState._formatExportCountdown(gift.canExportAt);

    final overflowItems =
        <({String icon, String label, bool destructive, VoidCallback onTap})>[];
    if (canManage && gift.isUnique && gift.uniqueId != 0) {
      overflowItems.add((
        icon: 'palette',
        label: 'Apply Profile Color',
        destructive: false,
        onTap: () {
          store.wearStarGift(gift.uniqueId, 'profile_color');
          store.showToast('Applied as profile color');
        },
      ));
      overflowItems.add((
        icon: 'check_circle',
        label: 'Apply Status & Color',
        destructive: false,
        onTap: () {
          store.wearStarGift(gift.uniqueId, 'both');
          store.showToast('Applied status & color');
        },
      ));
    }
    if (canManage && !gift.hidden) {
      overflowItems.add((
        icon: gift.pinned ? 'unpin' : 'pin',
        label: gift.pinned ? 'Unpin from Profile' : 'Pin to Profile',
        destructive: false,
        onTap: () {
          store.manageStarGift(
            pid,
            gift.savedId,
            gift.pinned ? 'unpin' : 'pin',
          );
          store.showToast(gift.pinned ? 'Gift unpinned' : 'Gift pinned');
          Navigator.of(context).pop();
        },
      ));
    }
    if (canManage) {
      final showOnProfile = gift.hidden || gift.canSave || !gift.saved;
      overflowItems.add((
        icon: showOnProfile ? 'eye' : 'eye_off',
        label: showOnProfile ? 'Show on Profile' : 'Hide from Profile',
        destructive: false,
        onTap: () {
          store.manageStarGift(
            pid,
            gift.savedId,
            showOnProfile ? 'save' : 'unsave',
          );
          store.showToast(
            showOnProfile
                ? 'Gift displayed on profile'
                : 'Gift hidden from profile',
          );
          Navigator.of(context).pop();
        },
      ));
      if (collections.isNotEmpty || gift.collectionIds.isNotEmpty) {
        overflowItems.add((
          icon: 'folder',
          label: 'Collections',
          destructive: false,
          onTap: () => _setState(() {
            _errorText = '';
            _panel = _DetailPanel.collections;
          }),
        ));
      }
    }
    if (canManage && gift.isUnique && !isTonNft) {
      overflowItems.add((
        icon: 'filter_money',
        label: (gift.resaleStars > 0 || gift.resaleNanoTon > 0)
            ? 'Manage Sale'
            : 'Sell',
        destructive: false,
        onTap: () => _openResalePanel(gift),
      ));
      if (!gift.burned) {
        overflowItems.add((
          icon: 'settings_gift',
          label: 'Craft',
          destructive: false,
          onTap: () => _openCraftPanel(gift),
        ));
      }
    }
    if (gift.slug.isNotEmpty) {
      overflowItems.add((
        icon: 'copy',
        label: 'Copy Link',
        destructive: false,
        onTap: () {
          Clipboard.setData(
            ClipboardData(text: 'https://t.me/nft/${gift.slug}'),
          );
          store.showToast('Link copied');
        },
      ));
      overflowItems.add((
        icon: 'share',
        label: 'Share',
        destructive: false,
        onTap: () => _showShareGiftDialog(
          context,
          store,
          p,
          config,
          fontFamily,
          gift,
        ),
      ));
      overflowItems.add((
        icon: 'external',
        label: 'Open in Fragment',
        destructive: false,
        onTap: () => unawaited(
          openExternalUrl('https://fragment.com/gift/${gift.slug}'),
        ),
      ));
    }
    if (gift.giftAddress.isNotEmpty) {
      overflowItems.add((
        icon: 'external',
        label: 'TON Explorer',
        destructive: false,
        onTap: () => unawaited(
          openExternalUrl('https://tonviewer.com/${gift.giftAddress}'),
        ),
      ));
    }
    final effConvertStars =
        gift.convertStars > 0 ? gift.convertStars : gift.stars;
    if (canManage &&
        !gift.isUnique &&
        !gift.converted &&
        !gift.refunded &&
        (gift.canConvert || gift.convertStars > 0)) {
      overflowItems.add((
        icon: 'star',
        label: effConvertStars > 0
            ? 'Convert to ${_StarGiftDetailDialogState._formatCount(effConvertStars)} Stars'
            : 'Convert to Stars',
        destructive: true,
        onTap: () => _showConvertGiftConfirmDialog(
          context,
          store,
          p,
          config,
          fontFamily,
          gift,
          pid,
          effConvertStars,
        ),
      ));
    }

    if (!gift.isUnique) {
      return _buildRegularMainView(
        context,
        store,
        gift,
        p,
        config,
        fontFamily,
        pid: pid,
        sender: sender,
        canManage: canManage,
        canUpgrade: canUpgrade,
        overflowItems: overflowItems,
      );
    }

    final tableRows = <Widget>[
      if (isTonNft) ...<Widget>[
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Owner',
          value: ownerLabel,
          valueAccent: false,
          onTap: () {
            Clipboard.setData(ClipboardData(text: gift.ownerAddress));
            store.showToast('Owner address copied');
          },
        ),
        if (tgOwnerName.isNotEmpty)
          _TraitRow(
            palette: p,
            fontFamily: fontFamily,
            label: 'Telegram',
            value: tgOwnerName,
            ownerPeerId: tgPeerId,
            valueAccent: true,
            store: store,
            onTap: tgPeerId != 0
                ? () {
                    final hostCtx =
                        Navigator.of(context).overlay?.context ?? context;
                    Navigator.of(context).pop();
                    showPeerProfileModal(hostCtx, store, peerId: tgPeerId);
                  }
                : null,
          ),
      ] else if (ownerLabel.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Owner',
          value: ownerLabel,
          ownerPeerId: gift.ownerPeerId,
          valueAccent: gift.ownerPeerId != 0,
          store: store,
          onTap: gift.ownerPeerId != 0
              ? () {
                  final targetId = gift.ownerPeerId;
                  final hostCtx =
                      Navigator.of(context).overlay?.context ?? context;
                  Navigator.of(context).pop();
                  showPeerProfileModal(hostCtx, store, peerId: targetId);
                }
              : null,
        ),
      if (sender.isNotEmpty && (!gift.isUnique || ownerLabel.isEmpty))
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'From',
          value: sender,
          ownerPeerId: !gift.anonymous ? gift.fromPeerId : 0,
          valueAccent: !gift.anonymous && gift.fromPeerId != 0,
          store: store,
          onTap: !gift.anonymous && gift.fromPeerId != 0
              ? () {
                  final targetId = gift.fromPeerId;
                  final hostCtx =
                      Navigator.of(context).overlay?.context ?? context;
                  Navigator.of(context).pop();
                  showPeerProfileModal(hostCtx, store, peerId: targetId);
                }
              : null,
        ),
      if (gift.modelName.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Model',
          value: gift.modelName,
          valueAccent: false,
          rarityText: modelRarity,
          rarityColor: _kTonBlue,
        ),
      if (gift.patternName.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Symbol',
          value: gift.patternName,
          valueAccent: false,
          rarityText: patternRarity,
          rarityColor: _kTonBlue,
        ),
      if (gift.backdropName.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Backdrop',
          value: gift.backdropName,
          valueAccent: false,
          rarityText: backdropRarity,
          rarityColor: _kTonBlue,
        ),
      if (gift.availabilityTotal > 0)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Quantity',
          value:
              '${_StarGiftDetailDialogState._formatCount(issuedCount)}/${_StarGiftDetailDialogState._formatCount(gift.availabilityTotal)} issued',
        ),
      if (valueText.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Value',
          value: valueText,
          subtitle: valueSubParts.join(' · '),
          actionPillLabel:
              (gift.valueAmount > 0 || gift.slug.isNotEmpty)
                  ? 'learn more'
                  : '',
          onActionPillTap: (gift.valueAmount > 0 || gift.slug.isNotEmpty)
              ? () => _showValueInfoDialog(
                    context,
                    p,
                    config,
                    fontFamily,
                    gift,
                  )
              : null,
        ),
      if (giftCollectionTitles.isNotEmpty || (canManage && collections.isNotEmpty))
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Collection',
          value: giftCollectionTitles.isNotEmpty
              ? giftCollectionTitles.join(', ')
              : 'None',
          valueAccent: canManage,
          onTap: canManage
              ? () => _setState(() {
                    _errorText = '';
                    _panel = _DetailPanel.collections;
                  })
              : null,
        ),
      if (exportCountdown.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Export',
          value: exportCountdown,
        ),
      if (dateText.isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Date',
          value: dateText,
        ),
      if (gift.message.trim().isNotEmpty)
        _TraitRow(
          palette: p,
          fontFamily: fontFamily,
          label: 'Original details',
          value: gift.message.trim(),
          maxLines: 4,
        ),
    ];

    final isVisibleOnProfile = gift.saved && !gift.hidden;
    final isForSaleViewer =
        !widget.isOwner && (gift.resaleStars > 0 || gift.resaleNanoTon > 0);
    final String footerLabel;
    final String? footerIcon;
    final VoidCallback footerAction;
    if (canUpgrade) {
      footerLabel = gift.upgradeStars > 0
          ? 'Upgrade (${_StarGiftDetailDialogState._formatCount(gift.upgradeStars)} Stars)'
          : 'Upgrade to Unique';
      footerIcon = 'settings_premium';
      footerAction = () {
        store.loadStarGiftUpgradePreview(gift.id);
        _setState(() {
          _errorText = '';
          _panel = _DetailPanel.upgrade;
        });
      };
    } else if (isForSaleViewer) {
      final priceStr = gift.resaleStars > 0 && !gift.resaleTonOnly
          ? '${_StarGiftDetailDialogState._formatCount(gift.resaleStars)} Stars'
          : '${_StarGiftDetailDialogState._formatTon(gift.resaleNanoTon)} TON';
      footerLabel = 'Buy for $priceStr';
      footerIcon = gift.resaleStars > 0 && !gift.resaleTonOnly ? 'star' : null;
      footerAction = () {
        if (gift.slug.isEmpty) {
          store.showToast('Listing unavailable');
          return;
        }
        _showBuyResaleConfirmDialog(context, store, p, config, fontFamily, gift);
      };
    } else if (canOffer) {
      footerLabel = 'Make an Offer';
      footerIcon = 'filter_trade';
      footerAction = () => _setState(() {
            _errorText = '';
            _panel = _DetailPanel.offer;
          });
    } else {
      footerLabel = 'OK';
      footerIcon = null;
      footerAction = () => Navigator.of(context).pop();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _buildHeroHeader(
                  context,
                  store,
                  gift,
                  p,
                  config,
                  fontFamily,
                  canManage: canManage,
                  canOffer: canOffer,
                  canUpgrade: canUpgrade,
                  overflowItems: overflowItems,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (hasTonNotice && tonViewerId.isNotEmpty) ...<Widget>[
                        Center(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => unawaited(
                                openExternalUrl(
                                  'https://tonviewer.com/$tonViewerId',
                                ),
                              ),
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
                                        text:
                                            'This gift is on the TON Blockchain. ',
                                        style: TextStyle(
                                          color: p.textSecondary,
                                        ),
                                      ),
                                      TextSpan(
                                        text: 'View >',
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
                      if (tableRows.isNotEmpty)
                        Container(
                          decoration: BoxDecoration(
                            color: p.settingsCard,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: p.divider.withValues(alpha: 0.72),
                              width: 1.0,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: <Widget>[
                              for (var i = 0; i < tableRows.length; i++) ...<Widget>[
                                if (i > 0)
                                  Container(
                                    height: 1.0,
                                    color: p.divider.withValues(alpha: 0.65),
                                  ),
                                tableRows[i],
                              ],
                            ],
                          ),
                        ),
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
              ],
            ),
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
              if (canManage) ...<Widget>[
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
                icon: footerIcon,
                label: footerLabel,
                onTap: footerAction,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOverflowGlassMenu(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    List<({String icon, String label, bool destructive, VoidCallback onTap})>
        overflowItems, {
    double? maxHeight,
    ScrollController? scrollController,
  }) {
    return Container(
      width: 218,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.30),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: GlassSurface(
        palette: p,
        surfaceStyle: config.glassSurfaceStyle,
        outlineStyle: config.glassOutlineStyle,
        baseColor: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Builder(
            builder: (menuCtx) {
              final screenH = MediaQuery.sizeOf(menuCtx).height;
              final maxMenuH = maxHeight ?? math.max(120.0, screenH - 32.0);
              return ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxMenuH),
                child: Scrollbar(
                  controller: scrollController,
                  thickness: 3.0,
                  radius: const Radius.circular(99),
                  child: SingleChildScrollView(
                    controller: scrollController,
                    primary: false,
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (var i = 0; i < overflowItems.length; i++) ...<Widget>[
                        if (i > 0)
                          Container(
                            height: 0.6,
                            color: p.divider.withValues(alpha: 0.38),
                          ),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              _dismissOverflowMenu();
                              overflowItems[i].onTap();
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9.0,
                              ),
                              child: Row(
                                children: <Widget>[
                                  SolarIcon(
                                    overflowItems[i].icon,
                                    size: 16,
                                    color: overflowItems[i].destructive
                                        ? p.danger
                                        : p.iconPrimary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      overflowItems[i].label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: overflowItems[i].destructive
                                            ? p.danger
                                            : p.textPrimary,
                                        fontSize: 13.0,
                                        fontWeight: FontWeight.w500,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
