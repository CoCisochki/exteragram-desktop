part of '../gift_visual_helpers.dart';

const Color _kRatingBlue = Color(0xFF2A82F0);

String _formatCompactRating(int n) {
  final abs = n.abs();
  final sign = n < 0 ? '-' : '';
  if (abs >= 1000000) {
    final m = abs / 1000000.0;
    final rounded = (m * 10).round() / 10.0;
    final str = rounded == rounded.truncateToDouble()
        ? rounded.toInt().toString()
        : rounded.toStringAsFixed(1);
    return '$sign${str}M';
  }
  if (abs >= 1000) {
    final k = abs / 1000.0;
    final rounded = (k * 10).round() / 10.0;
    final str = rounded == rounded.truncateToDouble()
        ? rounded.toInt().toString()
        : rounded.toStringAsFixed(1);
    return '$sign${str}K';
  }
  return '$n';
}

Future<void> showStarRatingModal(
  BuildContext context, {
  required ExteraPalette palette,
  PeerInfo? peerInfo,
  int? level,
  int? stars,
  int? nextLevelStars,
  int? thisLevelStars,
  int? pendingLevel,
  int? pendingStars,
  int? pendingNextStars,
  int? pendingDate,
  String? peerName,
  bool? isSelf,
  String? fontFamily,
  ExteraConfig? config,
}) {
  final cfg = config ?? ExteraConfig.defaults();
  final effLevel = level ?? peerInfo?.starsRatingLevel ?? 0;
  final effStars = stars ?? peerInfo?.starsRatingStars ?? 0;
  final effNextStars = nextLevelStars ?? peerInfo?.starsRatingNextStars ?? 0;
  final effThisLevelStars =
      thisLevelStars ?? peerInfo?.starsRatingThisLevelStars ?? 0;
  final effPendingLevel =
      pendingLevel ?? peerInfo?.starsRatingPendingLevel ?? 0;
  final effPendingStars =
      pendingStars ?? peerInfo?.starsRatingPendingStars ?? 0;
  final effPendingNextStars =
      pendingNextStars ?? peerInfo?.starsRatingPendingNextStars ?? 0;
  final effPendingDate =
      pendingDate ?? peerInfo?.starsRatingPendingDate ?? 0;
  final effPeerName = peerName ?? peerInfo?.title ?? '';
  final effIsSelf = isSelf ?? peerInfo?.isSelf ?? true;

  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black54,
    builder: (dlgCtx) => ExteraDialogShell(
      palette: palette,
      config: cfg,
      title: '',
      width: 400,
      maxHeight: 590,
      fontFamily: fontFamily,
      child: _StarRatingDialogBody(
        palette: palette,
        fontFamily: fontFamily,
        level: effLevel,
        stars: effStars,
        nextStars: effNextStars,
        thisLevelStars: effThisLevelStars,
        pendingLevel: effPendingLevel,
        pendingStars: effPendingStars,
        pendingNextStars: effPendingNextStars,
        pendingDate: effPendingDate,
        peerName: effPeerName,
        isSelf: effIsSelf,
        onClose: () => Navigator.of(dlgCtx).pop(),
      ),
    ),
  );
}

class _StarRatingDialogBody extends StatefulWidget {
  const _StarRatingDialogBody({
    required this.palette,
    required this.fontFamily,
    required this.level,
    required this.stars,
    required this.nextStars,
    required this.thisLevelStars,
    required this.pendingLevel,
    required this.pendingStars,
    required this.pendingNextStars,
    required this.pendingDate,
    required this.peerName,
    required this.isSelf,
    required this.onClose,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final int level;
  final int stars;
  final int nextStars;
  final int thisLevelStars;
  final int pendingLevel;
  final int pendingStars;
  final int pendingNextStars;
  final int pendingDate;
  final String peerName;
  final bool isSelf;
  final VoidCallback onClose;

  @override
  State<_StarRatingDialogBody> createState() => _StarRatingDialogBodyState();
}

class _StarRatingDialogBodyState extends State<_StarRatingDialogBody>
    with TickerProviderStateMixin {
  bool _previewPending = false;
  bool _initialized = false;

  late final AnimationController _entranceCtrl;
  late final AnimationController _barCtrl;
  late final AnimationController _shimmerCtrl;

  double _fromProgress = 0.0;
  double _toProgress = 0.0;
  double _direction = 1.0;
  int _fromStars = 0;
  int _toStars = 0;

  @override
  void initState() {
    super.initState();
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
    );
    _barCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
  }

  void _syncShimmer() {
    final allow =
        TickerMode.of(context) && ExteraMotion.animationsEnabled(context);
    if (allow && !_shimmerCtrl.isAnimating) {
      _shimmerCtrl.repeat();
    } else if (!allow && _shimmerCtrl.isAnimating) {
      _shimmerCtrl.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final metrics = _computeMetrics(_previewPending);
      _fromProgress = 0.0;
      _toProgress = metrics.progress;
      _fromStars = 0;
      _toStars = metrics.activeStars;
      _direction = 1.0;
      final reduceMotion = ExteraMotion.duration(
            context,
            const Duration(milliseconds: 650),
          ) ==
          Duration.zero;
      if (reduceMotion) {
        _entranceCtrl.value = 1.0;
        _barCtrl.value = 1.0;
      } else {
        _entranceCtrl.forward();
        _barCtrl.forward();
      }
    }
    _syncShimmer();
  }

  @override
  void didUpdateWidget(covariant _StarRatingDialogBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncShimmer();
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    _barCtrl.dispose();
    _shimmerCtrl.dispose();
    super.dispose();
  }

  ({
    int activeLevel,
    int activeStars,
    int activeNextStars,
    double progress,
  }) _computeMetrics(bool previewPending) {
    final activeLevel = previewPending && widget.pendingLevel > 0
        ? widget.pendingLevel
        : widget.level;
    final activeStars = previewPending && widget.pendingStars > 0
        ? widget.pendingStars
        : widget.stars;
    final activeNextStars = previewPending && widget.pendingNextStars > 0
        ? widget.pendingNextStars
        : widget.nextStars;
    final int activeMinStars;
    if (!previewPending) {
      activeMinStars = widget.thisLevelStars;
    } else if (activeLevel == widget.level) {
      activeMinStars = widget.thisLevelStars;
    } else if (activeLevel == widget.level + 1 && widget.nextStars > 0) {
      activeMinStars = widget.nextStars;
    } else {
      activeMinStars = 0;
    }
    final double progress;
    if (activeNextStars > activeMinStars) {
      progress = ((activeStars - activeMinStars) /
              (activeNextStars - activeMinStars))
          .clamp(0.0, 1.0);
    } else if (activeNextStars > 0) {
      progress = (activeStars / activeNextStars).clamp(0.0, 1.0);
    } else {
      progress = 1.0;
    }
    return (
      activeLevel: activeLevel,
      activeStars: activeStars,
      activeNextStars: activeNextStars,
      progress: progress,
    );
  }

  void _togglePreview() {
    final eased = Curves.easeOutCubic.transform(_barCtrl.value);
    final curProg =
        ui.lerpDouble(_fromProgress, _toProgress, eased) ?? _toProgress;
    final curStars =
        (_fromStars + (_toStars - _fromStars) * eased).round();
    final nextPreview = !_previewPending;
    final nextMetrics = _computeMetrics(nextPreview);
    setState(() {
      _previewPending = nextPreview;
      _fromProgress = curProg;
      _toProgress = nextMetrics.progress;
      _fromStars = curStars;
      _toStars = nextMetrics.activeStars;
      _direction = (nextMetrics.progress >= curProg) ? 1.0 : -1.0;
    });
    final dur = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 650),
    );
    if (dur == Duration.zero) {
      _barCtrl.value = 1.0;
    } else {
      _barCtrl.forward(from: 0.0);
    }
  }

  double _measurePillWidth(String label, String? fontFamily) {
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontSize: 13.0,
          fontWeight: FontWeight.w700,
          height: 1.1,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return tp.width + 22.0 + 14.0 + 5.0;
  }

  Widget _staggeredReveal({
    required double start,
    required double end,
    required Widget child,
  }) {
    final anim = CurvedAnimation(
      parent: _entranceCtrl,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (context, inner) {
        final t = anim.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0.0, (1.0 - t) * 14.0),
            child: inner,
          ),
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final metrics = _computeMetrics(_previewPending);
    final activeLevel = metrics.activeLevel;
    final activeNextStars = metrics.activeNextStars;

    final hasPending = widget.pendingDate > 0;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final daysLeft =
        math.max(((widget.pendingDate - nowSec) + 43200) ~/ 86400, 1);
    final pendingDelta = math.max(0, widget.pendingStars - widget.stars);

    final trackBg = p.isDark
        ? const Color(0xFF2B2F37)
        : const Color(0xFFE7ECF2);
    final deductedColor = p.isDark
        ? const Color(0xFF474C56)
        : const Color(0xFF6B7280);

    final aboutCopy = (widget.isSelf || widget.peerName.trim().isEmpty)
        ? 'This rating reflects your activity on Telegram. It is based on:'
        : 'This rating reflects ${widget.peerName.trim()}\'s activity on Telegram. It is based on:';

    final cardAnim = CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOutCubic),
    );

    return AnimatedBuilder(
      animation: cardAnim,
      builder: (context, child) {
        final t = cardAnim.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 0.95 + 0.05 * t,
            child: child,
          ),
        );
      },
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            LayoutBuilder(
              builder: (context, constraints) {
                final barW = constraints.maxWidth;
                return AnimatedBuilder(
                  animation: Listenable.merge(<Listenable>[
                    _barCtrl,
                    _shimmerCtrl,
                  ]),
                  builder: (context, _) {
                    final rawT = _barCtrl.value;
                    final easedT = Curves.easeOutCubic.transform(rawT);
                    final animProgress = (ui.lerpDouble(
                              _fromProgress,
                              _toProgress,
                              easedT,
                            ) ??
                            _toProgress)
                        .clamp(0.0, 1.0);
                    final animStars = (_fromStars +
                            (_toStars - _fromStars) * easedT)
                        .round();
                    final pillLabel = activeNextStars > 0
                        ? '${_formatCompactRating(animStars)}/${_formatCompactRating(activeNextStars)}'
                        : _formatCompactRating(animStars);
                    final double pillW = _measurePillWidth(pillLabel, ff)
                        .clamp(60.0, math.max(60.0, barW))
                        .toDouble();

                    final double fillW =
                        (barW * animProgress).clamp(0.0, barW).toDouble();
                    final double tipX =
                        fillW.clamp(12.0, math.max(12.0, barW - 12.0)).toDouble();
                    final double pillLeft = (tipX - pillW * 0.5)
                        .clamp(0.0, math.max(0.0, barW - pillW))
                        .toDouble();

                    final double tilt = _barCtrl.isAnimating
                        ? math.sin(rawT * math.pi * 2.2) *
                            (1.0 - rawT) *
                            _direction *
                            0.14
                        : 0.0;
                    final double bounceY = _barCtrl.isAnimating
                        ? -math.sin(rawT * math.pi) * 2.6
                        : 0.0;
                    final double bubbleScale = _barCtrl.isAnimating
                        ? 1.0 + math.sin(rawT * math.pi) * 0.045
                        : 1.0;

                    final shimmerPhase = _shimmerCtrl.value;
                    final double crownPulse = _shimmerCtrl.isAnimating
                        ? 1.0 +
                            0.06 *
                                math
                                    .sin(shimmerPhase * math.pi * 2.0)
                                    .clamp(0.0, 1.0)
                        : 1.0;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SizedBox(
                          height: 40,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: <Widget>[
                              Positioned(
                                left: pillLeft,
                                top: 0,
                                child: Transform(
                                  alignment: Alignment.bottomCenter,
                                  transform: Matrix4.identity()
                                    ..translate(0.0, bounceY)
                                    ..rotateZ(tilt)
                                    ..scale(bubbleScale),
                                  child: SizedBox(
                                    width: pillW,
                                    height: 34,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: <Widget>[
                                        Positioned(
                                          left: 0,
                                          right: 0,
                                          top: 0,
                                          height: 28,
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(18),
                                            child: DecoratedBox(
                                              decoration: const BoxDecoration(
                                                color: _kRatingBlue,
                                              ),
                                              child: Stack(
                                                alignment: Alignment.center,
                                                children: <Widget>[
                                                  if (_shimmerCtrl.isAnimating)
                                                    Positioned.fill(
                                                      child: FractionalTranslation(
                                                        translation: Offset(
                                                          -1.4 +
                                                              shimmerPhase *
                                                                  2.8,
                                                          0.0,
                                                        ),
                                                        child: DecoratedBox(
                                                          decoration:
                                                              BoxDecoration(
                                                            gradient:
                                                                LinearGradient(
                                                              begin: Alignment
                                                                  .centerLeft,
                                                              end: Alignment
                                                                  .centerRight,
                                                              colors: <Color>[
                                                                Colors.white
                                                                    .withValues(
                                                                  alpha: 0.0,
                                                                ),
                                                                Colors.white
                                                                    .withValues(
                                                                  alpha: 0.22,
                                                                ),
                                                                Colors.white
                                                                    .withValues(
                                                                  alpha: 0.0,
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  Padding(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 11,
                                                      vertical: 5.5,
                                                    ),
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: <Widget>[
                                                        Transform.scale(
                                                          scale: crownPulse,
                                                          child:
                                                              const SolarIcon(
                                                            'filter_crown',
                                                            size: 14,
                                                            color: Colors.white,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            width: 5),
                                                        Text(
                                                          pillLabel,
                                                          style: TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 13.0,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            height: 1.1,
                                                            fontFamily: ff,
                                                            fontFamilyFallback:
                                                                ExteraTypography
                                                                    .fallbackChain,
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
                                        Positioned(
                                          top: 26,
                                          left: (tipX - pillLeft - 6.0).clamp(
                                            8.0,
                                            math.max(8.0, pillW - 20.0),
                                          ),
                                          child: const CustomPaint(
                                            size: Size(12, 6),
                                            painter: _TriangleDownPainter(
                                              color: _kRatingBlue,
                                            ),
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
                        ClipRRect(
                          borderRadius: BorderRadius.circular(15),
                          child: SizedBox(
                            height: 30,
                            width: barW,
                            child: Stack(
                              fit: StackFit.expand,
                              children: <Widget>[
                                ColoredBox(color: trackBg),
                                _RatingBarLabels(
                                  leftText: 'Level $activeLevel',
                                  rightText: 'Level ${activeLevel + 1}',
                                  leftColor: p.textPrimary,
                                  rightColor: p.textSecondary,
                                  fontFamily: ff,
                                ),
                                ClipRect(
                                  clipper: _WidthClipper(width: fillW),
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                      color: _kRatingBlue,
                                    ),
                                    child: _RatingBarLabels(
                                      leftText: 'Level $activeLevel',
                                      rightText: 'Level ${activeLevel + 1}',
                                      leftColor: Colors.white,
                                      rightColor: Colors.white,
                                      fontFamily: ff,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
            if (hasPending) ...<Widget>[
              const SizedBox(height: 12),
              _staggeredReveal(
                start: 0.12,
                end: 0.48,
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.6,
                      height: 1.38,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                    children: <InlineSpan>[
                      TextSpan(
                        text:
                            'This rating will update in $daysLeft ${daysLeft == 1 ? 'day' : 'days'}.\n$pendingDelta ${pendingDelta == 1 ? 'point is' : 'points are'} pending. ',
                      ),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.baseline,
                        baseline: TextBaseline.alphabetic,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _togglePreview,
                            child: Text(
                              _previewPending ? 'Back >' : 'Preview >',
                              style: TextStyle(
                                color: _kRatingBlue,
                                fontSize: 12.6,
                                fontWeight: FontWeight.w600,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: 16),
            _staggeredReveal(
              start: 0.16,
              end: 0.54,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AnimatedSwitcher(
                    duration: ExteraMotion.duration(
                      context,
                      const Duration(milliseconds: 220),
                    ),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeOutCubic,
                    child: Text(
                      _previewPending ? 'Future Rating' : 'Rating',
                      key: ValueKey<bool>(_previewPending),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 20.0,
                        fontWeight: FontWeight.w600,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    aboutCopy,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.0,
                      height: 1.35,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _staggeredReveal(
              start: 0.24,
              end: 0.62,
              child: _RatingRuleRow(
                palette: p,
                fontFamily: ff,
                icon: 'gift',
                title: 'Gifts from Telegram',
                pillLabel: 'ADDED',
                pillColor: _kRatingBlue,
                description:
                    '100% of the Stars spent on gifts purchased from Telegram.',
              ),
            ),
            const SizedBox(height: 12),
            _staggeredReveal(
              start: 0.34,
              end: 0.72,
              child: _RatingRuleRow(
                palette: p,
                fontFamily: ff,
                icon: 'settings_stars',
                title: 'Gifts and Posts from Users',
                pillLabel: 'ADDED',
                pillColor: _kRatingBlue,
                description:
                    '20% of the Stars spent on resold gifts, paid messages and channel posts.',
              ),
            ),
            const SizedBox(height: 12),
            _staggeredReveal(
              start: 0.44,
              end: 0.82,
              child: _RatingRuleRow(
                palette: p,
                fontFamily: ff,
                icon: 'history',
                title: 'Refunds and Conversions',
                pillLabel: 'DEDUCTED',
                pillColor: deductedColor,
                description:
                    '10x refunded Stars and 85% of gifts converted back to Stars.',
              ),
            ),
            const SizedBox(height: 20),
            _staggeredReveal(
              start: 0.52,
              end: 0.92,
              child: ExteraSpringTap(
                onTap: widget.onClose,
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: _kRatingBlue,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const SolarIcon(
                        'check_circle',
                        size: 17,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'Understood',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14.0,
                          fontWeight: FontWeight.w600,
                          fontFamily: ff,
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
