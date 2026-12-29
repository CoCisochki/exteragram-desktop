part of '../peer_info_panel.dart';

class _ProfileActionSpec {
  const _ProfileActionSpec({
    this.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final GlobalKey? key;
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
}

class _ProfileActionsSection extends StatelessWidget {
  const _ProfileActionsSection({
    required this.palette,
    required this.style,
    required this.cardRadius,
    required this.transitionMode,
    required this.fontFamily,
    required this.actions,
    this.overHero = false,
  });

  final ExteraPalette palette;
  final ProfileActionsStyle style;
  final double cardRadius;
  final TransitionMode transitionMode;
  final String fontFamily;
  final List<_ProfileActionSpec> actions;
  final bool overHero;

  @override
  Widget build(BuildContext context) {
    if (style == ProfileActionsStyle.classicTiles) {
      return Container(
        decoration: BoxDecoration(
          color: overHero
              ? Colors.black.withValues(alpha: 0.22)
              : palette.settingsCard.withValues(
                  alpha: palette.isDark ? 0.72 : 0.84,
                ),
          borderRadius: BorderRadius.circular(cardRadius),
        ),
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        child: Row(
          children: <Widget>[
            for (var i = 0; i < actions.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 3),
              Expanded(
                child: _ClassicActionTile(
                  key: actions[i].key,
                  palette: palette,
                  spec: actions[i],
                  fontFamily: fontFamily,
                  overHero: overHero,
                ),
              ),
            ],
          ],
        ),
      );
    }

    final gap = actions.length >= 5 ? 4.0 : 8.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (var i = 0; i < actions.length; i++) ...<Widget>[
          if (i > 0) SizedBox(width: gap),
          Expanded(
            child: _ExpressiveActionPill(
              key: actions[i].key,
              palette: palette,
              spec: actions[i],
              transitionMode: transitionMode,
              fontFamily: fontFamily,
              overHero: overHero,
            ),
          ),
        ],
      ],
    );
  }
}

class _ExpressiveActionPill extends StatefulWidget {
  const _ExpressiveActionPill({
    super.key,
    required this.palette,
    required this.spec,
    required this.transitionMode,
    required this.fontFamily,
    this.overHero = false,
  });

  final ExteraPalette palette;
  final _ProfileActionSpec spec;
  final TransitionMode transitionMode;
  final String fontFamily;
  final bool overHero;

  @override
  State<_ExpressiveActionPill> createState() => _ExpressiveActionPillState();
}

class _ExpressiveActionPillState extends State<_ExpressiveActionPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _radiusCtrl;
  bool _hovered = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _radiusCtrl = AnimationController(
      vsync: this,
      value: 20.0,
      lowerBound: 10.0,
      upperBound: 22.0,
    );
  }

  @override
  void dispose() {
    _radiusCtrl.dispose();
    super.dispose();
  }

  void _animateRadius() {
    final target = _pressed ? 12.0 : (_hovered ? 17.0 : 20.0);
    if (widget.transitionMode == TransitionMode.spring) {
      final sim = SpringSimulation(
        Material3Tokens.fastSpatial.toDescription(),
        _radiusCtrl.value,
        target,
        0.0,
      );
      _radiusCtrl.animateWith(sim);
    } else {
      _radiusCtrl.animateTo(
        target,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final active = widget.spec.active;
    final Color bgColor;
    final Color fgColor;
    final Color labelColor;
    if (widget.overHero) {
      bgColor = active
          ? Colors.white.withValues(alpha: 0.28)
          : (_hovered
              ? Colors.white.withValues(alpha: 0.22)
              : Colors.black.withValues(alpha: 0.22));
      fgColor = Colors.white;
      labelColor = Colors.white;
    } else {
      bgColor = active
          ? p.accentSoft
          : (_hovered
              ? Color.lerp(p.settingsCard, p.accent, 0.10)!
              : p.settingsCard.withValues(alpha: p.isDark ? 0.72 : 0.84));
      fgColor = active ? p.accent : (_hovered ? p.accent : p.textPrimary);
      labelColor =
          active ? p.accent : (_hovered ? p.textPrimary : p.textSecondary);
    }
    final bevelColor = Colors.white.withValues(
      alpha: widget.overHero ? 0.22 : (p.isDark ? 0.09 : 0.45),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        _hovered = true;
        _animateRadius();
        setState(() {});
      },
      onExit: (_) {
        _hovered = false;
        _pressed = false;
        _animateRadius();
        setState(() {});
      },
      child: ExteraSpringTap(
        pressScale: 0.94,
        onTap: widget.spec.onTap,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) {
            _pressed = true;
            _animateRadius();
            setState(() {});
          },
          onPointerUp: (_) {
            _pressed = false;
            _animateRadius();
            setState(() {});
          },
          onPointerCancel: (_) {
            _pressed = false;
            _animateRadius();
            setState(() {});
          },
          child: AnimatedBuilder(
            animation: _radiusCtrl,
            builder: (context, child) {
              final r = _radiusCtrl.value.clamp(10.0, 22.0);
              return ClipRRect(
                borderRadius: BorderRadius.circular(r),
                child: Container(
                  height: 58.0,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(r),
                    border: Border.all(
                      color: bevelColor,
                      width: 0.75,
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      Positioned(
                        top: 0,
                        left: r * 0.45,
                        right: r * 0.45,
                        height: 0.85,
                        child: IgnorePointer(
                          child: ColoredBox(
                            color: Colors.white.withValues(
                              alpha: widget.overHero
                                  ? 0.26
                                  : (p.isDark ? 0.12 : 0.55),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.0),
                        child: child,
                      ),
                    ],
                  ),
                ),
              );
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                SolarIcon(
                  widget.spec.icon,
                  size: 18,
                  color: fgColor,
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.spec.label,
                    maxLines: 1,
                    softWrap: false,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: labelColor,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      height: 1.1,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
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

class _ClassicActionTile extends StatefulWidget {
  const _ClassicActionTile({
    super.key,
    required this.palette,
    required this.spec,
    required this.fontFamily,
    this.overHero = false,
  });

  final ExteraPalette palette;
  final _ProfileActionSpec spec;
  final String fontFamily;
  final bool overHero;

  @override
  State<_ClassicActionTile> createState() => _ClassicActionTileState();
}

class _ClassicActionTileState extends State<_ClassicActionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final active = widget.spec.active;
    final bgColor = widget.overHero
        ? (active
            ? Colors.white.withValues(alpha: 0.24)
            : (_hovered
                ? Colors.white.withValues(alpha: 0.16)
                : Colors.transparent))
        : (active ? p.accentSoft : (_hovered ? p.hoverRow : Colors.transparent));
    final fgColor = widget.overHero
        ? Colors.white
        : (active ? p.accent : p.textPrimary);
    final iconColor = widget.overHero
        ? Colors.white
        : (active ? p.accent : p.textSecondary);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.96,
        onTap: widget.spec.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          height: 56.0,
          padding: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(13.0),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SolarIcon(
                widget.spec.icon,
                size: 19,
                color: iconColor,
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.spec.label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: fgColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineActionIconButton extends StatefulWidget {
  const _InlineActionIconButton({
    super.key,
    required this.tooltip,
    required this.palette,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_InlineActionIconButton> createState() =>
      _InlineActionIconButtonState();
}

class _InlineActionIconButtonState extends State<_InlineActionIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Tooltip(
          message: widget.tooltip,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered ? widget.palette.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatefulWidget {
  const _HeaderIconButton({
    super.key,
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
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
        child: Tooltip(
          message: widget.tooltip,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 18,
              color: _hovered ? p.iconPrimary : p.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactHeaderPillButton extends StatefulWidget {
  const _CompactHeaderPillButton({
    required this.palette,
    required this.icon,
    required this.label,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String label;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_CompactHeaderPillButton> createState() =>
      _CompactHeaderPillButtonState();
}

class _CompactHeaderPillButtonState extends State<_CompactHeaderPillButton> {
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _hovered
                ? p.accent.withValues(alpha: 0.2)
                : p.accent.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 13, color: p.accent),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: TextStyle(
                  color: p.accent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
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
