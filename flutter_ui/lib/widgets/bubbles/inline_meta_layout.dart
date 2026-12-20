import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../state/chat_store.dart';
import '../animated_custom_emoji.dart';

/// Lays out message text and its inline metadata (timestamp, edited/deleted
/// indicators, checkmarks) so the metadata sits on the last line whenever
/// horizontal room permits and drops cleanly onto a compact row otherwise.
class BubbleTextWithMeta extends MultiChildRenderObjectWidget {
  BubbleTextWithMeta({
    super.key,
    required Widget text,
    required Widget meta,
    this.metaGap = 8.0,
    this.metaBottomSpacing = 3.0,
    this.lastLineIntrinsicWidth,
  }) : super(children: <Widget>[text, meta]);

  final double metaGap;
  final double metaBottomSpacing;

  /// When the text contains explicit newlines, pass the intrinsic width of the
  /// final line so `IntrinsicWidth` does not widen the bubble unnecessarily.
  final double? lastLineIntrinsicWidth;

  @override
  RenderBubbleTextWithMeta createRenderObject(BuildContext context) {
    return RenderBubbleTextWithMeta(
      metaGap: metaGap,
      metaBottomSpacing: metaBottomSpacing,
      lastLineIntrinsicWidth: lastLineIntrinsicWidth,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderBubbleTextWithMeta renderObject,
  ) {
    renderObject
      ..metaGap = metaGap
      ..metaBottomSpacing = metaBottomSpacing
      ..lastLineIntrinsicWidth = lastLineIntrinsicWidth;
  }
}

class _BubbleTextMetaParentData extends ContainerBoxParentData<RenderBox> {}

class RenderBubbleTextWithMeta extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _BubbleTextMetaParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _BubbleTextMetaParentData> {
  RenderBubbleTextWithMeta({
    required double metaGap,
    required double metaBottomSpacing,
    double? lastLineIntrinsicWidth,
  })  : _metaGap = metaGap,
        _metaBottomSpacing = metaBottomSpacing,
        _lastLineIntrinsicWidth = lastLineIntrinsicWidth;

  double _metaGap;
  double get metaGap => _metaGap;
  set metaGap(double value) {
    if (_metaGap == value) return;
    _metaGap = value;
    markNeedsLayout();
  }

  double _metaBottomSpacing;
  double get metaBottomSpacing => _metaBottomSpacing;
  set metaBottomSpacing(double value) {
    if (_metaBottomSpacing == value) return;
    _metaBottomSpacing = value;
    markNeedsLayout();
  }

  double? _lastLineIntrinsicWidth;
  double? get lastLineIntrinsicWidth => _lastLineIntrinsicWidth;
  set lastLineIntrinsicWidth(double? value) {
    if (_lastLineIntrinsicWidth == value) return;
    _lastLineIntrinsicWidth = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _BubbleTextMetaParentData) {
      child.parentData = _BubbleTextMetaParentData();
    }
  }

  RenderParagraph? _findRenderParagraph(RenderObject node) {
    if (node is RenderParagraph) {
      return node;
    }
    RenderParagraph? found;
    node.visitChildren((child) {
      found ??= _findRenderParagraph(child);
    });
    return found;
  }

  double _measureLastLineRight(RenderBox textChild, Size textSize) {
    final paragraph = _findRenderParagraph(textChild);
    if (paragraph == null) {
      return textSize.width;
    }
    final plain = paragraph.text.toPlainText(
      includePlaceholders: true,
      includeSemanticsLabels: false,
    );
    if (plain.isEmpty) {
      return 0.0;
    }
    if (plain.endsWith('\n')) {
      return 0.0;
    }
    final caretDx = paragraph
        .getOffsetForCaret(
          TextPosition(offset: plain.length, affinity: TextAffinity.upstream),
          Rect.zero,
        )
        .dx;
    if (caretDx > 0.0) {
      return caretDx.clamp(0.0, textSize.width);
    }
    final tailStart = math.max(0, plain.length - 4);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: tailStart, extentOffset: plain.length),
    );
    if (boxes.isEmpty) {
      return textSize.width;
    }
    ui.TextBox bottomMost = boxes.first;
    for (final box in boxes) {
      if (box.bottom > bottomMost.bottom) {
        bottomMost = box;
      }
    }
    final lastLineMidY = (bottomMost.top + bottomMost.bottom) * 0.5;
    double right = 0.0;
    for (final box in boxes) {
      if (box.bottom > lastLineMidY && box.right > right) {
        right = box.right;
      }
    }
    return right.clamp(0.0, textSize.width);
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    final textChild = firstChild;
    final metaChild = lastChild;
    if (textChild == null) return 0.0;
    final textMin = textChild.getMinIntrinsicWidth(height);
    if (metaChild == null || metaChild == textChild) return textMin;
    return math.max(textMin, metaChild.getMinIntrinsicWidth(height));
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    final textChild = firstChild;
    final metaChild = lastChild;
    if (textChild == null) return 0.0;
    final textMax = textChild.getMaxIntrinsicWidth(height);
    if (metaChild == null || metaChild == textChild) return textMax;
    final metaMax = metaChild.getMaxIntrinsicWidth(height);
    final lastW = _lastLineIntrinsicWidth ?? textMax;
    // +1.5px safety cushion prevents subpixel SkParagraph rounding from pushing
    // short single-line timestamps onto an orphan line inside IntrinsicWidth.
    return math.max(textMax, lastW + _metaGap + metaMax) + 1.5;
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    final textChild = firstChild;
    final metaChild = lastChild;
    if (textChild == null) return 0.0;
    final textH = textChild.getMinIntrinsicHeight(width);
    if (metaChild == null || metaChild == textChild) return textH;
    return math.max(textH, metaChild.getMinIntrinsicHeight(width));
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    final textChild = firstChild;
    final metaChild = lastChild;
    if (textChild == null) return 0.0;
    final textH = textChild.getMaxIntrinsicHeight(width);
    if (metaChild == null || metaChild == textChild) return textH;
    final metaH = metaChild.getMaxIntrinsicHeight(width);
    final textMaxW = textChild.getMaxIntrinsicWidth(double.infinity);
    final metaMaxW = metaChild.getMaxIntrinsicWidth(double.infinity);
    final lastW = _lastLineIntrinsicWidth ?? textMaxW;
    if (lastW + _metaGap + metaMaxW <= width + 0.5) {
      return math.max(textH, metaH);
    }
    return textH + _metaBottomSpacing + metaH;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final textChild = firstChild;
    final metaChild = lastChild;
    if (textChild == null) return constraints.smallest;
    final textSize = textChild.getDryLayout(
      BoxConstraints(minWidth: 0, maxWidth: constraints.maxWidth),
    );
    if (metaChild == null || metaChild == textChild) {
      return constraints.constrain(textSize);
    }
    final metaSize = metaChild.getDryLayout(
      BoxConstraints.loose(Size(constraints.maxWidth, constraints.maxHeight)),
    );
    final lastW = _lastLineIntrinsicWidth ?? textSize.width;
    final fitsInline = lastW + _metaGap + metaSize.width <= constraints.maxWidth + 0.5;
    final width = constraints.hasTightWidth
        ? constraints.maxWidth
        : (fitsInline
            ? math.max(textSize.width, lastW + _metaGap + metaSize.width)
            : math.max(textSize.width, metaSize.width));
    final height = fitsInline
        ? math.max(textSize.height, metaSize.height)
        : textSize.height + _metaBottomSpacing + metaSize.height;
    return constraints.constrain(Size(width, height));
  }

  @override
  void performLayout() {
    final textChild = firstChild;
    final metaChild = lastChild;
    if (textChild == null) {
      size = constraints.smallest;
      return;
    }

    textChild.layout(
      BoxConstraints(minWidth: 0, maxWidth: constraints.maxWidth),
      parentUsesSize: true,
    );
    final textSize = textChild.size;
    (textChild.parentData! as _BubbleTextMetaParentData).offset = Offset.zero;

    if (metaChild == null || metaChild == textChild) {
      size = constraints.constrain(textSize);
      return;
    }

    metaChild.layout(
      BoxConstraints.loose(Size(constraints.maxWidth, constraints.maxHeight)),
      parentUsesSize: true,
    );
    final metaSize = metaChild.size;
    final lastLineRight = _measureLastLineRight(textChild, textSize);

    final double resolvedWidth;
    if (constraints.hasTightWidth) {
      resolvedWidth = constraints.maxWidth;
    } else if (lastLineRight + _metaGap + metaSize.width <=
        constraints.maxWidth + 0.5) {
      resolvedWidth = constraints.constrainWidth(
        math.max(textSize.width, lastLineRight + _metaGap + metaSize.width),
      );
    } else {
      resolvedWidth = constraints.constrainWidth(
        math.max(textSize.width, metaSize.width),
      );
    }

    final fitsInline =
        lastLineRight + _metaGap + metaSize.width <= resolvedWidth + 0.5;

    final double resolvedHeight;
    final Offset metaOffset;
    if (fitsInline) {
      resolvedHeight = math.max(textSize.height, metaSize.height);
      metaOffset = Offset(
        math.max(0.0, resolvedWidth - metaSize.width),
        math.max(0.0, resolvedHeight - metaSize.height),
      );
    } else {
      resolvedHeight = textSize.height + _metaBottomSpacing + metaSize.height;
      metaOffset = Offset(
        math.max(0.0, resolvedWidth - metaSize.width),
        textSize.height + _metaBottomSpacing,
      );
    }

    (metaChild.parentData! as _BubbleTextMetaParentData).offset = metaOffset;
    size = constraints.constrain(Size(resolvedWidth, resolvedHeight));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}

class BubbleCustomEmojiInline extends StatelessWidget {
  const BubbleCustomEmojiInline({
    super.key,
    required this.store,
    required this.docId,
    required this.fallbackText,
    required this.size,
    required this.animate,
    required this.style,
  });

  final ChatStore store;
  final int docId;
  final String fallbackText;
  final double size;
  final bool animate;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return AnimatedCustomEmoji(
      store: store,
      docId: docId,
      fallbackEmoji: fallbackText,
      size: size,
      animate: animate,
      fallbackStyle: style,
    );
  }
}

class BubbleSpoilerParticlesBox extends StatefulWidget {
  const BubbleSpoilerParticlesBox({
    super.key,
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
  State<BubbleSpoilerParticlesBox> createState() =>
      _BubbleSpoilerParticlesBoxState();
}

class _BubbleSpoilerParticlesBoxState extends State<BubbleSpoilerParticlesBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.animate) {
      _ctrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant BubbleSpoilerParticlesBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.animate && _ctrl.isAnimating) {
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
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onReveal,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 5.5, sigmaY: 5.5),
                child: Text(widget.text, style: widget.style),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _SpoilerDotsPainter(
                    progress: _ctrl,
                    color: widget.particleColor,
                    seed: widget.text.hashCode,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpoilerDotsPainter extends CustomPainter {
  _SpoilerDotsPainter({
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
        math.max(8, (size.width * size.height / 36).round().clamp(8, 60));
    final t = progress.value * math.pi * 2;
    var state = seed == 0 ? 1337 : seed;
    for (var i = 0; i < count; i++) {
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final fx = (state % 1000) / 1000.0;
      state = (state * 1664525 + 1013904223) & 0x7fffffff;
      final fy = (state % 1000) / 1000.0;
      final phase = (i * 0.73) % (math.pi * 2);
      final alpha = 0.25 + 0.65 * (0.5 + 0.5 * math.sin(t + phase));
      final dx = (fx * size.width) + math.sin(t * 0.5 + phase) * 1.6;
      final dy = (fy * size.height) + math.cos(t * 0.5 + phase) * 1.6;
      paint.color = color.withValues(alpha: alpha);
      canvas.drawCircle(
        Offset(dx.clamp(0, size.width), dy.clamp(0, size.height)),
        1.25,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpoilerDotsPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.seed != seed;
}

class BubbleTailPainter extends CustomPainter {
  const BubbleTailPainter({
    required this.color,
    required this.borderColor,
    required this.borderWidth,
    required this.isOut,
  });

  final Color color;
  final Color? borderColor;
  final double borderWidth;
  final bool isOut;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (!isOut) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }

    final fillPath = Path()
      ..moveTo(0, 0)
      ..lineTo(5.0, 0)
      ..cubicTo(5.0, 9.0, 6.2, 14.8, 10.4, 17.6)
      ..cubicTo(11.1, 18.1, 10.9, 19.8, 9.6, 20.0)
      ..lineTo(0, 20.0)
      ..close();

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawPath(fillPath, fillPaint);

    if (borderColor != null && borderWidth > 0) {
      final inset = borderWidth * 0.5;
      final strokePath = Path()
        ..moveTo(5.0 - inset, 0)
        ..cubicTo(
          5.0 - inset,
          9.0,
          6.2 - inset,
          14.8,
          10.4 - inset,
          17.6,
        )
        ..cubicTo(
          11.1 - inset,
          18.1,
          10.9 - inset,
          20.0 - inset,
          9.6,
          20.0 - inset,
        )
        ..lineTo(0.5, 20.0 - inset);

      final strokePaint = Paint()
        ..color = borderColor!
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true;
      canvas.drawPath(strokePath, strokePaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(BubbleTailPainter oldDelegate) {
    return color != oldDelegate.color ||
        borderColor != oldDelegate.borderColor ||
        borderWidth != oldDelegate.borderWidth ||
        isOut != oldDelegate.isOut;
  }
}

class BubbleVoiceWaveformPainter extends CustomPainter {
  const BubbleVoiceWaveformPainter({
    required this.waveform,
    required this.progress01,
    required this.playedColor,
    required this.unplayedColor,
  });

  static const List<int> _kFallbackEnvelope = <int>[
    6, 10, 16, 22, 14, 26, 20, 12, 18, 28, 24, 15, 11, 20,
    25, 19, 13, 23, 27, 17, 10, 15, 21, 14, 9, 13, 8, 5,
  ];

  final List<int> waveform;
  final double progress01;
  final Color playedColor;
  final Color unplayedColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) {
      return;
    }
    final source = waveform.isNotEmpty ? waveform : _kFallbackEnvelope;
    const barWidth = 2.6;
    const gap = 2.0;
    final barCount =
        ((size.width + gap) / (barWidth + gap)).floor().clamp(14, 40);
    final totalUsedWidth = barCount * barWidth + (barCount - 1) * gap;
    final startX = math.max(0.0, (size.width - totalUsedWidth) * 0.5);

    final playedPaint = Paint()
      ..color = playedColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final unplayedPaint = Paint()
      ..color = unplayedColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    for (var i = 0; i < barCount; i++) {
      final srcIdx =
          ((i / barCount) * source.length).floor().clamp(0, source.length - 1);
      final amp = (source[srcIdx].clamp(0, 31)) / 31.0;
      final barHeight = math.max(3.0, amp * size.height);
      final left = startX + i * (barWidth + gap);
      final top = size.height - barHeight;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, barWidth, barHeight),
        const Radius.circular(1.3),
      );
      final barCenterProgress = (i + 0.5) / barCount;
      canvas.drawRRect(
        rect,
        barCenterProgress <= progress01 ? playedPaint : unplayedPaint,
      );
    }
  }

  @override
  bool shouldRepaint(BubbleVoiceWaveformPainter oldDelegate) {
    return progress01 != oldDelegate.progress01 ||
        playedColor != oldDelegate.playedColor ||
        unplayedColor != oldDelegate.unplayedColor ||
        waveform != oldDelegate.waveform;
  }
}
