part of '../premium_stars_pages.dart';

class TelegramStarsPage extends StatefulWidget {
  const TelegramStarsPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.peerId = 0,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final int peerId;

  @override
  State<TelegramStarsPage> createState() => _TelegramStarsPageState();
}

class _TelegramStarsPageState extends State<TelegramStarsPage> {
  final ScrollController _scrollCtrl = ScrollController();
  String _txFilter = 'all';
  int _lastEconomySeq = 0;

  int get _targetPeerId =>
      widget.peerId != 0 ? widget.peerId : widget.store.session.selfId;

  @override
  void initState() {
    super.initState();
    _lastEconomySeq =
        (widget.store.economyActionNotifier.value?['seq'] as num?)?.toInt() ??
            0;
    widget.store.economyActionNotifier.addListener(_onEconomyEvent);
    _scrollCtrl.addListener(_onScroll);
    widget.store.loadPremiumStars();
    widget.store.loadStarsOptions();
    widget.store.loadStarsTransactions('all', offset: '');
    _loadSubscriptions();
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    widget.store.economyActionNotifier.removeListener(_onEconomyEvent);
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) {
      return;
    }
    final pos = _scrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 260) {
      _loadMoreTransactions();
    }
  }

  void _onEconomyEvent() {
    final res = widget.store.economyActionNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq <= _lastEconomySeq) {
      return;
    }
    _lastEconomySeq = seq;
    final action = res['action'] as String? ?? '';
    final ok = res['ok'] as bool? ?? false;
    final err = (res['error'] as String? ?? '').trim();
    if (ok &&
        (action == 'cancel' || action == 'renew' || action == 'fulfill')) {
      widget.store.showToast('Subscription updated');
      _loadSubscriptions();
    } else if (!ok && err.isNotEmpty) {
      widget.store.showToast(err);
    }
  }

  void _loadSubscriptions() {
    widget.store.starsSubscriptionsAction(<String, dynamic>{
      'action': 'load',
      'peerId': _targetPeerId,
    });
  }

  void _selectTxFilter(String filter) {
    if (_txFilter == filter) {
      return;
    }
    setState(() => _txFilter = filter);
    widget.store.loadStarsTransactions(filter, offset: '');
  }

  void _loadMoreTransactions() {
    if (widget.store.starsTransactionsLoading ||
        widget.store.starsTransactionsAllLoaded) {
      return;
    }
    final offset = widget.store.starsTransactionsNextOffset;
    if (offset.isEmpty) {
      return;
    }
    widget.store.loadStarsTransactions(_txFilter, offset: offset);
  }

  void _openAboutStarsModal() {
    final p = widget.palette;
    final cfg = widget.config;
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: p,
        config: cfg,
        title: 'About Telegram Stars',
        fontFamily: widget.fontFamily,
        width: 400,
        maxHeight: 420,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Telegram Stars pay for digital goods and services inside bots and mini apps, star reactions, paid messages, channel subscriptions, and Star Gifts.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.5,
                  height: 1.4,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Creators and affiliate participants can track revenue inside Stats and withdraw eligible balances via Fragment.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.5,
                  height: 1.4,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 16),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: widget.fontFamily,
                label: 'Got It',
                onTap: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openTopupModal() {
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _StarsTopupDialog(store: widget.store),
    );
  }

  void _openGiftStarsModal() {
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _GiftStarsDialog(store: widget.store),
    );
  }

  void _openStatsModal() {
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _StarsStatsDialog(
        store: widget.store,
        peerId: _targetPeerId,
        fontFamily: widget.fontFamily,
      ),
    );
  }

  void _openAffiliateModal() {
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _AffiliateProgramsDialog(
        store: widget.store,
        fontFamily: widget.fontFamily,
      ),
    );
  }

  void _openSubscriptionDetail(StarSubscriptionItem sub) {
    final p = widget.palette;
    final cfg = widget.config;
    final name = sub.title.trim().isNotEmpty
        ? sub.title.trim()
        : (sub.peerName.trim().isNotEmpty
            ? sub.peerName.trim()
            : 'Subscription');
    final periodLabel = _formatSubscriptionPeriod(sub.period);
    final dateText = _formatShortMonthDay(sub.untilDate);
    final isCanceled = sub.canceled || sub.botCanceled;

    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: p,
        config: cfg,
        title: name,
        fontFamily: widget.fontFamily,
        width: 390,
        maxHeight: 420,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: PeerAvatar(
                  size: 56,
                  colorIndex: sub.peerId.abs(),
                  initials: name.isNotEmpty ? name[0].toUpperCase() : '?',
                  avatarCorners: 999,
                  store: widget.store,
                  peerId: sub.peerId,
                  hasAvatar: sub.peerId != 0,
                ),
              ),
              const SizedBox(height: 12),
              ExteraSectionCard(
                palette: p,
                radius: 16,
                margin: EdgeInsets.zero,
                dividerIndent: 14,
                children: <Widget>[
                  _RevenueKpiRow(
                    palette: p,
                    label: 'Status',
                    value: isCanceled
                        ? 'Canceled'
                        : (sub.missingBalance ? 'Low Balance' : 'Active'),
                    valueColor: isCanceled
                        ? p.danger
                        : (sub.missingBalance ? _kStarsGold : _kIncomingGreen),
                    fontFamily: widget.fontFamily,
                  ),
                  _RevenueKpiRow(
                    palette: p,
                    label: 'Price',
                    value: '${_formatGroupedInt(sub.stars)} Stars / $periodLabel',
                    valueColor: _kStarsGold,
                    fontFamily: widget.fontFamily,
                  ),
                  if (dateText.isNotEmpty)
                    _RevenueKpiRow(
                      palette: p,
                      label: isCanceled ? 'Expires on' : 'Renews on',
                      value: dateText,
                      fontFamily: widget.fontFamily,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  if (sub.canRefulfill || sub.missingBalance) ...<Widget>[
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        label: 'Fulfill',
                        height: 40,
                        onTap: () {
                          widget.store.starsSubscriptionsAction(
                            <String, dynamic>{
                              'action': 'fulfill',
                              'peerId': _targetPeerId,
                              'subscriptionId': sub.id,
                            },
                          );
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: isCanceled
                        ? ExteraTonalButton(
                            palette: p,
                            fontFamily: widget.fontFamily,
                            label: 'Renew',
                            height: 40,
                            onTap: () {
                              widget.store.starsSubscriptionsAction(
                                <String, dynamic>{
                                  'action': 'renew',
                                  'peerId': _targetPeerId,
                                  'subscriptionId': sub.id,
                                },
                              );
                              Navigator.of(ctx).pop();
                            },
                          )
                        : ExteraDangerButton(
                            palette: p,
                            fontFamily: widget.fontFamily,
                            label: 'Cancel',
                            height: 40,
                            onTap: () {
                              widget.store.starsSubscriptionsAction(
                                <String, dynamic>{
                                  'action': 'cancel',
                                  'peerId': _targetPeerId,
                                  'subscriptionId': sub.id,
                                },
                              );
                              Navigator.of(ctx).pop();
                            },
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.palette;
        final cfg = widget.config;
        final ps = widget.store.premiumStars;
        final subs = widget.store.starsSubscriptions;
        final txLoading = widget.store.starsTransactionsLoading;
        final hasPage = widget.store.starsTransactionsFilter == _txFilter;
        final transactions = hasPage && widget.store.starsTransactionsPage.isNotEmpty
            ? widget.store.starsTransactionsPage
            : (_txFilter == 'all' && !txLoading
                ? ps.transactions
                : const <StarsTransactionItem>[]);
        final canLoadMore = hasPage &&
            !widget.store.starsTransactionsAllLoaded &&
            widget.store.starsTransactionsNextOffset.isNotEmpty;

        return ListView(
          controller: _scrollCtrl,
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 28),
          children: <Widget>[
            _EconomyStarryHero(
              palette: p,
              fontFamily: widget.fontFamily,
              title: 'Telegram Stars',
              isGold: true,
              animate: widget.store.coreSettings
                  .isAnimationEnabled(PowerSavingBits.animations),
              subtitle: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openAboutStarsModal,
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.5,
                        height: 1.35,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                      children: <InlineSpan>[
                        const TextSpan(
                          text:
                              'Buy Stars to unlock content and services\nin mini apps on Telegram. ',
                        ),
                        TextSpan(
                          text: 'More about Stars >',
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
            _buildBalanceCard(p, cfg, ps),
            const SizedBox(height: 10),
            _buildEarnStarsCard(p),
            if (subs.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              _buildSubscriptionsCard(p, subs),
            ],
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: ExteraSlidingPillBar<String>(
                items: const <ExteraPillTabItem<String>>[
                  ExteraPillTabItem<String>(
                    value: 'all',
                    label: 'All Transactions',
                  ),
                  ExteraPillTabItem<String>(
                    value: 'in',
                    label: 'Incoming',
                  ),
                  ExteraPillTabItem<String>(
                    value: 'out',
                    label: 'Outgoing',
                  ),
                ],
                selected: _txFilter,
                onSelected: _selectTxFilter,
                pillColor: p.accent.withValues(alpha: 0.18),
                backgroundColor: p.settingsCard,
                activeTextColor: p.accent,
                inactiveTextColor: p.textSecondary,
                height: 40,
                fontFamily: widget.fontFamily,
              ),
            ),
            if (transactions.isEmpty && txLoading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 34),
                child: Center(
                  child: ExteraM3Loader(
                    color: p.accent,
                    size: 28,
                    enabled: cfg.newLoadingStyle,
                  ),
                ),
              )
            else if (transactions.isEmpty)
              _buildEmptyState(
                p,
                cfg,
                icon: 'settings_stars',
                title: ps.loaded
                    ? 'No Transactions Yet'
                    : 'Loading Transactions...',
                subtitle: _txFilter == 'in'
                    ? 'Incoming Telegram Stars transactions will appear here.'
                    : (_txFilter == 'out'
                        ? 'Outgoing Telegram Stars transactions will appear here.'
                        : 'Incoming and outgoing Telegram Stars transactions will appear here.'),
              )
            else
              ExteraSectionCard(
                palette: p,
                radius: widget.config.sectionRadius,
                dividerIndent: 68,
                children: <Widget>[
                  for (final tx in transactions)
                    _StarsTransactionRow(
                      store: widget.store,
                      palette: p,
                      config: cfg,
                      tx: tx,
                      fontFamily: widget.fontFamily,
                    ),
                ],
              ),
            if (transactions.isNotEmpty && txLoading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: ExteraM3Loader(
                    color: p.accent,
                    size: 22,
                    enabled: cfg.newLoadingStyle,
                  ),
                ),
              )
            else if (canLoadMore)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: ExteraTonalButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: 'Load More',
                  height: 40,
                  radius: 14,
                  onTap: _loadMoreTransactions,
                ),
              ),
          ],
        );
      },
    );
  }
}
