part of '../message_bubble.dart';

class _MessageEffectBadge extends StatefulWidget {
  const _MessageEffectBadge({
    required this.emoji,
    required this.isOut,
    required this.palette,
    required this.animate,
    this.onTap,
  });

  final String emoji;
  final bool isOut;
  final ExteraPalette palette;
  final bool animate;
  final VoidCallback? onTap;

  @override
  State<_MessageEffectBadge> createState() => _MessageEffectBadgeState();
}

class _MessageEffectBadgeState extends State<_MessageEffectBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerCtrl;
  bool _tickerEnabled = true;

  bool get _shouldAnimate =>
      widget.animate &&
      _tickerEnabled &&
      PerformanceController.instance.policy.isUltra;

  void _syncAnimation() {
    if (_shouldAnimate && !_shimmerCtrl.isAnimating) {
      _shimmerCtrl.repeat(reverse: true);
    } else if (!_shouldAnimate && _shimmerCtrl.isAnimating) {
      _shimmerCtrl.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    PerformanceController.instance.addListener(_syncAnimation);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.of(context);
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _MessageEffectBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  @override
  void dispose() {
    PerformanceController.instance.removeListener(_syncAnimation);
    _shimmerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bgBase = widget.isOut
        ? Colors.white.withValues(alpha: 0.16)
        : p.accentSoft;

    return Tooltip(
      message: 'Replay message effect',
      child: ExteraSpringTap(
        enabled: widget.onTap != null,
        pressScale: 0.88,
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _shimmerCtrl,
          builder: (context, child) {
            final glow = _shouldAnimate
                ? (0.12 + 0.16 * _shimmerCtrl.value)
                : 0.14;
            return Container(
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: bgBase,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: (widget.isOut ? Colors.white : p.accent)
                      .withValues(alpha: glow),
                  width: 0.75,
                ),
              ),
              alignment: Alignment.center,
              child: child,
            );
          },
          child: widget.emoji.isNotEmpty
              ? AppleEmojiGlyph(emoji: widget.emoji, size: 12)
              : SolarIcon(
                  'star',
                  size: 11,
                  color: widget.isOut ? Colors.white : p.accent,
                ),
        ),
      ),
    );
  }
}

class _MessageEffectBurstOverlay extends StatefulWidget {
  const _MessageEffectBurstOverlay({
    required this.burstSeq,
    required this.emoji,
    required this.accent,
    required this.animate,
    required this.child,
  });

  final int burstSeq;
  final String emoji;
  final Color accent;
  final bool animate;
  final Widget child;

  @override
  State<_MessageEffectBurstOverlay> createState() =>
      _MessageEffectBurstOverlayState();
}

class _MessageEffectBurstOverlayState
    extends State<_MessageEffectBurstOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  int _seed = 1;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 880),
    );
    if (widget.burstSeq > 0 && widget.animate) {
      _playBurst();
    }
  }

  @override
  void didUpdateWidget(covariant _MessageEffectBurstOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.burstSeq != oldWidget.burstSeq &&
        widget.burstSeq > 0 &&
        widget.animate) {
      _playBurst();
    }
  }

  void _playBurst() {
    _seed = widget.burstSeq * 7919 + widget.emoji.hashCode;
    _ctrl.forward(from: 0.0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) {
                if (!_ctrl.isAnimating && _ctrl.value == 0.0) {
                  return const SizedBox.shrink();
                }
                if (_ctrl.isCompleted) {
                  return const SizedBox.shrink();
                }
                final t = Curves.easeOutCubic.transform(_ctrl.value);
                final fade = (1.0 - ((_ctrl.value - 0.55) / 0.45).clamp(0.0, 1.0))
                    .clamp(0.0, 1.0);
                return Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _EffectBurstPainter(
                          t: t,
                          opacity: fade,
                          accent: widget.accent,
                          seed: _seed,
                        ),
                      ),
                    ),
                    for (var i = 0; i < 6; i++)
                      Positioned.fill(
                        child: Align(
                          alignment: Alignment(
                            math.cos((i / 6.0) * math.pi * 2 + 0.3) *
                                (0.35 + t * 0.85),
                            math.sin((i / 6.0) * math.pi * 2 + 0.3) *
                                (0.35 + t * 0.85),
                          ),
                          child: Opacity(
                            opacity: fade,
                            child: Transform.scale(
                              scale: 0.6 + 0.65 * math.sin(t * math.pi),
                              child: widget.emoji.isNotEmpty
                                  ? AppleEmojiGlyph(
                                      emoji: widget.emoji,
                                      size: 15,
                                    )
                                  : SolarIcon(
                                      'star',
                                      size: 13,
                                      color: widget.accent,
                                    ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _EffectBurstPainter extends CustomPainter {
  const _EffectBurstPainter({
    required this.t,
    required this.opacity,
    required this.accent,
    required this.seed,
  });

  final double t;
  final double opacity;
  final Color accent;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || opacity <= 0.01) {
      return;
    }
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final maxR = math.max(size.width, size.height) * 0.62;
    final rng = math.Random(seed);
    final paint = Paint()..style = PaintingStyle.fill;
    const colors = <Color>[
      Color(0xFFF5A623),
      Color(0xFFFF5E7E),
      Color(0xFF4CD964),
      Color(0xFF5AC8FA),
      Color(0xFFAF52DE),
    ];

    for (var i = 0; i < 20; i++) {
      final angle = (i / 20.0) * math.pi * 2 + (rng.nextDouble() - 0.5) * 0.3;
      final dist = maxR * (0.25 + 0.85 * rng.nextDouble()) * t;
      final radius = (1.6 + rng.nextDouble() * 2.2) * (1.0 - t * 0.35);
      final pos = Offset(
        center.dx + math.cos(angle) * dist,
        center.dy + math.sin(angle) * dist,
      );
      final c = i % 3 == 0 ? accent : colors[i % colors.length];
      paint.color = c.withValues(alpha: opacity * 0.9);
      canvas.drawCircle(pos, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _EffectBurstPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.opacity != opacity ||
      oldDelegate.seed != seed;
}

class _AnimatedSpoilerTextSpan extends StatefulWidget {
  const _AnimatedSpoilerTextSpan({
    required this.text,
    required this.style,
    required this.particleColor,
    required this.animate,
    required this.onReveal,
  });

  final String text;
  final TextStyle style;
  final Color particleColor;
  final bool animate;
  final VoidCallback onReveal;

  @override
  State<_AnimatedSpoilerTextSpan> createState() =>
      _AnimatedSpoilerTextSpanState();
}

class _AnimatedSpoilerTextSpanState extends State<_AnimatedSpoilerTextSpan>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _revealing = false;
  bool _tickerEnabled = true;
  Timer? _revealTimer;

  void _syncAnimation() {
    final shouldRun = widget.animate &&
        !_revealing &&
        _tickerEnabled &&
        PerformanceController.instance.policy.isUltra;
    if (shouldRun && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!shouldRun && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    PerformanceController.instance.addListener(_syncAnimation);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.of(context);
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _AnimatedSpoilerTextSpan oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  @override
  void dispose() {
    PerformanceController.instance.removeListener(_syncAnimation);
    _revealTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _triggerReveal() {
    if (_revealing) {
      return;
    }
    setState(() => _revealing = true);
    final delay = ExteraMotion.animationsEnabled(context)
        ? const Duration(milliseconds: 160)
        : Duration.zero;
    if (delay == Duration.zero) {
      widget.onReveal();
    } else {
      _revealTimer = Timer(delay, () {
        if (mounted) {
          widget.onReveal();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fadeDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 160),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _triggerReveal,
        child: SelectionContainer.disabled(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                AnimatedOpacity(
                  opacity: _revealing ? 1.0 : 0.0,
                  duration: fadeDuration,
                  curve: Curves.easeOutCubic,
                  child: Text(widget.text, style: widget.style),
                ),
                AnimatedOpacity(
                  opacity: _revealing ? 0.0 : 1.0,
                  duration: fadeDuration,
                  curve: Curves.easeOutCubic,
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      if (PerformanceController.instance.policy.allowChromeBlur)
                        ImageFiltered(
                          imageFilter:
                              ui.ImageFilter.blur(sigmaX: 5.5, sigmaY: 5.5),
                          child: Text(widget.text, style: widget.style),
                        )
                      else
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: widget.particleColor.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Opacity(
                            opacity: 0.0,
                            child: Text(widget.text, style: widget.style),
                          ),
                        ),
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _SpoilerNoiseFieldPainter(
                              progress: _ctrl,
                              color: widget.particleColor,
                              seed: widget.text.hashCode,
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _SpoilerNoiseFieldPainter extends CustomPainter {
  _SpoilerNoiseFieldPainter({
    required this.progress,
    required this.color,
    required this.seed,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final paint = Paint()..style = PaintingStyle.fill;
    final count =
        math.max(10, (size.width * size.height / 30).round().clamp(10, 84));
    final t = progress.value * math.pi * 2;
    var state = seed == 0 ? 1337 : seed;
    for (var i = 0; i < count; i++) {
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final fx = (state % 1000) / 1000.0;
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final fy = (state % 1000) / 1000.0;
      final phase = (i * 0.6180339887) * math.pi * 2;
      final twinkle = 0.5 + 0.5 * math.sin(t * (1 + (i % 2)) + phase);
      final alpha = 0.18 + 0.72 * twinkle * twinkle;
      final dx = (fx * size.width) + math.sin(t * 0.7 + phase) * 2.0;
      final dy = (fy * size.height) + math.cos(t * 0.7 + phase) * 2.0;
      paint.color = color.withValues(alpha: alpha);
      canvas.drawCircle(
        Offset(dx.clamp(0, size.width), dy.clamp(0, size.height)),
        0.95 + (i % 3) * 0.35,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpoilerNoiseFieldPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.seed != seed;
}

class _InlineCurrencyHighlightPill extends StatefulWidget {
  const _InlineCurrencyHighlightPill({
    required this.text,
    required this.match,
    required this.palette,
    required this.isOut,
    required this.textStyle,
    required this.onTapRect,
  });

  final String text;
  final CurrencyMatch match;
  final ExteraPalette palette;
  final bool isOut;
  final TextStyle textStyle;
  final ValueChanged<Rect> onTapRect;

  @override
  State<_InlineCurrencyHighlightPill> createState() =>
      _InlineCurrencyHighlightPillState();
}

class _InlineCurrencyHighlightPillState
    extends State<_InlineCurrencyHighlightPill> {
  bool _hovered = false;

  void _handleTap() {
    final ro = context.findRenderObject();
    if (ro is RenderBox && ro.hasSize) {
      final topLeft = ro.localToGlobal(Offset.zero);
      widget.onTapRect(topLeft & ro.size);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bgAlpha = widget.isOut
        ? (_hovered ? 0.26 : 0.16)
        : (_hovered ? 0.20 : 0.11);
    final pillBg = (widget.isOut ? Colors.white : p.accent)
        .withValues(alpha: bgAlpha);

    return Tooltip(
      message: widget.match.formattedResult,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
            decoration: BoxDecoration(
              color: pillBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              widget.text,
              style: widget.textStyle,
            ),
          ),
        ),
      ),
    );
  }
}
