part of '../gift_visual_helpers.dart';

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
        TickerMode.of(context) &&
        ExteraMotion.animationsEnabled(context);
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
