import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../state/chat_store.dart';
import '../../state/controllers/performance_controller.dart';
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
    this.maxTextWidth,
  }) : super(children: <Widget>[text, meta]);

  final double metaGap;
  final double metaBottomSpacing;

  /// When the text contains explicit newlines, pass the intrinsic width of the
  /// final line so `IntrinsicWidth` does not widen the bubble unnecessarily.
  final double? lastLineIntrinsicWidth;

  /// Upper width constraint used by `computeMaxIntrinsicWidth` so wrapped
  /// multi-line text does not stretch `IntrinsicWidth` to the full max width.
  final double? maxTextWidth;

  @override
  RenderBubbleTextWithMeta createRenderObject(BuildContext context) {
    return RenderBubbleTextWithMeta(
      metaGap: metaGap,
      metaBottomSpacing: metaBottomSpacing,
      lastLineIntrinsicWidth: lastLineIntrinsicWidth,
      maxTextWidth: maxTextWidth,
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
      ..lastLineIntrinsicWidth = lastLineIntrinsicWidth
      ..maxTextWidth = maxTextWidth;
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
    double? maxTextWidth,
  })  : _metaGap = metaGap,
        _metaBottomSpacing = metaBottomSpacing,
        _lastLineIntrinsicWidth = lastLineIntrinsicWidth,
        _maxTextWidth = maxTextWidth;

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

  double? _maxTextWidth;
  double? get maxTextWidth => _maxTextWidth;
  set maxTextWidth(double? value) {
    if (_maxTextWidth == value) return;
    _maxTextWidth = value;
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

  int _trimmedTextLength(String plain) {
    var len = plain.length;
    while (len > 0) {
      final cu = plain.codeUnitAt(len - 1);
      if (cu == 0x0A || cu == 0x0D || cu == 0x20 || cu == 0x09) {
        len--;
      } else {
        break;
      }
    }
    return len;
  }

  ({
    double maxLineRight,
    double lastLineRight,
    double lastLineLeft,
    bool lastLineRtl,
  }) _groupLineBoxes(
    List<ui.TextBox> boxes,
    double clampWidth,
    bool endsWithNewline,
    TextDirection? fallbackDirection,
  ) {
    final lineTops = <double>[];
    final lineRights = <double>[];
    final lineLefts = <double>[];
    final lineRtls = <bool>[];
    for (final box in boxes) {
      final left = box.left.clamp(0.0, clampWidth);
      final right = box.right.clamp(0.0, clampWidth);
      final isRtl = box.direction == ui.TextDirection.rtl;
      var matchedIdx = -1;
      for (var i = 0; i < lineTops.length; i++) {
        if ((box.top - lineTops[i]).abs() <= 2.0) {
          matchedIdx = i;
          break;
        }
      }
      if (matchedIdx < 0) {
        lineTops.add(box.top);
        lineLefts.add(left);
        lineRights.add(right);
        lineRtls.add(isRtl);
      } else {
        if (left < lineLefts[matchedIdx]) {
          lineLefts[matchedIdx] = left;
        }
        if (right > lineRights[matchedIdx]) {
          lineRights[matchedIdx] = right;
        }
        if (isRtl) {
          lineRtls[matchedIdx] = true;
        }
      }
    }

    var maxLineRight = 0.0;
    var bottomLineTop = -double.infinity;
    var lastLineRight = 0.0;
    var lastLineLeft = 0.0;
    var lastLineRtl = fallbackDirection == TextDirection.rtl;
    for (var i = 0; i < lineTops.length; i++) {
      final spanW = lineRights[i] - lineLefts[i];
      if (lineRights[i] > maxLineRight) {
        maxLineRight = lineRights[i];
      }
      if (spanW > maxLineRight) {
        maxLineRight = spanW;
      }
      if (lineTops[i] > bottomLineTop) {
        bottomLineTop = lineTops[i];
        lastLineRight = lineRights[i];
        lastLineLeft = lineLefts[i];
        lastLineRtl =
            lineRtls[i] || fallbackDirection == TextDirection.rtl;
      }
    }
    if (endsWithNewline) {
      lastLineRight = 0.0;
      lastLineLeft = clampWidth;
    }
    return (
      maxLineRight: maxLineRight.clamp(0.0, clampWidth),
      lastLineRight: lastLineRight.clamp(0.0, clampWidth),
      lastLineLeft: lastLineLeft.clamp(0.0, clampWidth),
      lastLineRtl: lastLineRtl,
    );
  }

  ({
    double maxLineRight,
    double lastLineRight,
    double lastLineLeft,
    bool lastLineRtl,
  }) _measureTextLines(
    RenderBox textChild,
    Size textSize,
  ) {
    final paragraph = _findRenderParagraph(textChild);
    if (paragraph == null) {
      return (
        maxLineRight: textSize.width,
        lastLineRight: textSize.width,
        lastLineLeft: 0.0,
        lastLineRtl: false,
      );
    }
    final isRtlDir = paragraph.textDirection == TextDirection.rtl;
    final plain = paragraph.text.toPlainText(
      includePlaceholders: true,
      includeSemanticsLabels: false,
    );
    if (plain.isEmpty) {
      return (
        maxLineRight: 0.0,
        lastLineRight: 0.0,
        lastLineLeft: textSize.width,
        lastLineRtl: isRtlDir,
      );
    }
    final endsWithNewline = plain.endsWith('\n');
    final trimmedLen = _trimmedTextLength(plain);
    if (trimmedLen == 0) {
      return (
        maxLineRight: 0.0,
        lastLineRight: 0.0,
        lastLineLeft: textSize.width,
        lastLineRtl: isRtlDir,
      );
    }
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: trimmedLen),
    );
    if (boxes.isEmpty) {
      return (
        maxLineRight: textSize.width,
        lastLineRight: endsWithNewline ? 0.0 : textSize.width,
        lastLineLeft: endsWithNewline ? textSize.width : 0.0,
        lastLineRtl: isRtlDir,
      );
    }
    return _groupLineBoxes(
      boxes,
      textSize.width,
      endsWithNewline,
      paragraph.textDirection,
    );
  }

  ({
    double maxLineRight,
    double lastLineRight,
    double lastLineLeft,
    bool lastLineRtl,
    double height,
  })? _measureWrappedAt(RenderBox textChild, double wrapMaxW) {
    if (!wrapMaxW.isFinite || wrapMaxW <= 0.0) {
      return null;
    }
    final paragraph = _findRenderParagraph(textChild);
    if (paragraph == null) {
      return null;
    }
    final plain = paragraph.text.toPlainText(
      includePlaceholders: true,
      includeSemanticsLabels: false,
    );
    if (plain.isEmpty) {
      return (
        maxLineRight: 0.0,
        lastLineRight: 0.0,
        lastLineLeft: wrapMaxW,
        lastLineRtl: paragraph.textDirection == TextDirection.rtl,
        height: 0.0,
      );
    }

    var placeholderCount = 0;
    paragraph.text.visitChildren((span) {
      if (span is PlaceholderSpan) {
        placeholderCount++;
      }
      return true;
    });

    final placeholderDims = <PlaceholderDimensions>[];
    if (placeholderCount > 0) {
      paragraph.visitChildren((child) {
        if (child is RenderBox) {
          final w = child.getMaxIntrinsicWidth(double.infinity);
          final h = child.getMaxIntrinsicHeight(w);
          placeholderDims.add(
            PlaceholderDimensions(
              size: Size(w, h),
              alignment: PlaceholderAlignment.middle,
            ),
          );
        }
      });
      if (placeholderDims.length != placeholderCount) {
        return null;
      }
    }

    final tp = TextPainter(
      text: paragraph.text,
      textDirection: paragraph.textDirection,
      textAlign: paragraph.textAlign,
      textScaler: paragraph.textScaler,
      maxLines: paragraph.maxLines,
      locale: paragraph.locale,
      strutStyle: paragraph.strutStyle,
      textWidthBasis: paragraph.textWidthBasis,
      textHeightBehavior: paragraph.textHeightBehavior,
    );
    try {
      if (placeholderDims.isNotEmpty) {
        tp.setPlaceholderDimensions(placeholderDims);
      }
      tp.layout(maxWidth: wrapMaxW);
      final endsWithNewline = plain.endsWith('\n');
      final trimmedLen = _trimmedTextLength(plain);
      if (trimmedLen == 0) {
        return (
          maxLineRight: 0.0,
          lastLineRight: 0.0,
          lastLineLeft: wrapMaxW,
          lastLineRtl: paragraph.textDirection == TextDirection.rtl,
          height: tp.height,
        );
      }
      final boxes = tp.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: trimmedLen),
      );
      if (boxes.isEmpty) {
        final w = tp.width.clamp(0.0, wrapMaxW);
        return (
          maxLineRight: w,
          lastLineRight: endsWithNewline ? 0.0 : w,
          lastLineLeft: endsWithNewline ? wrapMaxW : 0.0,
          lastLineRtl: paragraph.textDirection == TextDirection.rtl,
          height: tp.height,
        );
      }
      final grouped = _groupLineBoxes(
        boxes,
        wrapMaxW,
        endsWithNewline,
        paragraph.textDirection,
      );
      return (
        maxLineRight: grouped.maxLineRight,
        lastLineRight: grouped.lastLineRight,
        lastLineLeft: grouped.lastLineLeft,
        lastLineRtl: grouped.lastLineRtl,
        height: tp.height,
      );
    } finally {
      tp.dispose();
    }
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
    final maxW = _maxTextWidth;
    if (maxW != null && maxW.isFinite && maxW > 0.0) {
      if (textMax > maxW) {
        final wrapped = _measureWrappedAt(textChild, maxW);
        if (wrapped != null) {
          final fitsInline =
              wrapped.lastLineRight + _metaGap + metaMax <= maxW + 0.5;
          final needed = fitsInline
              ? math.max(
                  wrapped.maxLineRight,
                  wrapped.lastLineRight + _metaGap + metaMax,
                )
              : math.max(wrapped.maxLineRight, metaMax);
          return math.min(maxW, needed + 1.5);
        }
      } else if (lastW + _metaGap + metaMax > maxW + 0.5) {
        return math.min(maxW, math.max(textMax, metaMax) + 1.5);
      }
    }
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
    final metaMaxW = metaChild.getMaxIntrinsicWidth(double.infinity);
    if (width.isFinite && width > 0.0) {
      final wrapped = _measureWrappedAt(textChild, width);
      if (wrapped != null) {
        final fitsInline =
            wrapped.lastLineRight + _metaGap + metaMaxW <= width + 0.5;
        return fitsInline
            ? math.max(wrapped.height, metaH)
            : wrapped.height + _metaBottomSpacing + metaH;
      }
    }
    final textMaxW = textChild.getMaxIntrinsicWidth(double.infinity);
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
    final wrapped = constraints.maxWidth.isFinite
        ? _measureWrappedAt(textChild, constraints.maxWidth)
        : null;
    final maxLineRight = wrapped?.maxLineRight ?? textSize.width;
    final lastLineRight =
        wrapped?.lastLineRight ?? (_lastLineIntrinsicWidth ?? textSize.width);
    final fitsInline =
        lastLineRight + _metaGap + metaSize.width <= constraints.maxWidth + 0.5;
    final width = constraints.hasTightWidth
        ? constraints.maxWidth
        : constraints.constrainWidth(
            math.max(
              constraints.minWidth,
              fitsInline
                  ? math.max(
                      maxLineRight,
                      lastLineRight + _metaGap + metaSize.width,
                    )
                  : math.max(maxLineRight, metaSize.width),
            ),
          );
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

    final maxW = constraints.maxWidth;
    final minW = constraints.minWidth;

    textChild.layout(
      BoxConstraints(minWidth: 0, maxWidth: maxW),
      parentUsesSize: true,
    );
    final textSize = textChild.size;
    (textChild.parentData! as _BubbleTextMetaParentData).offset = Offset.zero;

    if (metaChild == null || metaChild == textChild) {
      size = constraints.constrain(textSize);
      return;
    }

    metaChild.layout(
      BoxConstraints.loose(Size(maxW, constraints.maxHeight)),
      parentUsesSize: true,
    );
    final metaSize = metaChild.size;
    final measured = _measureTextLines(textChild, textSize);
    final maxLineRight = measured.maxLineRight;
    final lastLineRight = measured.lastLineRight;
    final lastLineLeft = measured.lastLineLeft;
    final lastLineRtl = measured.lastLineRtl;

    // For RTL paragraphs, trailing metadata sits on the left edge so it never
    // overlaps right-anchored Arabic/Hebrew text on the last line.
    final bool fitsInline = lastLineRtl
        ? (lastLineLeft >= metaSize.width + _metaGap - 0.5 ||
            (textSize.width - lastLineLeft) + _metaGap + metaSize.width <=
                maxW + 0.5)
        : (lastLineRight + _metaGap + metaSize.width <= maxW + 0.5);

    final double resolvedWidth;
    if (constraints.hasTightWidth) {
      resolvedWidth = maxW;
    } else if (fitsInline) {
      final neededInline = lastLineRtl
          ? math.max(
              maxLineRight,
              (textSize.width - lastLineLeft) + _metaGap + metaSize.width,
            )
          : math.max(maxLineRight, lastLineRight + _metaGap + metaSize.width);
      resolvedWidth = constraints.constrainWidth(math.max(minW, neededInline));
    } else {
      resolvedWidth = constraints.constrainWidth(
        math.max(minW, math.max(maxLineRight, metaSize.width)),
      );
    }

    final placeInline = fitsInline &&
        (lastLineRtl
            ? (lastLineLeft >= metaSize.width + _metaGap - 0.5 ||
                (resolvedWidth - (textSize.width - lastLineLeft)) >=
                    metaSize.width + _metaGap - 0.5)
            : (lastLineRight + _metaGap + metaSize.width <=
                resolvedWidth + 0.5));

    final double resolvedHeight;
    final Offset metaOffset;
    if (placeInline) {
      resolvedHeight = math.max(textSize.height, metaSize.height);
      final metaX = lastLineRtl
          ? 0.0
          : math.max(0.0, resolvedWidth - metaSize.width);
      metaOffset = Offset(
        metaX,
        math.max(0.0, resolvedHeight - metaSize.height),
      );
    } else {
      resolvedHeight = textSize.height + _metaBottomSpacing + metaSize.height;
      final metaX = lastLineRtl
          ? 0.0
          : math.max(0.0, resolvedWidth - metaSize.width);
      metaOffset = Offset(
        metaX,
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
  bool _tickerEnabled = true;

  static final Map<(String, TextStyle, double, TextDirection, TextScaler),
      List<Rect>> _lineRectsCache =
      <(String, TextStyle, double, TextDirection, TextScaler), List<Rect>>{};

  void _syncAnimation() {
    final shouldRun = widget.animate &&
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
      duration: const Duration(milliseconds: 1400),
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
  void didUpdateWidget(covariant BubbleSpoilerParticlesBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  @override
  void dispose() {
    PerformanceController.instance.removeListener(_syncAnimation);
    _ctrl.dispose();
    super.dispose();
  }

  static List<Rect> _computeLineRects(
    String text,
    TextStyle style,
    double maxWidth,
    TextDirection textDirection,
    TextScaler textScaler,
  ) {
    if (text.isEmpty || maxWidth <= 0) {
      return const <Rect>[];
    }
    final cacheKey = (text, style, maxWidth, textDirection, textScaler);
    final cached = _lineRectsCache.remove(cacheKey);
    if (cached != null) {
      _lineRectsCache[cacheKey] = cached;
      return cached;
    }
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(maxWidth: maxWidth);
    try {
      final boxes = tp.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: text.length),
      );
      final rects = <Rect>[];
      for (final b in boxes) {
        final r = Rect.fromLTRB(b.left, b.top, b.right, b.bottom);
        if (r.isEmpty) continue;
        final idx = rects.indexWhere((prev) => (prev.top - r.top).abs() <= 2.0);
        if (idx >= 0) {
          rects[idx] = rects[idx].expandToInclude(r);
        } else {
          rects.add(r);
        }
      }
      while (_lineRectsCache.length >= 128) {
        _lineRectsCache.remove(_lineRectsCache.keys.first);
      }
      _lineRectsCache[cacheKey] = rects;
      return rects;
    } finally {
      tp.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onReveal,
        child: ClipPath(
          clipper: _SpoilerLinesClipper(
            text: widget.text,
            style: widget.style,
            textDirection: textDirection,
            textScaler: textScaler,
          ),
          child: Stack(
            alignment: Alignment.topLeft,
            children: <Widget>[
              if (PerformanceController.instance.policy.allowChromeBlur)
                ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 5.5, sigmaY: 5.5),
                  child: Text(widget.text, style: widget.style),
                )
              else
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: widget.particleColor.withValues(alpha: 0.22),
                  ),
                  child: Opacity(
                    opacity: 0.0,
                    child: Text(widget.text, style: widget.style),
                  ),
                ),
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _SpoilerDotsPainter(
                      progress: _ctrl,
                      color: widget.particleColor,
                      seed: widget.text.hashCode,
                      text: widget.text,
                      style: widget.style,
                      textDirection: textDirection,
                      textScaler: textScaler,
                    ),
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

class _SpoilerLinesClipper extends CustomClipper<Path> {
  const _SpoilerLinesClipper({
    required this.text,
    required this.style,
    required this.textDirection,
    required this.textScaler,
  });

  final String text;
  final TextStyle style;
  final TextDirection textDirection;
  final TextScaler textScaler;

  @override
  Path getClip(Size size) {
    final lineRects = size.width > 0 && size.width.isFinite
        ? _BubbleSpoilerParticlesBoxState._computeLineRects(
            text,
            style,
            size.width,
            textDirection,
            textScaler,
          )
        : const <Rect>[];
    final path = Path();
    if (lineRects.isEmpty) {
      path.addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4)),
      );
      return path;
    }
    for (final r in lineRects) {
      path.addRRect(
        RRect.fromRectAndRadius(r.inflate(1.5), const Radius.circular(4)),
      );
    }
    return path;
  }

  @override
  bool shouldReclip(covariant _SpoilerLinesClipper oldClipper) {
    return oldClipper.text != text ||
        oldClipper.style != style ||
        oldClipper.textDirection != textDirection ||
        oldClipper.textScaler != textScaler;
  }
}

class _SpoilerDotsPainter extends CustomPainter {
  _SpoilerDotsPainter({
    required this.progress,
    required this.color,
    required this.seed,
    required this.text,
    required this.style,
    required this.textDirection,
    required this.textScaler,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final int seed;
  final String text;
  final TextStyle style;
  final TextDirection textDirection;
  final TextScaler textScaler;
  double _cachedWidth = -1;
  List<Rect> _cachedRects = const <Rect>[];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    if ((_cachedWidth - size.width).abs() > 0.5) {
      _cachedWidth = size.width;
      _cachedRects = size.width > 0 && size.width.isFinite
          ? _BubbleSpoilerParticlesBoxState._computeLineRects(
              text,
              style,
              size.width,
              textDirection,
              textScaler,
            )
          : const <Rect>[];
    }
    final targets =
        _cachedRects.isNotEmpty ? _cachedRects : <Rect>[Offset.zero & size];
    final paint = Paint()..style = PaintingStyle.fill;
    final t = progress.value * math.pi * 2;
    var state = seed == 0 ? 1337 : seed;
    for (final rect in targets) {
      final count = math.max(
        6,
        (rect.width * rect.height / 36).round().clamp(6, 48),
      );
      for (var i = 0; i < count; i++) {
        state = (state * 1664525 + 1013904223) & 0x7fffffff;
        final fx = (state % 1000) / 1000.0;
        state = (state * 1664525 + 1013904223) & 0x7fffffff;
        final fy = (state % 1000) / 1000.0;
        final phase = (i * 0.73) % (math.pi * 2);
        final alpha = 0.25 + 0.65 * (0.5 + 0.5 * math.sin(t + phase));
        final dx = rect.left +
            (fx * rect.width) +
            math.sin(t * 0.5 + phase) * 1.6;
        final dy = rect.top +
            (fy * rect.height) +
            math.cos(t * 0.5 + phase) * 1.6;
        paint.color = color.withValues(alpha: alpha);
        canvas.drawCircle(
          Offset(
            dx.clamp(rect.left, rect.right),
            dy.clamp(rect.top, rect.bottom),
          ),
          1.25,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SpoilerDotsPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.seed != seed ||
      oldDelegate.text != text ||
      oldDelegate.style != style ||
      oldDelegate.textDirection != textDirection ||
      oldDelegate.textScaler != textScaler;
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
