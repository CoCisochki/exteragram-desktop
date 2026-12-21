import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/extera_theme.dart';

class ProgressiveBlurBar extends StatelessWidget {
  const ProgressiveBlurBar({
    super.key,
    required this.palette,
    required this.height,
    required this.child,
    this.isBottom = false,
    this.style = HeaderBlurStyle.defaultBlur,
    this.outlineStyle = GlassOutlineStyle.hidden,
    this.dividerStyle = DividerStyle.line,
  });

  final ExteraPalette palette;
  final double height;
  final Widget child;
  final bool isBottom;
  final HeaderBlurStyle style;
  final GlassOutlineStyle outlineStyle;
  final DividerStyle dividerStyle;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _buildBackdrop(),
            _buildScrim(),
            _buildOutline(),
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildBackdrop() {
    switch (style) {
      case HeaderBlurStyle.solid:
      case HeaderBlurStyle.fade:
        return const SizedBox.shrink();
      case HeaderBlurStyle.defaultBlur:
        return ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: 12.0,
              sigmaY: 12.0,
              tileMode: TileMode.clamp,
            ),
            child: const SizedBox.expand(),
          ),
        );
      case HeaderBlurStyle.progressive:
        final begin = isBottom ? Alignment.bottomCenter : Alignment.topCenter;
        final end = isBottom ? Alignment.topCenter : Alignment.bottomCenter;
        const bands = <({double fraction, double sigma, double fadeStart})>[
          (fraction: 0.42, sigma: 16.0, fadeStart: 0.55),
          (fraction: 0.64, sigma: 10.0, fadeStart: 0.45),
          (fraction: 0.84, sigma: 5.0, fadeStart: 0.35),
          (fraction: 1.00, sigma: 2.0, fadeStart: 0.25),
        ];
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            for (var i = bands.length - 1; i >= 0; i--)
              Positioned(
                top: isBottom ? null : 0,
                bottom: isBottom ? 0 : null,
                left: 0,
                right: 0,
                height: height * bands[i].fraction,
                child: ClipRect(
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (bounds) => LinearGradient(
                      begin: begin,
                      end: end,
                      stops: <double>[0.0, bands[i].fadeStart, 1.0],
                      colors: const <Color>[
                        Colors.white,
                        Colors.white,
                        Colors.transparent,
                      ],
                    ).createShader(bounds),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: bands[i].sigma,
                        sigmaY: bands[i].sigma,
                        tileMode: TileMode.clamp,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
          ],
        );
    }
  }

  Widget _buildScrim() {
    switch (style) {
      case HeaderBlurStyle.solid:
        return ColoredBox(color: palette.headerBg);
      case HeaderBlurStyle.defaultBlur:
        return ColoredBox(color: palette.headerBg.withValues(alpha: 0.90));
      case HeaderBlurStyle.progressive:
        return _buildGradientScrim(
          outerAlpha: 0.90,
          midAlpha: 0.78,
          innerAlpha: 0.60,
        );
      case HeaderBlurStyle.fade:
        return _buildGradientScrim(
          outerAlpha: 0.96,
          midAlpha: 0.88,
          innerAlpha: 0.74,
        );
    }
  }

  Widget _buildGradientScrim({
    required double outerAlpha,
    required double midAlpha,
    required double innerAlpha,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: isBottom ? Alignment.bottomCenter : Alignment.topCenter,
          end: isBottom ? Alignment.topCenter : Alignment.bottomCenter,
          colors: <Color>[
            palette.headerBg.withValues(alpha: outerAlpha),
            palette.headerBg.withValues(alpha: midAlpha),
            palette.headerBg.withValues(alpha: innerAlpha),
          ],
          stops: const <double>[0.0, 0.52, 1.0],
        ),
      ),
    );
  }

  Widget _buildOutline() {
    final alignment = isBottom ? Alignment.topCenter : Alignment.bottomCenter;
    if (outlineStyle == GlassOutlineStyle.glare) {
      return Align(
        alignment: alignment,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: <Color>[
                Colors.transparent,
                palette.hairlineGlare,
                Colors.transparent,
              ],
            ),
          ),
          child: const SizedBox(width: double.infinity, height: 1.0),
        ),
      );
    }
    if (outlineStyle == GlassOutlineStyle.solid ||
        dividerStyle == DividerStyle.line) {
      return Align(
        alignment: alignment,
        child: ColoredBox(
          color: palette.divider,
          child: const SizedBox(width: double.infinity, height: 1.0),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
