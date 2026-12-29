part of '../group_call_modal.dart';

({String action, String icon, String label, Color bg, Color fg})
    _groupCallMicSpec(GroupCallStateInfo gc, ExteraPalette p) {
  switch (gc.muteState) {
    case 'active':
    case 'push_to_talk':
      return (
        action: 'mute',
        icon: 'mic',
        label: 'Mute',
        bg: const Color(0xFF2EA44F),
        fg: Colors.white,
      );
    case 'force_muted':
      return (
        action: 'raise_hand',
        icon: 'stop_hand',
        label: 'Raise Hand',
        bg: p.accent,
        fg: p.onAccent,
      );
    case 'raised_hand':
      return (
        action: 'mute',
        icon: 'stop_hand',
        label: 'Hand Raised',
        bg: p.accent.withValues(alpha: 0.22),
        fg: p.accent,
      );
    case 'muted':
    default:
      return (
        action: 'unmute',
        icon: 'mute',
        label: 'Unmute',
        bg: p.accent,
        fg: p.onAccent,
      );
  }
}

class _RecordingBadgePill extends StatelessWidget {
  const _RecordingBadgePill({
    required this.pulse,
    required this.startDateSec,
    required this.fontFamily,
  });

  final Animation<double> pulse;
  final int startDateSec;
  final String? fontFamily;

  String _formatElapsed() {
    if (startDateSec <= 0) {
      return '00:00';
    }
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final elapsed = math.max(0, nowSec - startDateSec);
    final h = elapsed ~/ 3600;
    final m = (elapsed % 3600) ~/ 60;
    final s = elapsed % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    const recColor = Color(0xFFE5484D);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: recColor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: recColor.withValues(alpha: 0.34),
          width: 0.75,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AnimatedBuilder(
            animation: pulse,
            builder: (_, __) {
              final opacity = 0.40 + 0.60 * pulse.value;
              return Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: recColor.withValues(alpha: opacity),
                  shape: BoxShape.circle,
                ),
              );
            },
          ),
          const SizedBox(width: 5),
          Text(
            'REC ${_formatElapsed()}',
            style: TextStyle(
              color: recColor,
              fontSize: 11.2,
              fontWeight: FontWeight.w700,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadgePill extends StatelessWidget {
  const _StatusBadgePill({
    required this.icon,
    required this.label,
    required this.color,
    required this.fontFamily,
  });

  final String icon;
  final String label;
  final Color color;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolarIcon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.2,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoiseSuppressionChip extends StatelessWidget {
  const _NoiseSuppressionChip({
    required this.enabled,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final bool enabled;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: enabled
          ? 'Noise suppression enabled'
          : 'Noise suppression disabled',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: enabled
                  ? palette.accent.withValues(alpha: 0.16)
                  : (palette.isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.05)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SolarIcon(
                  'settings_sounds',
                  size: 12,
                  color: enabled ? palette.accent : palette.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  'NS',
                  style: TextStyle(
                    color: enabled ? palette.accent : palette.textSecondary,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderGlassPillBtn extends StatelessWidget {
  const _HeaderGlassPillBtn({
    required this.palette,
    required this.config,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: ExteraSpringTap(
        pressScale: 0.93,
        onTap: onTap,
        child: GlassSurface(
          palette: palette,
          surfaceStyle: config.glassSurfaceStyle,
          outlineStyle: config.glassOutlineStyle,
          baseColor: palette.isDark
              ? (Color.lerp(palette.settingsCard, Colors.white, 0.09) ??
                  palette.settingsCard)
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          width: 36,
          height: 36,
          child: Center(
            child: SolarIcon(icon, size: 17, color: palette.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _SmallRoundIconBtn extends StatelessWidget {
  const _SmallRoundIconBtn({
    required this.icon,
    required this.tooltip,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final String icon;
  final String tooltip;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: ExteraSpringTap(
        pressScale: 0.93,
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: SolarIcon(icon, size: 15, color: fg),
        ),
      ),
    );
  }
}

class _SmallActionChip extends StatelessWidget {
  const _SmallActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.fontFamily,
    required this.onTap,
  });

  final String icon;
  final String label;
  final Color color;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(icon, size: 13, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupControlButton extends StatefulWidget {
  const _GroupControlButton({
    required this.palette,
    required this.fontFamily,
    required this.size,
    required this.iconSize,
    required this.color,
    required this.iconColor,
    this.icon,
    this.iconWidget,
    required this.label,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final double size;
  final double iconSize;
  final Color color;
  final Color iconColor;
  final String? icon;
  final Widget? iconWidget;
  final String label;
  final VoidCallback onTap;

  @override
  State<_GroupControlButton> createState() => _GroupControlButtonState();
}

class _GroupControlButtonState extends State<_GroupControlButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered
        ? (Color.lerp(widget.color, Colors.white, 0.10) ?? widget.color)
        : widget.color;
    return ExteraSpringTap(
      pressScale: 0.93,
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: SizedBox(
        width: 78,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AnimatedContainer(
              duration: ExteraMotion.duration(
                context,
                const Duration(milliseconds: 110),
              ),
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: widget.iconWidget ??
                  SolarIcon(
                    widget.icon ?? 'calls',
                    size: widget.iconSize,
                    color: widget.iconColor,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: widget.palette.textSecondary,
                fontSize: 11.4,
                fontWeight: FontWeight.w500,
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
