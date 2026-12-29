part of '../bubble_media.dart';

class BubbleReactionsRow extends StatelessWidget {
  const BubbleReactionsRow({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.isVisualOnly,
    required this.metaReserveWidth,
    required this.forPreview,
    this.padding,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool isVisualOnly;
  final double metaReserveWidth;
  final bool forPreview;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final animateCe = !forPreview &&
        store.coreSettings.isAnimationEnabled(PowerSavingBits.emojiChat);

    return SelectionContainer.disabled(
      child: Padding(
        padding: padding ??
            EdgeInsets.fromLTRB(
              10,
              isVisualOnly ? 6 : 4,
              isVisualOnly ? 10 : metaReserveWidth + 10,
              6,
            ),
        child: Wrap(
          spacing: 5,
          runSpacing: 4,
          children: <Widget>[
            for (final r in message.reactions)
              MouseRegion(
                cursor: forPreview
                    ? MouseCursor.defer
                    : SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: forPreview
                      ? null
                      : () => store.toggleReaction(
                            message,
                            r.customId != 0 ? 'custom:${r.customId}' : r.emoji,
                          ),
                  child: Container(
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: r.chosen
                          ? (isOut
                              ? Colors.white.withValues(alpha: 0.25)
                              : p.accentSoft)
                          : textColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (r.customId != 0) ...<Widget>[
                          AnimatedCustomEmoji(
                            store: store,
                            docId: r.customId,
                            fallbackEmoji:
                                (r.emoji.isNotEmpty && r.emoji != '*')
                                    ? r.emoji
                                    : '',
                            size: 18,
                            animate: animateCe,
                            fallbackStyle: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ] else if (r.emoji == '*' || r.emoji.isEmpty) ...<Widget>[
                          SolarIcon(
                            'star',
                            size: 14.5,
                            color: r.chosen
                                ? (isOut ? Colors.white : const Color(0xFFFFB74D))
                                : const Color(0xFFFFB74D),
                          ),
                          const SizedBox(width: 3.5),
                        ] else ...<Widget>[
                          AppleEmojiGlyph(
                            emoji: r.emoji,
                            size: 18,
                            style: TextStyle(
                              color: textColor,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          '${r.count}',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CircularProgressRingPainter extends CustomPainter {
  const _CircularProgressRingPainter({
    required this.progress01,
    required this.color,
    required this.trackColor,
  });

  final double progress01;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = 3.0;
    final rect = Rect.fromLTWH(
      stroke * 0.5 + 1.5,
      stroke * 0.5 + 1.5,
      size.width - stroke - 3.0,
      size.height - stroke - 3.0,
    );
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (progress01 > 0.002) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress01.clamp(0.0, 1.0),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CircularProgressRingPainter oldDelegate) {
    return oldDelegate.progress01 != progress01 ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor;
  }
}

class BubbleAnimatedSpoilerOverlay extends StatefulWidget {
  const BubbleAnimatedSpoilerOverlay({
    super.key,
    required this.revealed,
    required this.animate,
    required this.seed,
    required this.fontFamily,
    this.showLabel = true,
  });

  final bool revealed;
  final bool animate;
  final int seed;
  final String fontFamily;
  final bool showLabel;

  @override
  State<BubbleAnimatedSpoilerOverlay> createState() =>
      _BubbleAnimatedSpoilerOverlayState();
}

class _BubbleAnimatedSpoilerOverlayState
    extends State<BubbleAnimatedSpoilerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _tickerEnabled = true;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    PerformanceController.instance.addListener(_syncTicker);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.of(context);
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant BubbleAnimatedSpoilerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  void _syncTicker() {
    final shouldRun = widget.animate &&
        !widget.revealed &&
        _tickerEnabled &&
        PerformanceController.instance.policy.isUltra;
    if (shouldRun && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!shouldRun && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    PerformanceController.instance.removeListener(_syncTicker);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fadeDuration = ExteraMotion.duration(
      context,
      ExteraSprings.smoothDuration,
    );
    final allowChromeBlur =
        PerformanceController.instance.policy.allowChromeBlur;
    return IgnorePointer(
      ignoring: widget.revealed,
      child: AnimatedOpacity(
        opacity: widget.revealed ? 0.0 : 1.0,
        duration: fadeDuration,
        curve: Curves.easeOutCubic,
        child: ClipRect(
          child: exteraOptionalBlur(
            enabled: allowChromeBlur,
            sigmaX: 22,
            sigmaY: 22,
            child: Container(
              color: allowChromeBlur
                  ? Colors.black.withValues(alpha: 0.30)
                  : const Color(0xFF181C24),
              child: CustomPaint(
                painter: _AnimatedSpoilerPainter(
                  progress: _ctrl,
                  seed: widget.seed,
                ),
                child: widget.showLabel
                    ? Center(
                        child: BubbleFrostedBadge(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const SolarIcon(
                                'eye',
                                size: 13,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Tap to reveal',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnimatedSpoilerPainter extends CustomPainter {
  _AnimatedSpoilerPainter({
    required this.progress,
    required this.seed,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final dotPaint = Paint()..style = PaintingStyle.fill;
    final starPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..strokeCap = StrokeCap.round;
    final count = ((size.width * size.height) / 520).round().clamp(36, 150);
    final t = progress.value * math.pi * 2;
    var state = seed == 0 ? 7919 : seed;

    for (var i = 0; i < count; i++) {
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final fx = (state % 1000) / 1000.0;
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final fy = (state % 1000) / 1000.0;
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final speedMult = 1 + (state % 3);
      final phase = (i * 0.6180339887) * math.pi * 2;

      final twinkle = 0.5 + 0.5 * math.sin(t * speedMult + phase);
      final alpha = (0.14 + 0.72 * twinkle * twinkle).clamp(0.0, 1.0);
      final driftX = math.sin(t + phase * 0.7) * 3.5;
      final driftY = math.cos(t + phase * 1.1) * 3.5;
      final x = ((fx * size.width) + driftX).clamp(0.0, size.width);
      final y = ((fy * size.height) + driftY).clamp(0.0, size.height);
      final r = 0.75 + (i % 4) * 0.38;

      if (i % 9 == 0) {
        final arm = r * (1.8 + 0.9 * twinkle);
        starPaint.color = Colors.white.withValues(alpha: alpha * 0.9);
        canvas.drawLine(Offset(x - arm, y), Offset(x + arm, y), starPaint);
        canvas.drawLine(Offset(x, y - arm), Offset(x, y + arm), starPaint);
      } else {
        dotPaint.color = Colors.white.withValues(alpha: alpha);
        canvas.drawCircle(Offset(x, y), r, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AnimatedSpoilerPainter oldDelegate) =>
      oldDelegate.seed != seed;
}
