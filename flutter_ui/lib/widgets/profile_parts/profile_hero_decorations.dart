part of '../profile_modal.dart';

class ProfileBalancePill extends StatefulWidget {
  const ProfileBalancePill({
    super.key,
    required this.tonNano,
    required this.fontFamily,
    required this.onTap,
  });

  final int tonNano;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<ProfileBalancePill> createState() => _ProfileBalancePillState();
}

class _ProfileBalancePillState extends State<ProfileBalancePill> {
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: _hovered
                ? Colors.black.withValues(alpha: 0.34)
                : Colors.black.withValues(alpha: 0.24),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'Balance:',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                ),
              ),
              const SizedBox(width: 5),
              const SizedBox(
                width: 12,
                height: 12,
                child: CustomPaint(painter: _ProfileTonPainter()),
              ),
              const SizedBox(width: 4),
              Text(
                formatTonCompact(widget.tonNano),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.4,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                ),
              ),
              const SizedBox(width: 3),
              SolarIcon(
                'chevron_right',
                size: 13,
                color: Colors.white.withValues(alpha: 0.80),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileTonPainter extends CustomPainter {
  const _ProfileTonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.22, h * 0.14)
      ..lineTo(w * 0.78, h * 0.14)
      ..lineTo(w * 0.96, h * 0.42)
      ..lineTo(w * 0.50, h * 0.92)
      ..lineTo(w * 0.04, h * 0.42)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF9CD4FF)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _ProfileTonPainter oldDelegate) => false;
}

class ProfileBackgroundEmojiLayer extends StatelessWidget {
  const ProfileBackgroundEmojiLayer({
    super.key,
    required this.store,
    required this.emojiId,
    required this.heroCenter,
    required this.heroEdge,
  });

  final ChatStore store;
  final int emojiId;
  final Color heroCenter;
  final Color heroEdge;

  static const List<({double fx, double fy, double size, double alpha, double angle})>
      _slots = <({double fx, double fy, double size, double alpha, double angle})>[
    (fx: 0.08, fy: 0.18, size: 22, alpha: 0.24, angle: -0.25),
    (fx: 0.23, fy: 0.10, size: 18, alpha: 0.18, angle: 0.18),
    (fx: 0.36, fy: 0.14, size: 20, alpha: 0.20, angle: -0.14),
    (fx: 0.64, fy: 0.12, size: 20, alpha: 0.20, angle: 0.22),
    (fx: 0.78, fy: 0.10, size: 18, alpha: 0.18, angle: -0.18),
    (fx: 0.91, fy: 0.22, size: 22, alpha: 0.24, angle: 0.28),
    (fx: 0.14, fy: 0.44, size: 20, alpha: 0.22, angle: 0.16),
    (fx: 0.28, fy: 0.34, size: 18, alpha: 0.16, angle: -0.22),
    (fx: 0.72, fy: 0.34, size: 18, alpha: 0.16, angle: 0.20),
    (fx: 0.86, fy: 0.44, size: 20, alpha: 0.22, angle: -0.16),
    (fx: 0.06, fy: 0.68, size: 18, alpha: 0.18, angle: 0.26),
    (fx: 0.22, fy: 0.62, size: 16, alpha: 0.15, angle: -0.15),
    (fx: 0.78, fy: 0.62, size: 16, alpha: 0.15, angle: 0.14),
    (fx: 0.93, fy: 0.70, size: 18, alpha: 0.18, angle: -0.24),
  ];

  @override
  Widget build(BuildContext context) {
    if (emojiId == 0) {
      return CustomPaint(
        painter: _ProfileBackdropPatternPainter(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      );
    }
    final isVeryDark =
        heroCenter.computeLuminance() < 0.08 && heroEdge.computeLuminance() < 0.06;
    final tint = isVeryDark
        ? Colors.white.withValues(alpha: 0.85)
        : Colors.black.withValues(alpha: 0.85);
    return ValueListenableBuilder<int>(
      valueListenable: store.docThumbByIdNotifier(emojiId),
      builder: (context, _, __) {
        store.ensureDocThumbById(emojiId);
        final thumb = store.docThumbById(emojiId);
        return LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) {
              return const SizedBox.shrink();
            }
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                for (final slot in _slots)
                  Positioned(
                    left: (w * slot.fx) - (slot.size / 2),
                    top: (h * slot.fy) - (slot.size / 2),
                    child: IgnorePointer(
                      child: Transform.rotate(
                        angle: slot.angle,
                        child: Opacity(
                          opacity: slot.alpha,
                          child: ColorFiltered(
                            colorFilter: ColorFilter.mode(
                              tint,
                              BlendMode.srcIn,
                            ),
                            child: thumb != null
                                ? Image.memory(
                                    thumb,
                                    width: slot.size,
                                    height: slot.size,
                                    cacheWidth: 64,
                                    cacheHeight: 64,
                                    fit: BoxFit.contain,
                                    gaplessPlayback: true,
                                  )
                                : AnimatedCustomEmoji(
                                    store: store,
                                    docId: emojiId,
                                    size: slot.size,
                                    animate: false,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ProfileBackdropPatternPainter extends CustomPainter {
  const _ProfileBackdropPatternPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.30;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    const rings = <({double rx, double ry, int count, double base, double r})>[
      (rx: 74, ry: 52, count: 6, base: 0.3, r: 6.5),
      (rx: 126, ry: 88, count: 10, base: 0.6, r: 7.5),
      (rx: 184, ry: 122, count: 12, base: 0.15, r: 6.0),
    ];
    for (final ring in rings) {
      for (var i = 0; i < ring.count; i++) {
        final angle = ring.base + (i * math.pi * 2 / ring.count);
        final x = cx + math.cos(angle) * ring.rx;
        final y = cy + math.sin(angle) * ring.ry;
        if (y < 8 || y > size.height - 20) continue;
        final r = ring.r;
        final path = Path()
          ..moveTo(x, y - r)
          ..quadraticBezierTo(x + r * 0.2, y - r * 0.2, x + r, y)
          ..quadraticBezierTo(x + r * 0.2, y + r * 0.2, x, y + r)
          ..quadraticBezierTo(x - r * 0.2, y + r * 0.2, x - r, y)
          ..quadraticBezierTo(x - r * 0.2, y - r * 0.2, x, y - r)
          ..close();
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ProfileBackdropPatternPainter oldDelegate) =>
      oldDelegate.color != color;
}

({
  StarGiftItem? backdropGift,
  StarGiftItem? badgeGift,
  List<StarGiftItem> orbitingGifts,
}) prioritizeProfileGifts(List<StarGiftItem> gifts) {
  StarGiftItem? wornBackdrop;
  StarGiftItem? pinnedBackdrop;
  StarGiftItem? anyBackdrop;
  StarGiftItem? wornInStatusGift;

  for (final g in gifts) {
    final hasBackdrop = g.isUnique &&
        (g.backdropCenterColor != 0 ||
            g.backdropEdgeColor != 0 ||
            g.backdropCenter != 0 ||
            g.backdropEdge != 0);
    if (hasBackdrop) {
      if (g.worn && wornBackdrop == null) wornBackdrop = g;
      if (g.pinned && pinnedBackdrop == null) pinnedBackdrop = g;
      anyBackdrop ??= g;
    }
    if (g.wornInStatus && wornInStatusGift == null) {
      wornInStatusGift = g;
    }
  }

  int priority(StarGiftItem g) {
    if (g.worn && g.isUnique) return 0;
    if (g.pinned && g.isUnique) return 1;
    if (g.worn) return 2;
    if (g.pinned) return 3;
    return 4;
  }

  final orbiting = gifts
      .where((g) => g.docId != 0 && (g.pinned || g.worn || g.isUnique))
      .toList(growable: false)
    ..sort((a, b) => priority(a).compareTo(priority(b)));

  return (
    backdropGift: wornBackdrop ?? pinnedBackdrop ?? anyBackdrop,
    badgeGift: wornInStatusGift,
    orbitingGifts: orbiting.take(6).toList(growable: false),
  );
}

class ProfileFloatingGiftsOverlay extends StatelessWidget {
  const ProfileFloatingGiftsOverlay({
    super.key,
    required this.store,
    required this.gifts,
    required this.animate,
    required this.palette,
    this.peerId = 0,
    this.isOwner = false,
    this.surfaceKey = 'orbit',
    this.onTapGift,
  });

  final ChatStore store;
  final List<StarGiftItem> gifts;
  final bool animate;
  final ExteraPalette palette;
  final int peerId;
  final bool isOwner;
  final String surfaceKey;
  final ValueChanged<StarGiftItem>? onTapGift;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cx = w * 0.5;
        final compact = w < 300;
        final r1 = compact ? 74.0 : 94.0;
        final r2 = compact ? 98.0 : 138.0;
        final size = compact ? 24.0 : 28.0;
        final slots = <Offset>[
          Offset(cx - r2, 10),
          Offset(cx + r1, 2),
          Offset(cx - r1 + 6, 52),
          Offset(cx + r2, 34),
          Offset(cx - r2 - 6, 50),
          Offset(cx + r1 - 2, 58),
        ];
        return Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            for (var i = 0; i < gifts.length && i < slots.length; i++)
              Positioned(
                left: (slots[i].dx - size / 2)
                    .clamp(4.0, math.max(4.0, w - size - 4.0)),
                top: slots[i].dy,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      final g = gifts[i];
                      if (onTapGift != null) {
                        onTapGift!(g);
                      } else if (peerId != 0) {
                        StarGiftDetailModal.show(
                          context,
                          store,
                          g,
                          peerId: peerId,
                          isOwner: isOwner,
                        );
                      }
                    },
                    child: Opacity(
                      opacity: 0.94,
                      child: _GiftStickerPreview(
                        store: store,
                        gift: gifts[i],
                        size: size,
                        animate: animate,
                        palette: palette,
                        streamKey:
                            '$surfaceKey:$i:${gifts[i].savedId.isNotEmpty ? gifts[i].savedId : gifts[i].docId}',
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class ProfilePinnedGiftBadge extends StatelessWidget {
  const ProfilePinnedGiftBadge({
    super.key,
    required this.gift,
    required this.fontFamily,
    this.onTap,
    this.maxWidth = 190,
  });

  final StarGiftItem gift;
  final String? fontFamily;
  final VoidCallback? onTap;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final number = gift.num > 0 ? gift.num : gift.number;
    final label = number > 0 ? '${gift.title} #$number' : gift.title;
    final chip = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Colors.white.withValues(alpha: 0.22),
              Colors.black.withValues(alpha: 0.44),
            ],
          ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.34),
            width: 0.85,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: 11.2,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      ),
    );
    if (onTap == null) {
      return chip;
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: chip,
      ),
    );
  }
}

/// Positions [ProfilePinnedGiftBadge] directly centered over the worn gift /
/// emoji-status icon so the caption tracks the gift regardless of name length.
class AnchoredProfileGiftBadge extends StatefulWidget {
  const AnchoredProfileGiftBadge({
    super.key,
    required this.heroKey,
    required this.statusIconKey,
    required this.fallbackRowKey,
    required this.gift,
    required this.fontFamily,
    required this.syncToken,
    this.maxWidth = 190.0,
    this.minTop = 12.0,
    this.gap = 5.0,
    this.opacity = 1.0,
    this.onTap,
  });

  final GlobalKey heroKey;
  final GlobalKey statusIconKey;
  final GlobalKey fallbackRowKey;
  final StarGiftItem gift;
  final String? fontFamily;
  final String syncToken;
  final double maxWidth;
  final double minTop;
  final double gap;
  final double opacity;
  final VoidCallback? onTap;

  @override
  State<AnchoredProfileGiftBadge> createState() =>
      _AnchoredProfileGiftBadgeState();
}

class _AnchoredProfileGiftBadgeState extends State<AnchoredProfileGiftBadge> {
  final GlobalKey _pillKey = GlobalKey();
  double? _left;
  double? _top;
  bool _syncScheduled = false;
  int _retryCount = 0;

  @override
  void initState() {
    super.initState();
    _scheduleSync();
  }

  @override
  void didUpdateWidget(covariant AnchoredProfileGiftBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.syncToken != widget.syncToken ||
        oldWidget.maxWidth != widget.maxWidth ||
        oldWidget.minTop != widget.minTop ||
        oldWidget.gap != widget.gap ||
        oldWidget.gift.id != widget.gift.id) {
      _retryCount = 0;
      _scheduleSync();
    }
  }

  void _scheduleSync() {
    if (_syncScheduled) {
      return;
    }
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (mounted) {
        _measure();
      }
    });
  }

  void _measure() {
    final heroBox =
        widget.heroKey.currentContext?.findRenderObject() as RenderBox?;
    final pillBox = _pillKey.currentContext?.findRenderObject() as RenderBox?;
    final statusBox =
        widget.statusIconKey.currentContext?.findRenderObject() as RenderBox?;
    final fallbackBox =
        widget.fallbackRowKey.currentContext?.findRenderObject() as RenderBox?;
    final useStatus = statusBox != null &&
        statusBox.attached &&
        statusBox.hasSize &&
        !statusBox.size.isEmpty;
    final targetBox = useStatus ? statusBox : fallbackBox;

    if (heroBox == null ||
        !heroBox.attached ||
        !heroBox.hasSize ||
        heroBox.size.isEmpty ||
        pillBox == null ||
        !pillBox.attached ||
        !pillBox.hasSize ||
        pillBox.size.isEmpty ||
        targetBox == null ||
        !targetBox.attached ||
        !targetBox.hasSize ||
        targetBox.size.isEmpty) {
      if (_retryCount < 12) {
        _retryCount++;
        _scheduleSync();
      }
      return;
    }

    // Status icon can mount a frame after the name row; retry so the pill
    // snaps onto the icon instead of staying anchored to the fallback row.
    if (!useStatus && _retryCount < 12) {
      _retryCount++;
      _scheduleSync();
    }

    final heroW = heroBox.size.width;
    final heroH = heroBox.size.height;
    final pillW = pillBox.size.width;
    final pillH = pillBox.size.height;
    final targetOrigin =
        targetBox.localToGlobal(Offset.zero, ancestor: heroBox);
    final fallbackOrigin = (fallbackBox != null &&
            fallbackBox.attached &&
            fallbackBox.hasSize &&
            !fallbackBox.size.isEmpty)
        ? fallbackBox.localToGlobal(Offset.zero, ancestor: heroBox)
        : targetOrigin;
    final anchorTopY = math.min(targetOrigin.dy, fallbackOrigin.dy);
    // Center over the fallback name row when no status icon is present so the
    // pill never drifts to the far-right edge without an icon beneath it.
    final centerX = targetOrigin.dx + targetBox.size.width * 0.5;
    final nextLeft = (centerX - pillW * 0.5)
        .clamp(10.0, math.max(10.0, heroW - pillW - 10.0))
        .toDouble();
    final nextTop = (anchorTopY - pillH - widget.gap)
        .clamp(widget.minTop, math.max(widget.minTop, heroH - pillH - 6.0))
        .toDouble();

    if (_left == null ||
        _top == null ||
        (_left! - nextLeft).abs() > 0.5 ||
        (_top! - nextTop).abs() > 0.5) {
      setState(() {
        _left = nextLeft;
        _top = nextTop;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _scheduleSync();
    final pill = Opacity(
      opacity: _left == null ? 0.0 : widget.opacity,
      child: KeyedSubtree(
        key: _pillKey,
        child: ProfilePinnedGiftBadge(
          gift: widget.gift,
          fontFamily: widget.fontFamily,
          maxWidth: widget.maxWidth,
          onTap: widget.onTap,
        ),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned(
          left: _left ?? 10.0,
          top: _top ?? widget.minTop,
          child: pill,
        ),
      ],
    );
  }
}

class _AnchoredExteraBadgeCaption extends StatefulWidget {
  const _AnchoredExteraBadgeCaption({
    required this.heroKey,
    required this.statusIconKey,
    required this.fallbackRowKey,
    required this.label,
    required this.hasEmojiStatus,
    required this.hasFlagPill,
    required this.fontFamily,
    required this.syncToken,
    this.maxWidth = 190.0,
    this.minTop = 12.0,
    this.gap = 5.0,
    this.opacity = 1.0,
    this.onTap,
  });

  final GlobalKey heroKey;
  final GlobalKey statusIconKey;
  final GlobalKey fallbackRowKey;
  final String label;
  final bool hasEmojiStatus;
  final bool hasFlagPill;
  final String? fontFamily;
  final String syncToken;
  final double maxWidth;
  final double minTop;
  final double gap;
  final double opacity;
  final VoidCallback? onTap;

  @override
  State<_AnchoredExteraBadgeCaption> createState() =>
      _AnchoredExteraBadgeCaptionState();
}

class _AnchoredExteraBadgeCaptionState
    extends State<_AnchoredExteraBadgeCaption> {
  static const double _badgeSize = 17.0;
  static const double _badgeSpacing = 3.0;

  final GlobalKey _pillKey = GlobalKey();
  double? _left;
  double? _top;
  bool _syncScheduled = false;
  int _retryCount = 0;

  @override
  void initState() {
    super.initState();
    _scheduleSync();
  }

  @override
  void didUpdateWidget(covariant _AnchoredExteraBadgeCaption oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.syncToken != widget.syncToken ||
        oldWidget.label != widget.label ||
        oldWidget.maxWidth != widget.maxWidth ||
        oldWidget.minTop != widget.minTop ||
        oldWidget.gap != widget.gap) {
      _retryCount = 0;
      _scheduleSync();
    }
  }

  void _scheduleSync() {
    if (_syncScheduled) {
      return;
    }
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (mounted) {
        _measure();
      }
    });
  }

  void _measure() {
    final heroBox =
        widget.heroKey.currentContext?.findRenderObject() as RenderBox?;
    final pillBox = _pillKey.currentContext?.findRenderObject() as RenderBox?;
    final statusBox =
        widget.statusIconKey.currentContext?.findRenderObject() as RenderBox?;
    final fallbackBox =
        widget.fallbackRowKey.currentContext?.findRenderObject() as RenderBox?;
    final useStatus =
        statusBox != null && statusBox.attached && statusBox.hasSize;
    final targetBox = useStatus ? statusBox : fallbackBox;

    if (heroBox == null ||
        !heroBox.attached ||
        !heroBox.hasSize ||
        pillBox == null ||
        !pillBox.attached ||
        !pillBox.hasSize ||
        targetBox == null ||
        !targetBox.attached ||
        !targetBox.hasSize) {
      if (_retryCount < 12) {
        _retryCount++;
        _scheduleSync();
      }
      return;
    }

    final heroW = heroBox.size.width;
    final heroH = heroBox.size.height;
    final pillW = pillBox.size.width;
    final pillH = pillBox.size.height;
    final targetOrigin =
        targetBox.localToGlobal(Offset.zero, ancestor: heroBox);
    final fallbackOrigin =
        (fallbackBox != null && fallbackBox.attached && fallbackBox.hasSize)
            ? fallbackBox.localToGlobal(Offset.zero, ancestor: heroBox)
            : targetOrigin;
    final anchorTopY = math.min(targetOrigin.dy, fallbackOrigin.dy);
    final double centerX;
    if (useStatus) {
      centerX = widget.hasEmojiStatus
          ? targetOrigin.dx +
              targetBox.size.width +
              _badgeSpacing +
              _badgeSize * 0.5
          : targetOrigin.dx - _badgeSpacing - _badgeSize * 0.5;
    } else {
      centerX = targetOrigin.dx +
          math.max(
            0.0,
            targetBox.size.width -
                (widget.hasFlagPill ? 46.0 : _badgeSize * 0.5),
          );
    }
    final nextLeft = (centerX - pillW * 0.5)
        .clamp(10.0, math.max(10.0, heroW - pillW - 10.0))
        .toDouble();
    final nextTop = (anchorTopY - pillH - widget.gap)
        .clamp(widget.minTop, math.max(widget.minTop, heroH - pillH - 6.0))
        .toDouble();

    if (_left == null ||
        _top == null ||
        (_left! - nextLeft).abs() > 0.5 ||
        (_top! - nextTop).abs() > 0.5) {
      setState(() {
        _left = nextLeft;
        _top = nextTop;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _scheduleSync();
    final chip = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: widget.maxWidth),
      child: Container(
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Colors.white.withValues(alpha: 0.22),
              Colors.black.withValues(alpha: 0.44),
            ],
          ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.34),
            width: 0.85,
          ),
        ),
        child: Text(
          widget.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: 11.2,
            fontWeight: FontWeight.w600,
            fontFamily: widget.fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      ),
    );
    final interactiveChip = widget.onTap == null
        ? chip
        : MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              child: chip,
            ),
          );
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned(
          left: _left ?? 10.0,
          top: _top ?? widget.minTop,
          child: Opacity(
            opacity: _left == null ? 0.0 : widget.opacity,
            child: KeyedSubtree(
              key: _pillKey,
              child: interactiveChip,
            ),
          ),
        ),
      ],
    );
  }
}
