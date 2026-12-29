part of '../star_gift_detail_modal.dart';

extension _StarGiftDetailUpgradeTransfer on _StarGiftDetailDialogState {
  Widget _buildUpgradeView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final preview = store.starGiftUpgradePreview;
    final hasPreview = preview != null &&
        (preview.giftId == 0 || preview.giftId == gift.id);
    final upgradeCost = (hasPreview && preview.upgradeStars > 0)
        ? preview.upgradeStars
        : gift.upgradeStars;
    final animateGift =
        store.coreSettings.isAnimationEnabled(PowerSavingBits.stickersPanel);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Upgrading converts this Star Gift into a unique collectible NFT with randomized model, symbol, and backdrop.',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.8,
              height: 1.4,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(height: 12),
          if (!hasPreview)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: ExteraM3Loader(
                  color: p.accent,
                  size: 30,
                  enabled: config.newLoadingStyle,
                ),
              ),
            )
          else ...<Widget>[
            if (preview.models.isNotEmpty) ...<Widget>[
              ExteraSectionHeader(
                title: 'Sample Models (${preview.models.length})',
                palette: p,
                fontFamily: fontFamily,
              ),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: preview.models.length.clamp(0, 16),
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final m = preview.models[idx];
                    return Container(
                      width: 82,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.black.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: <Widget>[
                          Expanded(
                            child: _GiftArtPreview(
                              store: store,
                              streamKey: 'gift_upgrade_model:$idx:${m.docId}',
                              docId: m.docId,
                              size: 40,
                              animate: animateGift,
                              fallbackColor: p.accent,
                            ),
                          ),
                          Text(
                            m.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              fontFamily: fontFamily,
                            ),
                          ),
                          if (m.rarityPermille > 0)
                            Text(
                              _StarGiftDetailDialogState._formatPermille(m.rarityPermille),
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 9.8,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (preview.backdrops.isNotEmpty) ...<Widget>[
              ExteraSectionHeader(
                title: 'Possible Backdrops (${preview.backdrops.length})',
                palette: p,
                fontFamily: fontFamily,
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: preview.backdrops.take(12).map((b) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: LinearGradient(
                        colors: <Color>[
                          _StarGiftDetailDialogState._resolveColor(b.centerColor),
                          _StarGiftDetailDialogState._resolveColor(b.edgeColor),
                        ],
                      ),
                    ),
                    child: Text(
                      b.rarityPermille > 0
                          ? '${b.name} (${_StarGiftDetailDialogState._formatPermille(b.rarityPermille)})'
                          : b.name,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                  );
                }).toList(growable: false),
              ),
              const SizedBox(height: 12),
            ],
          ],
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: config.sectionRadius,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'info',
                title: 'Keep original details',
                subtitle: 'Preserve sender, date, and gift message',
                switchValue: _keepOriginalDetails,
                md3Controls: config.md3Controls,
                transitionMode: config.transitionMode,
                onSwitchChanged: (v) =>
                    _setState(() => _keepOriginalDetails = v),
              ),
              if (upgradeCost > 0)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'star',
                  title: 'Pay with Stars',
                  subtitle: '${_StarGiftDetailDialogState._formatCount(upgradeCost)} Stars',
                  switchValue: _upgradePayStars,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: (v) =>
                      _setState(() => _upgradePayStars = v),
                ),
            ],
          ),
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ErrorBanner(palette: p, fontFamily: fontFamily, text: _errorText),
          ],
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'settings_premium',
            label: _busy
                ? 'Upgrading...'
                : (upgradeCost > 0 && _upgradePayStars
                    ? 'Upgrade for ${_StarGiftDetailDialogState._formatCount(upgradeCost)} Stars'
                    : 'Confirm Upgrade'),
            onTap: _busy
                ? null
                : () {
                    _setState(() {
                      _busy = true;
                      _errorText = '';
                    });
                    store.upgradeStarGift(
                      gift.savedId,
                      keepOriginalDetails: _keepOriginalDetails,
                      payStars: _upgradePayStars,
                    );
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildTransferView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final query = _transferSearchCtrl.text.trim().toLowerCase();
    final peers = store.dialogs
        .where((d) =>
            d.peerId != 0 &&
            d.peerId != store.session.selfId &&
            d.peerKind == 'user' &&
            (query.isEmpty || d.title.toLowerCase().contains(query)))
        .take(20)
        .toList(growable: false);
    final manualId = parseUint64Id(_transferPeerIdCtrl.text.trim());
    final resolvedPeerId =
        manualId != 0 ? manualId : _selectedTransferPeerId;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSearchBar(
            controller: _transferSearchCtrl,
            palette: p,
            hintText: 'Filter chats...',
            fontFamily: fontFamily,
            onChanged: (_) => _setState(() {}),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 190),
            child: peers.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'No matching users in recent chats',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: peers.length,
                    itemBuilder: (_, idx) {
                      final d = peers[idx];
                      final selected = _selectedTransferPeerId == d.peerId &&
                          manualId == 0;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _setState(() {
                          _selectedTransferPeerId = d.peerId;
                          _transferPeerIdCtrl.clear();
                        }),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? p.accent.withValues(alpha: 0.16)
                                : (p.isDark
                                    ? Colors.white.withValues(alpha: 0.04)
                                    : Colors.black.withValues(alpha: 0.03)),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: <Widget>[
                              PeerAvatar(
                                size: 32,
                                colorIndex: d.colorIndex,
                                initials: d.initials,
                                store: store,
                                peerId: d.peerId,
                                hasAvatar: d.hasAvatar,
                                avatarCorners: config.avatarCorners,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  d.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 13.2,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ),
                              if (selected)
                                SolarIcon(
                                  'check_circle',
                                  size: 18,
                                  color: p.accent,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 8),
          ExteraTextField(
            controller: _transferPeerIdCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: 'Or Peer ID',
            hintText: 'Numeric user ID',
            keyboardType: TextInputType.number,
            onChanged: (_) => _setState(() {}),
          ),
          if (gift.transferStars > 0) ...<Widget>[
            const SizedBox(height: 10),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: config.sectionRadius,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'star',
                  title: 'Transfer Fee',
                  subtitle: '${_StarGiftDetailDialogState._formatCount(gift.transferStars)} Stars',
                  switchValue: _transferPayStars,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: (v) =>
                      _setState(() => _transferPayStars = v),
                ),
              ],
            ),
          ],
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ErrorBanner(palette: p, fontFamily: fontFamily, text: _errorText),
          ],
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'forward',
            label: _busy ? 'Transferring...' : 'Confirm Transfer',
            onTap: _busy || resolvedPeerId == 0
                ? null
                : () {
                    _setState(() {
                      _busy = true;
                      _errorText = '';
                    });
                    store.transferStarGift(
                      gift.savedId,
                      resolvedPeerId,
                      payStars: _transferPayStars,
                    );
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildOfferView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final targetOwnerId =
        gift.ownerPeerId != 0 ? gift.ownerPeerId : _effectivePeerId;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraPillSelector<bool>(
            palette: p,
            fontFamily: fontFamily,
            value: _offerIsTon,
            options: const <({bool value, String label})>[
              (value: false, label: 'Offer Stars'),
              (value: true, label: 'Offer TON'),
            ],
            onChanged: (v) => _setState(() => _offerIsTon = v),
          ),
          const SizedBox(height: 10),
          ExteraTextField(
            controller: _offerAmountCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: _offerIsTon ? 'Offer Amount (TON)' : 'Offer Amount (Stars)',
            hintText: _offerIsTon ? '2.0' : '1000',
            prefixIcon: _offerIsTon ? 'filter_money' : 'star',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 10),
          ExteraPillSelector<int>(
            palette: p,
            fontFamily: fontFamily,
            value: _offerDurationSec,
            options: const <({int value, String label})>[
              (value: 86400, label: '24h'),
              (value: 172800, label: '48h'),
              (value: 259200, label: '72h'),
            ],
            onChanged: (v) => _setState(() => _offerDurationSec = v),
          ),
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            _ErrorBanner(palette: p, fontFamily: fontFamily, text: _errorText),
          ],
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'send',
            label: _busy ? 'Sending Offer...' : 'Send Offer',
            onTap: _busy || targetOwnerId == 0
                ? null
                : () {
                    final amount = _offerIsTon
                        ? _StarGiftDetailDialogState._parseTonNano(_offerAmountCtrl.text)
                        : int.tryParse(_offerAmountCtrl.text.trim());
                    if (amount == null || amount <= 0) {
                      _setState(() => _errorText = 'Enter a valid offer amount');
                      return;
                    }
                    _setState(() {
                      _busy = true;
                      _errorText = '';
                    });
                    store.starGiftOfferAction(<String, dynamic>{
                      'action': 'send',
                      'peerId': targetOwnerId.toString(),
                      'slug': gift.slug,
                      'amount': amount,
                      'isTon': _offerIsTon,
                      'duration': _offerDurationSec,
                    });
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildCollectionsView(
    ChatStore store,
    StarGiftItem gift,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final pid = _effectivePeerId;
    final collections = store.starGiftCollectionsFor(pid);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (collections.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text(
                'No gift collections created yet.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  fontFamily: fontFamily,
                ),
              ),
            )
          else
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: config.sectionRadius,
              showDividers: config.dividerStyle == DividerStyle.line,
              children: collections.map((col) {
                final member = gift.collectionIds.contains(col.collectionId);
                return ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'folder',
                  title: col.title,
                  subtitle: '${col.giftsCount} gifts',
                  trailing: SolarIcon(
                    member ? 'check_circle' : 'add',
                    size: 18,
                    color: member ? p.accent : p.iconSecondary,
                  ),
                  onTap: () {
                    store.starGiftCollectionsAction(<String, dynamic>{
                      'action': 'update',
                      'peerId': pid.toString(),
                      'collectionId': col.collectionId,
                      if (member)
                        'deleteSavedIds': <String>[gift.savedId]
                      else
                        'addSavedIds': <String>[gift.savedId],
                    });
                    store.showToast(
                      member
                          ? 'Removed from ${col.title}'
                          : 'Added to ${col.title}',
                    );
                  },
                );
              }).toList(growable: false),
            ),
        ],
      ),
    );
  }
}
