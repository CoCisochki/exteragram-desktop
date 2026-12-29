part of '../wallet_modal.dart';

class _RollingTonBalanceText extends StatelessWidget {
  const _RollingTonBalanceText({
    required this.value,
    required this.style,
    this.animate = true,
  });

  final String value;
  final TextStyle style;
  final bool animate;

  static bool _isDigit(String ch) {
    if (ch.length != 1) return false;
    final code = ch.codeUnitAt(0);
    return code >= 48 && code <= 57;
  }

  @override
  Widget build(BuildContext context) {
    if (!animate || !ExteraMotion.animationsEnabled(context)) {
      return Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }

    final dotIdx = value.indexOf('.');
    final intPart = dotIdx >= 0 ? value.substring(0, dotIdx) : value;
    final fracPart = dotIdx >= 0 ? value.substring(dotIdx + 1) : '';
    final slotHeight = (style.fontSize ?? 30.0) * (style.height ?? 1.05);

    final children = <Widget>[];
    for (var i = 0; i < intPart.length; i++) {
      final ch = intPart[i];
      final place = intPart.length - 1 - i;
      if (_isDigit(ch)) {
        children.add(
          _RollingDigitChar(
            key: ValueKey<String>('int_$place'),
            digit: ch,
            height: slotHeight,
            style: style,
            staggerIndex: i,
          ),
        );
      } else {
        children.add(
          Text(
            ch,
            key: ValueKey<String>('sym_i_$i'),
            style: style,
          ),
        );
      }
    }
    if (dotIdx >= 0) {
      children.add(
        Text(
          '.',
          key: const ValueKey<String>('dot'),
          style: style,
        ),
      );
      for (var j = 0; j < fracPart.length; j++) {
        final ch = fracPart[j];
        if (_isDigit(ch)) {
          children.add(
            _RollingDigitChar(
              key: ValueKey<String>('frac_$j'),
              digit: ch,
              height: slotHeight,
              style: style,
              staggerIndex: intPart.length + j,
            ),
          );
        } else {
          children.add(
            Text(
              ch,
              key: ValueKey<String>('sym_f_$j'),
              style: style,
            ),
          );
        }
      }
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: children,
      ),
    );
  }
}

class _RollingDigitChar extends StatefulWidget {
  const _RollingDigitChar({
    super.key,
    required this.digit,
    required this.height,
    required this.style,
    this.staggerIndex = 0,
  });

  final String digit;
  final double height;
  final TextStyle style;
  final int staggerIndex;

  @override
  State<_RollingDigitChar> createState() => _RollingDigitCharState();
}

class _RollingDigitCharState extends State<_RollingDigitChar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Timer? _staggerTimer;
  String? _prevDigit;
  late String _currDigit;
  bool _rollUp = true;

  @override
  void initState() {
    super.initState();
    _currDigit = widget.digit;
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant _RollingDigitChar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.digit == _currDigit) {
      return;
    }
    _staggerTimer?.cancel();
    _prevDigit = _currDigit;
    _currDigit = widget.digit;
    final prevVal = int.tryParse(_prevDigit ?? '');
    final nextVal = int.tryParse(_currDigit);
    _rollUp = (prevVal != null && nextVal != null) ? nextVal >= prevVal : true;
    final delayMs = (widget.staggerIndex * 24).clamp(0, 120);
    if (delayMs == 0) {
      _ctrl.forward(from: 0.0);
    } else {
      _ctrl.value = 0.0;
      _staggerTimer = Timer(Duration(milliseconds: delayMs), () {
        if (mounted) {
          _ctrl.forward(from: 0.0);
        }
      });
    }
  }

  @override
  void dispose() {
    _staggerTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prev = _prevDigit;
    if (prev == null) {
      return Text(_currDigit, style: widget.style);
    }
    return ClipRect(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_ctrl.value).clamp(0.0, 1.0);
          if (t >= 0.999) {
            return Text(_currDigit, style: widget.style);
          }
          final dir = _rollUp ? 1.0 : -1.0;
          final h = widget.height * 0.72;
          return Stack(
            alignment: Alignment.center,
            children: <Widget>[
              // Stationary transparent anchor preserves width and text baseline during roll.
              Text(
                _currDigit,
                style: widget.style.copyWith(color: Colors.transparent),
              ),
              Positioned.fill(
                child: Center(
                  child: Opacity(
                    opacity: (1.0 - t).clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0.0, -dir * h * t),
                      child: Text(prev, style: widget.style),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Center(
                  child: Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0.0, dir * h * (1.0 - t)),
                      child: Text(_currDigit, style: widget.style),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AnimatedTonDiamond extends StatefulWidget {
  const _AnimatedTonDiamond({
    required this.size,
    required this.pulseTick,
    this.animate = true,
  });

  final double size;
  final int pulseTick;
  final bool animate;

  @override
  State<_AnimatedTonDiamond> createState() => _AnimatedTonDiamondState();
}

class _AnimatedTonDiamondState extends State<_AnimatedTonDiamond>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
    if (widget.animate) {
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedTonDiamond oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && widget.pulseTick != oldWidget.pulseTick) {
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.animate) {
      return _TonDiamondIcon(size: widget.size);
    }
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final raw = _ctrl.value;
        final t = Curves.easeOutCubic.transform(raw).clamp(0.0, 1.0);
        final wave = math.sin(math.pi * t);
        final scale = 1.0 + 0.14 * wave;
        final liftY = -2.8 * wave;
        final haloAlpha = _ctrl.isAnimating ? (0.34 * (1.0 - t)) : 0.0;
        final haloScale = 0.85 + 0.65 * t;

        return SizedBox(
          width: widget.size,
          height: widget.size * 0.92,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: <Widget>[
              if (haloAlpha > 0.002)
                Transform.scale(
                  scale: haloScale,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: <Color>[
                          Colors.white.withValues(alpha: haloAlpha),
                          const Color(0xFF7FD0FF).withValues(
                            alpha: haloAlpha * 0.55,
                          ),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(0.0, liftY),
                child: Transform.scale(
                  scale: scale,
                  child: ShaderMask(
                    blendMode: BlendMode.srcATop,
                    shaderCallback: (bounds) {
                      if (!_ctrl.isAnimating) {
                        return const LinearGradient(
                          colors: <Color>[
                            Colors.transparent,
                            Colors.transparent,
                          ],
                        ).createShader(bounds);
                      }
                      final sweep = -1.2 + t * 2.4;
                      return LinearGradient(
                        begin: Alignment(sweep - 0.55, -0.8),
                        end: Alignment(sweep + 0.55, 0.8),
                        colors: <Color>[
                          Colors.transparent,
                          Colors.white.withValues(alpha: 0.42 * wave),
                          Colors.transparent,
                        ],
                        stops: const <double>[0.0, 0.5, 1.0],
                      ).createShader(bounds);
                    },
                    child: _TonDiamondIcon(size: widget.size),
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

class _CardSpecularRimPainter extends CustomPainter {
  const _CardSpecularRimPainter({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.6),
      Radius.circular(radius - 0.5),
    );
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Colors.white.withValues(alpha: 0.42),
          Colors.white.withValues(alpha: 0.08),
          Colors.black.withValues(alpha: 0.14),
        ],
        stops: const <double>[0.0, 0.34, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _CardSpecularRimPainter oldDelegate) =>
      oldDelegate.radius != radius;
}

class _BankCardSunburstPainter extends CustomPainter {
  const _BankCardSunburstPainter({this.customTint});

  final Color? customTint;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = Offset(size.width * 0.48, size.height * 0.47);
    final leftColor = customTint != null
        ? Color.lerp(const Color(0xFF0656C8), customTint, 0.32)!
        : const Color(0xFF0656C8);
    final midColor = customTint != null
        ? Color.lerp(const Color(0xFF1A8DF9), customTint, 0.22)!
        : const Color(0xFF1A8DF9);
    final rightColor = customTint != null
        ? Color.lerp(const Color(0xFF0A6AE8), customTint, 0.32)!
        : const Color(0xFF0A6AE8);

    // Primary metallic royal-blue base gradient
    final basePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: <Color>[leftColor, midColor, rightColor],
        stops: const <double>[0.0, 0.50, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, basePaint);

    // Fine radial sunburst rays fanning from card center
    final maxR = math.sqrt(size.width * size.width + size.height * size.height);
    const rayCount = 72;
    final rayPaint = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < rayCount; i++) {
      final angle = (i / rayCount) * math.pi * 2.0;
      final strength = (math.sin(angle * 3.0 + 0.6) * 0.5 + 0.5);
      final isLight = i.isEven;
      rayPaint
        ..strokeWidth = isLight ? 1.1 : 0.8
        ..color = (isLight ? Colors.white : const Color(0xFF023180))
            .withValues(alpha: isLight ? (0.02 + 0.045 * strength) : 0.032);
      canvas.drawLine(
        center,
        Offset(
          center.dx + math.cos(angle) * maxR,
          center.dy + math.sin(angle) * maxR,
        ),
        rayPaint,
      );
    }

    // Subtle concentric brushed metallic sheen rings
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;
    for (var r = 18.0; r < maxR * 0.55; r += 9.5) {
      ringPaint.color = Colors.white.withValues(alpha: 0.022);
      canvas.drawCircle(center, r, ringPaint);
    }

    // Brushed metallic sweep sheen
    final sweepPaint = Paint()
      ..shader = SweepGradient(
        center: const Alignment(-0.04, -0.06),
        colors: <Color>[
          Colors.white.withValues(alpha: 0.00),
          Colors.white.withValues(alpha: 0.16),
          Colors.black.withValues(alpha: 0.10),
          Colors.white.withValues(alpha: 0.00),
          Colors.white.withValues(alpha: 0.14),
          Colors.black.withValues(alpha: 0.09),
          Colors.white.withValues(alpha: 0.00),
        ],
        stops: const <double>[0.0, 0.16, 0.32, 0.50, 0.68, 0.84, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, sweepPaint);

    // Soft radial center gleam
    final radialPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.04, -0.06),
        radius: 0.80,
        colors: <Color>[
          const Color(0xFF47B6FF).withValues(alpha: 0.42),
          const Color(0xFF1784F2).withValues(alpha: 0.10),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.52, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, radialPaint);

    // Subtle top glossy highlight band
    final topGloss = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Colors.white.withValues(alpha: 0.16),
          Colors.white.withValues(alpha: 0.00),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.28));
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * 0.28),
      topGloss,
    );

    // Crisp 4-point sparkles
    _drawSparkle(canvas, Offset(size.width * 0.77, size.height * 0.29), 4.6, 0.52);
    _drawSparkle(canvas, Offset(size.width * 0.79, size.height * 0.66), 4.8, 0.46);
    _drawSparkle(canvas, Offset(size.width * 0.35, size.height * 0.44), 3.6, 0.38);
    _drawSparkle(canvas, Offset(size.width * 0.22, size.height * 0.66), 4.6, 0.44);
    _drawSparkle(canvas, Offset(size.width * 0.10, size.height * 0.90), 4.4, 0.32);
    _drawSparkle(canvas, Offset(size.width * 0.84, size.height * 0.89), 4.0, 0.32);
  }

  void _drawSparkle(Canvas canvas, Offset center, double radius, double alpha) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: alpha)
      ..style = PaintingStyle.fill;
    final inner = radius * 0.26;
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(
          center.dx + inner, center.dy - inner, center.dx + radius, center.dy)
      ..quadraticBezierTo(
          center.dx + inner, center.dy + inner, center.dx, center.dy + radius)
      ..quadraticBezierTo(
          center.dx - inner, center.dy + inner, center.dx - radius, center.dy)
      ..quadraticBezierTo(
          center.dx - inner, center.dy - inner, center.dx, center.dy - radius)
      ..close();
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _BankCardSunburstPainter oldDelegate) {
    return oldDelegate.customTint != customTint;
  }
}

class _SilverEmvChipButton extends StatefulWidget {
  const _SilverEmvChipButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_SilverEmvChipButton> createState() => _SilverEmvChipButtonState();
}

class _SilverEmvChipButtonState extends State<_SilverEmvChipButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: 'Receive TON (QR)',
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 110),
            scale: _hovered ? 1.04 : 1.0,
            child: Container(
              width: 48,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    Color(0xFFF3F6FA),
                    Color(0xFFD6DEE8),
                    Color(0xFFE9EFF6),
                    Color(0xFFBAC5D3),
                  ],
                  stops: <double>[0.0, 0.36, 0.68, 1.0],
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: CustomPaint(
                size: const Size(20, 20),
                painter: _EmvQrGlyphPainter(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmvQrGlyphPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = const Color(0xFF475569)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = const Color(0xFF475569)
      ..style = PaintingStyle.fill;

    final box = size.width * 0.34;
    final r = const Radius.circular(2.0);
    // Top-left, top-right, bottom-left finder squares
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(2, 2, box, box), r),
      stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width - box - 2, 2, box, box),
        r,
      ),
      stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2, size.height - box - 2, box, box),
        r,
      ),
      stroke,
    );
    // Bottom-right mini pattern
    final x0 = size.width - box - 2;
    final y0 = size.height - box - 2;
    final dot = box * 0.36;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x0, y0, dot, dot), const Radius.circular(1)),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x0 + box - dot, y0, dot, dot),
        const Radius.circular(1),
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x0, y0 + box - dot, dot, dot),
        const Radius.circular(1),
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x0 + box - dot, y0 + box - dot, dot, dot),
        const Radius.circular(1),
      ),
      fill,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TonDiamondIcon extends StatelessWidget {
  const _TonDiamondIcon({
    required this.size,
    this.color,
  });

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size * 0.92),
      painter: _TonDiamondPainter(solidTint: color),
    );
  }
}

class _TonDiamondPainter extends CustomPainter {
  const _TonDiamondPainter({this.solidTint});

  final Color? solidTint;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final topLeft = Offset(w * 0.22, h * 0.04);
    final topRight = Offset(w * 0.78, h * 0.04);
    final midLeft = Offset(0, h * 0.36);
    final midInnerLeft = Offset(w * 0.30, h * 0.36);
    final midInnerRight = Offset(w * 0.70, h * 0.36);
    final midRight = Offset(w, h * 0.36);
    final bottom = Offset(w * 0.50, h * 0.98);

    final base = solidTint;
    final cTopLeft = base != null
        ? Color.lerp(base, Colors.white, 0.35)!
        : const Color(0xFFEAF6FF);
    final cTopCenter = base != null
        ? Color.lerp(base, Colors.white, 0.55)!
        : const Color(0xFFFFFFFF);
    final cTopRight = base != null
        ? Color.lerp(base, Colors.white, 0.20)!
        : const Color(0xFFCDE9FF);
    final cBotLeft = base ?? const Color(0xFF9DD3FF);
    final cBotCenter = base != null
        ? Color.lerp(base, Colors.white, 0.12)!
        : const Color(0xFFBBE3FF);
    final cBotRight = base != null
        ? Color.lerp(base, const Color(0xFF0A4DA8), 0.22)!
        : const Color(0xFF7CB8EE);

    void drawPoly(List<Offset> pts, Color color) {
      final path = Path()..moveTo(pts[0].dx, pts[0].dy);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = color);
    }

    drawPoly([topLeft, midInnerLeft, midLeft], cTopLeft);
    drawPoly([topLeft, topRight, midInnerRight, midInnerLeft], cTopCenter);
    drawPoly([topRight, midRight, midInnerRight], cTopRight);
    drawPoly([midLeft, midInnerLeft, bottom], cBotLeft);
    drawPoly([midInnerLeft, midInnerRight, bottom], cBotCenter);
    drawPoly([midInnerRight, midRight, bottom], cBotRight);
  }

  @override
  bool shouldRepaint(covariant _TonDiamondPainter oldDelegate) {
    return oldDelegate.solidTint != solidTint;
  }
}
