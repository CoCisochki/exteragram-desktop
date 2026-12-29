part of '../composer_bar.dart';

class _GlassActionCircle extends StatefulWidget {
  const _GlassActionCircle({
    super.key,
    required this.palette,
    required this.config,
    required this.icon,
    required this.tooltip,
    required this.accentTinted,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTapUp,
    this.skipBackdropBlur = false,
    this.surfaceStyleOverride,
    this.outlineStyleOverride,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String icon;
  final String tooltip;
  final bool accentTinted;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final GestureTapUpCallback? onSecondaryTapUp;
  final bool skipBackdropBlur;
  final GlassSurfaceStyle? surfaceStyleOverride;
  final GlassOutlineStyle? outlineStyleOverride;

  @override
  State<_GlassActionCircle> createState() => _GlassActionCircleState();
}

class _GlassActionCircleState extends State<_GlassActionCircle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final baseBg = widget.accentTinted
        ? Color.lerp(p.composerBg, p.accent, _hovered ? 0.30 : 0.22)!
        : (_hovered
            ? Color.lerp(p.composerBg, p.textPrimary, 0.08)!
            : p.composerBg);
    final iconColor = widget.accentTinted
        ? p.accent
        : (_hovered
            ? p.textPrimary
            : Color.lerp(p.textPrimary, p.textSecondary, 0.32)!);

    return Tooltip(
      message: widget.tooltip,
      child: ExteraSpringTap(
        pressScale: 0.92,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: _hovered ? 1.06 : 1.0,
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 140),
          ),
          curve: ExteraSprings.snappy,
          child: GlassSurface(
            palette: p,
            baseColor: baseBg,
            surfaceStyle:
                widget.surfaceStyleOverride ?? widget.config.glassSurfaceStyle,
            outlineStyle:
                widget.outlineStyleOverride ?? widget.config.glassOutlineStyle,
            borderRadius: BorderRadius.circular(22),
            width: 44,
            height: 44,
            skipBackdropBlur: widget.skipBackdropBlur,
            child: Center(
              child: SolarIcon(
                widget.icon,
                size: 20,
                color: iconColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerIconButton extends StatefulWidget {
  const _ComposerIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.palette,
    required this.height,
    this.active = false,
    this.iconSize = 21,
    this.onTap,
    this.onSecondaryTapUp,
  });

  final String icon;
  final String tooltip;
  final ExteraPalette palette;
  final double height;
  final bool active;
  final double iconSize;
  final VoidCallback? onTap;
  final GestureTapUpCallback? onSecondaryTapUp;

  @override
  State<_ComposerIconButton> createState() => _ComposerIconButtonState();
}

class _ComposerIconButtonState extends State<_ComposerIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bgColor = widget.active
        ? p.accentSoft
        : (_hovered ? p.hoverRow : Colors.transparent);
    final iconColor = widget.active
        ? p.accent
        : (_hovered
            ? p.textPrimary
            : Color.lerp(p.textPrimary, p.textSecondary, 0.32)!);

    final tapChild = ExteraSpringTap(
      pressScale: 0.90,
      onTap: widget.onTap,
      onSecondaryTapUp: widget.onSecondaryTapUp,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: SizedBox(
        width: 38,
        height: widget.height,
        child: Center(
          child: AnimatedContainer(
            duration: ExteraMotion.duration(
              context,
              const Duration(milliseconds: 130),
            ),
            curve: Curves.easeOutCubic,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: widget.iconSize,
              color: iconColor,
            ),
          ),
        ),
      ),
    );

    if (widget.active || widget.tooltip.isEmpty) {
      return tapChild;
    }
    return Tooltip(
      message: widget.tooltip,
      child: tapChild,
    );
  }
}

class _ClassicSendButton extends StatefulWidget {
  const _ClassicSendButton({
    super.key,
    required this.palette,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTapUp,
    this.icon = 'send',
    this.tooltip = 'Send',
  });

  final ExteraPalette palette;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final GestureTapUpCallback? onSecondaryTapUp;
  final String icon;
  final String tooltip;

  @override
  State<_ClassicSendButton> createState() => _ClassicSendButtonState();
}

class _ClassicSendButtonState extends State<_ClassicSendButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final enabled = widget.onTap != null;
    return Tooltip(
      message: widget.tooltip,
      child: ExteraSpringTap(
        enabled: enabled,
        pressScale: 0.90,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        onHoverChanged: enabled
            ? (hovered) => setState(() => _hovered = hovered)
            : null,
        child: AnimatedContainer(
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 130),
          ),
          curve: Curves.easeOutCubic,
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: enabled && _hovered ? p.accentSoft : Colors.transparent,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: SolarIcon(
            widget.icon,
            size: 20,
            color: enabled ? p.accent : p.textMuted.withValues(alpha: 0.45),
          ),
        ),
      ),
    );
  }
}

class _FloatingMicCircle extends StatefulWidget {
  const _FloatingMicCircle({
    super.key,
    required this.palette,
    required this.bgColor,
    this.border,
    this.icon = 'mic',
    this.tooltip = 'Record voice message',
  });

  final ExteraPalette palette;
  final Color bgColor;
  final Border? border;
  final String icon;
  final String tooltip;

  @override
  State<_FloatingMicCircle> createState() => _FloatingMicCircleState();
}

class _FloatingMicCircleState extends State<_FloatingMicCircle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final allowChromeBlur =
        PerformanceController.instance.policy.allowChromeBlur;
    final baseBg = allowChromeBlur
        ? widget.bgColor
        : Color.alphaBlend(
            widget.bgColor.a < 0.94
                ? widget.bgColor.withValues(alpha: 0.94)
                : widget.bgColor,
            p.composerBg,
          );
    return Tooltip(
      message: widget.tooltip,
      child: ExteraSpringTap(
        pressScale: 0.92,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: _hovered ? 1.04 : 1.0,
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 140),
          ),
          curve: ExteraSprings.snappy,
          child: ClipOval(
            child: exteraOptionalBlur(
              enabled: allowChromeBlur,
              sigmaX: 14,
              sigmaY: 14,
              child: AnimatedContainer(
                duration: ExteraMotion.duration(
                  context,
                  const Duration(milliseconds: 140),
                ),
                curve: Curves.easeOutCubic,
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _hovered
                      ? Color.lerp(baseBg, p.textPrimary, 0.08)!
                      : baseBg,
                  shape: BoxShape.circle,
                  border: widget.border,
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  widget.icon,
                  size: 20,
                  color: _hovered
                      ? p.textPrimary
                      : Color.lerp(p.textPrimary, p.textSecondary, 0.32)!,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingSendCircle extends StatefulWidget {
  const _FloatingSendCircle({
    super.key,
    required this.accentColor,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTapUp,
    this.icon = 'send',
    this.tooltip = 'Send',
  });

  final Color accentColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final GestureTapUpCallback? onSecondaryTapUp;
  final String icon;
  final String tooltip;

  @override
  State<_FloatingSendCircle> createState() => _FloatingSendCircleState();
}

class _FloatingSendCircleState extends State<_FloatingSendCircle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final bg = enabled
        ? (_hovered
            ? Color.lerp(widget.accentColor, Colors.white, 0.12)!
            : widget.accentColor)
        : widget.accentColor.withValues(alpha: 0.42);
    return Tooltip(
      message: widget.tooltip,
      child: ExteraSpringTap(
        enabled: enabled,
        pressScale: 0.92,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        onHoverChanged: enabled
            ? (hovered) => setState(() => _hovered = hovered)
            : null,
        child: AnimatedScale(
          scale: enabled && _hovered ? 1.06 : 1.0,
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 140),
          ),
          curve: ExteraSprings.snappy,
          child: AnimatedContainer(
            duration: ExteraMotion.duration(
              context,
              const Duration(milliseconds: 140),
            ),
            curve: Curves.easeOutCubic,
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 19,
              color: Colors.white.withValues(alpha: enabled ? 1.0 : 0.65),
            ),
          ),
        ),
      ),
    );
  }
}
