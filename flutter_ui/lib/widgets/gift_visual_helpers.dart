import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../services/extera_badges_service.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_custom_emoji.dart';
import 'animated_media_frame.dart';
import 'solar_icon.dart';

class _PatternImageCache {
  _PatternImageCache._();
  static final _PatternImageCache instance = _PatternImageCache._();

  static const int _maxEntries = 64;

  final LinkedHashMap<int, ui.Image> _images = LinkedHashMap<int, ui.Image>();
  final Map<int, int> _refCounts = <int, int>{};
  final Set<int> _decoding = <int>{};
  final Map<int, ValueNotifier<int>> _notifiers = <int, ValueNotifier<int>>{};

  ValueNotifier<int> notifierFor(int docId) =>
      _notifiers.putIfAbsent(docId, () => ValueNotifier<int>(0));

  void acquire(int docId) {
    if (docId == 0) {
      return;
    }
    _refCounts[docId] = (_refCounts[docId] ?? 0) + 1;
  }

  void release(int docId) {
    if (docId == 0) {
      return;
    }
    final next = (_refCounts[docId] ?? 0) - 1;
    if (next <= 0) {
      _refCounts.remove(docId);
      _evictUnused();
    } else {
      _refCounts[docId] = next;
    }
  }

  void _evictUnused() {
    while (_images.length > _maxEntries) {
      int? candidate;
      for (final k in _images.keys) {
        if ((_refCounts[k] ?? 0) <= 0) {
          candidate = k;
          break;
        }
      }
      if (candidate == null) {
        break;
      }
      final evicted = _images.remove(candidate);
      if (evicted != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => evicted.dispose());
      }
    }
  }

  ui.Image? imageFor(int docId, Uint8List? bytes) {
    if (docId == 0) {
      return null;
    }
    final existing = _images.remove(docId);
    if (existing != null) {
      _images[docId] = existing;
      return existing;
    }
    if (bytes != null && bytes.isNotEmpty && !_decoding.contains(docId)) {
      _decoding.add(docId);
      _decode(docId, bytes);
    }
    return null;
  }

  Future<void> _decode(int docId, Uint8List bytes) async {
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 64,
        targetHeight: 64,
      );
      final frame = await codec.getNextFrame();
      final decoded = frame.image;
      final existing = _images[docId];
      if (existing != null) {
        decoded.dispose();
        return;
      }
      _images[docId] = decoded;
      _evictUnused();
      _notifiers[docId]?.value++;
    } catch (_) {
      // Ignore malformed pattern thumb bytes; painter renders diamond fallback.
    } finally {
      codec?.dispose();
      _decoding.remove(docId);
    }
  }
}

void _drawDiamondPath(Canvas canvas, double cx, double cy, double r, Paint paint) {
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
      _PatternImageCache.instance.acquire(widget.patternDocId);
      widget.store.ensureDocThumbById(widget.patternDocId);
    }
  }

  @override
  void didUpdateWidget(covariant TelegramGiftPatternOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patternDocId != widget.patternDocId &&
        oldWidget.patternDocId != 0) {
      _PatternImageCache.instance.release(oldWidget.patternDocId);
    }
    if (widget.patternDocId != 0 &&
        (oldWidget.store != widget.store ||
            oldWidget.patternDocId != widget.patternDocId)) {
      if (oldWidget.patternDocId != widget.patternDocId) {
        _PatternImageCache.instance.acquire(widget.patternDocId);
      }
      widget.store.ensureDocThumbById(widget.patternDocId);
    }
  }

  @override
  void dispose() {
    if (widget.patternDocId != 0) {
      _PatternImageCache.instance.release(widget.patternDocId);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.small ? _kBgPointsSmall : _kBgPointsLarge;
    if (widget.patternDocId == 0) {
      if (!widget.showFallbackWhenEmpty) {
        return const SizedBox.shrink();
      }
      return RepaintBoundary(
        child: IgnorePointer(
          child: CustomPaint(
            size: Size.infinite,
            painter: _GiftPatternPainter(
              image: null,
              points: points,
              color: widget.patternColor,
              opacityScale: widget.opacityScale * 0.55,
              small: widget.small,
            ),
          ),
        ),
      );
    }
    return RepaintBoundary(
      child: IgnorePointer(
        child: ValueListenableBuilder<int>(
          valueListenable: widget.store.docThumbByIdNotifier(widget.patternDocId),
          builder: (context, _, __) {
            final thumb = widget.store.docThumbById(widget.patternDocId);
            return ValueListenableBuilder<int>(
              valueListenable:
                  _PatternImageCache.instance.notifierFor(widget.patternDocId),
              builder: (context, _, __) {
                final image = _PatternImageCache.instance
                    .imageFor(widget.patternDocId, thumb);
                return CustomPaint(
                  size: Size.infinite,
                  painter: _GiftPatternPainter(
                    image: image,
                    points: points,
                    color: widget.patternColor,
                    opacityScale:
                        image != null ? widget.opacityScale : widget.opacityScale * 0.55,
                    small: widget.small,
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _GiftPatternPainter extends CustomPainter {
  const _GiftPatternPainter({
    required this.image,
    required this.points,
    required this.color,
    required this.opacityScale,
    required this.small,
  });

  final ui.Image? image;
  final List<_PatternPoint> points;
  final Color color;
  final double opacityScale;
  final bool small;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final areaX = small ? -w / 3.0 : 0.0;
    final areaW = small ? w + 2.0 * w / 3.0 : w;
    final img = image;
    if (img != null) {
      final basePx = small
          ? 26.0 * (math.min(w, h) / 96.0).clamp(0.75, 1.25)
          : 26.0 * (math.min(w, h) / 170.0).clamp(0.75, 1.45);
      final srcRect = Rect.fromLTWH(
        0,
        0,
        img.width.toDouble(),
        img.height.toDouble(),
      );
      final paint = Paint()
        ..isAntiAlias = true
        ..filterQuality = FilterQuality.medium;
      for (final pt in points) {
        final alpha = (pt.alpha * opacityScale).clamp(0.0, 1.0);
        if (alpha <= 0.01) {
          continue;
        }
        final cx = areaX + areaW * pt.fx;
        final cy = h * pt.fy;
        final d = basePx * pt.sizeFactor;
        paint.colorFilter = ColorFilter.mode(
          color.withValues(alpha: alpha),
          BlendMode.srcIn,
        );
        canvas.drawImageRect(
          img,
          srcRect,
          Rect.fromCenter(center: Offset(cx, cy), width: d, height: d),
          paint,
        );
      }
    } else {
      final baseR = small
          ? 8.5 * (math.min(w, h) / 96.0).clamp(0.6, 1.15)
          : 10.0 * (math.min(w, h) / 170.0).clamp(0.65, 1.25);
      final paint = Paint()..style = PaintingStyle.fill;
      for (final pt in points) {
        final alpha = (pt.alpha * opacityScale).clamp(0.0, 1.0);
        if (alpha <= 0.01) {
          continue;
        }
        paint.color = color.withValues(alpha: alpha);
        _drawDiamondPath(
          canvas,
          areaX + areaW * pt.fx,
          h * pt.fy,
          baseR * pt.sizeFactor,
          paint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GiftPatternPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.color != color ||
        oldDelegate.opacityScale != opacityScale ||
        oldDelegate.small != small ||
        oldDelegate.points != points;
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
      _PatternImageCache.instance.acquire(widget.patternDocId);
      widget.store.ensureDocThumbById(widget.patternDocId);
    }
  }

  @override
  void didUpdateWidget(covariant TelegramProfileAvatarPatternOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patternDocId != widget.patternDocId &&
        oldWidget.patternDocId != 0) {
      _PatternImageCache.instance.release(oldWidget.patternDocId);
    }
    if (widget.patternDocId != 0 &&
        (oldWidget.store != widget.store ||
            oldWidget.patternDocId != widget.patternDocId)) {
      if (oldWidget.patternDocId != widget.patternDocId) {
        _PatternImageCache.instance.acquire(widget.patternDocId);
      }
      widget.store.ensureDocThumbById(widget.patternDocId);
    }
  }

  @override
  void dispose() {
    if (widget.patternDocId != 0) {
      _PatternImageCache.instance.release(widget.patternDocId);
    }
    super.dispose();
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
    return RepaintBoundary(
      child: IgnorePointer(
        child: ValueListenableBuilder<int>(
          valueListenable: widget.store.docThumbByIdNotifier(widget.patternDocId),
          builder: (context, _, __) {
            final thumb = widget.store.docThumbById(widget.patternDocId);
            return ValueListenableBuilder<int>(
              valueListenable:
                  _PatternImageCache.instance.notifierFor(widget.patternDocId),
              builder: (context, _, __) {
                final image = _PatternImageCache.instance
                    .imageFor(widget.patternDocId, thumb);
                return CustomPaint(
                  size: Size.infinite,
                  painter: _AvatarPatternPainter(
                    image: image,
                    patternColor: widget.patternColor,
                    avatarSize: widget.avatarSize,
                    avatarTop: widget.avatarTop,
                    scrollProgress: sp,
                    cos120: _kCos120,
                    cos160: _kCos160,
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _AvatarPatternPainter extends CustomPainter {
  const _AvatarPatternPainter({
    required this.image,
    required this.patternColor,
    required this.avatarSize,
    required this.avatarTop,
    required this.scrollProgress,
    required this.cos120,
    required this.cos160,
  });

  final ui.Image? image;
  final Color patternColor;
  final double avatarSize;
  final double avatarTop;
  final double scrollProgress;
  final double cos120;
  final double cos160;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final aw = avatarSize;
    final ah = avatarSize;
    final ax = (w - aw) * 0.5;
    final ay = avatarTop;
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
    final c120 = (p48 + aw * 0.5) * cos120;
    final c160 = (p16 + ah * 0.5) * cos160;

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

    final img = image;
    final srcRect = img != null
        ? Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble())
        : Rect.zero;
    final paint = Paint()
      ..isAntiAlias = true
      ..filterQuality = FilterQuality.medium;

    for (final pt in pts) {
      final rx = acx + (pt.x - acx) * (1.0 - scrollProgress);
      final ry = acy + (pt.y - acy) * (1.0 - scrollProgress);
      if (rx < -24 || rx > w + 24 || ry < -24 || ry > h + 24) {
        continue;
      }
      final dist = math.sqrt(
        (pt.x - acx) * (pt.x - acx) + (pt.y - acy) * (pt.y - acy),
      );
      final bottomFade = h > 56.0 ? ((h - ry) / 56.0).clamp(0.0, 1.0) : 1.0;
      final alpha = (1.0 - scrollProgress) *
          (1.0 - (dist / (2.0 * aw)).clamp(0.0, 1.0)) *
          0.5 *
          bottomFade;
      if (alpha <= 0.01) {
        continue;
      }
      if (img != null) {
        paint.colorFilter = ColorFilter.mode(
          patternColor.withValues(alpha: alpha.clamp(0.0, 1.0)),
          BlendMode.srcIn,
        );
        canvas.drawImageRect(
          img,
          srcRect,
          Rect.fromCenter(center: Offset(rx, ry), width: pt.size, height: pt.size),
          paint,
        );
      } else {
        paint.colorFilter = null;
        paint.color = patternColor.withValues(alpha: alpha.clamp(0.0, 1.0));
        _drawDiamondPath(canvas, rx, ry, pt.size * 0.325, paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AvatarPatternPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.patternColor != patternColor ||
        oldDelegate.avatarSize != avatarSize ||
        oldDelegate.avatarTop != avatarTop ||
        oldDelegate.scrollProgress != scrollProgress;
  }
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

        // Wider horizontal orbit spread matching mobile exteraGram / Telegram hero.
        final xScale = (w / 320.0).clamp(0.75, 1.75);
        final slots = <({double x, double y, double delay})>[
          (x: ax - 74.0 * xScale, y: acy - 12.0, delay: 1.6), // L
          (x: ax - 28.0 * xScale, y: ay - 6.0, delay: 0.0), // TL
          (x: ax - 34.0 * xScale, y: ay + ah - 14.0, delay: 0.9), // BL
          (x: ax + aw + 64.0 * xScale, y: acy - 12.0, delay: 1.6), // R
          (x: acx + (aw / 3.0 + 38.0) * xScale, y: ay - 6.0, delay: 0.9), // TR
          (x: acx + (aw / 3.0 + 48.0) * xScale, y: ay + ah - 14.0, delay: 0.0), // BR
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      return;
    }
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
      _shimmerCtrl.repeat();
    }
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
                    switchOutCurve: Curves.easeIn,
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

class _RatingBarLabels extends StatelessWidget {
  const _RatingBarLabels({
    required this.leftText,
    required this.rightText,
    required this.leftColor,
    required this.rightColor,
    required this.fontFamily,
  });

  final String leftText;
  final String rightText;
  final Color leftColor;
  final Color rightColor;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: <Widget>[
          Text(
            leftText,
            style: TextStyle(
              color: leftColor,
              fontSize: 12.6,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const Spacer(),
          Text(
            rightText,
            style: TextStyle(
              color: rightColor,
              fontSize: 12.6,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingRuleRow extends StatelessWidget {
  const _RatingRuleRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.title,
    required this.pillLabel,
    required this.pillColor,
    required this.description,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String icon;
  final String title;
  final String pillLabel;
  final Color pillColor;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: SolarIcon(
            icon,
            size: 21,
            color: _kRatingBlue,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13.8,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 3),
              Text.rich(
                TextSpan(
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12.4,
                    height: 1.35,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                  children: <InlineSpan>[
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5.5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: pillColor,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          pillLabel,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.6,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            height: 1.1,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                    ),
                    const TextSpan(text: ' '),
                    TextSpan(text: description),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WidthClipper extends CustomClipper<Rect> {
  const _WidthClipper({required this.width});

  final double width;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, width.clamp(0.0, size.width), size.height);

  @override
  bool shouldReclip(covariant _WidthClipper oldClipper) =>
      oldClipper.width != width;
}

class _TriangleDownPainter extends CustomPainter {
  const _TriangleDownPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width * 0.5, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _TriangleDownPainter oldDelegate) =>
      oldDelegate.color != color;
}

const Set<String> _kGenericExteraBadgeTexts = <String>{
  'exteraGram Developer',
  'Official exteraGram Channel',
  'exteraGram Supporter',
  'exteraGram Supporter Channel',
  'Verified exteraGram Badge',
  'exteraGram Custom Badge',
};

Future<void> showExteraBadgePerksModal(
  BuildContext context,
  ChatStore store, {
  int? peerId,
  String? peerTitle,
  bool isChannel = false,
}) {
  final selfId = store.session.selfId;
  final targetPeerId = (peerId != null && peerId != 0) ? peerId : selfId;
  final bareId =
      targetPeerId != 0 ? ExteraBadgesService.peerIdToBareId(targetPeerId) : 0;
  if (bareId > 0) {
    unawaited(store.exteraBadges.fetchProfileDetail(bareId));
  }

  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);

  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black54,
    builder: (dlgCtx) => ExteraDialogShell(
      palette: p,
      config: cfg,
      title: '',
      width: 400,
      maxHeight: 620,
      fontFamily: ff,
      child: ValueListenableBuilder<int>(
        valueListenable: store.badgesTick,
        builder: (ctx, _, __) {
          final badge = targetPeerId != 0
              ? store.exteraBadges.badgeForPeer(
                  targetPeerId,
                  isChannel: isChannel,
                )
              : null;
          final status = badge?.status;
          final underlying = badge?.underlyingStatus;
          final isDev = status == ExteraBadgeStatus.developer ||
              underlying == ExteraBadgeStatus.developer;
          final isOfficial = status == ExteraBadgeStatus.officialChannel ||
              underlying == ExteraBadgeStatus.officialChannel;
          final isSupCh = status == ExteraBadgeStatus.supporterChannel ||
              underlying == ExteraBadgeStatus.supporterChannel ||
              (isChannel && status == ExteraBadgeStatus.supporter);
          final isSupUser = status == ExteraBadgeStatus.supporter ||
              underlying == ExteraBadgeStatus.supporter;
          final isSelf = peerId == null ||
              peerId == 0 ||
              (selfId != 0 && targetPeerId == selfId);

          final trimmedPeerTitle = (peerTitle ?? '').trim();
          final fallbackProfileTitle = isSelf
              ? (store.selfProfile?.title.trim() ?? '')
              : (store.peerInfo?.peerId == targetPeerId
                  ? store.peerInfo!.title.trim()
                  : '');
          final effectiveTitle = trimmedPeerTitle.isNotEmpty
              ? trimmedPeerTitle
              : fallbackProfileTitle;

          final String headerTitle;
          if (isDev && isSelf) {
            headerTitle = 'Your Perks';
          } else if (isDev) {
            headerTitle = 'exteraGram Developer';
          } else if (isOfficial) {
            headerTitle = 'Official exteraGram Channel';
          } else if (isSelf && (isSupUser || badge == null)) {
            headerTitle = 'Thank You for Your Support!';
          } else if (effectiveTitle.isNotEmpty) {
            headerTitle = '$effectiveTitle supports exteraGram';
          } else if (isSupCh || isChannel) {
            headerTitle = 'Verified Supporter Channel';
          } else {
            headerTitle = 'exteraGram Supporter';
          }

          final String rolePillLabel;
          if (isDev) {
            rolePillLabel = 'Developer';
          } else if (isOfficial) {
            rolePillLabel = 'Official Channel';
          } else if (isSupCh || isChannel) {
            rolePillLabel = 'Supporter Channel';
          } else if (isSupUser || badge == null) {
            rolePillLabel = 'exteraGram Supporter';
          } else {
            rolePillLabel = 'Custom Badge';
          }

          final number = badge?.number;
          final String formattedNumber = (number != null && number > 0)
              ? number.toString().replaceAllMapped(
                    RegExp(r'(\d)(?=(\d{3})+$)'),
                    (m) => '${m[1]},',
                  )
              : '';
          final rawText = badge?.text.trim() ?? '';
          final hasCustomCaption = rawText.isNotEmpty &&
              !_kGenericExteraBadgeTexts.contains(rawText);
          final captionName = trimmedPeerTitle.isNotEmpty
              ? trimmedPeerTitle
              : (effectiveTitle.isNotEmpty ? effectiveTitle : 'User');
          final resolvedCaption =
              rawText.replaceAll('{name}', captionName);

          final showPerksList =
              isDev || isSupUser || isSupCh || badge == null;
          final String subtitleText;
          if (isSelf) {
            subtitleText = formattedNumber.isNotEmpty && !isDev
                ? 'Badge #$formattedNumber — here\'s what you get:'
                : 'Here\'s what you have now:';
          } else if (showPerksList) {
            subtitleText = 'Supporters get these perks:';
          } else {
            subtitleText = '';
          }

          void handleUrlTap(String url) {
            final lower = url.toLowerCase();
            if (lower.startsWith('tg:') ||
                lower.contains('t.me/') ||
                lower.contains('telegram.me/')) {
              Navigator.of(dlgCtx).maybePop();
            }
            unawaited(openExternalUrl(url));
          }

          void handleUsernameTap(String username) {
            Navigator.of(dlgCtx).maybePop();
            store.resolveUsernameInfo(username);
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: p.accent.withValues(alpha: 0.24),
                        width: 1.0,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: AnimatedCustomEmoji(
                      store: store,
                      docId: badge?.documentId ?? 0,
                      size: 52,
                      color: Color.lerp(p.accent, Colors.white, 0.22) ??
                          p.accent,
                      animate: true,
                      fallbackWidget: SolarIcon(
                        'extera_filled',
                        size: 32,
                        color: p.accent,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  headerTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 20.0,
                    fontWeight: FontWeight.w700,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                if (subtitleText.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    subtitleText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.2,
                      height: 1.35,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      _ExteraBadgePill(
                        palette: p,
                        fontFamily: ff,
                        icon: 'extera',
                        label: rolePillLabel,
                      ),
                      if (number != null && number > 0)
                        _ExteraBadgePill(
                          palette: p,
                          fontFamily: ff,
                          label: '#$formattedNumber',
                          emphasized: true,
                        ),
                    ],
                  ),
                ),
                if (hasCustomCaption) ...<Widget>[
                  const SizedBox(height: 14),
                  _ExteraBadgeCaptionCard(
                    caption: resolvedCaption,
                    palette: p,
                    fontFamily: ff,
                    onTapUrl: handleUrlTap,
                    onTapUsername: handleUsernameTap,
                  ),
                ],
                if (showPerksList) ...<Widget>[
                  const SizedBox(height: 18),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'extera',
                    title: 'Numbered Badge',
                    description:
                        'A badge with your number next to your name, visible to everyone on exteraGram.',
                  ),
                  const SizedBox(height: 13),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'play',
                    title: 'Now Playing',
                    description:
                        'Show the track you\'re playing on Last.fm or stats.fm in your profile.',
                  ),
                  const SizedBox(height: 13),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'history',
                    title: 'Registration Dates',
                    description:
                        'More accurate account creation dates in profiles.',
                  ),
                  const SizedBox(height: 13),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'settings_features',
                    title: 'Early Builds',
                    description:
                        'A private channel with test versions before they\'re released.',
                  ),
                ] else if (isOfficial) ...<Widget>[
                  const SizedBox(height: 18),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'verified',
                    title: 'Official Resource',
                    description:
                        'Verified official channel maintained by the exteraGram development team.',
                  ),
                ] else if (!hasCustomCaption) ...<Widget>[
                  const SizedBox(height: 18),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'verified',
                    title: 'Verified Badge',
                    description:
                        'Custom profile badge verified by exteraGram.',
                  ),
                ],
                if (!isSelf && !isDev && !isOfficial) ...<Widget>[
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'How to Get',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 12.8,
                        fontWeight: FontWeight.w600,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _ExteraPerkRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'extera_filled',
                    title: badge?.isCustom == true
                        ? 'Choose Your Badge'
                        : 'Receive Your Badge',
                    description: badge?.isCustom == true
                        ? 'Right after donating, tap the badge in your profile to set any emoji and an optional caption.'
                        : 'A numbered badge appears on your profile right after supporting exteraGram.',
                  ),
                  const SizedBox(height: 11),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => handleUsernameTap('@exteraOwner'),
                      child: _ExteraPerkRow(
                        palette: p,
                        fontFamily: ff,
                        icon: 'info',
                        title: 'Payment Issues',
                        description:
                            'If the badge didn\'t appear, message @exteraOwner.',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: ff,
                  radius: 22,
                  height: 44,
                  label: (!isSelf && showPerksList) ? 'Got It' : 'Close',
                  onTap: () => Navigator.of(dlgCtx).pop(),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _ExteraBadgePill extends StatelessWidget {
  const _ExteraBadgePill({
    required this.palette,
    required this.fontFamily,
    required this.label,
    this.icon,
    this.emphasized = false,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String label;
  final String? icon;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final bgAlpha = emphasized ? 0.18 : 0.12;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: palette.accent.withValues(alpha: bgAlpha),
        borderRadius: BorderRadius.circular(999),
        border: emphasized
            ? Border.all(
                color: palette.accent.withValues(alpha: 0.34),
                width: 1.0,
              )
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            SolarIcon(icon!, size: 13, color: palette.accent),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: palette.accent,
              fontSize: 12.2,
              fontWeight: emphasized ? FontWeight.w700 : FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExteraBadgeCaptionCard extends StatefulWidget {
  const _ExteraBadgeCaptionCard({
    required this.caption,
    required this.palette,
    required this.fontFamily,
    required this.onTapUrl,
    required this.onTapUsername,
  });

  final String caption;
  final ExteraPalette palette;
  final String? fontFamily;
  final ValueChanged<String> onTapUrl;
  final ValueChanged<String> onTapUsername;

  @override
  State<_ExteraBadgeCaptionCard> createState() =>
      _ExteraBadgeCaptionCardState();
}

class _ExteraBadgeCaptionCardState extends State<_ExteraBadgeCaptionCard> {
  static final RegExp _kTokenPattern = RegExp(
    r'\[([^\]]+)\]\(([^)\s]+)\)|\*\*([^*]+)\*\*|(?<![A-Za-z0-9_.])(@[A-Za-z][A-Za-z0-9_]{2,31})|(https?://[^\s<>\]\)]+)',
  );

  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];
  late InlineSpan _rootSpan;

  @override
  void initState() {
    super.initState();
    _rebuildSpan();
  }

  @override
  void didUpdateWidget(covariant _ExteraBadgeCaptionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.caption != widget.caption ||
        oldWidget.palette != widget.palette ||
        oldWidget.fontFamily != widget.fontFamily) {
      _disposeRecognizers();
      _rebuildSpan();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  TapGestureRecognizer _addRecognizer(VoidCallback onTap) {
    final rec = TapGestureRecognizer()..onTap = onTap;
    _recognizers.add(rec);
    return rec;
  }

  void _rebuildSpan() {
    final p = widget.palette;
    final baseStyle = TextStyle(
      color: p.textPrimary,
      fontSize: 13.8,
      height: 1.4,
      fontWeight: FontWeight.w400,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    _rootSpan = TextSpan(
      style: baseStyle,
      children: _parseSegments(
        widget.caption,
        baseStyle,
        p.accent,
      ),
    );
  }

  List<InlineSpan> _parseSegments(
    String input,
    TextStyle baseStyle,
    Color linkColor, {
    bool bold = false,
    String? activeUrl,
  }) {
    final spans = <InlineSpan>[];
    var cursor = 0;

    TextStyle styleFor({bool isLink = false}) {
      return baseStyle.copyWith(
        fontWeight: bold
            ? FontWeight.w700
            : (isLink ? FontWeight.w600 : FontWeight.w400),
        color: isLink ? linkColor : baseStyle.color,
      );
    }

    void addPlain(String text) {
      if (text.isEmpty) {
        return;
      }
      if (activeUrl != null) {
        final target = activeUrl;
        spans.add(
          TextSpan(
            text: text,
            style: styleFor(isLink: true),
            recognizer: _addRecognizer(() => widget.onTapUrl(target)),
          ),
        );
      } else {
        spans.add(TextSpan(text: text, style: styleFor()));
      }
    }

    for (final match in _kTokenPattern.allMatches(input)) {
      if (match.start > cursor) {
        addPlain(input.substring(cursor, match.start));
      }
      final linkLabel = match.group(1);
      final linkUrl = match.group(2);
      final boldInner = match.group(3);
      final username = match.group(4);
      final bareUrl = match.group(5);

      if (linkLabel != null && linkUrl != null) {
        spans.addAll(
          _parseSegments(
            linkLabel,
            baseStyle,
            linkColor,
            bold: bold,
            activeUrl: linkUrl,
          ),
        );
      } else if (boldInner != null) {
        spans.addAll(
          _parseSegments(
            boldInner,
            baseStyle,
            linkColor,
            bold: true,
            activeUrl: activeUrl,
          ),
        );
      } else if (username != null) {
        if (activeUrl != null) {
          addPlain(username);
        } else {
          final handle = username;
          spans.add(
            TextSpan(
              text: handle,
              style: styleFor(isLink: true),
              recognizer: _addRecognizer(() => widget.onTapUsername(handle)),
            ),
          );
        }
      } else if (bareUrl != null) {
        var cleanUrl = bareUrl;
        var trailing = '';
        while (cleanUrl.isNotEmpty &&
            '.,;:!?'.contains(cleanUrl[cleanUrl.length - 1])) {
          trailing = cleanUrl[cleanUrl.length - 1] + trailing;
          cleanUrl = cleanUrl.substring(0, cleanUrl.length - 1);
        }
        if (cleanUrl.isNotEmpty) {
          final target = activeUrl ?? cleanUrl;
          spans.add(
            TextSpan(
              text: cleanUrl,
              style: styleFor(isLink: true),
              recognizer: _addRecognizer(() => widget.onTapUrl(target)),
            ),
          );
        }
        if (trailing.isNotEmpty) {
          addPlain(trailing);
        }
      }
      cursor = match.end;
    }

    if (cursor < input.length) {
      addPlain(input.substring(cursor));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: p.textPrimary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: p.divider.withValues(alpha: 0.65),
          width: 1.0,
        ),
      ),
      child: Text.rich(
        _rootSpan,
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _ExteraPerkRow extends StatelessWidget {
  const _ExteraPerkRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.title,
    required this.description,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: palette.accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: SolarIcon(
            icon,
            size: 18,
            color: palette.accent,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13.8,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12.2,
                  height: 1.35,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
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

/// Subtle diagonal specular sheen sweep for unique collectible gift surfaces.
class GiftSheenOverlay extends StatefulWidget {
  const GiftSheenOverlay({
    super.key,
    this.enabled = true,
    this.opacity = 0.14,
  });

  final bool enabled;
  final double opacity;

  @override
  State<GiftSheenOverlay> createState() => _GiftSheenOverlayState();
}

class _GiftSheenOverlayState extends State<GiftSheenOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncRunning();
  }

  @override
  void didUpdateWidget(covariant GiftSheenOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      _syncRunning();
    }
  }

  void _syncRunning() {
    final allow = widget.enabled &&
        ExteraMotion.duration(context, const Duration(milliseconds: 300)) !=
            Duration.zero;
    if (allow && !_running) {
      _running = true;
      _ctrl.repeat();
    } else if (!allow && _running) {
      _running = false;
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_running) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _GiftSheenPainter(
            animation: _ctrl,
            maxOpacity: widget.opacity,
          ),
        ),
      ),
    );
  }
}

class _GiftSheenPainter extends CustomPainter {
  _GiftSheenPainter({
    required this.animation,
    required this.maxOpacity,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final double maxOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final raw = animation.value;
    // Sweep across during the first 26% of the cycle; rest cleanly afterwards.
    if (raw > 0.26 || size.isEmpty) {
      return;
    }
    final t = Curves.easeInOutCubic.transform((raw / 0.26).clamp(0.0, 1.0));
    final envelope = math.sin(t * math.pi).clamp(0.0, 1.0);
    final alpha = maxOpacity * envelope;
    if (alpha <= 0.005) {
      return;
    }
    final diag = size.width + size.height;
    final bandX = -size.height * 0.6 + diag * 1.4 * t;
    final bandW = math.max(54.0, size.width * 0.34);
    final rect = Offset.zero & size;
    final grad = ui.Gradient.linear(
      Offset(bandX - bandW, 0),
      Offset(bandX + bandW, size.height * 0.65),
      <Color>[
        Colors.white.withValues(alpha: 0.0),
        Colors.white.withValues(alpha: alpha),
        Colors.white.withValues(alpha: 0.0),
      ],
      const <double>[0.0, 0.5, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = grad);
  }

  @override
  bool shouldRepaint(covariant _GiftSheenPainter oldDelegate) =>
      oldDelegate.maxOpacity != maxOpacity;
}

/// Non-blocking celebratory burst/confetti overlay after buying, selling, upgrading, or sending gifts.
class GiftCelebrationOverlay {
  const GiftCelebrationOverlay._();

  static void show(
    BuildContext context, {
    Color primaryColor = const Color(0xFFF5B73E),
    Color secondaryColor = const Color(0xFF3390EC),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      return;
    }
    if (ExteraMotion.duration(context, const Duration(milliseconds: 300)) ==
        Duration.zero) {
      return;
    }
    late final OverlayEntry entry;
    var removed = false;
    void finish() {
      if (removed) {
        return;
      }
      removed = true;
      entry.remove();
    }

    entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: _GiftCelebrationBurst(
          primaryColor: primaryColor,
          secondaryColor: secondaryColor,
          onDone: finish,
        ),
      ),
    );
    overlay.insert(entry);
  }
}

class _CelebrationParticle {
  const _CelebrationParticle({
    required this.angle,
    required this.speed,
    required this.size,
    required this.spin,
    required this.color,
    required this.isStar,
  });

  final double angle;
  final double speed;
  final double size;
  final double spin;
  final Color color;
  final bool isStar;
}

class _GiftCelebrationBurst extends StatefulWidget {
  const _GiftCelebrationBurst({
    required this.primaryColor,
    required this.secondaryColor,
    required this.onDone,
  });

  final Color primaryColor;
  final Color secondaryColor;
  final VoidCallback onDone;

  @override
  State<_GiftCelebrationBurst> createState() => _GiftCelebrationBurstState();
}

class _GiftCelebrationBurstState extends State<_GiftCelebrationBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<_CelebrationParticle> _particles;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(DateTime.now().microsecondsSinceEpoch & 0xFFFF);
    final colors = <Color>[
      widget.primaryColor,
      widget.secondaryColor,
      const Color(0xFF34C759),
      const Color(0xFFFF6B8B),
      Colors.white,
    ];
    _particles = List<_CelebrationParticle>.generate(28, (i) {
      final baseAngle = (i / 28.0) * math.pi * 2.0;
      return _CelebrationParticle(
        angle: baseAngle + (rng.nextDouble() - 0.5) * 0.28,
        speed: 110.0 + rng.nextDouble() * 190.0,
        size: 4.5 + rng.nextDouble() * 4.5,
        spin: (rng.nextDouble() - 0.5) * 7.0,
        color: colors[i % colors.length],
        isStar: i.isEven,
      );
    }, growable: false);

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 920),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onDone();
        }
      });
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _CelebrationPainter(
          animation: _ctrl,
          particles: _particles,
        ),
      ),
    );
  }
}

class _CelebrationPainter extends CustomPainter {
  _CelebrationPainter({
    required this.animation,
    required this.particles,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final List<_CelebrationParticle> particles;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    if (t >= 1.0 || size.isEmpty) {
      return;
    }
    final origin = Offset(size.width * 0.5, size.height * 0.44);
    final travelT = Curves.easeOutCubic.transform(t);
    final alpha = t < 0.65
        ? 1.0
        : (1.0 - ((t - 0.65) / 0.35)).clamp(0.0, 1.0);
    if (alpha <= 0.01) {
      return;
    }
    final gravity = 240.0 * t * t;
    final paint = Paint()..style = PaintingStyle.fill;

    for (final p in particles) {
      final dx = math.cos(p.angle) * p.speed * travelT;
      final dy = math.sin(p.angle) * p.speed * travelT + gravity;
      final pos = origin + Offset(dx, dy);
      paint.color = p.color.withValues(alpha: alpha);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(p.spin * t);
      if (p.isStar) {
        final s = p.size * (0.75 + 0.35 * (1.0 - t));
        final path = Path()
          ..moveTo(0, -s)
          ..lineTo(s * 0.34, -s * 0.34)
          ..lineTo(s, 0)
          ..lineTo(s * 0.34, s * 0.34)
          ..lineTo(0, s)
          ..lineTo(-s * 0.34, s * 0.34)
          ..lineTo(-s, 0)
          ..lineTo(-s * 0.34, -s * 0.34)
          ..close();
        canvas.drawPath(path, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: p.size * 1.4,
              height: p.size * 0.72,
            ),
            const Radius.circular(2.0),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _CelebrationPainter oldDelegate) => false;
}
