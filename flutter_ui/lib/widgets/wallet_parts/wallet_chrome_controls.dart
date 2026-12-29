part of '../wallet_modal.dart';

class _GlassCircleButton extends StatefulWidget {
  const _GlassCircleButton({
    required this.palette,
    required this.size,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final ExteraPalette palette;
  final double size;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_GlassCircleButton> createState() => _GlassCircleButtonState();
}

class _GlassCircleButtonState extends State<_GlassCircleButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = p.isDark
        ? Colors.white.withValues(alpha: _hovered ? 0.14 : 0.08)
        : Colors.black.withValues(alpha: _hovered ? 0.09 : 0.055);
    final rim = p.isDark
        ? Colors.white.withValues(alpha: 0.11)
        : Colors.black.withValues(alpha: 0.06);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: Border.all(color: rim, width: 0.8),
            ),
            alignment: Alignment.center,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _MergedHeaderCapsule extends StatefulWidget {
  const _MergedHeaderCapsule({
    required this.palette,
    required this.hasPendingBadge,
    required this.onQrTap,
    required this.onMoreTap,
  });

  final ExteraPalette palette;
  final bool hasPendingBadge;
  final VoidCallback onQrTap;
  final VoidCallback onMoreTap;

  @override
  State<_MergedHeaderCapsule> createState() => _MergedHeaderCapsuleState();
}

class _MergedHeaderCapsuleState extends State<_MergedHeaderCapsule> {
  bool _hoverLeft = false;
  bool _hoverRight = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = p.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.055);
    final rim = p.isDark
        ? Colors.white.withValues(alpha: 0.11)
        : Colors.black.withValues(alpha: 0.06);

    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: rim, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hoverLeft = true),
            onExit: (_) => setState(() => _hoverLeft = false),
            child: Tooltip(
              message: 'Receive QR',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onQrTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: 42,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _hoverLeft
                        ? (p.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.05))
                        : Colors.transparent,
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(20),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: CustomPaint(
                    size: const Size(19, 19),
                    painter: _ScanViewfinderPainter(p.textPrimary),
                  ),
                ),
              ),
            ),
          ),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hoverRight = true),
            onExit: (_) => setState(() => _hoverRight = false),
            child: Tooltip(
              message: 'Wallet Menu',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onMoreTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _hoverRight
                        ? (p.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.05))
                        : Colors.transparent,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(20),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: <Widget>[
                      CustomPaint(
                        size: const Size(16, 16),
                        painter: _ThreeDotsPainter(p.textPrimary),
                      ),
                      if (widget.hasPendingBadge)
                        Positioned(
                          right: -3,
                          top: -3,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: _kActionBlue,
                              shape: BoxShape.circle,
                            ),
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
  }
}

class _ScanViewfinderPainter extends CustomPainter {
  const _ScanViewfinderPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.85
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    const pad = 1.6;
    const arm = 4.6;
    const r = 3.0;

    // Top-left bracket
    canvas.drawPath(
      Path()
        ..moveTo(pad, pad + arm)
        ..lineTo(pad, pad + r)
        ..quadraticBezierTo(pad, pad, pad + r, pad)
        ..lineTo(pad + arm, pad),
      stroke,
    );
    // Top-right bracket
    canvas.drawPath(
      Path()
        ..moveTo(w - pad - arm, pad)
        ..lineTo(w - pad - r, pad)
        ..quadraticBezierTo(w - pad, pad, w - pad, pad + r)
        ..lineTo(w - pad, pad + arm),
      stroke,
    );
    // Bottom-left bracket
    canvas.drawPath(
      Path()
        ..moveTo(pad, h - pad - arm)
        ..lineTo(pad, h - pad - r)
        ..quadraticBezierTo(pad, h - pad, pad + r, h - pad)
        ..lineTo(pad + arm, h - pad),
      stroke,
    );
    // Bottom-right bracket
    canvas.drawPath(
      Path()
        ..moveTo(w - pad - arm, h - pad)
        ..lineTo(w - pad - r, h - pad)
        ..quadraticBezierTo(w - pad, h - pad, w - pad, h - pad - r)
        ..lineTo(w - pad, h - pad - arm),
      stroke,
    );
    // Center horizontal scan bar
    canvas.drawLine(
      Offset(w * 0.27, h * 0.50),
      Offset(w * 0.73, h * 0.50),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _ScanViewfinderPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ThreeDotsPainter extends CustomPainter {
  const _ThreeDotsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final cx = size.width * 0.5;
    final r = 1.65;
    canvas.drawCircle(Offset(cx, size.height * 0.22), r, paint);
    canvas.drawCircle(Offset(cx, size.height * 0.50), r, paint);
    canvas.drawCircle(Offset(cx, size.height * 0.78), r, paint);
  }

  @override
  bool shouldRepaint(covariant _ThreeDotsPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _MenuActionRow extends StatefulWidget {
  const _MenuActionRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.onTap,
    this.customIcon,
    this.accentDot = false,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final VoidCallback onTap;
  final Widget? customIcon;
  final bool accentDot;

  @override
  State<_MenuActionRow> createState() => _MenuActionRowState();
}

class _MenuActionRowState extends State<_MenuActionRow> {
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
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              widget.customIcon ??
                  SolarIcon(widget.icon, size: 16, color: p.iconPrimary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                  ),
                ),
              ),
              if (widget.accentDot)
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: _kActionBlue,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Action Row, Staking Banner, Secondary Pill Strip
// =============================================================================

class _SolidBluePillButton extends StatefulWidget {
  const _SolidBluePillButton({
    required this.label,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_SolidBluePillButton> createState() => _SolidBluePillButtonState();
}

class _SolidBluePillButtonState extends State<_SolidBluePillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return ExteraSpringTap(
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        height: 46,
        decoration: BoxDecoration(
          color: _hovered ? const Color(0xFF339CF7) : _kActionBlue,
          borderRadius: BorderRadius.circular(23),
        ),
        alignment: Alignment.center,
        child: Text(
          widget.label,
          style: TextStyle(
            color: Colors.white,
            fontSize: 15.0,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
            fontFamily: widget.fontFamily,
          ),
        ),
      ),
    );
  }
}

class _StakingBannerCard extends StatefulWidget {
  const _StakingBannerCard({
    required this.palette,
    required this.fontFamily,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  State<_StakingBannerCard> createState() => _StakingBannerCardState();
}

class _StakingBannerCardState extends State<_StakingBannerCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.985,
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
          decoration: BoxDecoration(
            color: _hovered
                ? Color.lerp(
                    p.settingsCard,
                    p.isDark ? Colors.white : Colors.black,
                    p.isDark ? 0.045 : 0.04,
                  )
                : p.settingsCard,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: _kStakingGreen,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: CustomPaint(
                  size: const Size(20, 20),
                  painter: _StakingGrowthPainter(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 15.0,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.0,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SolarIcon('chevron_right', size: 16, color: p.iconSecondary),
            ],
          ),
        ),
    );
  }
}

class _StakingGrowthPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strokePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // 3 ascending rounded bars floating above the diagonal trend arrow (p_money.png).
    canvas.drawLine(
      Offset(w * 0.12, h * 0.42),
      Offset(w * 0.12, h * 0.67),
      strokePaint,
    );
    canvas.drawLine(
      Offset(w * 0.32, h * 0.27),
      Offset(w * 0.32, h * 0.48),
      strokePaint,
    );
    canvas.drawLine(
      Offset(w * 0.52, h * 0.12),
      Offset(w * 0.52, h * 0.48),
      strokePaint,
    );

    final trendPath = Path()
      ..moveTo(w * 0.13, h * 0.88)
      ..lineTo(w * 0.35, h * 0.69)
      ..lineTo(w * 0.51, h * 0.82)
      ..lineTo(w * 0.87, h * 0.46);
    canvas.drawPath(trendPath, strokePaint);

    final headPath = Path()
      ..moveTo(w * 0.70, h * 0.46)
      ..lineTo(w * 0.87, h * 0.46)
      ..lineTo(w * 0.87, h * 0.63);
    canvas.drawPath(headPath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
