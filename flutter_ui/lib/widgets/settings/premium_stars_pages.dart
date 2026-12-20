import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../../utils/url_launcher.dart';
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

String _formatTimestamp(int unixSeconds) {
  if (unixSeconds <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
  final now = DateTime.now();
  final month = _kShortMonths[dt.month - 1];
  final time = '${_twoDigits(dt.hour)}:${_twoDigits(dt.minute)}';
  if (dt.year == now.year) {
    return '$month ${dt.day}, $time';
  }
  return '$month ${dt.day}, ${dt.year}';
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

  static const List<({String icon, String title, String subtitle})> _kFeatures =
      <({String icon, String title, String subtitle})>[
    (
      icon: 'settings_folders',
      title: 'Doubled Limits',
      subtitle: 'Up to 1,000 channels, 20 folders, 10 pinned chats, and 4 GB uploads.',
    ),
    (
      icon: 'download',
      title: 'Faster Downloads',
      subtitle: 'Download media and documents without speed limits.',
    ),
    (
      icon: 'mic',
      title: 'Voice-to-Text',
      subtitle: 'Transcribe incoming voice and video messages on demand.',
    ),
    (
      icon: 'emoji',
      title: 'Custom Emoji',
      subtitle: 'Use animated custom emoji in messages, reactions, and status.',
    ),
    (
      icon: 'settings_features',
      title: 'Stories Perks',
      subtitle: 'Priority placement, stealth viewing, and longer story captions.',
    ),
    (
      icon: 'block',
      title: 'No Ads',
      subtitle: 'Hide sponsored messages across public channels.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    widget.store.loadPremiumStars();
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
                        Text(
                          opt.costNoDiscount.trim(),
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 11.8,
                            decoration: TextDecoration.lineThrough,
                            decorationColor: p.textMuted,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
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
              title: 'Included Features',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
            ExteraSectionCard(
              palette: p,
              radius: cfg.sectionRadius,
              dividerIndent: 58,
              children: _kFeatures
                  .map(
                    (f) => ExteraSettingsRow(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      icon: f.icon,
                      iconColor: p.accent,
                      title: f.title,
                      subtitle: f.subtitle,
                    ),
                  )
                  .toList(growable: false),
            ),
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
          child: gift.docId > 0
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
  return showDialog<void>(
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

enum _StarsTab { transactions, gifts }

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

  @override
  void initState() {
    super.initState();
    widget.store.loadPremiumStars();
    widget.store.loadStarGifts(peerId: widget.peerId);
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
                      Text(
                        ps.loaded ? balanceText : '—',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 24.0,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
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
                  SolarIcon('star', size: 13, color: _kStarsGold),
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
        final targetPeerId =
            widget.peerId != 0 ? widget.peerId : widget.store.session.selfId;
        final gifts = widget.store.starGiftsFor(targetPeerId);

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
                  (value: _StarsTab.transactions, label: 'Transactions'),
                  (value: _StarsTab.gifts, label: 'Star Gifts'),
                ],
                onChanged: (next) => setState(() => _tab = next),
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
            ] else ...<Widget>[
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
            ],
          ],
        );
      },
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
