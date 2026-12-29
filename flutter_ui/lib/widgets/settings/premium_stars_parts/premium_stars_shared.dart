part of '../premium_stars_pages.dart';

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
        ? const Color(0xFF000000)
        : (isGold
            ? Color.lerp(p.settingsCanvas, const Color(0xFFFFF4D6), 0.65)!
            : Color.lerp(p.settingsCanvas, const Color(0xFFEDE8FF), 0.60)!);

    return ClipRect(
      child: SizedBox(
        height: 342,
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
              padding: const EdgeInsets.fromLTRB(26, 14, 26, 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  SizedBox(
                    width: double.infinity,
                    height: 220,
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: <double>[0.0, 0.82, 1.0],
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
                            size: 148,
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
