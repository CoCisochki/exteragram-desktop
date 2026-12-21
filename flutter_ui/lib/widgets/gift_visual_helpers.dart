import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
import 'animated_media_frame.dart';
import 'solar_icon.dart';

Color resolveGiftBackdropRgb(int raw, Color fallback) {
  if (raw == 0) {
    return fallback;
  }
  return (raw & 0xFF000000) == 0 ? Color(0xFF000000 | raw) : Color(raw);
}

class _PatternPoint {
  const _PatternPoint(this.fx, this.fy, this.sizeFactor, this.alpha);
  final double fx;
  final double fy;
  final double sizeFactor;
  final double alpha;
}

// Exact 18 normalized points from tdesktop ui/top_background_gradient.cpp:133-205.
const List<_PatternPoint> _kBgPointsLarge = <_PatternPoint>[
  _PatternPoint(0.500, 0.066, 0.70, 0.20),
  _PatternPoint(0.177, 0.168, 0.70, 0.20),
  _PatternPoint(0.822, 0.168, 0.70, 0.20),
  _PatternPoint(0.370, 0.168, 0.85, 0.30),
  _PatternPoint(0.630, 0.168, 0.85, 0.30),
  _PatternPoint(0.277, 0.308, 0.70, 0.30),
  _PatternPoint(0.723, 0.308, 0.70, 0.30),
  _PatternPoint(0.130, 0.420, 0.70, 0.20),
  _PatternPoint(0.870, 0.420, 0.70, 0.20),
  _PatternPoint(0.270, 0.533, 0.85, 0.30),
  _PatternPoint(0.730, 0.533, 0.85, 0.30),
  _PatternPoint(0.200, 0.730, 0.70, 0.20),
  _PatternPoint(0.800, 0.730, 0.70, 0.20),
  _PatternPoint(0.302, 0.825, 0.85, 0.30),
  _PatternPoint(0.698, 0.825, 0.85, 0.30),
  _PatternPoint(0.500, 0.876, 0.85, 0.20),
  _PatternPoint(0.144, 0.936, 0.70, 0.20),
  _PatternPoint(0.856, 0.936, 0.70, 0.20),
];

const List<_PatternPoint> _kBgPointsSmall = <_PatternPoint>[
  _PatternPoint(0.500, 0.066, 0.45, 0.20),
  _PatternPoint(0.177, 0.168, 0.45, 0.20),
  _PatternPoint(0.822, 0.168, 0.45, 0.20),
  _PatternPoint(0.370, 0.168, 0.55, 0.30),
  _PatternPoint(0.630, 0.168, 0.55, 0.30),
  _PatternPoint(0.277, 0.308, 0.45, 0.30),
  _PatternPoint(0.723, 0.308, 0.45, 0.30),
  _PatternPoint(0.130, 0.420, 0.45, 0.20),
  _PatternPoint(0.870, 0.420, 0.45, 0.20),
  _PatternPoint(0.270, 0.533, 0.55, 0.30),
  _PatternPoint(0.730, 0.533, 0.55, 0.30),
  _PatternPoint(0.200, 0.730, 0.45, 0.20),
  _PatternPoint(0.800, 0.730, 0.45, 0.20),
  _PatternPoint(0.302, 0.825, 0.55, 0.30),
  _PatternPoint(0.698, 0.825, 0.55, 0.30),
  _PatternPoint(0.500, 0.876, 0.55, 0.20),
  _PatternPoint(0.144, 0.936, 0.45, 0.20),
  _PatternPoint(0.856, 0.936, 0.45, 0.20),
];

class TelegramGiftPatternOverlay extends StatefulWidget {
  const TelegramGiftPatternOverlay({
    super.key,
    required this.patternDocId,
    required this.patternColor,
    required this.store,
    this.small = false,
    this.opacityScale = 1.0,
    this.showFallbackWhenEmpty = false,
  });

  final int patternDocId;
  final Color patternColor;
  final ChatStore store;
  final bool small;
  final double opacityScale;
  final bool showFallbackWhenEmpty;

  @override
  State<TelegramGiftPatternOverlay> createState() =>
      _TelegramGiftPatternOverlayState();
}

class _TelegramGiftPatternOverlayState
    extends State<TelegramGiftPatternOverlay> {
  @override
  void initState() {
    super.initState();
    if (widget.patternDocId != 0) {
      widget.store.ensureDocThumbById(widget.patternDocId);
    }
  }

  @override
  void didUpdateWidget(covariant TelegramGiftPatternOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.patternDocId != 0 &&
        (oldWidget.store != widget.store ||
            oldWidget.patternDocId != widget.patternDocId)) {
      widget.store.ensureDocThumbById(widget.patternDocId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.patternDocId == 0) {
      if (!widget.showFallbackWhenEmpty) {
        return const SizedBox.shrink();
      }
      return IgnorePointer(
        child: CustomPaint(
          painter: _PatternLoadingDiamondPainter(
            points: widget.small ? _kBgPointsSmall : _kBgPointsLarge,
            color: widget.patternColor,
            opacityScale: widget.opacityScale * 0.55,
            small: widget.small,
          ),
        ),
      );
    }
    return IgnorePointer(
      child: ValueListenableBuilder<int>(
        valueListenable: widget.store.docThumbByIdNotifier(widget.patternDocId),
        builder: (context, _, __) {
          final thumb = widget.store.docThumbById(widget.patternDocId);
          final points = widget.small ? _kBgPointsSmall : _kBgPointsLarge;
          if (thumb == null) {
            return CustomPaint(
              painter: _PatternLoadingDiamondPainter(
                points: points,
                color: widget.patternColor,
                opacityScale: widget.opacityScale * 0.55,
                small: widget.small,
              ),
            );
          }
          return LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) {
                return const SizedBox.shrink();
              }
              final areaX = widget.small ? -w / 3.0 : 0.0;
              final areaW = widget.small ? w + 2.0 * w / 3.0 : w;
              final basePx = widget.small
                  ? 26.0 * (math.min(w, h) / 96.0).clamp(0.75, 1.25)
                  : 26.0 * (math.min(w, h) / 170.0).clamp(0.75, 1.45);
              return Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.hardEdge,
                children: <Widget>[
                  for (final pt in points)
                    Positioned(
                      left: areaX + areaW * pt.fx - (basePx * pt.sizeFactor) / 2,
                      top: h * pt.fy - (basePx * pt.sizeFactor) / 2,
                      child: Opacity(
                        opacity: (pt.alpha * widget.opacityScale).clamp(0.0, 1.0),
                        child: ColorFiltered(
                          colorFilter: ColorFilter.mode(
                            widget.patternColor,
                            BlendMode.srcIn,
                          ),
                          child: Image.memory(
                            thumb,
                            width: basePx * pt.sizeFactor,
                            height: basePx * pt.sizeFactor,
                            cacheWidth: 64,
                            cacheHeight: 64,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.medium,
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _PatternLoadingDiamondPainter extends CustomPainter {
  const _PatternLoadingDiamondPainter({
    required this.points,
    required this.color,
    required this.opacityScale,
    required this.small,
  });

  final List<_PatternPoint> points;
  final Color color;
  final double opacityScale;
  final bool small;

  @override
  void paint(Canvas canvas, Size size) {
    final areaX = small ? -size.width / 3.0 : 0.0;
    final areaW = small ? size.width + 2.0 * size.width / 3.0 : size.width;
    final baseR = small
        ? 8.5 * (math.min(size.width, size.height) / 96.0).clamp(0.6, 1.15)
        : 10.0 * (math.min(size.width, size.height) / 170.0).clamp(0.65, 1.25);
    final paint = Paint()..style = PaintingStyle.fill;
    for (final pt in points) {
      final a = (pt.alpha * opacityScale).clamp(0.0, 1.0);
      if (a <= 0.01) continue;
      paint.color = color.withValues(alpha: a);
      final cx = areaX + areaW * pt.fx;
      final cy = size.height * pt.fy;
      final r = baseR * pt.sizeFactor;
      final inner = r * 0.28;
      final path = Path()
        ..moveTo(cx, cy - r)
        ..quadraticBezierTo(cx + inner, cy - inner, cx + r, cy)
        ..quadraticBezierTo(cx + inner, cy + inner, cx, cy + r)
        ..quadraticBezierTo(cx - inner, cy + inner, cx - r, cy)
        ..quadraticBezierTo(cx - inner, cy - inner, cx, cy - r)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PatternLoadingDiamondPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.opacityScale != opacityScale ||
        oldDelegate.small != small;
  }
}

class TelegramProfileAvatarPatternOverlay extends StatefulWidget {
  const TelegramProfileAvatarPatternOverlay({
    super.key,
    required this.patternDocId,
    required this.patternColor,
    required this.store,
    required this.avatarSize,
    required this.avatarTop,
    this.scrollProgress = 0.0,
  });

  final int patternDocId;
  final Color patternColor;
  final ChatStore store;
  final double avatarSize;
  final double avatarTop;
  final double scrollProgress;

  @override
  State<TelegramProfileAvatarPatternOverlay> createState() =>
      _TelegramProfileAvatarPatternOverlayState();
}

class _TelegramProfileAvatarPatternOverlayState
    extends State<TelegramProfileAvatarPatternOverlay> {
  static final double _kCos120 = math.cos(math.pi * 120.0 / 180.0);
  static final double _kCos160 = math.cos(math.pi * 160.0 / 180.0);

  @override
  void initState() {
    super.initState();
    if (widget.patternDocId != 0) {
      widget.store.ensureDocThumbById(widget.patternDocId);
    }
  }

  @override
  void didUpdateWidget(covariant TelegramProfileAvatarPatternOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.patternDocId != 0 &&
        (oldWidget.store != widget.store ||
            oldWidget.patternDocId != widget.patternDocId)) {
      widget.store.ensureDocThumbById(widget.patternDocId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.patternDocId == 0) {
      return const SizedBox.shrink();
    }
    final sp = widget.scrollProgress.clamp(0.0, 1.0);
    if (sp >= 0.99) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: ValueListenableBuilder<int>(
        valueListenable: widget.store.docThumbByIdNotifier(widget.patternDocId),
        builder: (context, _, __) {
          final thumb = widget.store.docThumbById(widget.patternDocId);
          return LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) {
                return const SizedBox.shrink();
              }
              final aw = widget.avatarSize;
              final ah = widget.avatarSize;
              final ax = (w - aw) * 0.5;
              final ay = widget.avatarTop;
              final acx = ax + aw * 0.5;
              final acy = ay + ah * 0.5;

              // Exact 4-ring 18-point geometry from info_profile_top_bar.cpp:292-340.
              const s = 0.8;
              const p8 = 8.0 * s;
              const p12 = 12.0 * s;
              const p16 = 16.0 * s;
              const p24 = 24.0 * s;
              const p48 = 48.0 * s;
              const p96 = 96.0 * s;
              final c120 = (p48 + aw * 0.5) * _kCos120;
              final c160 = (p16 + ah * 0.5) * _kCos160;

              final pts = <({double x, double y, double size})>[
                // R1 (6)
                (x: acx, y: ay - p24, size: 20),
                (x: acx, y: ay + ah + p24, size: 20),
                (x: ax - p16, y: acy - ah / 4 - p8, size: 23),
                (x: ax + aw + p16, y: acy - ah / 4 - p8, size: 18),
                (x: ax - p16, y: acy + ah / 4 + p8, size: 24),
                (x: ax + aw + p16 - 4, y: acy + ah / 4 + p8, size: 24),
                // R2 (6)
                (x: ax - p48, y: acy, size: 19),
                (x: ax + aw + p48, y: acy, size: 19),
                (x: acx + c120, y: ay - p48 + p12, size: 17),
                (x: acx - c120, y: ay - p48 + p12, size: 17),
                (x: acx + c120, y: ay + ah + p48 - p12, size: 20),
                (x: acx - c120, y: ay + ah + p48 - p12, size: 20),
                // R3 (4)
                (x: ax - p48 - p8, y: acy + c160, size: 20),
                (x: ax + aw + p48 + p8, y: acy + c160, size: 19),
                (x: ax - p48 - p8, y: acy - c160, size: 21),
                (x: ax + aw + p48 + p8, y: acy - c160, size: 18),
                // R4 (2)
                (x: ax - p96, y: acy, size: 19),
                (x: ax + aw + p96, y: acy, size: 19),
              ];

              final children = <Widget>[];
              for (final pt in pts) {
                final rx = acx + (pt.x - acx) * (1.0 - sp);
                final ry = acy + (pt.y - acy) * (1.0 - sp);
                if (rx < -24 || rx > w + 24 || ry < -24 || ry > h + 24) {
                  continue;
                }
                final dist = math.sqrt(
                  (pt.x - acx) * (pt.x - acx) + (pt.y - acy) * (pt.y - acy),
                );
                final bottomFade = h > 56.0
                    ? ((h - ry) / 56.0).clamp(0.0, 1.0)
                    : 1.0;
                final alpha = (1.0 - sp) *
                    (1.0 - (dist / (2.0 * aw)).clamp(0.0, 1.0)) *
                    0.5 *
                    bottomFade;
                if (alpha <= 0.01) {
                  continue;
                }
                children.add(
                  Positioned(
                    left: rx - pt.size * 0.5,
                    top: ry - pt.size * 0.5,
                    child: Opacity(
                      opacity: alpha.clamp(0.0, 1.0),
                      child: thumb != null
                          ? ColorFiltered(
                              colorFilter: ColorFilter.mode(
                                widget.patternColor,
                                BlendMode.srcIn,
                              ),
                              child: Image.memory(
                                thumb,
                                width: pt.size,
                                height: pt.size,
                                cacheWidth: 64,
                                cacheHeight: 64,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.medium,
                                gaplessPlayback: true,
                              ),
                            )
                          : CustomPaint(
                              size: Size.square(pt.size * 0.65),
                              painter: _SingleDiamondPainter(
                                color: widget.patternColor,
                              ),
                            ),
                    ),
                  ),
                );
              }
              return Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.hardEdge,
                children: children,
              );
            },
          );
        },
      ),
    );
  }
}

class _SingleDiamondPainter extends CustomPainter {
  const _SingleDiamondPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final r = math.min(cx, cy);
    final inner = r * 0.28;
    final path = Path()
      ..moveTo(cx, cy - r)
      ..quadraticBezierTo(cx + inner, cy - inner, cx + r, cy)
      ..quadraticBezierTo(cx + inner, cy + inner, cx, cy + r)
      ..quadraticBezierTo(cx - inner, cy + inner, cx - r, cy)
      ..quadraticBezierTo(cx - inner, cy - inner, cx, cy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SingleDiamondPainter oldDelegate) =>
      oldDelegate.color != color;
}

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

        // Exact 6 slot definitions from info_profile_top_bar.cpp:3786-3825 + .style:58-64,
        // scaled horizontally with hero width so wider modals spread orbits evenly.
        final xScale = (w / 340.0).clamp(0.70, 1.55);
        final slots = <({double x, double y, double delay})>[
          (x: ax - 60.0 * xScale, y: acy - 13.0, delay: 1.6), // L
          (x: ax - 20.0 * xScale, y: ay - 4.0, delay: 0.0), // TL
          (x: ax - 25.0 * xScale, y: ay + ah - 16.0, delay: 0.9), // BL
          (x: ax + aw + 50.0 * xScale, y: acy - 13.0, delay: 1.6), // R
          (x: acx + (aw / 3.0 + 30.0) * xScale, y: ay - 4.0, delay: 0.9), // TR
          (x: acx + (aw / 3.0 + 40.0) * xScale, y: ay + ah - 13.0, delay: 0.0), // BR
        ];

        const delayFraction = 0.2;
        const maxDelayFraction = 1.6 * delayFraction;
        const intervalFraction = 1.0 - maxDelayFraction;
        const glowSize = 40.0;
        const stickerSize = 22.0;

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
          final clampedSlotX = slot.x.clamp(22.0, math.max(22.0, w - 22.0));
          final clampedSlotY = slot.y.clamp(22.0, math.max(22.0, h - 22.0));
          final gx = acx + (clampedSlotX - acx) * collapseX;
          final gy = acy + (clampedSlotY - acy) * collapse;

          final gCenter = gift.isUnique && gift.backdropCenterColor != 0
              ? resolveGiftBackdropRgb(gift.backdropCenterColor, centerColor)
              : (gift.isUnique && gift.backdropCenter != 0
                  ? resolveGiftBackdropRgb(gift.backdropCenter, centerColor)
                  : centerColor);
          final gEdge = gift.isUnique && gift.backdropEdgeColor != 0
              ? resolveGiftBackdropRgb(gift.backdropEdgeColor, edgeColor)
              : (gift.isUnique && gift.backdropEdge != 0
                  ? resolveGiftBackdropRgb(gift.backdropEdge, edgeColor)
                  : edgeColor);

          Widget node = SizedBox.square(
            dimension: glowSize,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    gCenter.withValues(alpha: 0.78),
                    gEdge.withValues(alpha: 0.0),
                  ],
                ),
              ),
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
              left: gx - glowSize * 0.5,
              top: gy - glowSize * 0.5,
              child: Opacity(
                opacity: progress,
                child: node,
              ),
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
  });

  final int level;
  final Color accentColor;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final text = '$level';
    return SizedBox(
      width: text.length > 1 ? 22 : 17,
      height: 18,
      child: CustomPaint(
        painter: _ShieldBadgePainter(color: accentColor),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 1.0),
            child: Text(
              text,
              maxLines: 1,
              style: TextStyle(
                color: Colors.white,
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
  }
}

class _ShieldBadgePainter extends CustomPainter {
  const _ShieldBadgePainter({required this.color});
  final Color color;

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
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
  }

  @override
  bool shouldRepaint(covariant _ShieldBadgePainter oldDelegate) =>
      oldDelegate.color != color;
}

class TonDiamondIcon extends StatelessWidget {
  const TonDiamondIcon({
    super.key,
    this.size = 14.0,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _TonDiamondPainter(color: color),
    );
  }
}

class _TonDiamondPainter extends CustomPainter {
  const _TonDiamondPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.5, h * 0.92)
      ..lineTo(w * 0.08, h * 0.24)
      ..quadraticBezierTo(w * 0.06, h * 0.12, w * 0.22, h * 0.12)
      ..lineTo(w * 0.78, h * 0.12)
      ..quadraticBezierTo(w * 0.94, h * 0.12, w * 0.92, h * 0.24)
      ..close();
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, w * 0.11)
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, paint);
    canvas.drawLine(Offset(w * 0.5, h * 0.12), Offset(w * 0.5, h * 0.90), paint);
  }

  @override
  bool shouldRepaint(covariant _TonDiamondPainter oldDelegate) =>
      oldDelegate.color != color;
}

class CalendarOutlineIcon extends StatelessWidget {
  const CalendarOutlineIcon({
    super.key,
    this.size = 15.0,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _CalendarPainter(color: color),
    );
  }
}

class _CalendarPainter extends CustomPainter {
  const _CalendarPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.15, w * 0.095)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTRB(w * 0.12, h * 0.22, w * 0.88, h * 0.88),
      Radius.circular(w * 0.14),
    );
    canvas.drawRRect(rect, stroke);
    canvas.drawLine(Offset(w * 0.14, h * 0.44), Offset(w * 0.86, h * 0.44), stroke);
    canvas.drawLine(Offset(w * 0.34, h * 0.12), Offset(w * 0.34, h * 0.28), stroke);
    canvas.drawLine(Offset(w * 0.66, h * 0.12), Offset(w * 0.66, h * 0.28), stroke);
  }

  @override
  bool shouldRepaint(covariant _CalendarPainter oldDelegate) =>
      oldDelegate.color != color;
}

class LocationPinIcon extends StatelessWidget {
  const LocationPinIcon({
    super.key,
    this.size = 16.0,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _LocationPinPainter(color: color),
    );
  }
}

class _LocationPinPainter extends CustomPainter {
  const _LocationPinPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.5, h * 0.92)
      ..cubicTo(w * 0.22, h * 0.62, w * 0.16, h * 0.42, w * 0.16, h * 0.36)
      ..arcToPoint(
        Offset(w * 0.84, h * 0.36),
        radius: Radius.circular(w * 0.34),
      )
      ..cubicTo(w * 0.84, h * 0.42, w * 0.78, h * 0.62, w * 0.5, h * 0.92)
      ..close();
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, w * 0.095)
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, stroke);
    canvas.drawCircle(Offset(w * 0.5, h * 0.36), w * 0.13, stroke);
  }

  @override
  bool shouldRepaint(covariant _LocationPinPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Estimates Telegram account registration date from a bare positive user ID.
({String label, String detail}) estimateTelegramRegDate(int userId) {
  final id = userId.abs();
  if (id <= 0) {
    return (label: 'Unknown', detail: 'Invalid user ID');
  }
  const anchors = <({int id, int year, int month})>[
    (id: 1000000, year: 2013, month: 8),
    (id: 2768409, year: 2013, month: 11),
    (id: 7679610, year: 2014, month: 1),
    (id: 11538514, year: 2014, month: 2),
    (id: 15835244, year: 2014, month: 3),
    (id: 23646077, year: 2014, month: 5),
    (id: 38015510, year: 2014, month: 7),
    (id: 44634663, year: 2014, month: 8),
    (id: 46145305, year: 2014, month: 9),
    (id: 54845238, year: 2014, month: 10),
    (id: 63263518, year: 2014, month: 11),
    (id: 101260938, year: 2015, month: 1),
    (id: 111385346, year: 2015, month: 3),
    (id: 127997655, year: 2015, month: 6),
    (id: 150000000, year: 2015, month: 10),
    (id: 200000000, year: 2016, month: 2),
    (id: 250000000, year: 2016, month: 7),
    (id: 300000000, year: 2016, month: 11),
    (id: 350000000, year: 2017, month: 4),
    (id: 400000000, year: 2017, month: 8),
    (id: 480000000, year: 2017, month: 12),
    (id: 550000000, year: 2018, month: 4),
    (id: 650000000, year: 2018, month: 9),
    (id: 750000000, year: 2019, month: 1),
    (id: 850000000, year: 2019, month: 6),
    (id: 980000000, year: 2019, month: 11),
    (id: 1100000000, year: 2020, month: 3),
    (id: 1280000000, year: 2020, month: 8),
    (id: 1500000000, year: 2021, month: 1),
    (id: 1750000000, year: 2021, month: 5),
    (id: 2000000000, year: 2021, month: 9),
    (id: 5000000000, year: 2022, month: 1),
    (id: 5400000000, year: 2022, month: 6),
    (id: 5800000000, year: 2022, month: 12),
    (id: 6200000000, year: 2023, month: 6),
    (id: 6700000000, year: 2023, month: 12),
    (id: 7200000000, year: 2024, month: 6),
    (id: 7700000000, year: 2024, month: 12),
    (id: 8200000000, year: 2025, month: 6),
    (id: 8700000000, year: 2025, month: 12),
  ];
  const months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  if (id <= anchors.first.id) {
    return (
      label: 'August 2013 or earlier',
      detail: 'Approximate date based on Telegram user ID range.',
    );
  }
  if (id >= anchors.last.id) {
    return (
      label: 'December 2025 or later',
      detail: 'Approximate date based on Telegram user ID range.',
    );
  }
  for (var i = 1; i < anchors.length; i++) {
    final prev = anchors[i - 1];
    final next = anchors[i];
    if (id <= next.id) {
      final prevM = prev.year * 12 + (prev.month - 1);
      final nextM = next.year * 12 + (next.month - 1);
      final t = (id - prev.id) / (next.id - prev.id);
      final est = (prevM + (nextM - prevM) * t).round();
      final y = est ~/ 12;
      final m = est % 12;
      return (
        label: '${months[m]} $y',
        detail: 'Approximate registration date interpolated from user ID $id.',
      );
    }
  }
  return (
    label: 'Unknown',
    detail: 'Unable to estimate registration date.',
  );
}
