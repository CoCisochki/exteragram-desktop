part of '../wallet_modal.dart';

extension _WalletModalOverviewAndChrome on _WalletModalState {
  String _headerTitle() {
    switch (_subView) {
      case _WalletSubView.send:
        return 'Send TON';
      case _WalletSubView.buy:
        return 'Add Funds';
      case _WalletSubView.staking:
        return 'Staking';
      case _WalletSubView.security:
        return 'Security & Backup';
      case _WalletSubView.customizeCard:
        return 'Customize Card';
      case _WalletSubView.collectibleDetail:
        final t = _activeCollectible?.title.trim() ?? '';
        return t.isNotEmpty ? t : 'Collectible';
      case _WalletSubView.none:
        return 'Money';
    }
  }

  Widget _buildTopBar({
    required ExteraPalette p,
    required String fontFamily,
    required WalletStateInfo state,
    required bool missingWallet,
    required bool isLocked,
  }) {
    final isSubView = _subView != _WalletSubView.none;
    final showOverviewCapsule = !missingWallet && !isLocked && !isSubView;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(
        children: <Widget>[
          _GlassCircleButton(
            palette: p,
            size: 40,
            tooltip: isSubView ? 'Back' : 'Close (Esc)',
            onTap: () {
              if (_menuOpen) {
                _setState(() => _menuOpen = false);
                return;
              }
              if (isSubView) {
                if (!_sending && !_actionBusy) {
                  _setSubView(_WalletSubView.none);
                }
              } else {
                Navigator.of(context).pop();
              }
            },
            child: SolarIcon(
              isSubView ? 'back' : 'close',
              size: 18,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              _headerTitle(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 19.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          if (showOverviewCapsule)
            _MergedHeaderCapsule(
              palette: p,
              hasPendingBadge: state.pendingTonConnectList.isNotEmpty,
              onQrTap: () {
                if (_menuOpen) {
                  _setState(() => _menuOpen = false);
                }
                _openReceiveQr(state);
              },
              onMoreTap: () => _setState(() => _menuOpen = !_menuOpen),
            )
          else if (isSubView)
            _GlassCircleButton(
              palette: p,
              size: 40,
              tooltip: 'Close (Esc)',
              onTap: () => Navigator.of(context).pop(),
              child: SolarIcon('close', size: 17, color: p.iconSecondary),
            )
          else
            _GlassCircleButton(
              palette: p,
              size: 40,
              tooltip: 'Refresh',
              onTap: () {
                _setState(() => _balancePulseTick++);
                widget.store.walletAction(
                  const <String, dynamic>{'action': 'refresh'},
                );
              },
              child: _RefreshVectorIcon(size: 17, color: p.textPrimary),
            ),
        ],
      ),
    );
  }

  Widget _buildOverflowMenu({
    required ExteraPalette p,
    required GlassSurfaceStyle surfaceStyle,
    required GlassOutlineStyle outlineStyle,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final activeCode =
        state.fiatCurrency.isNotEmpty ? state.fiatCurrency.toUpperCase() : 'USD';
    final pendingCount = state.pendingTonConnectList.length;

    return GlassSurface(
      palette: p,
      baseColor: p.settingsCard,
      surfaceStyle: surfaceStyle,
      outlineStyle: outlineStyle,
      borderRadius: BorderRadius.circular(18),
      width: 226,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Currency',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    for (final code in const <String>['USD', 'EUR', 'RUB', 'TON'])
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: code == 'TON' ? 0 : 4,
                          ),
                          child: GestureDetector(
                            onTap: () {
                              widget.store.walletAction(<String, dynamic>{
                                'action': 'set_currency',
                                'currency': code,
                              });
                              _setState(() => _menuOpen = false);
                            },
                            child: Container(
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: activeCode == code
                                    ? _kActionBlue
                                    : (p.isDark
                                        ? Colors.white.withValues(alpha: 0.07)
                                        : Colors.black.withValues(alpha: 0.06)),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                code,
                                style: TextStyle(
                                  color: activeCode == code
                                      ? Colors.white
                                      : p.textPrimary,
                                  fontSize: 11.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'palette',
            label: 'Customize Card',
            onTap: () => _openCustomizeCard(state),
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'two_step',
            label: 'Security & Backup',
            onTap: () {
              _cloudPwdCtrl.clear();
              _setState(() {
                _menuOpen = false;
                _navForward = true;
                _subView = _WalletSubView.security;
                _formError = '';
                _confirmingReset = false;
              });
            },
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'link',
            label: pendingCount > 0
                ? 'TON Connect ($pendingCount)'
                : 'TON Connect',
            accentDot: pendingCount > 0,
            onTap: () => _setState(() {
              _menuOpen = false;
              _prevTab = _tab;
              _tab = _WalletTab.tonConnect;
            }),
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'gift',
            label: 'Collectibles (NFTs)',
            onTap: () => _setState(() {
              _menuOpen = false;
              _prevTab = _tab;
              _tab = _WalletTab.collectibles;
            }),
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'history',
            label: 'Refresh',
            customIcon: _RefreshVectorIcon(size: 16, color: p.iconPrimary),
            onTap: () {
              _setState(() {
                _menuOpen = false;
                _balancePulseTick++;
              });
              widget.store.walletAction(
                const <String, dynamic>{'action': 'refresh'},
              );
              _requestStaking();
            },
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'external',
            label: 'Open Native Wallet',
            onTap: () {
              _setState(() => _menuOpen = false);
              widget.store.openNativeWallet();
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Overview (1:1 Physical Bank Card + Action Row + Staking + Activity)
  // ---------------------------------------------------------------------------

  Widget _buildOverview({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final activeCode =
        state.fiatCurrency.isNotEmpty ? state.fiatCurrency.toUpperCase() : 'USD';
    final fiatSym = _WalletModalState._currencySymbol(activeCode);
    final fiatText = state.tonUsdRate > 0 && activeCode != 'TON'
        ? '$fiatSym${(state.balanceTon * state.tonUsdRate).toStringAsFixed(2)}'
        : '';

    final rawAddr =
        state.addressFriendly.isNotEmpty ? state.addressFriendly : state.address;
    final friendlyAddr = _WalletModalState._toFriendlyTonAddress(rawAddr);
    final staking = widget.store.walletStakingInfo;
    final aprPct = (staking != null && staking.apr > 0)
        ? (staking.apr <= 1.0 ? staking.apr * 100.0 : staking.apr)
        : 0.0;
    final aprLabel = aprPct > 0
        ? 'Earn ${aprPct.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}% per year'
        : 'Earn with TON Staking';

    final cardTint = (state.ownCard != null &&
            state.ownCard!.backgroundAddress.isNotEmpty)
        ? p.accent
        : null;
    final animateStickers = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.stickersPanel);

    final animateCardEffects = widget.store.coreSettings
            .isAnimationEnabled(PowerSavingBits.animations) &&
        ExteraMotion.animationsEnabled(context);
    final tabCurve = ExteraMotion.curve(context, smooth: true);
    final tabDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 220),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      children: <Widget>[
        _PhysicalBankCard(
          balanceText: _WalletModalState._formatTon(state.balanceNano, maxDecimals: 4),
          fiatText: fiatText,
          holderName: _resolveSelfCardName(),
          friendlyAddress: friendlyAddr,
          palette: p,
          fontFamily: fontFamily,
          customTint: cardTint,
          ownCard: state.ownCard,
          collectibles: state.collectibles,
          store: widget.store,
          animate: animateStickers,
          animateEffects: animateCardEffects,
          pulseTick: _balancePulseTick,
          onChipTap: () => _openReceiveQr(state),
          onAddressTap: () => _copyAddress(friendlyAddr),
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Expanded(
              child: _SolidBluePillButton(
                label: 'Add Funds',
                fontFamily: fontFamily,
                onTap: () {
                  _setSubView(_WalletSubView.buy);
                  widget.store.walletAction(<String, dynamic>{
                    'action': 'request_onramp',
                    'currency': _onrampCurrency,
                  });
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SolidBluePillButton(
                label: 'Send',
                fontFamily: fontFamily,
                onTap: () => _setSubView(_WalletSubView.send),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _StakingBannerCard(
          palette: p,
          fontFamily: fontFamily,
          title: aprLabel,
          subtitle: 'Withdraw any time',
          onTap: () {
            _setSubView(_WalletSubView.staking);
            _requestStaking();
          },
        ),
        const SizedBox(height: 14),
        ExteraSlidingPillBar<_WalletTab>(
          items: <ExteraPillTabItem<_WalletTab>>[
            const ExteraPillTabItem<_WalletTab>(
              value: _WalletTab.activity,
              label: 'Activity',
            ),
            const ExteraPillTabItem<_WalletTab>(
              value: _WalletTab.collectibles,
              label: 'Collectibles',
            ),
            ExteraPillTabItem<_WalletTab>(
              value: _WalletTab.tonConnect,
              label: 'TON Connect',
              badgeCount: state.pendingTonConnectList.length,
            ),
          ],
          selected: _tab,
          onSelected: (next) {
            if (_tab == next) {
              return;
            }
            _setState(() {
              _prevTab = _tab;
              _tab = next;
            });
          },
          pillColor: p.isDark
              ? Colors.white.withValues(alpha: 0.13)
              : Colors.black.withValues(alpha: 0.08),
          backgroundColor: p.settingsCard,
          activeTextColor: p.textPrimary,
          inactiveTextColor: p.textSecondary,
          badgeColor: p.accent,
          badgeTextColor: p.onAccent,
          height: 38,
          padding: const EdgeInsets.all(3),
          fontFamily: fontFamily,
        ),
        const SizedBox(height: 12),
        ClipRect(
          child: ColoredBox(
            color: p.settingsCanvas.withValues(alpha: 1.0),
            child: AnimatedSize(
              duration: tabDuration,
              curve: tabCurve,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: tabDuration,
                switchInCurve: tabCurve,
                switchOutCurve: Curves.easeOutCubic,
                layoutBuilder: (currentChild, previousChildren) {
                  return Stack(
                    alignment: Alignment.topCenter,
                    children: <Widget>[
                      for (final prev in previousChildren)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: IgnorePointer(child: prev),
                        ),
                      if (currentChild != null) currentChild,
                    ],
                  );
                },
                transitionBuilder: (child, animation) {
                  return AnimatedBuilder(
                    animation: animation,
                    child: child,
                    builder: (context, inner) {
                      final isExit =
                          animation.status == AnimationStatus.reverse;
                      final liveForward = _tab.index >= _prevTab.index;
                      final v = animation.value.clamp(0.0, 1.0);
                      final opacity = isExit
                          ? ((v - 0.55) / 0.45).clamp(0.0, 1.0)
                          : ((v - 0.45) / 0.55).clamp(0.0, 1.0);
                      final dx = isExit
                          ? (liveForward ? -0.08 : 0.08) * (1.0 - v)
                          : (liveForward ? 0.10 : -0.10) * (1.0 - v);
                      return Opacity(
                        opacity: opacity,
                        child: FractionalTranslation(
                          translation: Offset(dx, 0.0),
                          child: inner,
                        ),
                      );
                    },
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey<_WalletTab>(_tab),
                  child: _buildTabBody(p, config, fontFamily, state),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabBody(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    WalletStateInfo state,
  ) {
    switch (_tab) {
      case _WalletTab.activity:
        if (state.transfers.isEmpty) {
          return _EmptyWalletCard(
            icon: 'history',
            title: 'No Activity Yet',
            subtitle: 'Recent TON transfers will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              decoration: BoxDecoration(
                color: p.settingsCard,
                borderRadius: BorderRadius.circular(20),
              ),
              clipBehavior: Clip.antiAlias,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: <Widget>[
                  for (var i = 0; i < state.transfers.length; i++) ...<Widget>[
                    if (i > 0)
                      Container(
                        margin: const EdgeInsets.only(left: 68, right: 14),
                        height: 0.7,
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.07),
                      ),
                    Builder(
                      builder: (_) {
                        final tx = state.transfers[i];
                        final matchedPeer =
                            _findPeerByName(tx.counterpartyName);
                        final friendlyCounterparty =
                            _WalletModalState._toFriendlyTonAddress(tx.counterparty);
                        final amountText =
                            '${tx.incoming ? '+' : '-'}${_WalletModalState._formatTon(tx.amountNano, maxDecimals: 4)}';
                        final dateLabel = _WalletModalState._formatDate12h(tx.date);
                        return _TransferRow(
                          tx: tx,
                          store: widget.store,
                          palette: p,
                          fontFamily: fontFamily,
                          matchedPeer: matchedPeer,
                          friendlyCounterparty: friendlyCounterparty,
                          amountText: amountText,
                          dateLabel: dateLabel,
                          sanitizedComment: _WalletModalState._sanitizeTransferComment(tx.comment),
                          onTap: () => _showTransactionDetailsModal(
                            tx,
                            matchedPeer: matchedPeer,
                            friendlyCounterparty: friendlyCounterparty,
                            amountText: amountText,
                            dateLabel: dateLabel,
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            if (state.historyHasNext) ...<Widget>[
              const SizedBox(height: 10),
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: 'Load More Activity',
                onTap: () => widget.store.walletAction(
                  const <String, dynamic>{'action': 'load_more_history'},
                ),
              ),
            ],
          ],
        );

      case _WalletTab.collectibles:
        if (state.collectibles.isEmpty) {
          return _EmptyWalletCard(
            icon: 'gift',
            title: 'No Collectibles',
            subtitle: 'TON NFTs and collectible gifts will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        final animate = widget.store.coreSettings
            .isAnimationEnabled(PowerSavingBits.stickersPanel);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.82,
              ),
              itemCount: state.collectibles.length,
              itemBuilder: (context, index) {
                final c = state.collectibles[index];
                return GestureDetector(
                  onTap: () => _setState(() {
                    _activeCollectible = c;
                    _nftDestCtrl.clear();
                    _nftCommentCtrl.clear();
                    _nftMaxFeeCtrl.clear();
                    _formError = '';
                    _navForward = true;
                    _subView = _WalletSubView.collectibleDetail;
                  }),
                  child: _CollectibleCard(
                    store: widget.store,
                    item: c,
                    palette: p,
                    animate: animate,
                    fontFamily: fontFamily,
                  ),
                );
              },
            ),
            if (state.collectiblesHasNext) ...<Widget>[
              const SizedBox(height: 10),
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: 'Load More Collectibles',
                onTap: () => widget.store.walletAction(
                  const <String, dynamic>{'action': 'load_more_collectibles'},
                ),
              ),
            ],
          ],
        );

      case _WalletTab.tonConnect:
        return _buildTonConnectSection(p, fontFamily, state);
    }
  }
}
