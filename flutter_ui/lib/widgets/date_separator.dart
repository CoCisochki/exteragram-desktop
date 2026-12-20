import 'package:flutter/material.dart';

import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import 'glass_surface.dart';

class DateSeparator extends StatelessWidget {
  const DateSeparator({
    super.key,
    required this.unixSec,
    required this.palette,
    this.config,
  });

  final int unixSec;
  final ExteraPalette palette;
  final ExteraConfig? config;

  static const List<String> _fullMonths = <String>[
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

  String _formatDate(int seconds) {
    final dt = DateTime.fromMillisecondsSinceEpoch(seconds * 1000).toLocal();
    final now = DateTime.now();
    final todayUtc = DateTime.utc(now.year, now.month, now.day);
    final msgUtc = DateTime.utc(dt.year, dt.month, dt.day);
    final diffDays = todayUtc.difference(msgUtc).inDays;

    if (diffDays == 0) {
      return 'Today';
    }
    if (diffDays == 1) {
      return 'Yesterday';
    }
    final monthName = _fullMonths[dt.month - 1];
    if (dt.year == now.year) {
      return '$monthName ${dt.day}';
    }
    return '$monthName ${dt.day}, ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    if (unixSec <= 0) {
      return const SizedBox.shrink();
    }

    final surfaceStyle = config?.glassSurfaceStyle ?? GlassSurfaceStyle.frosted;
    final outlineStyle = config?.glassOutlineStyle ?? GlassOutlineStyle.glare;
    final fontFamily = config != null
        ? ExteraTypography.fontFamily(config!.fontMode)
        : ExteraTypography.systemFamily;
    final isSolid = surfaceStyle == GlassSurfaceStyle.solid;
    final radius = BorderRadius.circular(999);

    final pillBg = isSolid
        ? palette.serviceBg
        : palette.serviceBg.withValues(alpha: palette.isDark ? 0.78 : 0.84);

    final Widget pillContent = Container(
      height: 25,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.center,
      color: pillBg,
      child: Text(
        _formatDate(unixSec),
        maxLines: 1,
        style: TextStyle(
          color: palette.serviceText,
          fontSize: 12.2,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
          height: 1.0,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
      ),
    );

    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: palette.isDark
                      ? const Color(0x28000000)
                      : const Color(0x16000000),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: CustomPaint(
                foregroundPainter: GlassRimPainter(
                  borderRadius: radius,
                  outlineStyle: outlineStyle,
                  isDark: palette.isDark,
                  topWidth: 0.55,
                  bottomWidth: 0.5,
                ),
                child: IntrinsicWidth(child: pillContent),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
