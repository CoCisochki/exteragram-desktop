part of '../premium_stars_pages.dart';

class TelegramPremiumPage extends StatefulWidget {
  const TelegramPremiumPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  State<TelegramPremiumPage> createState() => _TelegramPremiumPageState();
}

class _TelegramPremiumPageState extends State<TelegramPremiumPage> {
  int _selectedPlanIndex = 0;
  bool _retryingOptions = false;
  PremiumStarsState? _retrySnapshot;

  @override
  void initState() {
    super.initState();
    widget.store.loadPremiumStars();
  }

  String? _extractInvoiceSlug(PremiumOptionItem opt) {
    final rawUrl = opt.botUrl.trim();
    if (rawUrl.isNotEmpty) {
      final uri = Uri.tryParse(rawUrl);
      if (uri != null) {
        final scheme = uri.scheme.toLowerCase();
        final host = uri.host.toLowerCase();
        if (scheme == 'tg' &&
            (host == 'invoice' ||
                (uri.pathSegments.isNotEmpty &&
                    uri.pathSegments.first == 'invoice'))) {
          final slug = (uri.queryParameters['slug'] ?? '').trim();
          if (slug.isNotEmpty) {
            return slug;
          }
        }
        if (host == 't.me' ||
            host == 'www.t.me' ||
            host == 'telegram.me' ||
            host == 'www.telegram.me' ||
            host == 'telegram.dog') {
          if (uri.pathSegments.isNotEmpty &&
              uri.pathSegments.first.startsWith(r'$') &&
              uri.pathSegments.first.length > 1) {
            return uri.pathSegments.first.substring(1);
          }
          if (uri.pathSegments.length >= 2 &&
              uri.pathSegments.first == 'invoice' &&
              uri.pathSegments[1].trim().isNotEmpty) {
            return uri.pathSegments[1].trim();
          }
        }
      }
    }
    final prod = opt.storeProduct.trim();
    if (prod.isNotEmpty && rawUrl.isEmpty) {
      return prod;
    }
    return null;
  }

  void _openPremiumBot([PremiumOptionItem? opt]) {
    if (opt != null) {
      final slug = _extractInvoiceSlug(opt);
      if (slug != null && slug.isNotEmpty) {
        InvoiceCheckoutModal.show(
          context,
          widget.store,
          slug: slug,
        );
        return;
      }
      final botUrl = opt.botUrl.trim();
      if (botUrl.isNotEmpty) {
        unawaited(openExternalUrl(botUrl));
        return;
      }
      final storeProd = opt.storeProduct.trim();
      if (storeProd.isNotEmpty) {
        InvoiceCheckoutModal.show(
          context,
          widget.store,
          slug: storeProd,
        );
        return;
      }
    }
    widget.store.resolveUsername('PremiumBot');
    widget.store.showToast('Opening @PremiumBot');
  }

  void _retryLoadOptions() {
    setState(() {
      _retryingOptions = true;
      _retrySnapshot = widget.store.premiumStars;
    });
    widget.store.loadPremiumStars();
    Future<void>.delayed(const Duration(seconds: 6), () {
      if (mounted && _retryingOptions) {
        setState(() => _retryingOptions = false);
      }
    });
  }

  void _openGiftPremiumModal() {
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _GiftPremiumDialog(store: widget.store),
    );
  }

  void _openRedeemCodeModal() {
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _RedeemGiftCodeDialog(store: widget.store),
    );
  }

  void _openFeatureDetail(int initialIndex, {PremiumOptionItem? selectedOpt}) {
    final p = widget.palette;
    final cfg = widget.config;
    final ps = widget.store.premiumStars;
    final subscribeLabel = ps.isPremium
        ? 'Manage Subscription'
        : (selectedOpt != null && selectedOpt.total.trim().isNotEmpty
            ? 'Subscribe for ${selectedOpt.total.trim()}'
            : 'Subscribe to Premium');

    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => _PremiumFeatureDetailDialog(
        palette: p,
        config: cfg,
        fontFamily: widget.fontFamily,
        features: _kFeatures,
        initialIndex: initialIndex,
        isPremium: ps.isPremium,
        subscribeLabel: subscribeLabel,
        comparisonTable: _buildComparisonTable(p, cfg),
        onSubscribe: () {
          if (mounted) {
            _openPremiumBot(ps.isPremium ? null : selectedOpt);
          }
        },
      ),
    );
  }

  Widget _buildFeatureRow(
    ExteraPalette p,
    _PremiumFeatureSpec feat,
    int index, {
    PremiumOptionItem? selectedOpt,
  }) {
    final badgeColor = _spectrumColor(index, _kFeatures.length);
    return _InteractiveCardRow(
      palette: p,
      onTap: () => _openFeatureDetail(index, selectedOpt: selectedOpt),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color.lerp(badgeColor, Colors.white, 0.14) ?? badgeColor,
                  badgeColor,
                ],
              ),
            ),
            child: Center(
              child: feat.badgeText != null
                  ? Text(
                      feat.badgeText!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    )
                  : SolarIcon(
                      feat.icon!,
                      size: 18,
                      color: Colors.white,
                    ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  feat.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    height: 1.22,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2.5),
                Text(
                  feat.subtitle,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                    height: 1.28,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SolarIcon(
            'chevron_right',
            size: 16,
            color: p.textSecondary.withValues(alpha: 0.6),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionRow(
    ExteraPalette p,
    PremiumOptionItem opt,
    int index,
    bool selected,
  ) {
    final durationLabel =
        opt.duration.isNotEmpty ? opt.duration : '${opt.months} months';
    final hasDiscount = opt.discount.trim().isNotEmpty;
    final hasNoDiscount = opt.costNoDiscount.trim().isNotEmpty &&
        opt.costNoDiscount.trim() != opt.total.trim();
    final rightPrice = opt.costPerYear.trim().isNotEmpty
        ? opt.costPerYear.trim()
        : opt.total.trim();

    return _InteractiveCardRow(
      palette: p,
      onTap: () => setState(() => _selectedPlanIndex = index),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: <Widget>[
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? const Color(0xFF7B61FF) : Colors.transparent,
              border: Border.all(
                color: selected
                    ? const Color(0xFF7B61FF)
                    : p.textMuted.withValues(alpha: 0.55),
                width: 2,
              ),
            ),
            child: selected
                ? const Center(
                    child: SolarIcon('check', size: 13, color: Colors.white),
                  )
                : null,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        durationLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    if (hasDiscount) ...<Widget>[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6.5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: <Color>[
                              Color(0xFF7B61FF),
                              Color(0xFF3E8EF7),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          opt.discount.trim(),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.0,
                            fontWeight: FontWeight.w700,
                            fontFamily: widget.fontFamily,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (opt.costPerMonth.trim().isNotEmpty || hasNoDiscount) ...<Widget>[
                  const SizedBox(height: 2.5),
                  Row(
                    children: <Widget>[
                      if (opt.costPerMonth.trim().isNotEmpty)
                        Flexible(
                          child: Text(
                            opt.costPerMonth.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.4,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      if (hasNoDiscount) ...<Widget>[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            opt.costNoDiscount.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 11.8,
                              decoration: TextDecoration.lineThrough,
                              decorationColor: p.textMuted,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (rightPrice.isNotEmpty) ...<Widget>[
            const SizedBox(width: 10),
            Text(
              rightPrice,
              style: TextStyle(
                color: selected ? const Color(0xFF8B7BFF) : p.textPrimary,
                fontSize: 13.8,
                fontWeight: FontWeight.w600,
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildComparisonTable(ExteraPalette p, ExteraConfig cfg) {
    return ExteraSectionCard(
      palette: p,
      radius: 16,
      margin: EdgeInsets.zero,
      dividerIndent: 14,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                flex: 5,
                child: Text(
                  'Limit / Feature',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                    fontFamily: widget.fontFamily,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  'Free',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                    fontFamily: widget.fontFamily,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  'Premium',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w700,
                    fontFamily: widget.fontFamily,
                  ),
                ),
              ),
            ],
          ),
        ),
        for (final row in _kComparisonLimits)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  flex: 5,
                  child: Text(
                    row.feature,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 12.6,
                      fontWeight: FontWeight.w500,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    row.freeVal,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.2,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    row.premVal,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 12.2,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  List<InlineSpan> _boldPhraseSpans(String text, String phrase) {
    final spans = <InlineSpan>[];
    var start = 0;
    while (start < text.length) {
      final idx = text.indexOf(phrase, start);
      if (idx < 0) {
        spans.add(TextSpan(text: text.substring(start)));
        break;
      }
      if (idx > start) {
        spans.add(TextSpan(text: text.substring(start, idx)));
      }
      spans.add(TextSpan(
        text: phrase,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ));
      start = idx + phrase.length;
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.palette;
        final ps = widget.store.premiumStars;
        final opts = ps.options;
        final clampedIdx = opts.isEmpty
            ? 0
            : _selectedPlanIndex.clamp(0, opts.length - 1);
        final selectedOpt = opts.isEmpty ? null : opts[clampedIdx];
        final hideStickyCta =
            ps.isPremium && ps.statusText.toLowerCase().contains('gifted');
        final ctaLabel = ps.isPremium
            ? 'Manage Subscription'
            : (selectedOpt != null && selectedOpt.total.trim().isNotEmpty
                ? 'Subscribe for ${selectedOpt.total.trim()}'
                : 'Subscribe to Premium');

        return Stack(
          children: <Widget>[
            ListView(
              padding: EdgeInsets.fromLTRB(0, 0, 0, hideStickyCta ? 24 : 92),
              children: <Widget>[
                _EconomyStarryHero(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  title: 'Telegram Premium',
                  isGold: false,
                  animate: widget.store.coreSettings
                      .isAnimationEnabled(PowerSavingBits.animations),
                  subtitle: Text.rich(
                    TextSpan(
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.5,
                        height: 1.35,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                      children: ps.isPremium
                          ? (ps.statusText.trim().isNotEmpty
                              ? _boldPhraseSpans(
                                  ps.statusText.trim(),
                                  'Telegram Premium',
                                )
                              : const <InlineSpan>[
                                  TextSpan(text: 'Thank you for subscribing to '),
                                  TextSpan(
                                    text: 'Telegram Premium',
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  TextSpan(text: '.\nHere\'s what is now unlocked.'),
                                ])
                          : const <InlineSpan>[
                              TextSpan(
                                text:
                                    'Go beyond the limits and unlock dozens of exclusive features with ',
                              ),
                              TextSpan(
                                text: 'Telegram Premium',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              TextSpan(text: '.'),
                            ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                ExteraSectionCard(
                  palette: p,
                  radius: widget.config.sectionRadius,
                  dividerIndent: 64,
                  children: <Widget>[
                    for (var i = 0; i < _kFeatures.length; i++)
                      _buildFeatureRow(
                        p,
                        _kFeatures[i],
                        i,
                        selectedOpt: selectedOpt,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                ExteraSectionCard(
                  palette: p,
                  radius: widget.config.sectionRadius,
                  dividerIndent: 64,
                  children: <Widget>[
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      leading: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              Color(0xFFA855F7),
                              Color(0xFF6366F1),
                            ],
                          ),
                        ),
                        child: const Center(
                          child: SolarIcon('gift', size: 18, color: Colors.white),
                        ),
                      ),
                      title: 'Gift Premium to a Friend',
                      subtitle:
                          'Send a 3, 6, or 12-month subscription using Stars',
                      trailing: SolarIcon(
                        'chevron_right',
                        size: 16,
                        color: p.textSecondary.withValues(alpha: 0.6),
                      ),
                      onTap: _openGiftPremiumModal,
                    ),
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      leading: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              Color(0xFFFFB74D),
                              Color(0xFFF59E0B),
                            ],
                          ),
                        ),
                        child: const Center(
                          child: SolarIcon('code', size: 18, color: Colors.white),
                        ),
                      ),
                      title: 'Redeem Gift Code',
                      subtitle: 'Activate a Telegram Premium gift link',
                      trailing: SolarIcon(
                        'chevron_right',
                        size: 16,
                        color: p.textSecondary.withValues(alpha: 0.6),
                      ),
                      onTap: _openRedeemCodeModal,
                    ),
                  ],
                ),
                ExteraSectionHeader(
                  title: 'Subscription Plans',
                  palette: p,
                  fontFamily: widget.fontFamily,
                ),
                if (opts.isNotEmpty)
                  ExteraSectionCard(
                    palette: p,
                    radius: widget.config.sectionRadius,
                    dividerIndent: 52,
                    children: <Widget>[
                      for (var i = 0; i < opts.length; i++)
                        _buildOptionRow(p, opts[i], i, i == clampedIdx),
                    ],
                  )
                else if (!ps.loaded ||
                    (_retryingOptions && identical(ps, _retrySnapshot)))
                  ExteraSectionCard(
                    palette: p,
                    radius: widget.config.sectionRadius,
                    showDividers: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 20,
                    ),
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          ExteraM3Loader(
                            color: p.accent,
                            size: 20,
                            enabled: widget.config.newLoadingStyle,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Loading subscription plans...',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.5,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ],
                  )
                else
                  ExteraSectionCard(
                    palette: p,
                    radius: widget.config.sectionRadius,
                    showDividers: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    children: <Widget>[
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            'Unable to load subscription plans',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.2,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ExteraTonalButton(
                            palette: p,
                            fontFamily: widget.fontFamily,
                            label: 'Retry',
                            height: 36,
                            radius: 12,
                            onTap: _retryLoadOptions,
                          ),
                        ],
                      ),
                    ],
                  ),
                ExteraSectionCaption(
                  text:
                      'Subscriptions are billed through @PremiumBot and sync automatically across all devices.',
                  palette: p,
                  fontFamily: widget.fontFamily,
                ),
              ],
            ),
            if (!hideStickyCta)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        p.settingsCanvas.withValues(alpha: 0.0),
                        p.settingsCanvas.withValues(alpha: 0.92),
                        p.settingsCanvas,
                      ],
                      stops: const <double>[0.0, 0.35, 1.0],
                    ),
                  ),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          _openPremiumBot(ps.isPremium ? null : selectedOpt),
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: <Color>[
                              Color(0xFF4D94FF),
                              Color(0xFF8B5CF6),
                              Color(0xFFB55CE8),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: const Color(0xFF7B61FF)
                                  .withValues(alpha: p.isDark ? 0.35 : 0.24),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const SolarIcon(
                              'settings_premium',
                              size: 18,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              ctaLabel,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                fontFamily: widget.fontFamily,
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
              ),
          ],
        );
      },
    );
  }
}
