part of '../business_security_extra_pages.dart';

class _BusinessHeroSection extends StatelessWidget {
  const _BusinessHeroSection({
    required this.palette,
    required this.fontFamily,
    required this.animate,
    required this.isPremium,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final bool animate;
  final bool isPremium;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final topBg = p.isDark
        ? const Color(0xFF070713)
        : Color.lerp(p.settingsCanvas, const Color(0xFFEDE8FF), 0.55)!;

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
                    Color.lerp(topBg, p.settingsCanvas, 0.55)!,
                    p.settingsCanvas,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 12),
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
                        mode: StarParticleMode.dollar,
                        animationsEnabled: animate,
                        child: Center(
                          child: Premium3dHeroWidget(
                            kind: Premium3dKind.businessCoin,
                            size: 156,
                            animationsEnabled: animate,
                            isDark: p.isDark,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    'Telegram Business',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 23.0,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text.rich(
                    TextSpan(
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.5,
                        height: 1.35,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                      children: isPremium
                          ? const <InlineSpan>[
                              TextSpan(
                                text:
                                    'You have now unlocked Telegram Business features. These features are ',
                              ),
                              TextSpan(
                                text: 'temporarily included',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              TextSpan(
                                text: ' with your Premium Subscription.',
                              ),
                            ]
                          : const <InlineSpan>[
                              TextSpan(
                                text:
                                    'Upgrade your account with business features such as location, opening hours and quick replies.',
                              ),
                            ],
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatOpeningHoursSummary(BusinessStateData b) {
  final status = b.hoursOpenNow ? 'Open' : 'Closed';
  if (b.hoursWeekly.isEmpty) {
    return b.hoursTimezoneId.isNotEmpty
        ? '$status · ${b.hoursTimezoneId}'
        : 'Show to your customers when you are open for business.';
  }
  const dayNames = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const daySec = 86400;
  String fmtMin(int totalMin) {
    final clamped = totalMin.clamp(0, 1439);
    final h = (clamped ~/ 60).toString().padLeft(2, '0');
    final m = (clamped % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  final dayRanges = List<String?>.filled(7, null);
  for (final iv in b.hoursWeekly) {
    final start = (iv['start'] as num?)?.toInt() ?? 0;
    final end = (iv['end'] as num?)?.toInt() ?? 0;
    if (end <= start) continue;
    for (var d = 0; d < 7; d++) {
      final ds = d * daySec;
      final de = (d + 1) * daySec;
      final ovS = math.max(start, ds);
      final ovE = math.min(end, de);
      if (ovE > ovS) {
        final sMin = (ovS - ds) ~/ 60;
        final eMin = (ovE - ds) ~/ 60;
        dayRanges[d] = (eMin >= 1440 && sMin == 0)
            ? '24 hours'
            : '${fmtMin(sMin)} – ${fmtMin(eMin >= 1440 ? 1439 : eMin)}';
      }
    }
  }

  final todayIdx = (DateTime.now().weekday - 1).clamp(0, 6);
  final todayRange = dayRanges[todayIdx];
  if (todayRange != null) {
    return '$status · $todayRange';
  }
  for (var step = 1; step <= 7; step++) {
    final idx = (todayIdx + step) % 7;
    final range = dayRanges[idx];
    if (range != null) {
      final openPart = range == '24 hours' ? '00:00' : range.split(' – ').first;
      return '$status · Opens ${dayNames[idx]} $openPart';
    }
  }
  return b.hoursTimezoneId.isNotEmpty
      ? '$status · ${b.hoursTimezoneId}'
      : status;
}

class _BusinessMenuRow extends StatefulWidget {
  const _BusinessMenuRow({
    required this.palette,
    required this.fontFamily,
    required this.color,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final Color color;
  final String icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  State<_BusinessMenuRow> createState() => _BusinessMenuRowState();
}

class _BusinessMenuRowState extends State<_BusinessMenuRow> {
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
                      Color.lerp(widget.color, Colors.white, 0.14) ??
                          widget.color,
                      widget.color,
                    ],
                  ),
                ),
                child: Center(
                  child: SolarIcon(
                    widget.icon,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        height: 1.24,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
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
              widget.trailing ??
                  SolarIcon(
                    'chevron_right',
                    size: 17,
                    color: p.textSecondary.withValues(alpha: 0.65),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
