part of '../story_viewer_dialog.dart';

class _SegmentedStoryProgressBar extends StatefulWidget {
  const _SegmentedStoryProgressBar({
    required this.segmentCount,
    required this.currentIndex,
    required this.progress,
    this.overrideFraction,
    this.videoDurationMs = 0,
    this.videoPlaying = false,
  });

  final int segmentCount;
  final int currentIndex;
  final Animation<double> progress;
  final double? overrideFraction;
  final int videoDurationMs;
  final bool videoPlaying;

  @override
  State<_SegmentedStoryProgressBar> createState() =>
      _SegmentedStoryProgressBarState();
}

class _SegmentedStoryProgressBarState extends State<_SegmentedStoryProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _videoSmoothCtrl;

  @override
  void initState() {
    super.initState();
    _videoSmoothCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
    _syncVideoController();
  }

  @override
  void didUpdateWidget(covariant _SegmentedStoryProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _videoSmoothCtrl.stop();
      _videoSmoothCtrl.value = 0.0;
    }
    _syncVideoController();
  }

  void _syncVideoController() {
    final override = widget.overrideFraction;
    if (override == null) {
      if (_videoSmoothCtrl.isAnimating) {
        _videoSmoothCtrl.stop();
      }
      return;
    }
    final durMs = widget.videoDurationMs > 0 ? widget.videoDurationMs : 5000;
    _videoSmoothCtrl.duration = Duration(milliseconds: durMs);
    if ((_videoSmoothCtrl.value - override).abs() > 0.04 ||
        !widget.videoPlaying) {
      _videoSmoothCtrl.value = override.clamp(0.0, 1.0);
    }
    if (widget.videoPlaying && override < 1.0) {
      if (!_videoSmoothCtrl.isAnimating) {
        _videoSmoothCtrl.forward(from: _videoSmoothCtrl.value);
      }
    } else if (_videoSmoothCtrl.isAnimating) {
      _videoSmoothCtrl.stop();
    }
  }

  @override
  void dispose() {
    _videoSmoothCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Animation<double> effectiveAnim = widget.overrideFraction != null
        ? _videoSmoothCtrl
        : widget.progress;
    return AnimatedBuilder(
      animation: effectiveAnim,
      builder: (context, _) {
        final currentVal = effectiveAnim.value.clamp(0.0, 1.0);
        return Row(
          children: List<Widget>.generate(widget.segmentCount, (i) {
            final fill = i < widget.currentIndex
                ? 1.0
                : (i == widget.currentIndex ? currentVal : 0.0);
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: i == widget.segmentCount - 1 ? 0 : 4,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: SizedBox(
                    height: 2.6,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        ColoredBox(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                        if (fill > 0)
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: fill,
                            child: const ColoredBox(color: Colors.white),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

class _StoryGlassIconButton extends StatefulWidget {
  const _StoryGlassIconButton({
    required this.palette,
    required this.baseColor,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final Color baseColor;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_StoryGlassIconButton> createState() => _StoryGlassIconButtonState();
}

class _StoryGlassIconButtonState extends State<_StoryGlassIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _hovered ? 1.06 : 1.0,
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOutCubic,
            child: GlassSurface(
              palette: widget.palette,
              baseColor: widget.baseColor,
              surfaceStyle: widget.surfaceStyle,
              outlineStyle: widget.outlineStyle,
              borderRadius: BorderRadius.circular(18),
              width: 34,
              height: 34,
              child: Center(
                child: SolarIcon(
                  widget.icon,
                  size: 17,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StoryNavPill extends StatefulWidget {
  const _StoryNavPill({
    required this.palette,
    required this.baseColor,
    required this.surfaceStyle,
    required this.outlineStyle,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final ExteraPalette palette;
  final Color baseColor;
  final GlassSurfaceStyle surfaceStyle;
  final GlassOutlineStyle outlineStyle;
  final String icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_StoryNavPill> createState() => _StoryNavPillState();
}

class _StoryNavPillState extends State<_StoryNavPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return const SizedBox(width: 44, height: 44);
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _hovered ? 1.06 : 1.0,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: GlassSurface(
              palette: widget.palette,
              baseColor: widget.baseColor,
              surfaceStyle: widget.surfaceStyle,
              outlineStyle: widget.outlineStyle,
              borderRadius: BorderRadius.circular(22),
              width: 44,
              height: 44,
              child: Center(
                child: SolarIcon(
                  widget.icon,
                  size: 20,
                  color: _hovered
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.82),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReactionPillButton extends StatefulWidget {
  const _ReactionPillButton({
    required this.emoji,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final String emoji;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  State<_ReactionPillButton> createState() => _ReactionPillButtonState();
}

class _ReactionPillButtonState extends State<_ReactionPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return ExteraBouncePop(
      triggerKey: '${widget.emoji}:${widget.selected}',
      peakScale: 1.24,
      child: ExteraSpringTap(
        pressScale: 0.90,
        onTap: widget.onTap,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: _hovered ? 1.16 : 1.0,
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 110),
          ),
          curve: ExteraSprings.snappy,
          child: AnimatedContainer(
            duration: ExteraMotion.duration(
              context,
              const Duration(milliseconds: 130),
            ),
            width: 30,
            height: 28,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: widget.selected
                  ? widget.accentColor.withValues(alpha: 0.32)
                  : (_hovered
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.transparent),
              borderRadius: BorderRadius.circular(14),
              border: widget.selected
                  ? Border.all(
                      color: widget.accentColor.withValues(alpha: 0.85),
                      width: 1.0,
                    )
                  : null,
            ),
            alignment: Alignment.center,
            child: AppleEmojiGlyph(
              emoji: widget.emoji,
              size: 17,
            ),
          ),
        ),
      ),
    );
  }
}
