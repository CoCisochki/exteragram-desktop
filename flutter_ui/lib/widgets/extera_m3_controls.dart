import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

/// Material 3 Expressive Switch matching `phone_08_appearance_1.png`:
/// - `50 x 30 dp` compact pill
/// - Unchecked dark hollow track with `1.6 px` muted outline (`#6E747E`) + clean solid round thumb
/// - Checked vibrant accent track (`#3390EC` / `palette.accent`) with crisp clean thumb
/// - Spring physics (`damping = 0.65, stiffness = 510`) + squash-stretch pill morph
/// - Legacy Telegram thin-track switch when `md3 == false`
class ExteraM3Switch extends StatefulWidget {
  const ExteraM3Switch({
    super.key,
    required this.palette,
    required this.value,
    this.md3 = true,
    this.drawIcon = false,
    this.transitionMode = TransitionMode.spring,
    this.onChanged,
  });

  final ExteraPalette palette;
  final bool value;
  final bool md3;
  final bool drawIcon;
  final TransitionMode transitionMode;
  final ValueChanged<bool>? onChanged;

  @override
  State<ExteraM3Switch> createState() => _ExteraM3SwitchState();
}

class _ExteraM3SwitchState extends State<ExteraM3Switch>
    with TickerProviderStateMixin {
  late final AnimationController _toggleCtrl;
  late final AnimationController _pressCtrl;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _toggleCtrl = AnimationController(
      vsync: this,
      value: widget.value ? 1.0 : 0.0,
      lowerBound: -0.25,
      upperBound: 1.25,
    );
    _pressCtrl = AnimationController(
      vsync: this,
      value: 0.0,
      duration: const Duration(milliseconds: 100),
    );
  }

  @override
  void didUpdateWidget(covariant ExteraM3Switch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _animateToggle(widget.value);
    }
  }

  void _animateToggle(bool target) {
    final end = target ? 1.0 : 0.0;
    if (widget.transitionMode == TransitionMode.spring) {
      final sim = SpringSimulation(
        const SpringPreset(
          id: 'switch_spring',
          stiffness: 510.0,
          dampingRatio: 0.65,
        ).toDescription(),
        _toggleCtrl.value,
        end,
        0.0,
      );
      _toggleCtrl.animateWith(sim);
    } else {
      _toggleCtrl.animateTo(
        end,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _toggleCtrl.dispose();
    _pressCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final switchBody = SizedBox(
      width: widget.md3 ? 50.0 : 40.0,
      height: widget.md3 ? 30.0 : 24.0,
      child: AnimatedBuilder(
        animation: Listenable.merge(<Listenable>[_toggleCtrl, _pressCtrl]),
        builder: (context, _) {
          return CustomPaint(
            painter: _ExteraSwitchPainter(
              palette: widget.palette,
              progress: _toggleCtrl.value,
              pressed: _pressCtrl.value,
              hovered: _hovered,
              md3: widget.md3,
              drawIcon: widget.drawIcon,
              checkedTarget: widget.value,
            ),
          );
        },
      ),
    );

    if (widget.onChanged == null) {
      return switchBody;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _pressCtrl.forward(),
        onTapUp: (_) => _pressCtrl.reverse(),
        onTapCancel: () => _pressCtrl.reverse(),
        onTap: () => widget.onChanged!(!widget.value),
        child: switchBody,
      ),
    );
  }
}

class _ExteraSwitchPainter extends CustomPainter {
  const _ExteraSwitchPainter({
    required this.palette,
    required this.progress,
    required this.pressed,
    required this.hovered,
    required this.md3,
    required this.drawIcon,
    required this.checkedTarget,
  });

  final ExteraPalette palette;
  final double progress;
  final double pressed;
  final bool hovered;
  final bool md3;
  final bool drawIcon;
  final bool checkedTarget;

  @override
  void paint(Canvas canvas, Size size) {
    final p01 = progress.clamp(0.0, 1.0);
    if (!md3) {
      _paintLegacy(canvas, size, p01);
      return;
    }

    const trackW = 50.0;
    const trackH = 30.0;
    final left = (size.width - trackW) * 0.5;
    final top = (size.height - trackH) * 0.5;
    final trackRect = Rect.fromLTWH(left, top, trackW, trackH);
    final trackRRect = RRect.fromRectAndRadius(
      trackRect,
      const Radius.circular(trackH * 0.5),
    );

    final isDark = palette.isDark;
    final uncheckedTrack = isDark
        ? Color.lerp(palette.settingsCard, Colors.white, 0.06)!
        : Color.lerp(palette.settingsCanvas, Colors.black, 0.04)!;
    final checkedTrack = isDark
        ? Color.lerp(palette.accent, const Color(0xFF3390EC), 0.35)!
        : palette.accent;
    final trackColor = Color.lerp(uncheckedTrack, checkedTrack, p01)!;

    final outlineColor = isDark
        ? const Color(0xFF6E747E)
        : palette.textSecondary.withValues(alpha: 0.65);
    final uncheckedThumb = isDark
        ? const Color(0xFF8E949E)
        : palette.textSecondary.withValues(alpha: 0.85);
    final checkedThumb = isDark
        ? Color.lerp(palette.settingsCard, Colors.black, 0.28)!
        : Colors.white;
    final thumbColor = Color.lerp(uncheckedThumb, checkedThumb, p01)!;

    // 1. Track fill
    canvas.drawRRect(trackRRect, Paint()..color = trackColor);

    // 2. Unchecked border outline (`1.6px`)
    if (p01 < 0.99) {
      const strokeW = 1.6;
      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..color = outlineColor.withValues(alpha: (1.0 - p01) * outlineColor.a);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          trackRect.deflate(strokeW * 0.5),
          const Radius.circular((trackH - strokeW) * 0.5),
        ),
        strokePaint,
      );
    }

    // 3. Thumb center X & squash-stretch pill morph
    const travelHalf = 10.0;
    final cx = size.width * 0.5 + (progress * 2.0 - 1.0) * travelHalf;
    final cy = size.height * 0.5;

    const baseUncheckedR = 7.5;
    const baseCheckedR = 10.5;
    const morphMidR = 9.5;
    const maxSpan = 4.2;

    final motionTime = math.acos(1.0 - 2.0 * p01) / math.pi;
    final morphTime = checkedTarget ? motionTime : (1.0 - motionTime);
    final morphSplit = checkedTarget ? 0.6 : 0.4;
    final fromR = checkedTarget ? baseUncheckedR : baseCheckedR;
    final toR = checkedTarget ? baseCheckedR : baseUncheckedR;

    double thumbR;
    double span;
    if (morphTime < morphSplit) {
      final t =
          Curves.easeInOut.transform((morphTime / morphSplit).clamp(0.0, 1.0));
      thumbR = uiLerp(fromR, morphMidR, t);
      span = uiLerp(0.0, maxSpan, t);
    } else {
      final t = Curves.easeInOut.transform(
        ((morphTime - morphSplit) / (1.0 - morphSplit)).clamp(0.0, 1.0),
      );
      thumbR = uiLerp(morphMidR, toR, t);
      span = uiLerp(maxSpan, 0.0, t);
    }

    if (pressed > 0.001) {
      thumbR = uiLerp(thumbR, 12.0, pressed);
      span *= (1.0 - pressed);
    } else if (hovered) {
      canvas.drawCircle(
        Offset(cx, cy),
        15.0,
        Paint()..color = palette.accent.withValues(alpha: 0.08),
      );
    }

    final thumbRect = Rect.fromLTRB(
      cx - span - thumbR,
      cy - thumbR,
      cx + span + thumbR,
      cy + thumbR,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(thumbRect, Radius.circular(thumbR)),
      Paint()..color = thumbColor,
    );

    // 4. Optional subtle checkmark only when checked (never an `×` glyph on OFF)
    if (drawIcon && p01 > 0.25) {
      final checkAlpha = ((p01 - 0.25) / 0.75).clamp(0.0, 1.0);
      const unit = 0.56;
      final iconPaint = Paint()
        ..color = trackColor.withValues(alpha: checkAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.1 * unit
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      Offset mapPt(double gx, double gy) =>
          Offset(cx + (gx - 12.0) * unit, cy + (gy - 12.0) * unit);

      final path = Path()
        ..moveTo(mapPt(5.5, 12.5).dx, mapPt(5.5, 12.5).dy)
        ..lineTo(mapPt(10.0, 16.8).dx, mapPt(10.0, 16.8).dy)
        ..lineTo(mapPt(18.6, 7.6).dx, mapPt(18.6, 7.6).dy);
      canvas.drawPath(path, iconPaint);
    }
  }

  void _paintLegacy(Canvas canvas, Size size, double p01) {
    final trackColor = Color.lerp(
      palette.textMuted.withValues(alpha: 0.34),
      palette.accent.withValues(alpha: 0.50),
      p01,
    )!;
    final thumbColor =
        Color.lerp(palette.elevatedBg, palette.accent, p01)!;
    const trackW = 32.0;
    const trackH = 14.0;
    final trackRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.5),
      width: trackW,
      height: trackH,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(trackRect, const Radius.circular(7.0)),
      Paint()..color = trackColor,
    );
    final thumbCx = uiLerp(size.width * 0.5 - 8.0, size.width * 0.5 + 8.0, p01);
    final thumbCenter = Offset(thumbCx, size.height * 0.5);
    canvas.drawCircle(
      thumbCenter + const Offset(0, 1),
      9.5,
      Paint()..color = const Color(0x28000000),
    );
    canvas.drawCircle(thumbCenter, 9.5, Paint()..color = thumbColor);
  }

  static double uiLerp(double a, double b, double t) => a + (b - a) * t;

  @override
  bool shouldRepaint(covariant _ExteraSwitchPainter oldDelegate) {
    return oldDelegate.palette != palette ||
        oldDelegate.progress != progress ||
        oldDelegate.pressed != pressed ||
        oldDelegate.hovered != hovered ||
        oldDelegate.md3 != md3 ||
        oldDelegate.drawIcon != drawIcon ||
        oldDelegate.checkedTarget != checkedTarget;
  }
}

/// Material 3 Slider matching `phone_05` / `phone_08` / `phone_10`:
/// - `6dp` rounded accent bar (`3dp` outer / `2dp` inner corners facing thumb gap)
/// - `4 x 24dp` vertical pill handle (`2.5 x 24dp` on press)
/// - `5dp` clear gap splitting active & inactive tracks
/// - Optional accent value text on right (`fontWeight: w500`)
class ExteraM3Slider extends StatefulWidget {
  const ExteraM3Slider({
    super.key,
    required this.palette,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    this.md3 = true,
    this.valueText,
    this.fontFamily,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final bool md3;
  final String? valueText;
  final String? fontFamily;
  final ValueChanged<double> onChanged;

  @override
  State<ExteraM3Slider> createState() => _ExteraM3SliderState();
}

class _ExteraM3SliderState extends State<ExteraM3Slider> {
  bool _dragging = false;

  void _updateFromDx(double dx, double width) {
    const sidePad = 6.0;
    final usable = math.max(1.0, width - sidePad * 2);
    var t = ((dx - sidePad) / usable).clamp(0.0, 1.0);
    if (widget.divisions != null && widget.divisions! > 0) {
      t = (t * widget.divisions!).round() / widget.divisions!;
    }
    final next = widget.min + t * (widget.max - widget.min);
    widget.onChanged(next.clamp(widget.min, widget.max));
  }

  @override
  Widget build(BuildContext context) {
    final norm = widget.max > widget.min
        ? ((widget.value - widget.min) / (widget.max - widget.min))
            .clamp(0.0, 1.0)
        : 0.0;

    final sliderTrack = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) {
              setState(() => _dragging = true);
              _updateFromDx(d.localPosition.dx, width);
            },
            onHorizontalDragUpdate: (d) {
              _updateFromDx(d.localPosition.dx, width);
            },
            onHorizontalDragEnd: (_) => setState(() => _dragging = false),
            onHorizontalDragCancel: () => setState(() => _dragging = false),
            onTapDown: (d) {
              setState(() => _dragging = true);
              _updateFromDx(d.localPosition.dx, width);
            },
            onTapUp: (_) => setState(() => _dragging = false),
            child: SizedBox(
              height: 32,
              width: double.infinity,
              child: CustomPaint(
                painter: _ExteraSliderPainter(
                  palette: widget.palette,
                  norm: norm,
                  divisions: widget.divisions,
                  dragging: _dragging,
                  md3: widget.md3,
                ),
              ),
            ),
          );
        },
      ),
    );

    if (widget.valueText == null || widget.valueText!.isEmpty) {
      return sliderTrack;
    }

    return Row(
      children: <Widget>[
        Expanded(child: sliderTrack),
        const SizedBox(width: 12),
        Text(
          widget.valueText!,
          style: TextStyle(
            color: widget.palette.accent,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            fontFamily: widget.fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      ],
    );
  }
}

class _ExteraSliderPainter extends CustomPainter {
  const _ExteraSliderPainter({
    required this.palette,
    required this.norm,
    required this.divisions,
    required this.dragging,
    required this.md3,
  });

  final ExteraPalette palette;
  final double norm;
  final int? divisions;
  final bool dragging;
  final bool md3;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height * 0.5;
    const sidePad = 6.0;
    final left = sidePad;
    final right = math.max(left + 1.0, size.width - sidePad);
    final hx = left + norm * (right - left);

    final activeColor = palette.accent;
    final inactiveColor = palette.isDark
        ? palette.accent.withValues(alpha: 0.24)
        : palette.accent.withValues(alpha: 0.20);

    if (!md3) {
      final trackPaint = Paint()..strokeCap = StrokeCap.round..strokeWidth = 3.0;
      canvas.drawLine(
        Offset(left, cy),
        Offset(right, cy),
        trackPaint..color = inactiveColor,
      );
      canvas.drawLine(
        Offset(left, cy),
        Offset(hx, cy),
        trackPaint..color = activeColor,
      );
      canvas.drawCircle(
        Offset(hx, cy),
        dragging ? 7.5 : 6.0,
        Paint()..color = activeColor,
      );
      return;
    }

    const trackH = 6.0;
    const outerR = Radius.circular(3.0);
    const innerR = Radius.circular(2.0);
    final handleW = dragging ? 2.5 : 4.0;
    const handleH = 24.0;
    const gap = 5.0;

    final activeEnd = (hx - handleW * 0.5 - gap).clamp(left, right);
    final inactiveStart = (hx + handleW * 0.5 + gap).clamp(left, right);

    if (activeEnd > left + 1.0) {
      final rrect = RRect.fromRectAndCorners(
        Rect.fromLTRB(left, cy - trackH * 0.5, activeEnd, cy + trackH * 0.5),
        topLeft: outerR,
        bottomLeft: outerR,
        topRight: innerR,
        bottomRight: innerR,
      );
      canvas.drawRRect(rrect, Paint()..color = activeColor);
    }

    if (right > inactiveStart + 1.0) {
      final rrect = RRect.fromRectAndCorners(
        Rect.fromLTRB(
          inactiveStart,
          cy - trackH * 0.5,
          right,
          cy + trackH * 0.5,
        ),
        topLeft: innerR,
        bottomLeft: innerR,
        topRight: outerR,
        bottomRight: outerR,
      );
      canvas.drawRRect(rrect, Paint()..color = inactiveColor);
    }

    if (divisions != null && divisions! > 1 && divisions! <= 20) {
      for (var i = 0; i <= divisions!; i++) {
        final tx = left + (i / divisions!) * (right - left);
        if ((tx - hx).abs() < gap + handleW) {
          continue;
        }
        final isActiveTick = tx < hx;
        canvas.drawCircle(
          Offset(tx, cy),
          1.75,
          Paint()
            ..color = isActiveTick
                ? palette.windowBg.withValues(alpha: 0.72)
                : activeColor.withValues(alpha: 0.45),
        );
      }
    }

    // Vertical pill handle
    final handleRect = Rect.fromCenter(
      center: Offset(hx, cy),
      width: handleW,
      height: handleH,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(handleRect, Radius.circular(handleW * 0.5)),
      Paint()..color = activeColor,
    );
  }

  @override
  bool shouldRepaint(covariant _ExteraSliderPainter oldDelegate) {
    return oldDelegate.palette != palette ||
        oldDelegate.norm != norm ||
        oldDelegate.divisions != divisions ||
        oldDelegate.dragging != dragging ||
        oldDelegate.md3 != md3;
  }
}

/// 7-shape Material 3 Expressive Morphing Loader from `exteraGram-new`
/// (`RadialProgressView` / `STYLE_MATERIAL3_LOADING`).
class ExteraM3Loader extends StatefulWidget {
  const ExteraM3Loader({
    super.key,
    required this.color,
    this.size = 36.0,
    this.enabled = true,
  });

  final Color color;
  final double size;
  final bool enabled;

  @override
  State<ExteraM3Loader> createState() => _ExteraM3LoaderState();
}

class _ExteraM3LoaderState extends State<ExteraM3Loader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4550), // 7 shapes * 650ms
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: widget.color,
        ),
      );
    }

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          return CustomPaint(
            painter: _M3MorphLoaderPainter(
              color: widget.color,
              t: _ctrl.value,
            ),
          );
        },
      ),
    );
  }
}

class _M3MorphLoaderPainter extends CustomPainter {
  const _M3MorphLoaderPainter({
    required this.color,
    required this.t,
  });

  final Color color;
  final double t;

  static const int _samples = 48;

  // Polar-sampled smooth shapes corresponding to:
  // SOFT_BURST -> COOKIE_9 -> PENTAGON -> PILL -> SUNNY -> COOKIE_4 -> OVAL
  static double _shapeRadius(int shapeIdx, double theta) {
    switch (shapeIdx % 7) {
      case 0: // SOFT_BURST (10 soft petals)
        return 0.80 + 0.14 * math.cos(10 * theta);
      case 1: // COOKIE_9 (9 scalloped lobes)
        return 0.82 + 0.13 * math.cos(9 * theta);
      case 2: // PENTAGON (rounded)
        final sector = (2 * math.pi) / 5;
        final a = ((theta % sector) + sector) % sector - sector * 0.5;
        final poly = math.cos(sector * 0.5) / math.cos(a);
        return (poly * 0.78).clamp(0.68, 0.94);
      case 3: // PILL (capsule / elongated 2-lobe)
        return 0.72 + 0.24 * math.cos(2 * theta);
      case 4: // SUNNY (8 rays)
        return 0.79 + 0.16 * math.cos(8 * theta);
      case 5: // COOKIE_4 (4 scalloped lobes)
        return 0.82 + 0.14 * math.cos(4 * theta);
      case 6: // OVAL
      default:
        return 0.80 + 0.12 * math.sin(2 * theta);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final total = t * 7.0;
    final idx = total.floor() % 7;
    final nextIdx = (idx + 1) % 7;
    final localT = total - total.floorToDouble();
    final morph = Curves.easeInOutCubic.transform(
      ((localT - 0.12) / 0.76).clamp(0.0, 1.0),
    );

    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final rScale = math.min(cx, cy);
    final rotDeg = -90.0 + (idx * 140.0) + (localT * 50.0) + (morph * 90.0);

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(rotDeg * math.pi / 180.0);

    final path = Path();
    for (var i = 0; i < _samples; i++) {
      final theta = (i / _samples) * 2.0 * math.pi;
      final rA = _shapeRadius(idx, theta);
      final rB = _shapeRadius(nextIdx, theta);
      final r = (rA + (rB - rA) * morph) * rScale;
      final x = math.cos(theta) * r;
      final y = math.sin(theta) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _M3MorphLoaderPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.t != t;
  }
}

/// Glass option menu (`ExteraDropdownMenu`) matching `GlassMenuHelper`:
/// `26px` radius + `GlassRim`, `100px` hover pills with `4px` inset.
Future<T?> showExteraGlassMenu<T>({
  required BuildContext context,
  required Offset anchorGlobal,
  required ExteraPalette palette,
  required GlassSurfaceStyle surfaceStyle,
  required GlassOutlineStyle outlineStyle,
  required MessageMenuStyle menuStyle,
  required String? fontFamily,
  required List<({T value, String label, bool selected, String? icon})> options,
  double width = 220.0,
}) {
  final effectiveStyle = switch (menuStyle) {
    MessageMenuStyle.defaultSolid => GlassSurfaceStyle.solid,
    MessageMenuStyle.frosted => GlassSurfaceStyle.frosted,
    MessageMenuStyle.glass =>
      surfaceStyle == GlassSurfaceStyle.solid
          ? GlassSurfaceStyle.frosted
          : surfaceStyle,
  };
  final radius = menuStyle == MessageMenuStyle.glass ? 22.0 : 14.0;
  final useRim =
      menuStyle == MessageMenuStyle.glass && outlineStyle != GlassOutlineStyle.hidden;
  final enterCurve = ExteraMotion.curve(context);
  final fadeCurve = ExteraMotion.curve(context, smooth: true);
  final routeDuration = ExteraMotion.duration(
    context,
    const Duration(milliseconds: 180),
  );

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss menu',
    barrierColor: Colors.transparent,
    transitionDuration: routeDuration,
    pageBuilder: (ctx, anim, __) {
      final screen = MediaQuery.sizeOf(ctx);
      final menuH = options.length * 38.0 + 12.0;
      final left = (anchorGlobal.dx - width)
          .clamp(12.0, math.max(12.0, screen.width - width - 12.0))
          .toDouble();
      final top = (anchorGlobal.dy + 6.0)
          .clamp(12.0, math.max(12.0, screen.height - menuH - 12.0))
          .toDouble();

      return Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(ctx).pop(),
                onSecondaryTap: () => Navigator.of(ctx).pop(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: width,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1.0).animate(
                  CurvedAnimation(
                    parent: anim,
                    curve: anim.status == AnimationStatus.reverse
                        ? Curves.easeIn
                        : enterCurve,
                  ),
                ),
                alignment: Alignment.topRight,
                child: GlassSurface(
                  palette: palette,
                  baseColor: palette.elevatedBg,
                  surfaceStyle: effectiveStyle,
                  outlineStyle:
                      useRim ? GlassOutlineStyle.glare : GlassOutlineStyle.hidden,
                  borderRadius: BorderRadius.circular(radius),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final opt in options)
                        _ExteraDropdownRow<T>(
                          palette: palette,
                          fontFamily: fontFamily,
                          label: opt.label,
                          selected: opt.selected,
                          icon: opt.icon,
                          isPillHover: menuStyle == MessageMenuStyle.glass,
                          onTap: () => Navigator.of(ctx).pop(opt.value),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
    transitionBuilder: (_, anim, __, child) {
      return IgnorePointer(
        ignoring: anim.status == AnimationStatus.reverse,
        child: FadeTransition(
          opacity: CurvedAnimation(
            parent: anim,
            curve: anim.status == AnimationStatus.reverse
                ? Curves.easeIn
                : fadeCurve,
          ),
          child: child,
        ),
      );
    },
  );
}

class _ExteraDropdownRow<T> extends StatefulWidget {
  const _ExteraDropdownRow({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.selected,
    required this.icon,
    required this.isPillHover,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String label;
  final bool selected;
  final String? icon;
  final bool isPillHover;
  final VoidCallback onTap;

  @override
  State<_ExteraDropdownRow<T>> createState() => _ExteraDropdownRowState<T>();
}

class _ExteraDropdownRowState<T> extends State<_ExteraDropdownRow<T>> {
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
          height: 38,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: _hovered
                ? p.hoverRow
                : (widget.selected ? p.accentSoft : Colors.transparent),
            borderRadius:
                BorderRadius.circular(widget.isPillHover ? 100.0 : 10.0),
          ),
          child: Row(
            children: <Widget>[
              if (widget.icon != null && widget.icon!.isNotEmpty) ...<Widget>[
                SolarIcon(
                  widget.icon!,
                  size: 17,
                  color: widget.selected ? p.accent : p.iconSecondary,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.selected ? p.accent : p.textPrimary,
                    fontSize: 13.5,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              if (widget.selected)
                SolarIcon('check', size: 16, color: p.accent),
            ],
          ),
        ),
      ),
    );
  }
}
