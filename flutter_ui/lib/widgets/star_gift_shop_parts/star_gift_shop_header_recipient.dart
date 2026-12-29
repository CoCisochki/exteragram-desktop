part of '../star_gift_shop_modal.dart';

extension _StarGiftShopHeaderRecipient on _StarGiftShopModalState {
  Widget _buildShopHeroAndTabs(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final store = widget.store;
    final selfId = store.session.selfId;
    final isSelf = _recipientPeerId == 0 || _recipientPeerId == selfId;
    final targetId = isSelf ? selfId : _recipientPeerId;

    DialogItem? peerDialog;
    for (final d in store.dialogs) {
      if (d.peerId == targetId) {
        peerDialog = d;
        break;
      }
    }
    final heroTitle = isSelf
        ? 'Buy a gift'
        : 'Send a gift to ${_recipientLabel()}';
    final heroSubtitle = isSelf
        ? 'Buy yourself a gift to add to your profile or reserve for later.\nLimited-edition gifts upgraded to collectibles can be gifted to others.'
        : 'Send a gift to ${_recipientLabel()} to display on their profile.\nLimited-edition gifts can be upgraded to collectibles.';

    return Column(
      children: <Widget>[
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
          widget.store.loadContacts();
          _setState(() => _pickingRecipient = true);
        },
            child: Tooltip(
              message: 'Switch recipient',
              child: SizedBox(
                width: double.infinity,
                height: 152,
                child: TelegramStarParticlesWidget(
                  mode: StarParticleMode.stars,
                  animationsEnabled: store.coreSettings
                      .isAnimationEnabled(PowerSavingBits.stickersPanel),
                  child: Center(
                    child: ValueListenableBuilder<int>(
                      valueListenable: store.avatarNotifier(targetId),
                      builder: (context, _, __) {
                        final bytes = store.avatarFor(
                          targetId,
                          hasAvatar: peerDialog?.hasAvatar ?? true,
                        );
                        return PeerAvatar(
                          size: 80,
                          colorIndex: peerDialog?.colorIndex ?? 0,
                          initials: peerDialog?.initials ??
                              (_recipientLabel().isNotEmpty
                                  ? _recipientLabel()[0].toUpperCase()
                                  : '?'),
                          imageBytes: bytes,
                          avatarCorners: 40,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text.rich(
            TextSpan(
              children: buildAppleEmojiSpans(
                heroTitle,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 22.0,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            heroSubtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.8,
              height: 1.38,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _buildRecipientRow(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final store = widget.store;
    final selfId = store.session.selfId;
    final isSelf = _recipientPeerId == 0 || _recipientPeerId == selfId;
    final targetId = isSelf ? selfId : _recipientPeerId;
    DialogItem? dialog;
    for (final d in store.dialogs) {
      if (d.peerId == targetId) {
        dialog = d;
        break;
      }
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          widget.store.loadContacts();
          _setState(() => _pickingRecipient = true);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: p.settingsCard,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: <Widget>[
              ValueListenableBuilder<int>(
                valueListenable: store.avatarNotifier(targetId),
                builder: (context, _, __) {
                  return PeerAvatar(
                    size: 28,
                    colorIndex: dialog?.colorIndex ?? 0,
                    initials: dialog?.initials ?? '?',
                    imageBytes: store.avatarFor(
                      targetId,
                      hasAvatar: dialog?.hasAvatar ?? true,
                    ),
                    avatarCorners: config.avatarCorners,
                  );
                },
              ),
              const SizedBox(width: 10),
              Text(
                'Recipient',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: buildAppleEmojiSpans(
                      _recipientLabel(),
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              SolarIcon('chevron_right', size: 15, color: p.iconSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecipientPicker(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final store = widget.store;
    final query = _peerSearchCtrl.text.trim().toLowerCase();
    final selfId = store.session.selfId;
    final selfName = store.session.selfName.trim();
    final seen = <int>{};
    final peers = <({
      int peerId,
      String title,
      String subtitle,
      String initials,
      int colorIndex,
      bool hasAvatar,
    })>[];

    void addPeer({
      required int peerId,
      required String title,
      required String subtitle,
      required String initials,
      required int colorIndex,
      required bool hasAvatar,
    }) {
      if (peerId == 0 || peerId == selfId || !seen.add(peerId)) {
        return;
      }
      final trimmed = title.trim();
      if (trimmed.isEmpty) {
        return;
      }
      if (query.isNotEmpty && !trimmed.toLowerCase().contains(query)) {
        return;
      }
      peers.add((
        peerId: peerId,
        title: trimmed,
        subtitle: subtitle,
        initials: initials,
        colorIndex: colorIndex,
        hasAvatar: hasAvatar,
      ));
    }

    for (final d in store.dialogs) {
      if (d.peerKind != 'user' && d.peerKind != 'channel') {
        continue;
      }
      addPeer(
        peerId: d.peerId,
        title: d.title,
        subtitle: d.isOnline
            ? 'online'
            : (d.peerKind == 'channel' ? 'channel' : 'last seen recently'),
        initials: d.initials,
        colorIndex: d.colorIndex,
        hasAvatar: d.hasAvatar,
      );
    }
    for (final c in store.contacts) {
      addPeer(
        peerId: c.peerId,
        title: c.name,
        subtitle: c.isOnline ? 'online' : 'last seen recently',
        initials: c.initials,
        colorIndex: c.colorIndex,
        hasAvatar: c.hasAvatar,
      );
    }
    if (query.length >= 2) {
      for (final g in store.globalSearchResults) {
        if (g.peerKind != 'user' && g.peerKind != 'channel') {
          continue;
        }
        addPeer(
          peerId: g.peerId,
          title: g.title,
          subtitle: g.peerKind == 'channel' ? 'channel' : 'last seen recently',
          initials: g.initials,
          colorIndex: g.colorIndex,
          hasAvatar: g.hasAvatar,
        );
      }
    }

    peers.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

    final grouped = <String,
        List<
            ({
              int peerId,
              String title,
              String subtitle,
              String initials,
              int colorIndex,
              bool hasAvatar,
            })>>{};
    for (final peer in peers) {
      final first = peer.title.characters.first.toUpperCase();
      final isLetter = RegExp(r'^[A-ZА-ЯЁ0-9]$').hasMatch(first);
      final key = isLetter ? first : '#';
      grouped.putIfAbsent(key, () => []).add(peer);
    }
    final sortedKeys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == '#') return 1;
        if (b == '#') return -1;
        return a.compareTo(b);
      });

    return Column(
      children: <Widget>[
        const SizedBox(height: 60),
        if (_showPeerSearch)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: ExteraSearchBar(
              controller: _peerSearchCtrl,
              palette: p,
              hintText: 'Search contacts or channels...',
              fontFamily: fontFamily,
              autofocus: true,
              onChanged: (val) {
                _recipientSearchTimer?.cancel();
                final trimmed = val.trim();
                _setState(() {
                  _recipientSearchFetching = trimmed.length >= 2;
                });
                if (trimmed.length >= 2) {
                  _recipientSearchTimer = Timer(const Duration(seconds: 3), () {
                    if (mounted && _recipientSearchFetching) {
                      _setState(() => _recipientSearchFetching = false);
                    }
                  });
                }
                store.searchGlobalDebounced(val);
              },
              onClear: () {
                _recipientSearchTimer?.cancel();
                _setState(() => _recipientSearchFetching = false);
                store.searchGlobalDebounced('');
              },
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            children: <Widget>[
              if (selfId != 0 &&
                  (query.isEmpty ||
                      selfName.toLowerCase().contains(query) ||
                      'yourself'.contains(query))) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
                  child: Text(
                    'This is You',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 13.0,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                _RecipientPeerCard(
                  store: store,
                  palette: p,
                  fontFamily: fontFamily,
                  peerId: selfId,
                  title: selfName.isNotEmpty ? selfName : 'Yourself',
                  subtitle: 'buy yourself a gift',
                  initials: selfName.isNotEmpty
                      ? selfName.characters.first.toUpperCase()
                      : 'Y',
                  colorIndex: store.session.selfColorIndex,
                  avatarCorners: config.avatarCorners,
                  selected: _recipientPeerId == selfId,
                  showMore: false,
                  onTap: () => _setState(() {
                    _recipientPeerId = selfId;
                    _recipientTitle = selfName.isNotEmpty ? selfName : 'Yourself';
                    _pickingRecipient = false;
                    _showPeerSearch = false;
                    _peerSearchCtrl.clear();
                    store.searchGlobalDebounced('');
                  }),
                ),
                const SizedBox(height: 12),
              ],
              if (sortedKeys.isEmpty && query.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: _recipientSearchFetching
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            ExteraM3Loader(
                              color: p.accent,
                              size: 26,
                              enabled: config.newLoadingStyle,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Searching recipients…',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          'No matching recipients found.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.0,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                )
              else if (sortedKeys.isEmpty &&
                  store.dialogs.isEmpty &&
                  store.contacts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ExteraM3Loader(
                        color: p.accent,
                        size: 28,
                        enabled: config.newLoadingStyle,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Loading recipients…',
                        textAlign: TextAlign.center,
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
              for (final key in sortedKeys) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
                  child: Text(
                    key,
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 13.0,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                for (final d in grouped[key]!)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _RecipientPeerCard(
                      store: store,
                      palette: p,
                      fontFamily: fontFamily,
                      peerId: d.peerId,
                      title: d.title,
                      subtitle: d.subtitle,
                      initials: d.initials,
                      colorIndex: d.colorIndex,
                      avatarCorners: config.avatarCorners,
                      hasAvatar: d.hasAvatar,
                      selected: _recipientPeerId == d.peerId,
                      showMore: true,
                      onTap: () => _setState(() {
                        _recipientPeerId = d.peerId;
                        _recipientTitle = d.title;
                        _pickingRecipient = false;
                        _showPeerSearch = false;
                        _peerSearchCtrl.clear();
                        store.searchGlobalDebounced('');
                      }),
                    ),
                  ),
                const SizedBox(height: 4),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
