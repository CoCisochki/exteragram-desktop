part of '../gift_visual_helpers.dart';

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
