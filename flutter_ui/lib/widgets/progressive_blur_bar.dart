import 'package:flutter/material.dart';

import '../state/controllers/performance_controller.dart';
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
    final allowChromeBlur = PerformanceController.instance.policy.allowChromeBlur;
    return ClipRect(
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _buildBackdrop(allowChromeBlur),
            _buildScrim(allowChromeBlur),
            _buildOutline(),
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildBackdrop(bool allowChromeBlur) {
    if (!allowChromeBlur) {
      return const SizedBox.shrink();
    }
    switch (style) {
      case HeaderBlurStyle.solid:
      case HeaderBlurStyle.fade:
        return const SizedBox.shrink();
      case HeaderBlurStyle.defaultBlur:
        return ClipRect(
          child: exteraOptionalBlur(
            enabled: allowChromeBlur,
            sigmaX: 12.0,
            sigmaY: 12.0,
            child: const SizedBox.expand(),
          ),
        );
      case HeaderBlurStyle.progressive:
        return ClipRect(
          child: exteraOptionalBlur(
            enabled: allowChromeBlur,
            sigmaX: 14.0,
            sigmaY: 14.0,
            child: const SizedBox.expand(),
          ),
        );
    }
  }

  Widget _buildScrim(bool allowChromeBlur) {
    switch (style) {
      case HeaderBlurStyle.solid:
        return ColoredBox(color: palette.headerBg);
      case HeaderBlurStyle.defaultBlur:
        return ColoredBox(
          color: palette.headerBg.withValues(
            alpha: allowChromeBlur ? 0.90 : 0.96,
          ),
        );
      case HeaderBlurStyle.progressive:
        if (!allowChromeBlur) {
          return ColoredBox(color: palette.headerBg.withValues(alpha: 0.96));
        }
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
    final q1 = outerAlpha + (midAlpha - outerAlpha) * 0.45;
    final q3 = midAlpha + (innerAlpha - midAlpha) * 0.55;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: isBottom ? Alignment.bottomCenter : Alignment.topCenter,
          end: isBottom ? Alignment.topCenter : Alignment.bottomCenter,
          colors: <Color>[
            palette.headerBg.withValues(alpha: outerAlpha),
            palette.headerBg.withValues(alpha: q1),
            palette.headerBg.withValues(alpha: midAlpha),
            palette.headerBg.withValues(alpha: q3),
            palette.headerBg.withValues(alpha: innerAlpha),
          ],
          stops: const <double>[0.0, 0.25, 0.52, 0.78, 1.0],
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
