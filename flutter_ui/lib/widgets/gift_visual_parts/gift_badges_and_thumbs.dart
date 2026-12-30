part of '../gift_visual_helpers.dart';

class TelegramGiftStickerThumb extends StatefulWidget {
  const TelegramGiftStickerThumb({
    super.key,
    required this.store,
    required this.docId,
    required this.size,
    required this.animate,
    required this.streamKey,
    this.fallbackColor = const Color(0xFFF5B73E),
  });

  final ChatStore store;
  final int docId;
  final double size;
  final bool animate;
  final String streamKey;
  final Color fallbackColor;

  @override
  State<TelegramGiftStickerThumb> createState() =>
      _TelegramGiftStickerThumbState();
}

class _TelegramGiftStickerThumbState extends State<TelegramGiftStickerThumb> {
  @override
  void initState() {
    super.initState();
    if (widget.docId != 0) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  void didUpdateWidget(covariant TelegramGiftStickerThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.docId != 0 &&
        (oldWidget.store != widget.store || oldWidget.docId != widget.docId)) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.docId == 0) {
      return SolarIcon(
        'gift',
        size: widget.size * 0.62,
        color: widget.fallbackColor,
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: widget.store.docThumbByIdNotifier(widget.docId),
      builder: (context, _, __) {
        final thumb = widget.store.docThumbById(widget.docId);
        final cachePx = math.max(32, (widget.size * 2).round());
        final fallback = thumb != null
            ? Image.memory(
                thumb,
                width: widget.size,
                height: widget.size,
                cacheWidth: cachePx,
                cacheHeight: cachePx,
                fit: BoxFit.contain,
                gaplessPlayback: true,
              )
            : SolarIcon(
                'gift',
                size: widget.size * 0.62,
                color: widget.fallbackColor.withValues(alpha: 0.72),
              );
        if (!widget.animate) {
          return SizedBox.square(
            dimension: widget.size,
            child: Center(child: fallback),
          );
        }
        return AnimatedMediaFrame(
          store: widget.store,
          streamKey: widget.streamKey,
          docId: widget.docId,
          targetSize: cachePx,
          loop: true,
          enabled: true,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          fallbackBytes: thumb,
          placeholder: fallback,
        );
      },
    );
  }
}

class TelegramOrbitingGiftsLayer extends StatelessWidget {
  const TelegramOrbitingGiftsLayer({
    super.key,
    required this.gifts,
    required this.store,
    required this.avatarSize,
    required this.avatarTop,
    required this.centerColor,
    required this.edgeColor,
    this.scrollProgress = 0.0,
    this.animate = true,
    this.surfaceKey = 'orbit',
    this.hasBadgePill = false,
    this.onTapGift,
  });

  final List<StarGiftItem> gifts;
  final ChatStore store;
  final double avatarSize;
  final double avatarTop;
  final Color centerColor;
  final Color edgeColor;
  final double scrollProgress;
  final bool animate;
  final String surfaceKey;
  final bool hasBadgePill;
  final void Function(StarGiftItem)? onTapGift;

  @override
  Widget build(BuildContext context) {
    final visible = gifts
        .where((g) => g.docId != 0)
        .take(6)
        .toList(growable: false);
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }
    final progress = (1.0 - scrollProgress.clamp(0.0, 1.0)).clamp(0.0, 1.0);
    if (progress <= 0.01) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) {
          return const SizedBox.shrink();
        }
        final aw = avatarSize;
        final ah = avatarSize;
        final ax = (w - aw) * 0.5;
        final ay = avatarTop;
        final acx = ax + aw * 0.5;
        final acy = ay + ah * 0.5;

        // Wider horizontal orbit spread matching mobile exteraGram / Telegram hero.
        final xScale = (w / 320.0).clamp(0.75, 1.75);
        // Lift and tuck the bottom-right slot when a badge pill sits below the avatar.
        final isNarrowHero = w < 420.0;
        final brXOffset =
            hasBadgePill ? 38.0 : (isNarrowHero ? 58.0 : 48.0);
        final brYOffset =
            hasBadgePill ? 36.0 : (isNarrowHero ? 28.0 : 18.0);
        final slots = <({double x, double y, double delay})>[
          (x: ax - 74.0 * xScale, y: acy - 12.0, delay: 1.6), // L
          (x: ax - 28.0 * xScale, y: ay - 6.0, delay: 0.0), // TL
          (x: ax - 34.0 * xScale, y: ay + ah - 14.0, delay: 0.9), // BL
          (x: ax + aw + 64.0 * xScale, y: acy - 12.0, delay: 1.6), // R
          (x: acx + (aw / 3.0 + 38.0) * xScale, y: ay - 6.0, delay: 0.9), // TR
          (
            x: acx + (aw / 3.0 + brXOffset) * xScale,
            y: ay + ah - brYOffset,
            delay: 0.0,
          ), // BR
        ];

        const delayFraction = 0.2;
        const maxDelayFraction = 1.6 * delayFraction;
        const intervalFraction = 1.0 - maxDelayFraction;
        const hitSize = 30.0;
        const stickerSize = 27.0;

        final children = <Widget>[];
        for (var i = 0; i < visible.length; i++) {
          final gift = visible[i];
          final slot = slots[i];
          final delay = slot.delay * delayFraction;
          final collapse = progress >= 1.0 - delay
              ? 1.0
              : ((progress - maxDelayFraction + delay) / intervalFraction)
                  .clamp(0.0, 1.0);
          final collapseX = 1.0 - math.pow(1.0 - collapse, 2.0).toDouble();
          final clampedSlotX = slot.x.clamp(20.0, math.max(20.0, w - 20.0));
          final clampedSlotY = slot.y.clamp(20.0, math.max(20.0, h - 20.0));
          final gx = acx + (clampedSlotX - acx) * collapseX;
          final gy = acy + (clampedSlotY - acy) * collapse;

          Widget node = SizedBox.square(
            dimension: hitSize,
            child: Center(
              child: TelegramGiftStickerThumb(
                store: store,
                docId: gift.docId,
                size: stickerSize,
                animate: animate,
                streamKey:
                    '$surfaceKey:$i:${gift.savedId.isNotEmpty ? gift.savedId : gift.docId}',
                fallbackColor: Colors.white,
              ),
            ),
          );

          if (onTapGift != null) {
            node = MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTapGift!(gift),
                child: node,
              ),
            );
          }

          children.add(
            Positioned(
              left: gx - hitSize * 0.5,
              top: gy - hitSize * 0.5,
              child: progress < 0.995
                  ? Opacity(opacity: progress, child: node)
                  : node,
            ),
          );
        }

        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: children,
        );
      },
    );
  }
}

class TelegramDiagonalRibbon extends StatelessWidget {
  const TelegramDiagonalRibbon({
    super.key,
    required this.label,
    required this.gradientColors,
    this.topOffset = 10,
    this.fontSize = 9.5,
    this.fontFamily,
  });

  final String label;
  final List<Color> gradientColors;
  final double topOffset;
  final double fontSize;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final colors = gradientColors.length >= 2
        ? gradientColors
        : <Color>[
            gradientColors.isNotEmpty
                ? gradientColors.first
                : const Color(0xFF3390EC),
            gradientColors.isNotEmpty
                ? gradientColors.first
                : const Color(0xFF3390EC),
          ];
    return Positioned(
      top: topOffset,
      right: -28,
      child: Transform.rotate(
        angle: math.pi / 4,
        child: Container(
          width: 96,
          padding: const EdgeInsets.symmetric(vertical: 2.5),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: colors),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.15,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
              shadows: const <Shadow>[
                Shadow(
                  color: Color(0x66000000),
                  blurRadius: 2.0,
                  offset: Offset(0, 0.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TelegramStarLevelBadge extends StatelessWidget {
  const TelegramStarLevelBadge({
    super.key,
    required this.level,
    required this.accentColor,
    this.fontFamily,
    this.overColoredCover = false,
    this.coverTintColor,
    this.onTap,
  });

  final int level;
  final Color accentColor;
  final String? fontFamily;
  final bool overColoredCover;
  final Color? coverTintColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = '$level';
    final fillColor = overColoredCover ? Colors.white : accentColor;
    final textColor =
        overColoredCover ? (coverTintColor ?? accentColor) : Colors.white;
    final badge = SizedBox(
      width: text.length > 1 ? 22 : 17,
      height: 18,
      child: CustomPaint(
        painter: _ShieldBadgePainter(
          color: fillColor,
          overColoredCover: overColoredCover,
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 1.0),
            child: Text(
              text,
              maxLines: 1,
              style: TextStyle(
                color: textColor,
                fontSize: text.length > 1 ? 9.0 : 10.0,
                fontWeight: FontWeight.w800,
                height: 1.0,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ),
      ),
    );
    if (onTap == null) {
      return badge;
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: badge,
      ),
    );
  }
}

class _ShieldBadgePainter extends CustomPainter {
  const _ShieldBadgePainter({
    required this.color,
    this.overColoredCover = false,
  });
  final Color color;
  final bool overColoredCover;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.5, 0.8)
      ..quadraticBezierTo(w * 0.78, h * 0.12, w - 1.2, h * 0.18)
      ..lineTo(w - 1.2, h * 0.48)
      ..quadraticBezierTo(w * 0.96, h * 0.80, w * 0.5, h - 0.8)
      ..quadraticBezierTo(w * 0.04, h * 0.80, 1.2, h * 0.48)
      ..lineTo(1.2, h * 0.18)
      ..quadraticBezierTo(w * 0.22, h * 0.12, w * 0.5, 0.8)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(alpha: overColoredCover ? 0.65 : 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
  }

  @override
  bool shouldRepaint(covariant _ShieldBadgePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.overColoredCover != overColoredCover;
}
