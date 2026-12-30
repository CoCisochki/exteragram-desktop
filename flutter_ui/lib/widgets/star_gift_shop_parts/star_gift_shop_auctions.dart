part of '../star_gift_shop_modal.dart';

extension _StarGiftShopAuctions on _StarGiftShopModalState {
  Widget _buildAuctionsView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final auctions = store.activeStarGiftAuctions;
    return Column(
      key: const ValueKey<String>('auctions'),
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
                'Active Gift Auctions',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _startAuctionsFetch,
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
          child: auctions.isEmpty
              ? Center(
                  child: _auctionsFetching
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
                              'Loading active auctions…',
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
                              'settings_stars',
                              size: 32,
                              color: p.textMuted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No active auctions right now',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: auctions.length,
                  itemBuilder: (_, idx) {
                    final a = auctions[idx];
                    return RepaintBoundary(
                      child: GestureDetector(
                        onTap: () => _openAuctionDetail(a),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: p.isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.black.withValues(alpha: 0.035),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: <Widget>[
                              TelegramGiftStickerThumb(
                                store: store,
                                docId: a.docId,
                                size: 54,
                                animate: false,
                                streamKey: 'auction_row:${a.giftId}:${a.docId}',
                                fallbackColor: _kStarGold,
                              ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    a.title.isNotEmpty
                                        ? a.title
                                        : 'Gift Auction',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 14.0,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    a.finished
                                        ? 'Finished'
                                        : 'Round ${a.round}/${a.totalRounds} · ${a.giftsLeft} left',
                                    style: TextStyle(
                                      color: p.textSecondary,
                                      fontSize: 11.8,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                  if (a.myBidStars > 0)
                                    Text(
                                      'Your bid: ${_StarGiftShopModalState._formatCount(a.myBidStars)} Stars'
                                      '${a.myPosition > 0 ? ' (Rank #${a.myPosition})' : ''}',
                                      style: TextStyle(
                                        color: p.accent,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _kStarGold.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Min ${_StarGiftShopModalState._formatCount(a.minBidStars)}',
                                    style: TextStyle(
                                      color: _kStarGold,
                                      fontSize: 11.0,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SolarIcon(
                                  'chevron_right',
                                  size: 15,
                                  color: p.iconSecondary,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAuctionBidSheet({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required StarGiftAuctionState fallbackAuction,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final live = store.starGiftAuctionState;
    final state = (live != null &&
            (live.giftId == fallbackAuction.giftId ||
                (fallbackAuction.slug.isNotEmpty &&
                    live.slug == fallbackAuction.slug)))
        ? live
        : fallbackAuction;
    final isUpdate = state.myBidStars > 0;

    return ListView(
      key: ValueKey<String>('auction_${state.giftId}_${state.slug}'),
      padding: const EdgeInsets.fromLTRB(16, 62, 16, 20),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.settingsCard,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: <Widget>[
              _CatalogStickerPreview(
                store: store,
                docId: state.docId,
                size: 64,
                animate: animateStickers,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      state.finished
                          ? 'Auction Finished'
                          : 'Round ${state.round} of ${state.totalRounds}',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${state.giftsLeft} gifts left · Ends in ${_StarGiftShopModalState._formatCountdown(state.roundEndDate > 0 ? state.roundEndDate : state.endDate)}',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.0,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        Text(
                          'Min bid: ${_StarGiftShopModalState._formatCount(state.minBidStars)} Stars',
                          style: TextStyle(
                            color: _kStarGold,
                            fontSize: 12.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                        if (state.myPosition > 0) ...<Widget>[
                          const SizedBox(width: 10),
                          Text(
                            'Rank #${state.myPosition}',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 12.0,
                              fontWeight: FontWeight.w700,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (state.bidLevels.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: state.bidLevels.take(6).map((lvl) {
              return GestureDetector(
                onTap: () => _bidAmountCtrl.text = lvl.toString(),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _kStarGold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${_StarGiftShopModalState._formatCount(lvl)} Stars',
                    style: TextStyle(
                      color: _kStarGold,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              );
            }).toList(growable: false),
          ),
        ],
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _bidAmountCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: isUpdate ? 'New Bid Amount (Stars)' : 'Bid Amount (Stars)',
          hintText: state.minBidStars.toString(),
          prefixIcon: 'star',
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 10),
        _buildRecipientRow(p, config, fontFamily),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _bidMsgCtrl,
          palette: p,
          fontFamily: fontFamily,
          hintText: 'Message (optional)',
        ),
        const SizedBox(height: 8),
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'eye_off',
              title: 'Hide my name',
              switchValue: _bidHideName,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) => _setState(() => _bidHideName = v),
            ),
          ],
        ),
        if (_actionError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _ErrorBox(palette: p, fontFamily: fontFamily, text: _actionError),
        ],
        const SizedBox(height: 12),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'star',
          label: _actionBusy
              ? 'Submitting Bid...'
              : (isUpdate ? 'Update Bid' : 'Place Bid'),
          onTap: _actionBusy || state.finished
              ? null
              : () {
                  final amt = int.tryParse(_bidAmountCtrl.text.trim()) ?? 0;
                  if (amt <= 0 || amt < state.minBidStars) {
                    _setState(
                      () => _actionError =
                          'Minimum bid is ${_StarGiftShopModalState._formatCount(state.minBidStars)} Stars',
                    );
                    return;
                  }
                  if (isUpdate && amt <= state.myBidStars) {
                    _setState(
                      () => _actionError =
                          'New bid must exceed your current bid (${_StarGiftShopModalState._formatCount(state.myBidStars)} Stars)',
                    );
                    return;
                  }
                  _setState(() {
                    _actionBusy = true;
                    _actionError = '';
                  });
                  store.starGiftAuctionAction(<String, dynamic>{
                    'action': 'bid',
                    'giftId': state.giftId.toString(),
                    'amount': amt,
                    'peerId': _recipientPeerId.toString(),
                    'message': _bidMsgCtrl.text.trim(),
                    'hideName': _bidHideName,
                    'updateBid': isUpdate,
                  });
                },
        ),
        if (state.topBids.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          ExteraSectionHeader(
            title: 'Recent & Top Bids',
            palette: p,
            fontFamily: fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: config.sectionRadius,
            showDividers: config.dividerStyle == DividerStyle.line,
            children: state.topBids.take(10).map((b) {
              return ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: b.peerName.isNotEmpty
                    ? '#${b.position} · ${b.peerName}'
                    : 'Rank #${b.position}',
                titleColor: b.isSelf ? p.accent : null,
                trailingText: '${_StarGiftShopModalState._formatCount(b.amountStars)} Stars',
                minHeight: 40,
              );
            }).toList(growable: false),
          ),
        ],
      ],
    );
  }
}
