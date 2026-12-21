import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../../utils/url_launcher.dart';
import '../extera_m3_controls.dart';
import '../invoice_checkout_modal.dart';
import '../peer_avatar.dart';
import '../solar_icon.dart';

const List<String> _kShortMonths = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const Color _kStarsGold = Color(0xFFF5A623);
const Color _kIncomingGreen = Color(0xFF34C759);
const Color _kTonBlue = Color(0xFF0098EA);

const Set<String> _kZeroDecimalCurrencies = <String>{
  'BIF',
  'CLP',
  'DJF',
  'GNF',
  'HUF',
  'ISK',
  'JPY',
  'KMF',
  'KRW',
  'MGA',
  'PYG',
  'RWF',
  'UGX',
  'VND',
  'VUV',
  'XAF',
  'XOF',
  'XPF',
};

String _twoDigits(int n) => n < 10 ? '0$n' : '$n';

String _formatGroupedInt(int value) {
  final negative = value < 0;
  final digits = value.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buf.write(',');
    }
    buf.write(digits[i]);
  }
  return negative ? '-$buf' : buf.toString();
}

String _formatStarsBalance(int whole, int nano) {
  final base = _formatGroupedInt(whole);
  if (nano <= 0) {
    return base;
  }
  final padded = nano.abs().toString().padLeft(9, '0');
  var frac = padded.replaceFirst(RegExp(r'0+$'), '');
  if (frac.isEmpty) {
    return base;
  }
  if (frac.length > 4) {
    frac = frac.substring(0, 4).replaceFirst(RegExp(r'0+$'), '');
  }
  return frac.isEmpty ? base : '$base.$frac';
}

String _formatMinorCurrency(int amount, String currency) {
  final cur = currency.trim().toUpperCase();
  if (cur == 'XTR') {
    return '${_formatGroupedInt(amount)} Stars';
  }
  if (cur.isEmpty) {
    return _formatGroupedInt(amount);
  }
  if (_kZeroDecimalCurrencies.contains(cur)) {
    return '${_formatGroupedInt(amount)} $cur';
  }
  final abs = amount.abs();
  final whole = abs ~/ 100;
  final cents = (abs % 100).toString().padLeft(2, '0');
  final symbol = switch (cur) {
    'USD' => '\$',
    'EUR' => '€',
    'GBP' => '£',
    'RUB' => '₽',
    _ => '',
  };
  final numStr = '${_formatGroupedInt(whole)}.$cents';
  final signed = amount < 0 ? '-$numStr' : numStr;
  return symbol.isNotEmpty ? '$symbol$signed' : '$signed $cur';
}

String _formatTonNano(int nano) {
  final neg = nano < 0;
  final abs = nano.abs();
  final whole = abs ~/ 1000000000;
  final rem = (abs % 1000000000).toString().padLeft(9, '0');
  var frac = rem.substring(0, 4).replaceFirst(RegExp(r'0+$'), '');
  final val = frac.isEmpty
      ? _formatGroupedInt(whole)
      : '${_formatGroupedInt(whole)}.$frac';
  return '${neg ? '-' : ''}$val TON';
}

String _formatTimestamp(int unixSeconds) {
  if (unixSeconds <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000).toLocal();
  final now = DateTime.now();
  final month = _kShortMonths[dt.month - 1];
  final time = '${_twoDigits(dt.hour)}:${_twoDigits(dt.minute)}';
  if (dt.year == now.year) {
    return '$month ${dt.day}, $time';
  }
  return '$month ${dt.day}, ${dt.year}';
}

String _formatSubscriptionPeriod(int seconds) {
  if (seconds <= 0) {
    return 'month';
  }
  final days = (seconds / 86400).round();
  if (days >= 360) {
    return 'year';
  }
  if (days >= 28 && days <= 31) {
    return 'month';
  }
  if (days == 7) {
    return 'week';
  }
  return '$days d';
}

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
  static const String _kFallbackBotUrl = 'https://t.me/PremiumBot';

  static const List<
      ({
        String icon,
        String title,
        String subtitle,
        String badge,
        Color startColor,
        Color endColor,
      })> _kFeatures = <({
    String icon,
    String title,
    String subtitle,
    String badge,
    Color startColor,
    Color endColor,
  })>[
    (
      icon: 'settings_folders',
      title: 'Doubled Limits',
      subtitle:
          'Up to 1,000 channels, 20 folders, 10 pinned chats, and 4 GB uploads.',
      badge: '2x Capacity',
      startColor: Color(0xFF3A82F6),
      endColor: Color(0xFF225AD6),
    ),
    (
      icon: 'speed',
      title: 'Faster Downloads',
      subtitle: 'Download media and large files at full available bandwidth.',
      badge: 'Uncapped',
      startColor: Color(0xFF0EA5E9),
      endColor: Color(0xFF0369A1),
    ),
    (
      icon: 'mic',
      title: 'Voice-to-Text',
      subtitle: 'Transcribe incoming voice and video messages on demand.',
      badge: 'Unlimited',
      startColor: Color(0xFF10B981),
      endColor: Color(0xFF047857),
    ),
    (
      icon: 'emoji',
      title: 'Custom Emoji & Status',
      subtitle: 'Use animated custom emoji in messages, reactions, and bio.',
      badge: 'Unlimited',
      startColor: Color(0xFFF59E0B),
      endColor: Color(0xFFD97706),
    ),
    (
      icon: 'settings_features',
      title: 'Stories Perks',
      subtitle: 'Priority placement, stealth viewing, and longer story captions.',
      badge: 'Stealth Mode',
      startColor: Color(0xFF6366F1),
      endColor: Color(0xFF4338CA),
    ),
    (
      icon: 'block',
      title: 'No Ads',
      subtitle: 'Hide sponsored messages across all public channels.',
      badge: 'Clean Feed',
      startColor: Color(0xFFEC4899),
      endColor: Color(0xFFBE185D),
    ),
  ];

  static const List<({String feature, String freeVal, String premVal})>
      _kComparisonLimits =
      <({String feature, String freeVal, String premVal})>[
    (feature: 'Channels & Supergroups', freeVal: '500', premVal: '1,000'),
    (feature: 'Chat Folders', freeVal: '10', premVal: '20'),
    (feature: 'Pinned Chats', freeVal: '5', premVal: '10'),
    (feature: 'Public Links', freeVal: '10', premVal: '20'),
    (feature: 'File Upload Limit', freeVal: '2 GB', premVal: '4 GB'),
    (feature: 'Download Speed', freeVal: 'Standard', premVal: 'Unlimited'),
    (feature: 'Bio Length', freeVal: '70 chars', premVal: '140 chars'),
    (feature: 'Media Captions', freeVal: '1,024 chars', premVal: '2,048 chars'),
    (feature: 'Saved GIFs', freeVal: '200', premVal: '400'),
    (feature: 'Voice-to-Text', freeVal: '2 / week', premVal: 'Unlimited'),
    (feature: 'Channel Ads', freeVal: 'Shown', premVal: 'Hidden'),
  ];

  late final PageController _carouselCtrl;
  int _carouselIndex = 0;

  @override
  void initState() {
    super.initState();
    _carouselCtrl = PageController(viewportFraction: 0.90);
    widget.store.loadPremiumStars();
  }

  @override
  void dispose() {
    _carouselCtrl.dispose();
    super.dispose();
  }

  void _openPlan(PremiumOptionItem opt) {
    final url = opt.botUrl.trim();
    if (url.isNotEmpty) {
      unawaited(
        openExternalUrl(url).then((ok) {
          if (!ok) {
            Clipboard.setData(ClipboardData(text: url));
            widget.store.showToast('Subscription link copied');
          }
        }),
      );
      return;
    }
    Clipboard.setData(const ClipboardData(text: _kFallbackBotUrl));
    widget.store.showToast('Premium link copied');
  }

  void _stepCarousel(int delta) {
    final next = (_carouselIndex + delta).clamp(0, _kFeatures.length - 1);
    if (next == _carouselIndex) {
      return;
    }
    _carouselCtrl.animateToPage(
      next,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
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

  Widget _buildHeroCard(
    ExteraPalette p,
    ExteraConfig cfg,
    PremiumStarsState ps,
  ) {
    final active = ps.isPremium;
    final statusLabel = !ps.loaded
        ? 'Checking status...'
        : (active ? 'Active' : 'Not subscribed');
    final badgeBg = active
        ? _kIncomingGreen.withValues(alpha: 0.15)
        : p.accent.withValues(alpha: 0.13);
    final badgeFg = active ? _kIncomingGreen : p.accent;
    final summaryText = ps.statusText.trim().isNotEmpty
        ? ps.statusText.trim()
        : (active
            ? 'Telegram Premium is active on this account.'
            : 'Subscribe to unlock doubled limits, faster downloads, and custom emoji.');

    return ExteraSectionCard(
      palette: p,
      radius: cfg.sectionRadius,
      showDividers: false,
      padding: const EdgeInsets.all(18),
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Center(
                child: SolarIcon(
                  'settings_premium',
                  size: 27,
                  color: p.accent,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          'Telegram Premium',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            color: badgeFg,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    summaryText,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.0,
                      height: 1.35,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFeatureCarousel(ExteraPalette p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: 158,
          child: PageView.builder(
            controller: _carouselCtrl,
            itemCount: _kFeatures.length,
            onPageChanged: (idx) => setState(() => _carouselIndex = idx),
            itemBuilder: (context, index) {
              final feat = _kFeatures[index];
              final isActive = index == _carouselIndex;
              return AnimatedScale(
                scale: isActive ? 1.0 : 0.94,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: isActive ? 1.0 : 0.72,
                  duration: const Duration(milliseconds: 220),
                  child: Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 4,
                    ),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[feat.startColor, feat.endColor],
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: SolarIcon(
                                  feat.icon,
                                  size: 21,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.20),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                feat.badge,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          feat.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          feat.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.90),
                            fontSize: 12.4,
                            height: 1.3,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              _SmallIconPillButton(
                palette: p,
                icon: 'back',
                enabled: _carouselIndex > 0,
                onTap: () => _stepCarousel(-1),
              ),
              const SizedBox(width: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < _kFeatures.length; i++)
                    GestureDetector(
                      onTap: () => _carouselCtrl.animateToPage(
                        i,
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _carouselIndex ? 18 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i == _carouselIndex
                              ? p.accent
                              : p.textMuted.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 10),
              _SmallIconPillButton(
                palette: p,
                icon: 'chevron_right',
                enabled: _carouselIndex < _kFeatures.length - 1,
                onTap: () => _stepCarousel(1),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOptionRow(ExteraPalette p, PremiumOptionItem opt) {
    final durationLabel =
        opt.duration.isNotEmpty ? opt.duration : '${opt.months} months';
    final hasDiscount = opt.discount.trim().isNotEmpty;
    final hasNoDiscount = opt.costNoDiscount.trim().isNotEmpty &&
        opt.costNoDiscount.trim() != opt.total.trim();

    return _InteractiveCardRow(
      palette: p,
      onTap: () => _openPlan(opt),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: SolarIcon('premium', size: 18, color: p.accent),
            ),
          ),
          const SizedBox(width: 12),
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
                          fontWeight: FontWeight.w500,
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
                          color: p.accent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          opt.discount.trim(),
                          style: TextStyle(
                            color: p.onAccent,
                            fontSize: 11.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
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
          if (opt.total.trim().isNotEmpty) ...<Widget>[
            const SizedBox(width: 10),
            Text(
              opt.total.trim(),
              style: TextStyle(
                color: p.accent,
                fontSize: 14.0,
                fontWeight: FontWeight.w600,
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
          const SizedBox(width: 6),
          SolarIcon(
            opt.botUrl.trim().isNotEmpty ? 'external' : 'copy',
            size: 16,
            color: p.textSecondary,
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonTable(ExteraPalette p, ExteraConfig cfg) {
    return ExteraSectionCard(
      palette: p,
      radius: cfg.sectionRadius,
      dividerIndent: 16,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
          child: Row(
            children: <Widget>[
              Expanded(
                flex: 5,
                child: Text(
                  'Limit / Feature',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.0,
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
                    fontSize: 12.0,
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
                    fontSize: 12.0,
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  flex: 5,
                  child: Text(
                    row.feature,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13.2,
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
                      fontSize: 12.6,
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
                      fontSize: 12.8,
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.palette;
        final cfg = widget.config;
        final ps = widget.store.premiumStars;

        return ListView(
          padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
          children: <Widget>[
            _buildHeroCard(p, cfg, ps),
            const SizedBox(height: 10),
            _buildFeatureCarousel(p),
            ExteraSectionHeader(
              title: 'Gifts & Codes',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
            ExteraSectionCard(
              palette: p,
              radius: cfg.sectionRadius,
              dividerIndent: 58,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  icon: 'gift',
                  iconColor: p.accent,
                  title: 'Gift Premium to a Friend',
                  subtitle: 'Send a 3, 6, or 12-month subscription using Stars',
                  trailing: SolarIcon(
                    'chevron_right',
                    size: 16,
                    color: p.textSecondary,
                  ),
                  onTap: _openGiftPremiumModal,
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  icon: 'code',
                  iconColor: _kStarsGold,
                  title: 'Redeem Gift Code',
                  subtitle: 'Check and activate a Telegram Premium gift link',
                  trailing: SolarIcon(
                    'chevron_right',
                    size: 16,
                    color: p.textSecondary,
                  ),
                  onTap: _openRedeemCodeModal,
                ),
              ],
            ),
            ExteraSectionHeader(
              title: 'Subscription Options',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
            ExteraSectionCard(
              palette: p,
              radius: cfg.sectionRadius,
              dividerIndent: 62,
              children: ps.options.isNotEmpty
                  ? ps.options
                      .map((opt) => _buildOptionRow(p, opt))
                      .toList(growable: false)
                  : <Widget>[
                      ExteraSettingsRow(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        icon: 'info',
                        title: ps.loaded
                            ? 'No plans available'
                            : 'Loading subscription options...',
                        subtitle: ps.loaded
                            ? 'Open @PremiumBot to view or manage your subscription.'
                            : null,
                        trailing: ps.loaded
                            ? SolarIcon(
                                'external',
                                size: 16,
                                color: p.textSecondary,
                              )
                            : null,
                        onTap: ps.loaded
                            ? () {
                                unawaited(
                                  openExternalUrl(_kFallbackBotUrl).then((ok) {
                                    if (!ok) {
                                      Clipboard.setData(
                                        const ClipboardData(
                                          text: _kFallbackBotUrl,
                                        ),
                                      );
                                      widget.store.showToast('Link copied');
                                    }
                                  }),
                                );
                              }
                            : null,
                      ),
                    ],
            ),
            ExteraSectionHeader(
              title: 'Free vs Premium Limits',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
            _buildComparisonTable(p, cfg),
            ExteraSectionCaption(
              text:
                  'Subscriptions are billed through Telegram and sync automatically across all devices.',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
          ],
        );
      },
    );
  }
}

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

Widget _buildStarGiftRow({
  required ChatStore store,
  required ExteraPalette palette,
  required StarGiftItem gift,
  required String? fontFamily,
}) {
  final p = palette;
  final displayTitle =
      gift.number > 0 ? '${gift.title} #${gift.number}' : gift.title;
  final isLimited = gift.limitedCount > 0;
  final dateStr = _formatTimestamp(gift.date);
  final senderText = gift.anonymous ? 'Anonymous' : gift.fromName;

  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: _kStarsGold.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(13),
          ),
          clipBehavior: Clip.antiAlias,
          child: gift.docId != 0
              ? ValueListenableBuilder<int>(
                  valueListenable: store.docThumbByIdNotifier(gift.docId),
                  builder: (context, _, __) {
                    final thumbBytes = store.docThumbById(gift.docId);
                    if (thumbBytes != null) {
                      return Image.memory(
                        thumbBytes,
                        width: 48,
                        height: 48,
                        cacheWidth: 96,
                        cacheHeight: 96,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                      );
                    }
                    return const Center(
                      child: SolarIcon(
                        'settings_stars',
                        size: 24,
                        color: _kStarsGold,
                      ),
                    );
                  },
                )
              : const Center(
                  child: SolarIcon(
                    'settings_stars',
                    size: 24,
                    color: _kStarsGold,
                  ),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        _formatGroupedInt(gift.stars),
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.2,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(width: 3),
                      const SolarIcon('star', size: 12.5, color: _kStarsGold),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 2.5),
              Text(
                dateStr.isNotEmpty
                    ? 'From $senderText · $dateStr'
                    : 'From $senderText',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (gift.message.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  gift.message.trim(),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.8,
                    height: 1.3,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
              if (gift.upgradable || isLimited || gift.pinned) ...<Widget>[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: <Widget>[
                    if (gift.upgradable)
                      _BadgePill(
                        label: 'Upgradable',
                        bg: p.accent.withValues(alpha: 0.14),
                        fg: p.accent,
                        fontFamily: fontFamily,
                      ),
                    if (isLimited)
                      _BadgePill(
                        label: gift.limitedLeft > 0
                            ? 'Limited · ${_formatGroupedInt(gift.limitedLeft)} left'
                            : 'Limited · ${_formatGroupedInt(gift.limitedCount)}',
                        bg: _kStarsGold.withValues(alpha: 0.15),
                        fg: _kStarsGold,
                        fontFamily: fontFamily,
                      ),
                    if (gift.pinned)
                      _BadgePill(
                        label: 'Pinned',
                        bg: p.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.06),
                        fg: p.textSecondary,
                        fontFamily: fontFamily,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

Future<void> showPeerStarGiftsModal(
  BuildContext context,
  ChatStore store,
  int peerId,
  String peerTitle,
) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _PeerStarGiftsDialog(
      store: store,
      peerId: peerId,
      peerTitle: peerTitle,
    ),
  );
}

class _PeerStarGiftsDialog extends StatefulWidget {
  const _PeerStarGiftsDialog({
    required this.store,
    required this.peerId,
    required this.peerTitle,
  });

  final ChatStore store;
  final int peerId;
  final String peerTitle;

  @override
  State<_PeerStarGiftsDialog> createState() => _PeerStarGiftsDialogState();
}

class _PeerStarGiftsDialogState extends State<_PeerStarGiftsDialog> {
  @override
  void initState() {
    super.initState();
    widget.store.loadStarGifts(peerId: widget.peerId);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final gifts = widget.store.starGiftsFor(widget.peerId);
        final title = widget.peerTitle.trim().isNotEmpty
            ? 'Star Gifts · ${widget.peerTitle.trim()}'
            : 'Star Gifts';

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: title,
          fontFamily: fontFamily,
          width: 440,
          maxHeight: 560,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16),
            child: gifts.isEmpty
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(24, 34, 24, 34),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: _kStarsGold.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: SolarIcon(
                              'settings_gift',
                              size: 25,
                              color: _kStarsGold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No Star Gifts',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 15.0,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Star Gifts displayed on this profile will appear here.',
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
                  )
                : ExteraSectionCard(
                    palette: p,
                    radius: cfg.sectionRadius,
                    dividerIndent: 76,
                    children: gifts
                        .map(
                          (g) => _buildStarGiftRow(
                            store: widget.store,
                            palette: p,
                            gift: g,
                            fontFamily: fontFamily,
                          ),
                        )
                        .toList(growable: false),
                  ),
          ),
        );
      },
    );
  }
}

enum _StarsTab { transactions, gifts, subscriptions, revenue }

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
  _StarsTab _tab = _StarsTab.transactions;
  bool _revenueIsTon = false;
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
    widget.store.loadPremiumStars();
    widget.store.loadStarGifts(peerId: widget.peerId);
    widget.store.loadStarsOptions();
  }

  @override
  void dispose() {
    widget.store.economyActionNotifier.removeListener(_onEconomyEvent);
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
    final ok = res['ok'] as bool? ?? false;
    if (ok &&
        (action == 'cancel' || action == 'renew' || action == 'fulfill')) {
      widget.store.showToast('Subscription updated');
      _loadSubscriptions();
    }
  }

  void _loadSubscriptions() {
    widget.store.starsSubscriptionsAction(<String, dynamic>{
      'action': 'load',
      'peerId': _targetPeerId,
    });
  }

  void _loadRevenue() {
    final pid = _targetPeerId;
    if (pid != 0) {
      widget.store.loadStarsRevenue(pid, isTon: _revenueIsTon);
    }
  }

  void _selectTab(_StarsTab next) {
    setState(() => _tab = next);
    if (next == _StarsTab.subscriptions) {
      _loadSubscriptions();
    } else if (next == _StarsTab.revenue) {
      _loadRevenue();
    }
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

  void _openWithdrawSheet(StarsRevenueStatsData stats) {
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _WithdrawRevenueDialog(
        store: widget.store,
        peerId: _targetPeerId,
        isTon: _revenueIsTon,
        stats: stats,
      ),
    );
  }

  Widget _buildBalanceCard(
    ExteraPalette p,
    ExteraConfig cfg,
    PremiumStarsState ps,
  ) {
    final balanceText = _formatStarsBalance(
      ps.starsBalance,
      ps.starsBalanceNano,
    );
    final totalStars = ps.starsBalance + (ps.starsBalanceNano / 1e9);
    final hasUsd = ps.usdRate > 0 && totalStars > 0;
    final usdText =
        hasUsd ? '≈ \$${(totalStars * ps.usdRate).toStringAsFixed(2)} USD' : null;

    return ExteraSectionCard(
      palette: p,
      radius: cfg.sectionRadius,
      showDividers: false,
      padding: const EdgeInsets.all(18),
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: _kStarsGold.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(15),
              ),
              child: const Center(
                child: SolarIcon(
                  'settings_stars',
                  size: 27,
                  color: _kStarsGold,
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
                    'Stars Balance',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          ps.loaded ? balanceText : '—',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 24.0,
                            fontWeight: FontWeight.w600,
                            height: 1.15,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Stars',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                  if (usdText != null) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      usdText,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Expanded(
              child: ExteraPrimaryButton(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'star',
                label: 'Top Up Stars',
                height: 40,
                onTap: _openTopupModal,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ExteraTonalButton(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'gift',
                label: 'Gift Stars',
                height: 40,
                onTap: _openGiftStarsModal,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTransactionRow(ExteraPalette p, StarsTransactionItem tx) {
    final sign = tx.incoming ? '+' : '-';
    final amountText = '$sign${_formatGroupedInt(tx.amount.abs())}';
    final amountColor = tx.failed
        ? p.danger
        : (tx.incoming ? _kIncomingGreen : p.textPrimary);

    final statusTags = <String>[];
    if (tx.pending) statusTags.add('Pending');
    if (tx.refunded) statusTags.add('Refunded');
    if (tx.failed) statusTags.add('Failed');
    final statusLabel = statusTags.join(' · ');

    final dateStr = _formatTimestamp(tx.date);
    final subtitleParts = <String>[];
    if (tx.description.trim().isNotEmpty) {
      subtitleParts.add(tx.description.trim());
    }
    if (dateStr.isNotEmpty) {
      subtitleParts.add(dateStr);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: (tx.incoming ? _kIncomingGreen : p.accent)
                  .withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: SolarIcon(
                tx.incoming ? 'settings_stars' : 'star',
                size: 18,
                color: tx.incoming ? _kIncomingGreen : p.accent,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  tx.title.isNotEmpty ? tx.title : 'Transaction',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                if (subtitleParts.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.2,
                      height: 1.25,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    amountText,
                    style: TextStyle(
                      color: amountColor,
                      fontSize: 14.2,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const SolarIcon('star', size: 13, color: _kStarsGold),
                ],
              ),
              if (statusLabel.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  statusLabel,
                  style: TextStyle(
                    color: tx.failed ? p.danger : p.textMuted,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionRow(ExteraPalette p, StarSubscriptionItem sub) {
    final name = sub.title.trim().isNotEmpty
        ? sub.title.trim()
        : (sub.peerName.trim().isNotEmpty
            ? sub.peerName.trim()
            : 'Subscription');
    final periodLabel = _formatSubscriptionPeriod(sub.period);
    final untilText = _formatTimestamp(sub.untilDate);
    final statusStr = sub.canceled
        ? (untilText.isNotEmpty ? 'Canceled · Ends $untilText' : 'Canceled')
        : (sub.missingBalance
            ? 'Low balance · Renewal pending'
            : (untilText.isNotEmpty ? 'Renews $untilText' : 'Active'));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              PeerAvatar(
                size: 38,
                colorIndex: sub.peerId.abs(),
                initials: name.isNotEmpty ? name[0].toUpperCase() : '?',
                avatarCorners: widget.config.avatarCorners,
                store: widget.store,
                peerId: sub.peerId,
                hasAvatar: sub.peerId != 0,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusStr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: sub.missingBalance
                            ? p.danger
                            : (sub.canceled ? p.textMuted : p.textSecondary),
                        fontSize: 12.2,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '${_formatGroupedInt(sub.stars)} / $periodLabel',
                    style: TextStyle(
                      color: _kStarsGold,
                      fontSize: 12.6,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                    ),
                  ),
                  const SizedBox(width: 3),
                  const SolarIcon('star', size: 12.5, color: _kStarsGold),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              if (sub.canRefulfill || sub.missingBalance) ...<Widget>[
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Fulfill',
                    height: 36,
                    radius: 11,
                    onTap: () => widget.store.starsSubscriptionsAction(
                      <String, dynamic>{
                        'action': 'fulfill',
                        'peerId': _targetPeerId,
                        'subscriptionId': sub.id,
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: sub.canceled
                    ? ExteraTonalButton(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        label: 'Renew',
                        height: 36,
                        radius: 11,
                        onTap: () => widget.store.starsSubscriptionsAction(
                          <String, dynamic>{
                            'action': 'renew',
                            'peerId': _targetPeerId,
                            'subscriptionId': sub.id,
                          },
                        ),
                      )
                    : ExteraDangerButton(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        label: 'Cancel',
                        height: 36,
                        radius: 11,
                        onTap: () => widget.store.starsSubscriptionsAction(
                          <String, dynamic>{
                            'action': 'cancel',
                            'peerId': _targetPeerId,
                            'subscriptionId': sub.id,
                          },
                        ),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRevenueTab(ExteraPalette p, ExteraConfig cfg) {
    final stats = widget.store.starsRevenueStats;
    final matches = stats != null && stats.isTon == _revenueIsTon;
    final accent = _revenueIsTon ? _kTonBlue : _kStarsGold;

    String formatAmt(int val) {
      if (_revenueIsTon) {
        return _formatTonNano(val);
      }
      return '${_formatGroupedInt(val)} Stars';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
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
              _loadRevenue();
            },
          ),
        ),
        if (!matches)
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
        else if (stats.error.isNotEmpty)
          _buildEmptyState(
            p,
            cfg,
            icon: 'info',
            title: 'Revenue Unavailable',
            subtitle: stats.error,
          )
        else ...<Widget>[
          ExteraSectionHeader(
            title: 'Balances',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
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
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: ExteraPrimaryButton(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'external',
              label: stats.withdrawalEnabled || stats.availableBalance > 0
                  ? 'Withdraw ${_revenueIsTon ? 'TON' : 'Stars'}'
                  : (stats.nextWithdrawalAt > 0
                      ? 'Available ${_formatTimestamp(stats.nextWithdrawalAt)}'
                      : 'Withdrawal Unavailable'),
              onTap: (stats.withdrawalEnabled || stats.availableBalance > 0)
                  ? () => _openWithdrawSheet(stats)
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
                radius: cfg.sectionRadius,
                fontFamily: widget.fontFamily,
              ),
          ],
        ],
      ],
    );
  }

  Widget _buildGiftCard(ExteraPalette p, StarGiftItem gift) =>
      _buildStarGiftRow(
        store: widget.store,
        palette: p,
        gift: gift,
        fontFamily: widget.fontFamily,
      );

  Widget _buildEmptyState(
    ExteraPalette p,
    ExteraConfig cfg, {
    required String icon,
    required String title,
    required String subtitle,
  }) {
    return ExteraSectionCard(
      palette: p,
      radius: cfg.sectionRadius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 32),
      children: <Widget>[
        Center(
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: SolarIcon(icon, size: 24, color: p.accent),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            fontFamily: widget.fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12.8,
            height: 1.35,
            fontFamily: widget.fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      ],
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
        final gifts = widget.store.starGiftsFor(_targetPeerId);
        final subs = widget.store.starsSubscriptions;

        return ListView(
          padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
          children: <Widget>[
            _buildBalanceCard(p, cfg, ps),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: ExteraPillSelector<_StarsTab>(
                palette: p,
                fontFamily: widget.fontFamily,
                value: _tab,
                options: const <({_StarsTab value, String label})>[
                  (value: _StarsTab.transactions, label: 'Activity'),
                  (value: _StarsTab.gifts, label: 'Gifts'),
                  (value: _StarsTab.subscriptions, label: 'Subs'),
                  (value: _StarsTab.revenue, label: 'Revenue'),
                ],
                onChanged: _selectTab,
              ),
            ),
            if (_tab == _StarsTab.transactions) ...<Widget>[
              ExteraSectionHeader(
                title: 'Recent Activity',
                palette: p,
                fontFamily: widget.fontFamily,
              ),
              if (ps.transactions.isEmpty)
                _buildEmptyState(
                  p,
                  cfg,
                  icon: 'settings_stars',
                  title: ps.loaded
                      ? 'No Transactions Yet'
                      : 'Loading Transactions...',
                  subtitle: ps.loaded
                      ? 'Incoming and outgoing Telegram Stars transactions will appear here.'
                      : 'Fetching your recent Stars history.',
                )
              else
                ExteraSectionCard(
                  palette: p,
                  radius: cfg.sectionRadius,
                  dividerIndent: 62,
                  children: ps.transactions
                      .map((tx) => _buildTransactionRow(p, tx))
                      .toList(growable: false),
                ),
            ] else if (_tab == _StarsTab.gifts) ...<Widget>[
              ExteraSectionHeader(
                title: 'Saved Star Gifts',
                palette: p,
                fontFamily: widget.fontFamily,
              ),
              if (gifts.isEmpty)
                _buildEmptyState(
                  p,
                  cfg,
                  icon: 'settings_gift',
                  title: 'No Star Gifts',
                  subtitle:
                      'Star Gifts received on this profile will appear here.',
                )
              else
                ExteraSectionCard(
                  palette: p,
                  radius: cfg.sectionRadius,
                  dividerIndent: 76,
                  children: gifts
                      .map((g) => _buildGiftCard(p, g))
                      .toList(growable: false),
                ),
            ] else if (_tab == _StarsTab.subscriptions) ...<Widget>[
              ExteraSectionHeader(
                title: 'Star Subscriptions',
                palette: p,
                fontFamily: widget.fontFamily,
              ),
              if (subs.isEmpty)
                _buildEmptyState(
                  p,
                  cfg,
                  icon: 'channel',
                  title: 'No Active Subscriptions',
                  subtitle:
                      'Channel and bot subscriptions billed in Stars will appear here.',
                )
              else
                ExteraSectionCard(
                  palette: p,
                  radius: cfg.sectionRadius,
                  dividerIndent: 16,
                  children: subs
                      .map((s) => _buildSubscriptionRow(p, s))
                      .toList(growable: false),
                ),
            ] else ...<Widget>[
              _buildRevenueTab(p, cfg),
            ],
          ],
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

class _WithdrawRevenueDialog extends StatefulWidget {
  const _WithdrawRevenueDialog({
    required this.store,
    required this.peerId,
    required this.isTon,
    required this.stats,
  });

  final ChatStore store;
  final int peerId;
  final bool isTon;
  final StarsRevenueStatsData stats;

  @override
  State<_WithdrawRevenueDialog> createState() => _WithdrawRevenueDialogState();
}

class _WithdrawRevenueDialogState extends State<_WithdrawRevenueDialog> {
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();

  bool _submitting = false;
  bool _obscurePassword = true;
  String _errorText = '';
  String _fragmentUrl = '';
  int _lastWithdrawalSeq = 0;

  @override
  void initState() {
    super.initState();
    _lastWithdrawalSeq =
        (widget.store.starsWithdrawalNotifier.value?['seq'] as num?)?.toInt() ??
            0;
    widget.store.starsWithdrawalNotifier.addListener(_onWithdrawalResult);
    if (widget.stats.availableBalance > 0 && !widget.isTon) {
      _amountCtrl.text = '${widget.stats.availableBalance}';
    }
  }

  @override
  void dispose() {
    widget.store.starsWithdrawalNotifier.removeListener(_onWithdrawalResult);
    _amountCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _onWithdrawalResult() {
    final res = widget.store.starsWithdrawalNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq <= _lastWithdrawalSeq) {
      return;
    }
    _lastWithdrawalSeq = seq;
    if (!_submitting) {
      return;
    }
    final ok = res['ok'] as bool? ?? false;
    final url = res['url'] as String? ?? '';
    final err = res['error'] as String? ?? '';
    if (ok) {
      setState(() {
        _submitting = false;
        _fragmentUrl = url;
        _errorText = '';
      });
      if (url.isNotEmpty) {
        unawaited(openExternalUrl(url));
      }
    } else {
      setState(() {
        _submitting = false;
        _errorText = err.isNotEmpty ? err : 'Withdrawal failed';
      });
    }
  }

  int _parseAmount() {
    final raw = _amountCtrl.text.trim();
    if (raw.isEmpty) {
      return 0;
    }
    if (!widget.isTon) {
      return int.tryParse(raw.replaceAll(',', '')) ?? 0;
    }
    final parsed = double.tryParse(raw.replaceAll(',', ''));
    if (parsed == null || parsed <= 0) {
      return 0;
    }
    return (parsed * 1e9).round();
  }

  void _submit() {
    final amount = _parseAmount();
    if (amount <= 0) {
      setState(() => _errorText = 'Enter a valid withdrawal amount');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = '';
      _fragmentUrl = '';
    });
    widget.store.withdrawStarsRevenue(
      widget.peerId,
      isTon: widget.isTon,
      amount: amount,
      cloudPassword: _passwordCtrl.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final availableLabel = widget.isTon
        ? _formatTonNano(widget.stats.availableBalance)
        : '${_formatGroupedInt(widget.stats.availableBalance)} Stars';

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: widget.isTon ? 'Withdraw TON' : 'Withdraw Stars',
      fontFamily: fontFamily,
      width: 420,
      maxHeight: 540,
      child: SingleChildScrollView(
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
                Text(
                  'Available: $availableLabel',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _amountCtrl,
              palette: p,
              fontFamily: fontFamily,
              labelText: widget.isTon ? 'Amount (TON)' : 'Amount (Stars)',
              hintText: widget.isTon ? '10.0' : '1000',
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              trailing: GestureDetector(
                onTap: () {
                  setState(() {
                    if (widget.isTon) {
                      _amountCtrl.text =
                          (widget.stats.availableBalance / 1e9)
                              .toStringAsFixed(4);
                    } else {
                      _amountCtrl.text = '${widget.stats.availableBalance}';
                    }
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    'Max',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _passwordCtrl,
              palette: p,
              fontFamily: fontFamily,
              labelText: '2FA Cloud Password',
              hintText: 'Enter 2FA password (if enabled)',
              prefixIcon: 'two_step',
              obscureText: _obscurePassword,
              trailing: GestureDetector(
                onTap: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                child: SolarIcon(
                  _obscurePassword ? 'eye' : 'eye_off',
                  size: 18,
                  color: p.iconSecondary,
                ),
              ),
            ),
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
            if (_fragmentUrl.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              ExteraSectionCard(
                palette: p,
                margin: EdgeInsets.zero,
                radius: cfg.sectionRadius,
                children: <Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'external',
                    iconColor: _kIncomingGreen,
                    title: 'Fragment Withdrawal Ready',
                    subtitle: _fragmentUrl,
                    onTap: () => unawaited(openExternalUrl(_fragmentUrl)),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            ExteraPrimaryButton(
              palette: p,
              fontFamily: fontFamily,
              icon: _submitting ? null : 'external',
              label: _submitting
                  ? 'Requesting Fragment Link...'
                  : 'Withdraw on Fragment',
              onTap: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _RevenueKpiRow extends StatelessWidget {
  const _RevenueKpiRow({
    required this.palette,
    required this.label,
    required this.value,
    required this.fontFamily,
    this.valueColor,
  });

  final ExteraPalette palette;
  final String label;
  final String value;
  final String? fontFamily;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 13.2,
                fontFamily: fontFamily,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: valueColor ?? palette.textPrimary,
                fontSize: 14.0,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RevenueGraphCard extends StatelessWidget {
  const _RevenueGraphCard({
    required this.graph,
    required this.palette,
    required this.accentColor,
    required this.radius,
    required this.fontFamily,
  });

  final ChannelStatsGraph graph;
  final ExteraPalette palette;
  final Color accentColor;
  final double radius;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return ExteraSectionCard(
      palette: palette,
      radius: radius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      children: <Widget>[
        Text(
          graph.title.isNotEmpty ? graph.title : 'Revenue',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 13.8,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
        const SizedBox(height: 10),
        if (graph.series.isEmpty)
          Text(
            graph.error.isNotEmpty ? graph.error : 'No graph data yet.',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 12.4,
              fontFamily: fontFamily,
            ),
          )
        else
          SizedBox(
            height: 132,
            child: CustomPaint(
              painter: _RevenueGraphPainter(
                palette: palette,
                graph: graph,
                accentColor: accentColor,
                fontFamily: fontFamily ?? '',
              ),
            ),
          ),
      ],
    );
  }
}

class _RevenueGraphPainter extends CustomPainter {
  const _RevenueGraphPainter({
    required this.palette,
    required this.graph,
    required this.accentColor,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final ChannelStatsGraph graph;
  final Color accentColor;
  final String fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 38.0;
    const rightPad = 10.0;
    const topPad = 8.0;
    const bottomPad = 18.0;

    final plot = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(1.0, size.width - leftPad - rightPad),
      math.max(1.0, size.height - topPad - bottomPad),
    );

    var minVal = double.infinity;
    var maxVal = double.negativeInfinity;
    var maxLen = 0;
    for (final s in graph.series) {
      if (s.values.length > maxLen) {
        maxLen = s.values.length;
      }
      for (final v in s.values) {
        if (v < minVal) minVal = v;
        if (v > maxVal) maxVal = v;
      }
    }
    if (!minVal.isFinite || !maxVal.isFinite || maxLen <= 0) {
      return;
    }
    if (minVal > 0 && minVal < maxVal * 0.25) {
      minVal = 0;
    }
    if ((maxVal - minVal).abs() < 1e-6) {
      maxVal = minVal + 1.0;
    }

    final gridPaint = Paint()
      ..color = palette.divider.withValues(alpha: palette.isDark ? 0.28 : 0.55)
      ..strokeWidth = 0.75;

    for (var i = 0; i <= 2; i++) {
      final frac = i / 2;
      final y = plot.bottom - frac * plot.height;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      final v = minVal + (maxVal - minVal) * frac;
      final tp = TextPainter(
        text: TextSpan(
          text: v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}K' : '${v.round()}',
          style: TextStyle(
            color: palette.textMuted,
            fontSize: 9.8,
            fontFamily: fontFamily,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 4);
      tp.paint(canvas, Offset(leftPad - tp.width - 4, y - tp.height / 2));
    }

    for (var sIdx = 0; sIdx < graph.series.length; sIdx++) {
      final vals = graph.series[sIdx].values;
      if (vals.isEmpty) continue;
      final color = sIdx == 0 ? accentColor : palette.accent;
      final count = math.max(maxLen, vals.length);
      final pts = <Offset>[
        for (var i = 0; i < vals.length; i++)
          Offset(
            plot.left + (count <= 1 ? 0.5 : i / (count - 1)) * plot.width,
            plot.bottom -
                ((vals[i] - minVal) / (maxVal - minVal)).clamp(0.0, 1.0) *
                    plot.height,
          ),
      ];
      final line = Path()..moveTo(pts.first.dx, pts.first.dy);
      final area = Path()
        ..moveTo(pts.first.dx, plot.bottom)
        ..lineTo(pts.first.dx, pts.first.dy);
      for (var i = 0; i < pts.length - 1; i++) {
        final midX = (pts[i].dx + pts[i + 1].dx) * 0.5;
        line.cubicTo(
          midX,
          pts[i].dy,
          midX,
          pts[i + 1].dy,
          pts[i + 1].dx,
          pts[i + 1].dy,
        );
        area.cubicTo(
          midX,
          pts[i].dy,
          midX,
          pts[i + 1].dy,
          pts[i + 1].dx,
          pts[i + 1].dy,
        );
      }
      area
        ..lineTo(pts.last.dx, plot.bottom)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              color.withValues(alpha: 0.24),
              color.withValues(alpha: 0.0),
            ],
          ).createShader(plot),
      );
      canvas.drawPath(
        line,
        Paint()
          ..color = color
          ..strokeWidth = 2.0
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RevenueGraphPainter oldDelegate) =>
      oldDelegate.graph != graph ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.palette != palette;
}

class _StarsOptionTile extends StatefulWidget {
  const _StarsOptionTile({
    required this.palette,
    required this.stars,
    required this.price,
    required this.extended,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final int stars;
  final String price;
  final bool extended;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_StarsOptionTile> createState() => _StarsOptionTileState();
}

class _StarsOptionTileState extends State<_StarsOptionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : p.settingsCard,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const SolarIcon('star', size: 17, color: _kStarsGold),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${_formatGroupedInt(widget.stars)} Stars',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.price,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 13.0,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  ),
                  if (widget.extended)
                    _BadgePill(
                      label: 'Popular',
                      bg: _kStarsGold.withValues(alpha: 0.16),
                      fg: _kStarsGold,
                      fontFamily: widget.fontFamily,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PeerPickRow extends StatefulWidget {
  const _PeerPickRow({
    required this.store,
    required this.palette,
    required this.peer,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final DialogItem peer;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_PeerPickRow> createState() => _PeerPickRowState();
}

class _PeerPickRowState extends State<_PeerPickRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 38,
                colorIndex: widget.peer.colorIndex,
                initials: widget.peer.initials,
                avatarCorners: widget.store.config.avatarCorners,
                store: widget.store,
                peerId: widget.peer.peerId,
                hasAvatar: widget.peer.hasAvatar,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.peer.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              SolarIcon('chevron_right', size: 16, color: p.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallIconPillButton extends StatelessWidget {
  const _SmallIconPillButton({
    required this.palette,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: palette.isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: SolarIcon(
              icon,
              size: 14,
              color: enabled
                  ? palette.iconPrimary
                  : palette.textMuted.withValues(alpha: 0.4),
            ),
          ),
        ),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    required this.label,
    required this.bg,
    required this.fg,
    this.fontFamily,
  });

  final String label;
  final Color bg;
  final Color fg;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11.0,
          fontWeight: FontWeight.w500,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
      ),
    );
  }
}

class _InteractiveCardRow extends StatefulWidget {
  const _InteractiveCardRow({
    required this.palette,
    required this.child,
    required this.padding,
    this.onTap,
  });

  final ExteraPalette palette;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  State<_InteractiveCardRow> createState() => _InteractiveCardRowState();
}

class _InteractiveCardRowState extends State<_InteractiveCardRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? widget.palette.hoverRow : Colors.transparent,
          padding: widget.padding,
          child: widget.child,
        ),
      ),
    );
  }
}
