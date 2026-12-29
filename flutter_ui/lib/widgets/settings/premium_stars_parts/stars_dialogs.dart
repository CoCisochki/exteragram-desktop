part of '../premium_stars_pages.dart';

class _AffiliateProgramsDialog extends StatefulWidget {
  const _AffiliateProgramsDialog({
    required this.store,
    required this.fontFamily,
  });

  final ChatStore store;
  final String? fontFamily;

  @override
  State<_AffiliateProgramsDialog> createState() =>
      _AffiliateProgramsDialogState();
}

class _AffiliateProgramsDialogState extends State<_AffiliateProgramsDialog> {
  String _mode = 'suggested';

  @override
  void initState() {
    super.initState();
    widget.store.loadAffiliatePrograms('suggested');
  }

  void _switchMode(String mode) {
    if (_mode == mode) {
      return;
    }
    setState(() => _mode = mode);
    widget.store.loadAffiliatePrograms(mode);
  }

  String _formatCommission(int permille) {
    final pct = permille / 10.0;
    final txt = pct == pct.roundToDouble()
        ? '${pct.round()}%'
        : '${pct.toStringAsFixed(1)}%';
    return txt;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final loading = widget.store.affiliateLoading;
        final programs = widget.store.affiliateMode == _mode
            ? widget.store.affiliatePrograms
            : const <StarsAffiliateProgramItem>[];

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Earn Stars',
          fontFamily: widget.fontFamily,
          width: 440,
          maxHeight: 590,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: ExteraSlidingPillBar<String>(
                  items: const <ExteraPillTabItem<String>>[
                    ExteraPillTabItem<String>(
                      value: 'suggested',
                      label: 'Suggested',
                    ),
                    ExteraPillTabItem<String>(
                      value: 'connected',
                      label: 'Connected',
                    ),
                  ],
                  selected: _mode,
                  onSelected: _switchMode,
                  pillColor: p.accent.withValues(alpha: 0.18),
                  backgroundColor: p.settingsCard,
                  activeTextColor: p.accent,
                  inactiveTextColor: p.textSecondary,
                  height: 38,
                  fontFamily: widget.fontFamily,
                ),
              ),
              Flexible(
                child: loading && programs.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 42),
                        child: Center(
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 28,
                            enabled: cfg.newLoadingStyle,
                          ),
                        ),
                      )
                    : programs.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(24, 34, 24, 38),
                            child: Text(
                              _mode == 'connected'
                                  ? 'No connected affiliate programs yet.'
                                  : 'No suggested affiliate programs available right now.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.2,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(14, 5, 14, 14),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: SingleChildScrollView(
                                child: ExteraSectionCard(
                                  palette: p,
                                  margin: EdgeInsets.zero,
                                  radius: cfg.sectionRadius,
                                  dividerIndent: 68,
                              children: <Widget>[
                                for (final prog in programs)
                                  _InteractiveCardRow(
                                    palette: p,
                                    onTap: () {
                                      if (prog.url.isNotEmpty) {
                                        Clipboard.setData(
                                          ClipboardData(text: prog.url),
                                        );
                                        widget.store.showToast(
                                          'Affiliate link copied',
                                        );
                                      } else if (prog.botUsername.isNotEmpty) {
                                        widget.store.resolveUsername(
                                          prog.botUsername,
                                        );
                                        widget.store.showToast(
                                          'Opening @${prog.botUsername}',
                                        );
                                      }
                                    },
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        PeerAvatar(
                                          size: 40,
                                          colorIndex: prog.botId.abs(),
                                          initials: prog.botName.isNotEmpty
                                              ? prog.botName.characters.first
                                                  .toUpperCase()
                                              : '?',
                                          avatarCorners: 999,
                                          store: widget.store,
                                          peerId: prog.botId,
                                          hasAvatar: prog.botId != 0,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: <Widget>[
                                              Text(
                                                prog.botName.isNotEmpty
                                                    ? prog.botName
                                                    : (prog.botUsername
                                                            .isNotEmpty
                                                        ? '@${prog.botUsername}'
                                                        : 'Mini App'),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textPrimary,
                                                  fontSize: 14.2,
                                                  fontWeight: FontWeight.w600,
                                                  fontFamily: widget.fontFamily,
                                                  fontFamilyFallback:
                                                      ExteraTypography
                                                          .fallbackChain,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                <String>[
                                                  '${_formatCommission(prog.commissionPermille)} share',
                                                  prog.durationMonths > 0
                                                      ? '${prog.durationMonths} mo'
                                                      : 'Unlimited',
                                                  if (_mode == 'connected' &&
                                                      prog.revenue > 0)
                                                    '${_formatGroupedInt(prog.revenue)} Stars',
                                                  if (_mode == 'suggested' &&
                                                      prog.dailyRevenuePerUser >
                                                          0)
                                                    '~${prog.dailyRevenuePerUser.toStringAsFixed(1)}/user/day',
                                                ].join(' · '),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textSecondary,
                                                  fontSize: 12.2,
                                                  fontFamily: widget.fontFamily,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (prog.url.isNotEmpty)
                                          SolarIcon(
                                            'copy',
                                            size: 16,
                                            color: p.accent,
                                          )
                                        else
                                          SolarIcon(
                                            'chevron_right',
                                            size: 16,
                                            color: p.textSecondary
                                                .withValues(alpha: 0.65),
                                          ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StarsStatsDialog extends StatefulWidget {
  const _StarsStatsDialog({
    required this.store,
    required this.peerId,
    required this.fontFamily,
  });

  final ChatStore store;
  final int peerId;
  final String? fontFamily;

  @override
  State<_StarsStatsDialog> createState() => _StarsStatsDialogState();
}

class _StarsStatsDialogState extends State<_StarsStatsDialog> {
  bool _revenueIsTon = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    if (widget.peerId != 0) {
      widget.store.loadStarsRevenue(widget.peerId, isTon: _revenueIsTon);
    }
  }

  void _openWithdraw(StarsRevenueStatsData stats) {
    final hostCtx = Navigator.of(context).overlay?.context ?? context;
    Navigator.of(context).pop();
    showExteraDialog<void>(
      context: hostCtx,
      barrierColor: Colors.black54,
      builder: (_) => _WithdrawRevenueDialog(
        store: widget.store,
        peerId: widget.peerId,
        isTon: _revenueIsTon,
        stats: stats,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final stats = widget.store.starsRevenueStats;
        final matches = stats != null && stats.isTon == _revenueIsTon;
        final accent = _revenueIsTon ? _kTonBlue : _kStarsGold;

        String formatAmt(int val) {
          return _revenueIsTon
              ? _formatTonNano(val)
              : '${_formatGroupedInt(val)} Stars';
        }

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Stars & Revenue Stats',
          fontFamily: widget.fontFamily,
          width: 440,
          maxHeight: 600,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: ExteraPillSelector<bool>(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    value: _revenueIsTon,
                    options: const <({bool value, String label})>[
                      (value: false, label: 'Stars Revenue'),
                      (value: true, label: 'TON Revenue'),
                    ],
                    onChanged: (next) {
                      setState(() => _revenueIsTon = next);
                      _load();
                    },
                  ),
                ),
                if (!matches)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 38),
                    child: Center(
                      child: ExteraM3Loader(
                        color: p.accent,
                        size: 28,
                        enabled: cfg.newLoadingStyle,
                      ),
                    ),
                  )
                else if (stats.error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
                    child: Text(
                      stats.error,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.0,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  )
                else ...<Widget>[
                  ExteraSectionCard(
                    palette: p,
                    radius: 18,
                    dividerIndent: 16,
                    children: <Widget>[
                      _RevenueKpiRow(
                        palette: p,
                        label: 'Current Balance',
                        value: formatAmt(stats.currentBalance),
                        valueColor: accent,
                        fontFamily: widget.fontFamily,
                      ),
                      _RevenueKpiRow(
                        palette: p,
                        label: 'Available for Withdrawal',
                        value: formatAmt(stats.availableBalance),
                        valueColor: _kIncomingGreen,
                        fontFamily: widget.fontFamily,
                      ),
                      _RevenueKpiRow(
                        palette: p,
                        label: 'Overall Revenue',
                        value: formatAmt(stats.overallRevenue),
                        fontFamily: widget.fontFamily,
                      ),
                      if (stats.usdRate > 0)
                        _RevenueKpiRow(
                          palette: p,
                          label: 'Exchange Rate',
                          value: '1 unit ≈ \$${stats.usdRate.toStringAsFixed(4)}',
                          fontFamily: widget.fontFamily,
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                    child: ExteraPrimaryButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      icon: 'external',
                      label:
                          stats.withdrawalEnabled || stats.availableBalance > 0
                              ? 'Withdraw ${_revenueIsTon ? 'TON' : 'Stars'}'
                              : (stats.nextWithdrawalAt > 0
                                  ? 'Available ${_formatTimestamp(stats.nextWithdrawalAt)}'
                                  : 'Withdrawal Unavailable'),
                      onTap: (stats.withdrawalEnabled ||
                              stats.availableBalance > 0)
                          ? () => _openWithdraw(stats)
                          : null,
                    ),
                  ),
                  if (stats.graphs.isNotEmpty) ...<Widget>[
                    ExteraSectionHeader(
                      title: 'Revenue History',
                      palette: p,
                      fontFamily: widget.fontFamily,
                    ),
                    for (final graph in stats.graphs)
                      _RevenueGraphCard(
                        graph: graph,
                        palette: p,
                        accentColor: accent,
                        radius: 18,
                        fontFamily: widget.fontFamily,
                      ),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StarsTopupDialog extends StatefulWidget {
  const _StarsTopupDialog({required this.store});

  final ChatStore store;

  @override
  State<_StarsTopupDialog> createState() => _StarsTopupDialogState();
}

class _StarsTopupDialogState extends State<_StarsTopupDialog> {
  @override
  void initState() {
    super.initState();
    widget.store.loadStarsOptions();
  }

  void _selectOption(StarsOptionItem opt) {
    if (opt.botUrl.trim().isNotEmpty) {
      unawaited(openExternalUrl(opt.botUrl.trim()));
      return;
    }
    if (opt.storeProduct.trim().isNotEmpty) {
      final hostContext = Navigator.of(context).overlay?.context ?? context;
      Navigator.of(context).pop();
      InvoiceCheckoutModal.show(
        hostContext,
        widget.store,
        slug: opt.storeProduct.trim(),
      );
      return;
    }
    unawaited(openExternalUrl('https://t.me/PremiumBot'));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final options = widget.store.starsTopupOptions;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Top Up Stars',
          fontFamily: fontFamily,
          width: 440,
          maxHeight: 580,
          child: options.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(38),
                    child: ExteraM3Loader(
                      color: p.accent,
                      size: 28,
                      enabled: cfg.newLoadingStyle,
                    ),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 1.55,
                  ),
                  itemCount: options.length,
                  itemBuilder: (context, index) {
                    final opt = options[index];
                    final price = opt.formattedPrice.isNotEmpty
                        ? opt.formattedPrice
                        : _formatMinorCurrency(opt.amount, opt.currency);
                    return _StarsOptionTile(
                      palette: p,
                      stars: opt.stars,
                      price: price,
                      extended: opt.isExtended,
                      fontFamily: fontFamily,
                      onTap: () => _selectOption(opt),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _GiftStarsDialog extends StatefulWidget {
  const _GiftStarsDialog({required this.store});

  final ChatStore store;

  @override
  State<_GiftStarsDialog> createState() => _GiftStarsDialogState();
}

class _GiftStarsDialogState extends State<_GiftStarsDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  DialogItem? _selectedPeer;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _pickPeer(DialogItem peer) {
    setState(() => _selectedPeer = peer);
    widget.store.loadStarsOptions(userId: peer.peerId);
  }

  void _selectOption(StarsOptionItem opt) {
    if (opt.botUrl.trim().isNotEmpty) {
      unawaited(openExternalUrl(opt.botUrl.trim()));
      return;
    }
    if (opt.storeProduct.trim().isNotEmpty) {
      final hostContext = Navigator.of(context).overlay?.context ?? context;
      Navigator.of(context).pop();
      InvoiceCheckoutModal.show(
        hostContext,
        widget.store,
        slug: opt.storeProduct.trim(),
      );
      return;
    }
    unawaited(openExternalUrl('https://t.me/PremiumBot'));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final peer = _selectedPeer;
        final peers = widget.store.dialogs
            .where(
              (d) =>
                  d.peerId != 0 &&
                  d.peerId != widget.store.session.selfId &&
                  d.peerKind == 'user' &&
                  (_query.isEmpty ||
                      d.title.toLowerCase().contains(_query.toLowerCase())),
            )
            .toList(growable: false);
        final options = widget.store.starsGiftOptions;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: peer == null ? 'Gift Stars' : 'Gift Stars · ${peer.title}',
          fontFamily: fontFamily,
          width: 440,
          maxHeight: 590,
          headerActions: peer != null
              ? <Widget>[
                  _SmallIconPillButton(
                    palette: p,
                    icon: 'back',
                    enabled: true,
                    onTap: () => setState(() => _selectedPeer = null),
                  ),
                ]
              : const <Widget>[],
          child: peer == null
              ? Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: ExteraSearchBar(
                        controller: _searchCtrl,
                        palette: p,
                        fontFamily: fontFamily,
                        hintText: 'Select a friend',
                        onChanged: (q) => setState(() => _query = q.trim()),
                      ),
                    ),
                    Expanded(
                      child: peers.isEmpty
                          ? Center(
                              child: Text(
                                'No matching users',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13.2,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 14),
                              itemCount: peers.length,
                              itemBuilder: (context, index) => _PeerPickRow(
                                store: widget.store,
                                palette: p,
                                peer: peers[index],
                                fontFamily: fontFamily,
                                onTap: () => _pickPeer(peers[index]),
                              ),
                            ),
                    ),
                  ],
                )
              : options.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(38),
                        child: ExteraM3Loader(
                          color: p.accent,
                          size: 28,
                          enabled: cfg.newLoadingStyle,
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 1.55,
                      ),
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final opt = options[index];
                        final price = opt.formattedPrice.isNotEmpty
                            ? opt.formattedPrice
                            : _formatMinorCurrency(opt.amount, opt.currency);
                        return _StarsOptionTile(
                          palette: p,
                          stars: opt.stars,
                          price: price,
                          extended: opt.isExtended,
                          fontFamily: fontFamily,
                          onTap: () => _selectOption(opt),
                        );
                      },
                    ),
        );
      },
    );
  }
}
