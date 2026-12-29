part of '../premium_stars_pages.dart';

class _GiftPremiumDialog extends StatefulWidget {
  const _GiftPremiumDialog({required this.store});

  final ChatStore store;

  @override
  State<_GiftPremiumDialog> createState() => _GiftPremiumDialogState();
}

class _GiftPremiumDialogState extends State<_GiftPremiumDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _messageCtrl = TextEditingController();

  DialogItem? _selectedPeer;
  int _selectedMonths = 0;
  String _query = '';
  bool _sending = false;
  String _errorText = '';
  int _lastEconomySeq = 0;

  @override
  void initState() {
    super.initState();
    _lastEconomySeq =
        (widget.store.economyActionNotifier.value?['seq'] as num?)?.toInt() ??
            0;
    widget.store.economyActionNotifier.addListener(_onEconomyEvent);
    widget.store.loadPremiumStars();
  }

  @override
  void dispose() {
    widget.store.economyActionNotifier.removeListener(_onEconomyEvent);
    _searchCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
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
    if (action == 'gift_premium_stars' && _sending) {
      final ok = res['ok'] as bool? ?? false;
      final err = res['error'] as String? ?? '';
      if (ok) {
        widget.store.showToast('Premium gift sent');
        Navigator.of(context).pop();
      } else {
        final verifyUrl = res['url'] as String? ?? '';
        setState(() {
          _sending = false;
          _errorText = err.isNotEmpty ? err : 'Failed to send Premium gift';
        });
        if (verifyUrl.isNotEmpty) {
          unawaited(openExternalUrl(verifyUrl));
        }
      }
    }
  }

  void _pickPeer(DialogItem peer) {
    setState(() {
      _selectedPeer = peer;
      _selectedMonths = 0;
      _errorText = '';
    });
    widget.store.loadPremiumGiftOptions(peerId: peer.peerId);
  }

  void _submitGift(DialogItem peer, PremiumGiftOptionItem opt) {
    if (opt.stars <= 0 && opt.botUrl.isNotEmpty) {
      unawaited(openExternalUrl(opt.botUrl));
      return;
    }
    if (peer.peerId == 0 || opt.months <= 0 || _sending) {
      return;
    }
    setState(() {
      _sending = true;
      _errorText = '';
    });
    widget.store.giftPremiumStars(
      peer.peerId,
      opt.months,
      message: _messageCtrl.text.trim(),
    );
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

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: peer == null ? 'Select Recipient' : 'Gift · ${peer.title}',
          fontFamily: fontFamily,
          width: 440,
          maxHeight: 620,
          headerActions: peer != null
              ? <Widget>[
                  _SmallIconPillButton(
                    palette: p,
                    icon: 'back',
                    enabled: !_sending,
                    onTap: () => setState(() {
                      _selectedPeer = null;
                      _errorText = '';
                    }),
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
                        hintText: 'Search contacts & chats',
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
                              itemBuilder: (context, index) {
                                final item = peers[index];
                                return _PeerPickRow(
                                  store: widget.store,
                                  palette: p,
                                  peer: item,
                                  fontFamily: fontFamily,
                                  onTap: () => _pickPeer(item),
                                );
                              },
                            ),
                    ),
                  ],
                )
              : _buildOptionsBody(p, cfg, fontFamily, peer),
        );
      },
    );
  }

  Widget _buildOptionsBody(
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
    DialogItem peer,
  ) {
    final options = widget.store.premiumGiftOptions;
    final selected = options
        .where((o) => o.months == _selectedMonths)
        .firstOrNull ??
        (options.isNotEmpty ? options.first : null);
    final starsBalance = widget.store.premiumStars.starsBalance;
    final insufficient = selected != null &&
        selected.stars > 0 &&
        widget.store.premiumStars.loaded &&
        selected.stars > starsBalance;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: cfg.sectionRadius,
            showDividers: false,
            padding: const EdgeInsets.all(14),
            children: <Widget>[
              Row(
                children: <Widget>[
                  PeerAvatar(
                    size: 40,
                    colorIndex: peer.colorIndex,
                    initials: peer.initials,
                    avatarCorners: cfg.avatarCorners,
                    store: widget.store,
                    peerId: peer.peerId,
                    hasAvatar: peer.hasAvatar,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          peer.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Balance: ${_formatGroupedInt(starsBalance)} Stars',
                          style: TextStyle(
                            color: _kStarsGold,
                            fontSize: 12.0,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (options.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: ExteraM3Loader(
                  color: p.accent,
                  size: 28,
                  enabled: cfg.newLoadingStyle,
                ),
              ),
            )
          else ...<Widget>[
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: cfg.sectionRadius,
              dividerIndent: 52,
              children: options.map((opt) {
                final isSelected = selected?.months == opt.months;
                final priceText = opt.stars > 0
                    ? '${_formatGroupedInt(opt.stars)} Stars'
                    : (opt.formattedPrice.isNotEmpty
                        ? opt.formattedPrice
                        : _formatMinorCurrency(opt.amount, opt.currency));
                return ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: isSelected ? 'check_circle' : 'premium',
                  iconColor: isSelected ? p.accent : p.iconSecondary,
                  title: '${opt.months} ${opt.months == 1 ? 'Month' : 'Months'}',
                  subtitle: opt.discountPercent > 0
                      ? 'Save ${opt.discountPercent}%'
                      : null,
                  trailingText: priceText,
                  onTap: () => setState(() {
                    _selectedMonths = opt.months;
                    _errorText = '';
                  }),
                );
              }).toList(growable: false),
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _messageCtrl,
              palette: p,
              fontFamily: fontFamily,
              hintText: 'Add a personal message (optional)',
              maxLines: 3,
            ),
            if (insufficient) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                'Insufficient Stars balance (${_formatGroupedInt(starsBalance)} available)',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _kStarsGold,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
            ],
            if (_errorText.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _errorText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.danger,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (selected != null)
              ExteraPrimaryButton(
                palette: p,
                fontFamily: fontFamily,
                icon: _sending ? null : 'gift',
                label: _sending
                    ? 'Sending Gift...'
                    : (selected.stars > 0
                        ? 'Gift ${selected.months}M for ${_formatGroupedInt(selected.stars)} Stars'
                        : 'Open @PremiumBot'),
                onTap: (_sending || insufficient)
                    ? null
                    : () => _submitGift(peer, selected),
              ),
          ],
        ],
      ),
    );
  }
}

class _RedeemGiftCodeDialog extends StatefulWidget {
  const _RedeemGiftCodeDialog({required this.store});

  final ChatStore store;

  @override
  State<_RedeemGiftCodeDialog> createState() => _RedeemGiftCodeDialogState();
}

class _RedeemGiftCodeDialogState extends State<_RedeemGiftCodeDialog> {
  final TextEditingController _slugCtrl = TextEditingController();

  bool _checking = false;
  bool _applying = false;
  bool _applied = false;
  String _errorText = '';
  GiftCodeInfo? _prevSnapshot;
  int _lastEconomySeq = 0;

  @override
  void initState() {
    super.initState();
    _prevSnapshot = widget.store.giftCodeInfo;
    _lastEconomySeq =
        (widget.store.economyActionNotifier.value?['seq'] as num?)?.toInt() ??
            0;
    widget.store.addListener(_onStoreChanged);
    widget.store.economyActionNotifier.addListener(_onEconomyEvent);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    widget.store.economyActionNotifier.removeListener(_onEconomyEvent);
    _slugCtrl.dispose();
    super.dispose();
  }

  String _normalizeSlug(String raw) {
    var s = raw.trim();
    const prefixes = <String>[
      'https://t.me/giftcode/',
      'http://t.me/giftcode/',
      't.me/giftcode/',
      'tg://giftcode?slug=',
    ];
    for (final prefix in prefixes) {
      if (s.toLowerCase().startsWith(prefix.toLowerCase())) {
        s = s.substring(prefix.length);
        break;
      }
    }
    if (s.startsWith('/')) {
      s = s.substring(1);
    }
    final qIdx = s.indexOf('?');
    if (qIdx >= 0) {
      s = s.substring(0, qIdx);
    }
    return s.trim();
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final info = widget.store.giftCodeInfo;
    if (_checking && info != null && !identical(info, _prevSnapshot)) {
      _checking = false;
      _prevSnapshot = info;
    }
    setState(() {});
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
    if (res['action'] == 'apply_gift_code' && _applying) {
      final ok = res['ok'] as bool? ?? false;
      final err = res['error'] as String? ?? '';
      setState(() {
        _applying = false;
        if (ok) {
          _applied = true;
          _errorText = '';
          widget.store.showToast('Telegram Premium activated');
        } else {
          _errorText = err.isNotEmpty ? err : 'Failed to activate gift code';
        }
      });
    }
  }

  void _checkCode() {
    final slug = _normalizeSlug(_slugCtrl.text);
    if (slug.isEmpty) {
      setState(() => _errorText = 'Enter a gift code or t.me/giftcode link');
      return;
    }
    setState(() {
      _checking = true;
      _applied = false;
      _errorText = '';
      _prevSnapshot = widget.store.giftCodeInfo;
    });
    widget.store.giftCodeAction(slug, apply: false);
  }

  void _applyCode(String slug) {
    if (slug.isEmpty || _applying || _applied) {
      return;
    }
    setState(() {
      _applying = true;
      _errorText = '';
    });
    widget.store.giftCodeAction(slug, apply: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final info = widget.store.giftCodeInfo;
    final slug = _normalizeSlug(_slugCtrl.text);
    final showPreview = info != null &&
        slug.isNotEmpty &&
        info.slug.toLowerCase() == slug.toLowerCase();

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Redeem Gift Code',
      fontFamily: fontFamily,
      width: 420,
      maxHeight: 540,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _slugCtrl,
              palette: p,
              fontFamily: fontFamily,
              labelText: 'Gift Code or Link',
              hintText: 't.me/giftcode/...',
              prefixIcon: 'code',
              onSubmitted: (_) => _checkCode(),
            ),
            const SizedBox(height: 10),
            ExteraTonalButton(
              palette: p,
              fontFamily: fontFamily,
              icon: _checking ? null : 'search',
              label: _checking ? 'Checking...' : 'Check Gift Code',
              onTap: _checking ? null : _checkCode,
            ),
            if (showPreview) ...<Widget>[
              const SizedBox(height: 14),
              ExteraSectionCard(
                palette: p,
                margin: EdgeInsets.zero,
                radius: cfg.sectionRadius,
                dividerIndent: 16,
                children: <Widget>[
                  if (info.error.isNotEmpty || !info.valid)
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: <Widget>[
                          SolarIcon('info', size: 17, color: p.danger),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              info.error.isNotEmpty
                                  ? info.error
                                  : 'Invalid or expired gift code',
                              style: TextStyle(
                                color: p.danger,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...<Widget>[
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'premium',
                      iconColor: p.accent,
                      title:
                          '${info.months} ${info.months == 1 ? 'Month' : 'Months'} Telegram Premium',
                      subtitle: info.isGiveaway
                          ? 'From Giveaway'
                          : (info.fromName.isNotEmpty
                              ? 'From ${info.fromName}'
                              : null),
                    ),
                    if (info.usedDate > 0)
                      ExteraSettingsRow(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: 'check_circle',
                        iconColor: _kIncomingGreen,
                        title: 'Already Used',
                        subtitle: _formatTimestamp(info.usedDate),
                      ),
                  ],
                ],
              ),
              if (info.valid && info.error.isEmpty && info.usedDate == 0) ...<Widget>[
                const SizedBox(height: 12),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: _applied ? 'check_circle' : 'gift',
                  label: _applied
                      ? 'Activated'
                      : (_applying ? 'Activating...' : 'Activate Gift Code'),
                  onTap: (_applying || _applied)
                      ? null
                      : () => _applyCode(info.slug),
                ),
              ],
            ],
            if (_errorText.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _errorText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.danger,
                  fontSize: 12.2,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
