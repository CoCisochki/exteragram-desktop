import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../state/controllers/performance_controller.dart';
import '../theme/extera_theme.dart';

/// Port of exteraGram-new `GlassRimRenderer` crescent specular highlight and
/// `BlurredBackgroundDrawable` frosted / liquid glass surfaces.
class GlassShaderCache {
  GlassShaderCache._();

  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram?>? _loading;

  static ui.FragmentProgram? get program => _program;

  static Future<ui.FragmentProgram?> ensureLoaded() {
    if (_program != null) {
      return Future<ui.FragmentProgram?>.value(_program);
    }
    _loading ??= ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag')
        .then<ui.FragmentProgram?>((p) {
      _program = p;
      return p;
    }).catchError((_) => null);
    return _loading!;
  }
}

class _CrescentKey {
  const _CrescentKey(
    this.w,
    this.h,
    this.tl,
    this.tr,
    this.bl,
    this.br,
    this.topW,
    this.botW,
  );
  final double w;
  final double h;
  final double tl;
  final double tr;
  final double bl;
  final double br;
  final double topW;
  final double botW;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _CrescentKey &&
          other.w == w &&
          other.h == h &&
          other.tl == tl &&
          other.tr == tr &&
          other.bl == bl &&
          other.br == br &&
          other.topW == topW &&
          other.botW == botW;

  @override
  int get hashCode => Object.hash(w, h, tl, tr, bl, br, topW, botW);
}

typedef _CrescentPaths = ({Path? top, Path? bottom});

/// Paints exact crescent specular rim from `GlassRimRenderer.java` (TOP/BOTTOM
/// shape-difference crescents) or solid `1px` border depending on `outlineStyle`.
class GlassRimPainter extends CustomPainter {
  const GlassRimPainter({
    required this.borderRadius,
    required this.outlineStyle,
    required this.isDark,
    this.topWidth = 0.55,
    this.bottomWidth = 0.55,
    this.topColor,
    this.bottomColor,
    this.solidColor,
  });

  static final LinkedHashMap<_CrescentKey, _CrescentPaths> _crescentCache =
      LinkedHashMap<_CrescentKey, _CrescentPaths>();

  static _CrescentPaths _getOrCreateCrescents(
    Size size,
    BorderRadius borderRadius,
    double topWidth,
    double bottomWidth,
  ) {
    final key = _CrescentKey(
      size.width,
      size.height,
      borderRadius.topLeft.x,
      borderRadius.topRight.x,
      borderRadius.bottomLeft.x,
      borderRadius.bottomRight.x,
      topWidth,
      bottomWidth,
    );
    final hit = _crescentCache[key];
    if (hit != null) {
      return hit;
    }
    final rrect = borderRadius.toRRect(Offset.zero & size);
    final shape = Path()..addRRect(rrect);
    final Path? topPath = topWidth > 0
        ? Path.combine(PathOperation.difference, shape, shape.shift(Offset(0, topWidth)))
        : null;
    final Path? bottomPath = bottomWidth > 0
        ? Path.combine(PathOperation.difference, shape, shape.shift(Offset(0, -bottomWidth)))
        : null;
    while (_crescentCache.length >= 128) {
      _crescentCache.remove(_crescentCache.keys.first);
    }
    final pair = (top: topPath, bottom: bottomPath);
    _crescentCache[key] = pair;
    return pair;
  }

  final BorderRadius borderRadius;
  final GlassOutlineStyle outlineStyle;
  final bool isDark;
  final double topWidth;
  final double bottomWidth;
  final Color? topColor;
  final Color? bottomColor;
  final Color? solidColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (outlineStyle == GlassOutlineStyle.hidden ||
        size.width <= 2 ||
        size.height <= 2) {
      return;
    }

    final rect = Offset.zero & size;

    if (outlineStyle == GlassOutlineStyle.solid) {
      final rrect = borderRadius.toRRect(rect);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = solidColor ??
            (isDark ? const Color(0x26FFFFFF) : const Color(0x1E000000));
      canvas.drawRRect(rrect.deflate(0.5), paint);
      return;
    }

    // GLARE: GlassRimRenderer crescent top/bottom light paths (`LIGHT_TOP = 0 deg`).
    final crescents =
        _getOrCreateCrescents(size, borderRadius, topWidth, bottomWidth);

    if (crescents.top != null) {
      final topPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = topColor ??
            (isDark ? const Color(0x22FFFFFF) : const Color(0xCCFFFFFF));
      canvas.drawPath(crescents.top!, topPaint);
    }

    if (crescents.bottom != null) {
      final bottomPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = bottomColor ??
            (isDark ? const Color(0x14FFFFFF) : const Color(0x88FFFFFF));
      canvas.drawPath(crescents.bottom!, bottomPaint);
    }
  }

  @override
  bool shouldRepaint(covariant GlassRimPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.outlineStyle != outlineStyle ||
        oldDelegate.isDark != isDark ||
        oldDelegate.topWidth != topWidth ||
        oldDelegate.bottomWidth != bottomWidth ||
        oldDelegate.topColor != topColor ||
        oldDelegate.bottomColor != bottomColor ||
        oldDelegate.solidColor != solidColor;
  }
}

class _LiquidGlassLensPainter extends CustomPainter {
  const _LiquidGlassLensPainter({
    required this.shader,
    required this.radius,
    required this.tint,
    required this.isDark,
    required this.thickness,
    required this.refractIntensity,
  });

  final ui.FragmentShader shader;
  final double radius;
  final Color tint;
  final bool isDark;
  final double thickness;
  final double refractIntensity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1 || size.height <= 1) {
      return;
    }
    final a = tint.a;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, radius)
      ..setFloat(3, thickness)
      ..setFloat(4, refractIntensity)
      ..setFloat(5, tint.r * a)
      ..setFloat(6, tint.g * a)
      ..setFloat(7, tint.b * a)
      ..setFloat(8, a)
      ..setFloat(9, isDark ? 1.0 : 0.0);

    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = shader,
    );
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassLensPainter oldDelegate) {
    return oldDelegate.shader != shader ||
        oldDelegate.radius != radius ||
        oldDelegate.tint != tint ||
        oldDelegate.isDark != isDark ||
        oldDelegate.thickness != thickness ||
        oldDelegate.refractIntensity != refractIntensity;
  }
}

/// Color saturation boost filter (`ColorMatrix.setSaturation`) used behind
/// exteraGram-new frosted & liquid glass surfaces.
ui.ImageFilter _buildGlassFilter({
  required double sigma,
  required double saturationBoost,
}) {
  final blur = ui.ImageFilter.blur(
    sigmaX: sigma,
    sigmaY: sigma,
    tileMode: TileMode.clamp,
  );
  if (saturationBoost <= 1.01) {
    return blur;
  }
  final s = saturationBoost;
  const lumR = 0.2126;
  const lumG = 0.7152;
  const lumB = 0.0722;
  final sr = (1.0 - s) * lumR;
  final sg = (1.0 - s) * lumG;
  final sb = (1.0 - s) * lumB;
  final sat = ColorFilter.matrix(<double>[
    sr + s, sg, sb, 0, 0,
    sr, sg + s, sb, 0, 0,
    sr, sg, sb + s, 0, 0,
    0, 0, 0, 1, 0,
  ]);
  return ui.ImageFilter.compose(outer: sat, inner: blur);
}

/// Floating pill or menu glass container matching `exteraGram-new`
/// `GlassSurfaceStyle` (`frosted`, `liquid`, `macosSubtle`, `solid`) +
/// crescent specular rim (`GlassRimPainter`).
class GlassSurface extends StatefulWidget {
  const GlassSurface({
    super.key,
    required this.palette,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.borderRadius,
    required this.child,
    this.baseColor,
    this.width,
    this.height,
    this.padding,
    this.topRimWidth = 0.55,
    this.bottomRimWidth = 0.55,
    this.liquidThickness = 11.0,
    this.refractIntensity = 0.75,
    this.shadows,
    this.skipBackdropBlur = false,
    this.chromeBlur = false,
  });

  final ExteraPalette palette;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final BorderRadius borderRadius;
  final Widget child;
  final Color? baseColor;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final double topRimWidth;
  final double bottomRimWidth;
  final double liquidThickness;
  final double refractIntensity;
  final List<BoxShadow>? shadows;
  final bool skipBackdropBlur;
  final bool chromeBlur;

  @override
  State<GlassSurface> createState() => _GlassSurfaceState();
}

class _GlassSurfaceState extends State<GlassSurface> {
  ui.FragmentProgram? _program;
  ui.FragmentShader? _lensShader;

  void _attachProgram(ui.FragmentProgram? prog) {
    if (prog == null) return;
    if (_program != prog) {
      _lensShader?.dispose();
      _lensShader = prog.fragmentShader();
      _program = prog;
    }
  }

  @override
  void initState() {
    super.initState();
    if (!PerformanceController.instance.policy.isPotato) {
      _attachProgram(GlassShaderCache.program);
      if (_program == null && widget.surfaceStyle == GlassSurfaceStyle.liquid) {
        GlassShaderCache.ensureLoaded().then((prog) {
          if (mounted &&
              prog != null &&
              !PerformanceController.instance.policy.isPotato) {
            setState(() => _attachProgram(prog));
          }
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant GlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!PerformanceController.instance.policy.isPotato &&
        _program == null &&
        widget.surfaceStyle == GlassSurfaceStyle.liquid) {
      final cached = GlassShaderCache.program;
      if (cached != null) {
        _attachProgram(cached);
      } else {
        GlassShaderCache.ensureLoaded().then((prog) {
          if (mounted &&
              prog != null &&
              !PerformanceController.instance.policy.isPotato) {
            setState(() => _attachProgram(prog));
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _lensShader?.dispose();
    _lensShader = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final policy = PerformanceController.instance.policy;
    final base = widget.baseColor ?? p.headerBg;
    final isSolid = widget.surfaceStyle == GlassSurfaceStyle.solid;

    final (double tintAlpha, double sigma, double satBoost) =
        switch (widget.surfaceStyle) {
      GlassSurfaceStyle.frosted => (p.isDark ? 0.78 : 0.82, 14.0, 1.55),
      GlassSurfaceStyle.liquid => (p.isDark ? 0.72 : 0.76, 12.0, 1.85),
      GlassSurfaceStyle.macosSubtle => (p.isDark ? 0.82 : 0.86, 14.0, 1.15),
      GlassSurfaceStyle.solid => (1.0, 0.0, 1.0),
    };

    final allowBlur =
        widget.chromeBlur ? policy.allowChromeBlur : policy.allowStaticBlur;
    final useBackdropBlur =
        !isSolid && !widget.skipBackdropBlur && sigma > 0 && allowBlur;
    final useLiquidShader = !policy.isPotato &&
        widget.surfaceStyle == GlassSurfaceStyle.liquid &&
        _lensShader != null;

    final effectiveAlpha = (!isSolid && !useBackdropBlur)
        ? (p.isDark ? 0.94 : 0.96)
        : tintAlpha;
    final tintedColor =
        isSolid ? base : base.withValues(alpha: effectiveAlpha);
    final effectiveShadows = widget.shadows ??
        <BoxShadow>[
          BoxShadow(
            color: p.isDark
                ? const Color(0x36000000)
                : const Color(0x1E000000),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ];

    final maxRadius = widget.borderRadius.topLeft.x;

    Widget surface = Container(
      width: widget.width,
      height: widget.height,
      padding: widget.padding,
      color: useLiquidShader ? Colors.transparent : tintedColor,
      child: widget.child,
    );

    if (useLiquidShader) {
      surface = CustomPaint(
        painter: _LiquidGlassLensPainter(
          shader: _lensShader!,
          radius: maxRadius,
          tint: tintedColor,
          isDark: p.isDark,
          thickness: widget.liquidThickness,
          refractIntensity: widget.refractIntensity,
        ),
        child: surface,
      );
    }

    if (useBackdropBlur) {
      surface = BackdropFilter(
        filter: _buildGlassFilter(
          sigma: sigma,
          saturationBoost: satBoost,
        ),
        child: surface,
      );
    }

    if (!isSolid && widget.outlineStyle != GlassOutlineStyle.hidden) {
      surface = CustomPaint(
        foregroundPainter: GlassRimPainter(
          borderRadius: widget.borderRadius,
          outlineStyle: widget.outlineStyle,
          isDark: p.isDark,
          topWidth: widget.topRimWidth,
          bottomWidth: widget.bottomRimWidth,
          solidColor: p.divider,
        ),
        child: surface,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: widget.borderRadius,
        boxShadow: effectiveShadows,
      ),
      child: ClipRRect(
        borderRadius: widget.borderRadius,
        child: surface,
      ),
    );
  }
}

/// 7-stop progressive header/composer fade zone matching `GlassProgressiveBlur`
/// & `GlassUiHelper.HEADER_FADE_POSITIONS` / `HEADER_FADE_ALPHAS` from v13.4.6.
class GlassProgressiveFade extends StatelessWidget {
  const GlassProgressiveFade({
    super.key,
    required this.palette,
    required this.height,
    this.isBottom = false,
    this.surfaceStyle = GlassSurfaceStyle.frosted,
  });

  final ExteraPalette palette;
  final double height;
  final bool isBottom;
  final GlassSurfaceStyle surfaceStyle;

  static const List<double> _stops = <double>[
    0.00,
    0.30,
    0.50,
    0.68,
    0.84,
    0.94,
    1.00,
  ];
  static const List<double> _alphas = <double>[
    1.00,
    0.89,
    0.67,
    0.43,
    0.19,
    0.05,
    0.00,
  ];

  @override
  Widget build(BuildContext context) {
    if (surfaceStyle == GlassSurfaceStyle.solid) {
      return const SizedBox.shrink();
    }

    final begin = isBottom ? Alignment.bottomCenter : Alignment.topCenter;
    final end = isBottom ? Alignment.topCenter : Alignment.bottomCenter;
    final overlayColor = palette.chatCanvas;

    if (isBottom) {
      // Soft edge-to-edge bottom scrim without a rectangular BackdropFilter slab
      // so the rounded floating composer pill & action circle carry real glass.
      const bottomStops = <double>[0.00, 0.28, 0.58, 0.82, 1.00];
      const bottomAlphas = <double>[0.42, 0.27, 0.13, 0.04, 0.00];
      return IgnorePointer(
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: begin,
                end: end,
                stops: bottomStops,
                colors: <Color>[
                  for (final a in bottomAlphas)
                    overlayColor.withValues(alpha: a),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final allowChromeBlur = PerformanceController.instance.policy.allowChromeBlur;
    final edgeAlpha = allowChromeBlur
        ? (palette.isDark ? 0.86 : 0.90)
        : (palette.isDark ? 0.94 : 0.96);

    return IgnorePointer(
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: ClipRect(
          child: exteraOptionalBlur(
            enabled: allowChromeBlur,
            sigmaX: 14.0,
            sigmaY: 14.0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: begin,
                  end: end,
                  stops: _stops,
                  colors: <Color>[
                    for (final a in _alphas)
                      overlayColor.withValues(
                        alpha: (a * edgeAlpha).clamp(0.0, 1.0),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
