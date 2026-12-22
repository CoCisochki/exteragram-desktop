import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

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
import 'premium_3d_hero.dart';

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

String _formatTxTimestamp(int unixSeconds) {
  if (unixSeconds <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000).toLocal();
  final now = DateTime.now();
  final month = _kShortMonths[dt.month - 1];
  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final amPm = dt.hour >= 12 ? 'PM' : 'AM';
  final time = '$hour12:${_twoDigits(dt.minute)} $amPm';
  if (dt.year == now.year) {
    return '$month ${dt.day}, $time';
  }
  return '$month ${dt.day}, ${dt.year}';
}

String _formatShortMonthDay(int unixSeconds) {
  if (unixSeconds <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000).toLocal();
  const fullMonths = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final now = DateTime.now();
  final label = '${fullMonths[dt.month - 1]} ${dt.day}';
  return dt.year == now.year ? label : '$label, ${dt.year}';
}

({String whole, String frac}) _splitStarsBalance(int whole, int nano) {
  final wholeText = _formatGroupedInt(whole);
  if (nano <= 0) {
    return (whole: wholeText, frac: '');
  }
  final padded = nano.abs().toString().padLeft(9, '0');
  final trimmed = padded.substring(0, 4).replaceFirst(RegExp(r'0+$'), '');
  return (whole: wholeText, frac: trimmed.isEmpty ? '' : '.$trimmed');
}

const List<Color> _kRainbowStops = <Color>[
  Color(0xFFF5821F),
  Color(0xFFF05845),
  Color(0xFFE6447D),
  Color(0xFFC242C9),
  Color(0xFF8A56F4),
  Color(0xFF537AF8),
  Color(0xFF389FF6),
];

Color _spectrumColor(int index, int total) {
  if (total <= 1) {
    return _kRainbowStops.first;
  }
  final t = (index / (total - 1)).clamp(0.0, 1.0);
  final scaled = t * (_kRainbowStops.length - 1);
  final low = scaled.floor().clamp(0, _kRainbowStops.length - 2);
  final frac = scaled - low;
  return Color.lerp(_kRainbowStops[low], _kRainbowStops[low + 1], frac) ??
      _kRainbowStops[low];
}

class _EconomyStarryHero extends StatelessWidget {
  const _EconomyStarryHero({
    required this.palette,
    required this.fontFamily,
    required this.title,
    required this.subtitle,
    required this.isGold,
    required this.animate,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String title;
  final Widget subtitle;
  final bool isGold;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final topBg = p.isDark
        ? (isGold ? const Color(0xFF0A0803) : const Color(0xFF070713))
        : (isGold
            ? Color.lerp(p.settingsCanvas, const Color(0xFFFFF4D6), 0.65)!
            : Color.lerp(p.settingsCanvas, const Color(0xFFEDE8FF), 0.60)!);

    return ClipRect(
      child: SizedBox(
        height: 312,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const <double>[0.0, 0.72, 1.0],
                  colors: <Color>[
                    topBg,
                    Color.lerp(topBg, p.settingsCanvas, 0.52)!,
                    p.settingsCanvas,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 24, 26, 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  SizedBox(
                    width: double.infinity,
                    height: 190,
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: <double>[0.0, 0.72, 1.0],
                        colors: <Color>[
                          Colors.white,
                          Colors.white,
                          Colors.transparent,
                        ],
                      ).createShader(rect),
                      child: TelegramStarParticlesWidget(
                        mode: isGold
                            ? StarParticleMode.stars
                            : StarParticleMode.premium,
                        animationsEnabled: animate,
                        child: Center(
                          child: Premium3dHeroWidget(
                            kind: isGold
                                ? Premium3dKind.goldenStar
                                : Premium3dKind.premiumStar,
                            size: 156,
                            animationsEnabled: animate,
                            isDark: p.isDark,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 23.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.25,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 6),
                  subtitle,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceStarOrbitPainter extends CustomPainter {
  const _BalanceStarOrbitPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width * 0.5, size.height * 0.5);
    final haloRect = Rect.fromCircle(center: c, radius: size.width * 0.5);
    canvas.drawCircle(
      c,
      size.width * 0.5,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            const Color(0xFFFFC107).withValues(alpha: isDark ? 0.34 : 0.24),
            const Color(0xFFFF9800).withValues(alpha: isDark ? 0.14 : 0.08),
            Colors.transparent,
          ],
          stops: const <double>[0.0, 0.56, 1.0],
        ).createShader(haloRect),
    );
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.42);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: size.width * 0.94,
        height: size.height * 0.44,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..isAntiAlias = true
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: <Color>[
            const Color(0xFFFFD54F).withValues(alpha: isDark ? 0.95 : 0.85),
            const Color(0xFFFFA000).withValues(alpha: isDark ? 0.35 : 0.28),
            const Color(0xFFFFE082).withValues(alpha: isDark ? 0.90 : 0.80),
          ],
        ).createShader(
          Rect.fromCenter(
            center: Offset.zero,
            width: size.width,
            height: size.height * 0.5,
          ),
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BalanceStarOrbitPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _FragmentLogoPainter extends CustomPainter {
  const _FragmentLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = Colors.white
      ..isAntiAlias = true;
    final leftWing = Path()
      ..moveTo(w * 0.24, h * 0.32)
      ..lineTo(w * 0.76, h * 0.32)
      ..lineTo(w * 0.50, h * 0.76)
      ..close();
    canvas.drawPath(leftWing, paint);
    final cutPaint = Paint()
      ..color = const Color(0xFF101318)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.07
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(Offset(w * 0.50, h * 0.30), Offset(w * 0.50, h * 0.62), cutPaint);
    canvas.drawLine(Offset(w * 0.34, h * 0.42), Offset(w * 0.66, h * 0.42), cutPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MiniBarChartPainter extends CustomPainter {
  const _MiniBarChartPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..isAntiAlias = true;
    final r = Radius.circular(size.width * 0.10);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.12, size.height * 0.42, size.width * 0.20, size.height * 0.48),
        r,
      ),
      p,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.41, size.height * 0.14, size.width * 0.20, size.height * 0.76),
        r,
      ),
      p,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.70, size.height * 0.32, size.width * 0.20, size.height * 0.58),
        r,
      ),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniBarChartPainter oldDelegate) =>
      oldDelegate.color != color;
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

typedef _PremiumFeatureSpec = ({
  String? icon,
  String? badgeText,
  String title,
  String subtitle,
  String detail,
});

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
  static const List<_PremiumFeatureSpec> _kFeatures = <_PremiumFeatureSpec>[
    (
      icon: 'play',
      badgeText: null,
      title: 'Stories',
      subtitle:
          'Unlimited posting, priority order, stealth mode, permanent view history and more.',
      detail:
          'Post more stories daily, keep them visible in priority order, browse others in stealth mode, and preserve full view history.',
    ),
    (
      icon: 'file',
      badgeText: null,
      title: 'Unlimited Cloud Storage',
      subtitle:
          '4 GB per each document, unlimited storage for your chats and media overall.',
      detail:
          'Send files up to 4 GB each with unlimited cloud storage across all chats, channels, and Saved Messages.',
    ),
    (
      icon: null,
      badgeText: 'X2',
      title: 'Doubled Limits',
      subtitle:
          'Up to 1000 channels, 30 folders, 10 pins, 20 public links, 4 accounts and more.',
      detail:
          'Double nearly every Telegram account limit across channels, folders, pinned chats, links, bios, and saved media.',
    ),
    (
      icon: 'settings_business',
      badgeText: null,
      title: 'Telegram Business',
      subtitle:
          'Upgrade your account with business features such as location, opening hours and quick replies.',
      detail:
          'Add opening hours, location, automated greeting and away messages, quick replies, chat links, chatbots, and folder tags.',
    ),
    (
      icon: 'eye',
      badgeText: null,
      title: 'Last Seen Times',
      subtitle:
          'View the last seen and read times of others even if you hide yours.',
      detail:
          'Check when contacts were last online and when messages were read while keeping your own last seen and read receipts private.',
    ),
    (
      icon: 'mic',
      badgeText: null,
      title: 'Voice-to-Text Conversion',
      subtitle:
          'Ability to read the transcript of any incoming voice message.',
      detail:
          'Transcribe incoming voice and video messages into readable text on demand with no weekly quota.',
    ),
    (
      icon: 'speed',
      badgeText: null,
      title: 'Faster Download Speed',
      subtitle:
          'No more limits on the speed with which media and documents are downloaded.',
      detail:
          'Download large documents, videos, and media archives at the full speed supported by your network connection.',
    ),
    (
      icon: 'translate',
      badgeText: null,
      title: 'Real-Time Chat Translation',
      subtitle:
          'Automatically translate entire chats, groups and channels into other languages.',
      detail:
          'Translate incoming messages across full chats, groups, and channels directly in the timeline without switching apps.',
    ),
    (
      icon: 'emoji',
      badgeText: null,
      title: 'Animated Emoji',
      subtitle:
          'Include animated emoji from different sets in any message you send.',
      detail:
          'Insert animated custom emoji from any pack directly into messages, captions, and replies.',
    ),
    (
      icon: 'emoji_smileys',
      badgeText: null,
      title: 'Emoji Statuses',
      subtitle:
          'Choose from thousands of emoji to display current activity next to your name.',
      detail:
          'Show an animated custom emoji or collectible status badge next to your name across chats and profiles.',
    ),
    (
      icon: 'saved',
      badgeText: null,
      title: 'Tags in Saved Messages',
      subtitle:
          'Organize your Saved Messages with tags for quicker access.',
      detail:
          'Attach emoji tags to notes and forwarded posts inside Saved Messages so you can filter them instantaneously.',
    ),
    (
      icon: 'palette',
      badgeText: null,
      title: 'Name and Profile Colors',
      subtitle:
          'Choose a color and logo for your profile and replies to your messages.',
      detail:
          'Customize the accent color and background icon used for your name, link previews, quotes, and profile header.',
    ),
    (
      icon: 'photo',
      badgeText: null,
      title: 'Wallpaper for Both Sides',
      subtitle:
          'Set custom wallpapers for you and your chat partner.',
      detail:
          'Apply a shared custom chat background visible on both sides of any private conversation.',
    ),
    (
      icon: 'settings_premium',
      badgeText: null,
      title: 'Profile Badge',
      subtitle:
          'An exclusive badge next to your name showing that you subscribe to Telegram Premium.',
      detail:
          'Display the Telegram Premium star badge next to your name in chat lists, groups, and profiles.',
    ),
    (
      icon: 'filter_money',
      badgeText: null,
      title: 'Paid Messages',
      subtitle:
          'Charge a fee for messages from non-contacts or new senders.',
      detail:
          'Require a Telegram Stars fee before unknown senders can reach your inbox, reducing unsolicited spam.',
    ),
    (
      icon: 'incognito',
      badgeText: null,
      title: 'Disable Sharing',
      subtitle:
          'Prevent forwarding, saving and copying content in private chats.',
      detail:
          'Protect sensitive conversations by restricting copying, saving media, and forwarding messages out of private chats.',
    ),
    (
      icon: 'settings_folders',
      badgeText: null,
      title: 'Advanced Chat Management',
      subtitle:
          'Tools to set the default folder, auto-archive and hide new chats from non-contacts.',
      detail:
          'Automatically archive and mute new chats from unknown senders and select your default opening folder.',
    ),
    (
      icon: 'block',
      badgeText: null,
      title: 'No Ads',
      subtitle:
          'Hide sponsored messages that are sometimes shown in public channels.',
      detail:
          'Remove sponsored channel messages across public Telegram channels for an uninterrupted feed.',
    ),
    (
      icon: 'reactions',
      badgeText: null,
      title: 'Unique Reactions',
      subtitle:
          'React to messages with even more emoji, including custom sets.',
      detail:
          'Use exclusive animated reactions and attach up to three reactions per message in supported chats.',
    ),
    (
      icon: 'sticker',
      badgeText: null,
      title: 'Premium Stickers',
      subtitle:
          'Dozens of stickers with impressive full-screen animations, updated monthly.',
      detail:
          'Unlock stickers with large full-screen animations inside chats, refreshed regularly by Telegram artists.',
    ),
    (
      icon: 'emoji_custom',
      badgeText: null,
      title: 'Message Effects',
      subtitle:
          'Send messages with spectacular animated effects in private chats.',
      detail:
          'Attach full-screen animated effects when sending messages in 1-on-1 conversations.',
    ),
    (
      icon: 'camera',
      badgeText: null,
      title: 'Animated Profile Pictures',
      subtitle:
          'Your profile video will animate for everyone in chats and the chat list.',
      detail:
          'Play your animated profile video continuously in chat headers, message timelines, and chat lists.',
    ),
  ];

  static const List<({String feature, String freeVal, String premVal})>
      _kComparisonLimits =
      <({String feature, String freeVal, String premVal})>[
    (feature: 'Channels & Supergroups', freeVal: '500', premVal: '1,000'),
    (feature: 'Chat Folders', freeVal: '10', premVal: '30'),
    (feature: 'Pinned Chats', freeVal: '5', premVal: '10'),
    (feature: 'Public Links', freeVal: '10', premVal: '20'),
    (feature: 'Accounts', freeVal: '3', premVal: '4'),
    (feature: 'File Upload Limit', freeVal: '2 GB', premVal: '4 GB'),
    (feature: 'Download Speed', freeVal: 'Standard', premVal: 'Unlimited'),
    (feature: 'Bio Length', freeVal: '70 chars', premVal: '140 chars'),
    (feature: 'Media Captions', freeVal: '1,024 chars', premVal: '2,048 chars'),
    (feature: 'Saved GIFs', freeVal: '200', premVal: '400'),
    (feature: 'Voice-to-Text', freeVal: '2 / week', premVal: 'Unlimited'),
    (feature: 'Channel Ads', freeVal: 'Shown', premVal: 'Hidden'),
  ];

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
                  maxLines: 2,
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
                              ? <InlineSpan>[
                                  TextSpan(text: ps.statusText.trim()),
                                ]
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

  Widget _buildBalanceCard(
    ExteraPalette p,
    ExteraConfig cfg,
    PremiumStarsState ps,
  ) {
    final animationsEnabled = ExteraMotion.animationsEnabled(context) &&
        widget.store.coreSettings
            .isAnimationEnabled(PowerSavingBits.animations);
    final targetBalance = ps.starsBalance + (ps.starsBalanceNano / 1e9);

    return ExteraSectionCard(
      palette: p,
      radius: cfg.sectionRadius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      children: <Widget>[
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 58,
                height: 58,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    CustomPaint(
                      size: const Size(58, 58),
                      painter: _BalanceStarOrbitPainter(isDark: p.isDark),
                    ),
                    Premium3dHeroWidget(
                      kind: Premium3dKind.goldenStar,
                      size: 42,
                      interactive: false,
                      animationsEnabled: animationsEnabled,
                      isDark: p.isDark,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (!ps.loaded)
                Text(
                  '—',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 34.0,
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                    fontFamily: widget.fontFamily,
                  ),
                )
              else
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: targetBalance),
                  duration: animationsEnabled
                      ? const Duration(milliseconds: 520)
                      : Duration.zero,
                  curve: ExteraMotion.curve(context, smooth: true),
                  builder: (context, animatedVal, _) {
                    final settled = (animatedVal - targetBalance).abs() < 1e-6;
                    final bal = settled
                        ? _splitStarsBalance(
                            ps.starsBalance,
                            ps.starsBalanceNano,
                          )
                        : _splitStarsBalance(
                            animatedVal.truncate(),
                            ps.starsBalanceNano != 0
                                ? ((animatedVal - animatedVal.truncate())
                                            .abs() *
                                        1e9)
                                    .round()
                                : 0,
                          );
                    return RichText(
                      text: TextSpan(
                        style: TextStyle(
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                        children: <InlineSpan>[
                          TextSpan(
                            text: bal.whole,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 35.0,
                              fontWeight: FontWeight.w700,
                              height: 1.05,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          if (bal.frac.isNotEmpty)
                            TextSpan(
                              text: bal.frac,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 22.0,
                                fontWeight: FontWeight.w500,
                                height: 1.05,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'your balance',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 13.5,
            fontFamily: widget.fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: <Widget>[
            Expanded(
              child: _PillActionButton(
                label: 'Top Up',
                color: const Color(0xFF2EA6FF),
                fontFamily: widget.fontFamily,
                leading: Container(
                  width: 18,
                  height: 18,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: SolarIcon(
                      'add',
                      size: 13,
                      color: Color(0xFF2EA6FF),
                    ),
                  ),
                ),
                onTap: _openTopupModal,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PillActionButton(
                label: 'Stats',
                color: const Color(0xFF2EA6FF),
                fontFamily: widget.fontFamily,
                leading: const SizedBox(
                  width: 17,
                  height: 17,
                  child: CustomPaint(
                    painter: _MiniBarChartPainter(Colors.white),
                  ),
                ),
                onTap: _openStatsModal,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Center(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _openGiftStarsModal,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SolarIcon('gift', size: 17, color: p.accent),
                    const SizedBox(width: 7),
                    Text(
                      'Gift Stars to Friends',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 13.8,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEarnStarsCard(ExteraPalette p) {
    return ExteraSectionCard(
      palette: p,
      radius: widget.config.sectionRadius,
      showDividers: false,
      children: <Widget>[
        _InteractiveCardRow(
          palette: p,
          onTap: _openAffiliateModal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0xFF2FC852),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Center(
                  child: SolarIcon(
                    'reactions',
                    size: 19,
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
                    Row(
                      children: <Widget>[
                        Text(
                          'Earn Stars',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2EA6FF),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'NEW',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9.8,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              height: 1.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Distribute links to mini apps and earn a share of their revenue in Stars.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.6,
                        height: 1.3,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SolarIcon(
                'chevron_right',
                size: 17,
                color: p.textSecondary.withValues(alpha: 0.65),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSubscriptionsCard(
    ExteraPalette p,
    List<StarSubscriptionItem> subs,
  ) {
    return ExteraSectionCard(
      palette: p,
      radius: widget.config.sectionRadius,
      dividerIndent: 68,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            'My subscriptions',
            style: TextStyle(
              color: p.accent,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
        for (final sub in subs) _buildSubscriptionRow(p, sub),
      ],
    );
  }

  Widget _buildSubscriptionRow(ExteraPalette p, StarSubscriptionItem sub) {
    final name = sub.title.trim().isNotEmpty
        ? sub.title.trim()
        : (sub.peerName.trim().isNotEmpty
            ? sub.peerName.trim()
            : 'Subscription');
    final isCanceled = sub.canceled || sub.botCanceled;
    final dateText = _formatShortMonthDay(sub.untilDate);
    final subLine = dateText.isNotEmpty
        ? 'expires on $dateText'
        : (isCanceled ? 'canceled' : 'active');

    return _InteractiveCardRow(
      palette: p,
      onTap: () => _openSubscriptionDetail(sub),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        children: <Widget>[
          PeerAvatar(
            size: 40,
            colorIndex: sub.peerId.abs(),
            initials: name.isNotEmpty ? name[0].toUpperCase() : '?',
            avatarCorners: 999,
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
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.6,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            isCanceled ? 'canceled' : 'active',
            style: TextStyle(
              color: isCanceled ? const Color(0xFFF25555) : _kIncomingGreen,
              fontSize: 13.0,
              fontWeight: FontWeight.w500,
              fontFamily: widget.fontFamily,
            ),
          ),
        ],
      ),
    );
  }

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
              color: _kStarsGold.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: SolarIcon(icon, size: 24, color: _kStarsGold),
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

class _PillActionButton extends StatelessWidget {
  const _PillActionButton({
    required this.label,
    required this.color,
    required this.leading,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final Color color;
  final Widget leading;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              leading,
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StarsTransactionRow extends StatefulWidget {
  const _StarsTransactionRow({
    required this.store,
    required this.palette,
    required this.config,
    required this.tx,
    required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final StarsTransactionItem tx;
  final String? fontFamily;

  @override
  State<_StarsTransactionRow> createState() => _StarsTransactionRowState();
}

class _StarsTransactionRowState extends State<_StarsTransactionRow> {
  @override
  void initState() {
    super.initState();
    if (widget.tx.giftStickerDocId != 0) {
      widget.store.ensureDocThumbById(widget.tx.giftStickerDocId);
    }
  }

  @override
  void didUpdateWidget(covariant _StarsTransactionRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tx.giftStickerDocId != 0 &&
        (oldWidget.store != widget.store ||
            oldWidget.tx.giftStickerDocId != widget.tx.giftStickerDocId)) {
      widget.store.ensureDocThumbById(widget.tx.giftStickerDocId);
    }
  }

  String _resolvedTitle(StarsTransactionItem tx) {
    if (tx.peerTitle.trim().isNotEmpty) {
      return tx.peerTitle.trim();
    }
    final raw = tx.title.trim();
    if (raw.isNotEmpty && raw != 'Transaction') {
      return raw;
    }
    return switch (tx.txKind) {
      'gift' || 'stargift' => tx.incoming ? 'Received Gift' : 'Sent Gift',
      'gift_resale' => 'Gift Resale',
      'gift_offer' => 'Gift Offer',
      'gift_upgraded' => 'Collectible Upgrade',
      'reaction' => 'Star Reaction',
      'paid_messages' => 'Paid Messages',
      'subscription' => 'Subscription',
      'topup' => 'Top Up',
      _ => raw.isNotEmpty ? raw : 'Stars Activity',
    };
  }

  String _resolvedSubtitle(StarsTransactionItem tx, String title) {
    if (tx.uniqueGiftTitle.trim().isNotEmpty) {
      final numPart = tx.uniqueGiftNumber > 0 ? ' #${tx.uniqueGiftNumber}' : '';
      return '${tx.uniqueGiftTitle.trim()}$numPart';
    }
    if (tx.description.trim().isNotEmpty) {
      return tx.description.trim();
    }
    final peerLabel = switch (tx.peerType) {
      'fragment' => tx.incoming ? 'Fragment Deposit' : 'Fragment',
      'premium_bot' => 'Telegram Stars',
      'app_store' => 'App Store',
      'play_market' => 'Play Market',
      'ads' => 'Telegram Ads',
      'api' => 'Bot API',
      _ => '',
    };
    if (peerLabel.isNotEmpty) {
      return peerLabel;
    }
    return switch (tx.txKind) {
      'reaction' => 'Star Reaction',
      'gift' || 'stargift' => tx.peerId == 0 ? 'Unknown User' : 'Gift',
      'paid_messages' =>
        '${tx.paidMessagesCount} Paid Message${tx.paidMessagesCount == 1 ? '' : 's'}',
      'subscription' => 'Subscription',
      'topup' => 'Top Up',
      'gift_resale' => 'Gift Resale',
      'gift_offer' => 'Gift Offer',
      'gift_upgraded' => 'Upgraded Gift',
      _ => tx.title.trim().isNotEmpty && tx.title.trim() != title
          ? tx.title.trim()
          : 'Telegram Stars',
    };
  }

  String _amountText(StarsTransactionItem tx) {
    if (tx.isTon) {
      return _formatTonNano(tx.incoming ? tx.amountNano.abs() : -tx.amountNano.abs());
    }
    final sign = tx.incoming ? '+' : '-';
    if (tx.amountNano != 0) {
      final parts = _splitStarsBalance(tx.amount.abs(), tx.amountNano.abs());
      return parts.frac.isEmpty
          ? '$sign${parts.whole}'
          : '$sign${parts.whole}${parts.frac}';
    }
    return '$sign${_formatGroupedInt(tx.amount.abs())}';
  }

  Widget _buildLeading(StarsTransactionItem tx, String title) {
    if (tx.giftStickerDocId != 0) {
      return ValueListenableBuilder<int>(
        valueListenable: widget.store.docThumbByIdNotifier(tx.giftStickerDocId),
        builder: (context, _, __) {
          final thumb = widget.store.docThumbById(tx.giftStickerDocId);
          return Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _kStarsGold.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            clipBehavior: Clip.antiAlias,
            child: thumb != null
                ? Image.memory(
                    thumb,
                    width: 40,
                    height: 40,
                    cacheWidth: 80,
                    cacheHeight: 80,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  )
                : const Center(
                    child: SolarIcon('gift', size: 20, color: _kStarsGold),
                  ),
          );
        },
      );
    }
    if (tx.peerId != 0) {
      return PeerAvatar(
        size: 40,
        colorIndex: tx.peerId.abs(),
        initials: title.isNotEmpty ? title.characters.first.toUpperCase() : '?',
        avatarCorners: 999,
        store: widget.store,
        peerId: tx.peerId,
        hasAvatar: true,
      );
    }
    if (tx.peerType == 'fragment') {
      return Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: Color(0xFF101318),
          shape: BoxShape.circle,
        ),
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CustomPaint(painter: _FragmentLogoPainter()),
          ),
        ),
      );
    }
    final (bg, icon) = switch (tx.peerType) {
      'premium_bot' => (const Color(0xFF8B5CF6), 'settings_premium'),
      'app_store' => (const Color(0xFF2EA6FF), 'settings_stars'),
      'play_market' => (const Color(0xFF34C759), 'settings_stars'),
      'ads' => (const Color(0xFFF59E0B), 'channel'),
      'api' => (const Color(0xFF6366F1), 'code'),
      _ => (
          tx.incoming ? _kIncomingGreen : _kStarsGold,
          tx.txKind == 'gift' || tx.txKind == 'stargift' ? 'gift' : 'star',
        ),
    };
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: SolarIcon(icon, size: 20, color: Colors.white),
      ),
    );
  }

  void _openDetail(
    String title,
    String subtitle,
    String amountStr,
    Color amountColor,
    String dateStr,
  ) {
    final p = widget.palette;
    final cfg = widget.config;
    final tx = widget.tx;
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: p,
        config: cfg,
        title: 'Transaction Details',
        fontFamily: widget.fontFamily,
        width: 400,
        maxHeight: 520,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(child: _buildLeading(tx, title)),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 17.0,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    amountStr,
                    style: TextStyle(
                      color: amountColor,
                      fontSize: 20.0,
                      fontWeight: FontWeight.w700,
                      fontFamily: widget.fontFamily,
                    ),
                  ),
                  if (!tx.isTon) ...<Widget>[
                    const SizedBox(width: 5),
                    const SolarIcon('star', size: 17, color: _kStarsGold),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              ExteraSectionCard(
                palette: p,
                radius: 16,
                margin: EdgeInsets.zero,
                dividerIndent: 14,
                children: <Widget>[
                  _RevenueKpiRow(
                    palette: p,
                    label: 'Details',
                    value: subtitle,
                    fontFamily: widget.fontFamily,
                  ),
                  if (dateStr.isNotEmpty)
                    _RevenueKpiRow(
                      palette: p,
                      label: 'Date',
                      value: dateStr,
                      fontFamily: widget.fontFamily,
                    ),
                  _RevenueKpiRow(
                    palette: p,
                    label: 'Status',
                    value: tx.failed
                        ? 'Failed'
                        : (tx.refunded
                            ? 'Refunded'
                            : (tx.pending ? 'Pending' : 'Completed')),
                    valueColor: tx.failed
                        ? p.danger
                        : (tx.pending ? _kStarsGold : _kIncomingGreen),
                    fontFamily: widget.fontFamily,
                  ),
                  if (tx.id.isNotEmpty)
                    _InteractiveCardRow(
                      palette: p,
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: tx.id));
                        widget.store.showToast('Transaction ID copied');
                      },
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: <Widget>[
                          Text(
                            'ID',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.0,
                              fontFamily: widget.fontFamily,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              tx.id,
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 12.2,
                                fontFamily: widget.fontFamily,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SolarIcon('copy', size: 14, color: p.textSecondary),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: widget.fontFamily,
                label: 'Done',
                onTap: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final tx = widget.tx;
    final title = _resolvedTitle(tx);
    final subtitle = _resolvedSubtitle(tx, title);
    final dateStr = _formatTxTimestamp(tx.date);
    final amountStr = _amountText(tx);
    final amountColor = tx.incoming && !tx.failed
        ? _kIncomingGreen
        : const Color(0xFFF25555);
    final statusSuffix = <String>[
      if (tx.pending) 'Pending',
      if (tx.refunded) 'Refunded',
      if (tx.failed) 'Failed',
    ].join(' · ');
    final line2 = statusSuffix.isNotEmpty
        ? (dateStr.isNotEmpty ? '$dateStr · $statusSuffix' : statusSuffix)
        : dateStr;

    return _InteractiveCardRow(
      palette: p,
      onTap: () => _openDetail(title, subtitle, amountStr, amountColor, dateStr),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          _buildLeading(tx, title),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.6,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.6,
                    height: 1.22,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                if (line2.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 1.5),
                  Text(
                    line2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tx.failed ? p.danger : p.textMuted,
                      fontSize: 12.0,
                      height: 1.2,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                amountStr,
                style: TextStyle(
                  color: amountColor,
                  fontSize: 14.6,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (!tx.isTon) ...<Widget>[
                const SizedBox(width: 4),
                const SolarIcon('star', size: 14, color: _kStarsGold),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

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

class _PremiumFeatureDetailDialog extends StatefulWidget {
  const _PremiumFeatureDetailDialog({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.features,
    required this.initialIndex,
    required this.isPremium,
    required this.subscribeLabel,
    required this.comparisonTable,
    required this.onSubscribe,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final List<_PremiumFeatureSpec> features;
  final int initialIndex;
  final bool isPremium;
  final String subscribeLabel;
  final Widget comparisonTable;
  final VoidCallback onSubscribe;

  @override
  State<_PremiumFeatureDetailDialog> createState() =>
      _PremiumFeatureDetailDialogState();
}

class _PremiumFeatureDetailDialogState
    extends State<_PremiumFeatureDetailDialog> {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.features.length - 1);
  }

  void _step(int delta) {
    final len = widget.features.length;
    if (len <= 1) {
      return;
    }
    setState(() {
      _index = (_index + delta + len) % len;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final feat = widget.features[_index];
    final badgeColor = _spectrumColor(_index, widget.features.length);
    final switchDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 180),
    );

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: feat.title,
      fontFamily: widget.fontFamily,
      width: 428,
      maxHeight: 590,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: AnimatedSwitcher(
                duration: switchDuration,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: Column(
                  key: ValueKey<int>(_index),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Center(
                      child: Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              Color.lerp(badgeColor, Colors.white, 0.16) ??
                                  badgeColor,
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
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                )
                              : SolarIcon(
                                  feat.icon!,
                                  size: 28,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      feat.detail,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.5,
                        height: 1.4,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (feat.title == 'Doubled Limits') ...<Widget>[
                      const SizedBox(height: 14),
                      widget.comparisonTable,
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraSpringTap(
                        pressScale: 0.95,
                        onTap: () => _step(-1),
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: p.settingsCard,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: p.divider.withValues(alpha: 0.45),
                              width: 0.75,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              SolarIcon(
                                'chevron_left',
                                size: 16,
                                color: p.iconPrimary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Previous',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w500,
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
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        '${_index + 1} / ${widget.features.length}',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                          fontFamily: widget.fontFamily,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: ExteraSpringTap(
                        pressScale: 0.95,
                        onTap: () => _step(1),
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: p.settingsCard,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: p.divider.withValues(alpha: 0.45),
                              width: 0.75,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(
                                'Next',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const SizedBox(width: 4),
                              SolarIcon(
                                'chevron_right',
                                size: 16,
                                color: p.iconPrimary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (!widget.isPremium)
                  ExteraSpringTap(
                    pressScale: 0.97,
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onSubscribe();
                    },
                    child: Container(
                      height: 44,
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
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const SolarIcon(
                            'settings_premium',
                            size: 17,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            widget.subscribeLabel,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14.0,
                              fontWeight: FontWeight.w700,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Done',
                    onTap: () => Navigator.of(context).pop(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
