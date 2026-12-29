part of '../channel_stats_modal.dart';

class _StatsGraphPainter extends CustomPainter {
  const _StatsGraphPainter({
    required this.palette,
    required this.graph,
    required this.renderMode,
    required this.startIdx,
    required this.endIdx,
    required this.visibleSeriesIndices,
    required this.seriesColors,
    required this.hoverIndex,
    required this.fontFamily,
    required this.formatTimestamp,
  });

  final ExteraPalette palette;
  final ChannelStatsGraph graph;
  final _GraphRenderMode renderMode;
  final int startIdx;
  final int endIdx;
  final List<int> visibleSeriesIndices;
  final List<Color> seriesColors;
  final int? hoverIndex;
  final String fontFamily;
  final String Function(int ts) formatTimestamp;

  double _valAt(int sIdx, int globalIdx) {
    final vals = graph.series[sIdx].values;
    if (globalIdx < 0 || globalIdx >= vals.length) return 0.0;
    return vals[globalIdx];
  }

  void _paintGridAndXLabels(
    Canvas canvas,
    Rect plotRect,
    double leftPad,
    double minVal,
    double maxVal, {
    required bool isPercent,
    Color? leftLabelColor,
    double? rightMin,
    double? rightMax,
    Color? rightLabelColor,
  }) {
    final gridPaint = Paint()
      ..color = palette.divider.withValues(alpha: palette.isDark ? 0.26 : 0.55)
      ..strokeWidth = 0.75;

    const gridSteps = 3;
    for (var i = 0; i <= gridSteps; i++) {
      final frac = i / gridSteps;
      final y = plotRect.bottom - frac * plotRect.height;
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        gridPaint,
      );
      final val = minVal + (maxVal - minVal) * frac;
      final tp = TextPainter(
        text: TextSpan(
          text: _formatChartValue(val, isPercent: isPercent),
          style: TextStyle(
            color: leftLabelColor ?? palette.textMuted,
            fontSize: 10.0,
            fontFamily: fontFamily,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 6);
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));

      if (rightMin != null && rightMax != null) {
        final rVal = rightMin + (rightMax - rightMin) * frac;
        final rtp = TextPainter(
          text: TextSpan(
            text: _formatChartValue(rVal, isPercent: false),
            style: TextStyle(
              color: rightLabelColor ?? palette.textMuted,
              fontSize: 10.0,
              fontFamily: fontFamily,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 36);
        rtp.paint(canvas, Offset(plotRect.right + 6, y - rtp.height / 2));
      }
    }

    if (graph.xTimestamps.isNotEmpty) {
      final count = endIdx - startIdx + 1;
      final localIdxs = <int>{
        0,
        if (count > 2) count ~/ 2,
        math.max(0, count - 1),
      }.toList()
        ..sort();
      for (final local in localIdxs) {
        final global = startIdx + local;
        if (global < 0 || global >= graph.xTimestamps.length) continue;
        final label = formatTimestamp(graph.xTimestamps[global]);
        if (label.isEmpty) continue;
        final xFrac = count <= 1 ? 0.5 : local / (count - 1);
        final x = plotRect.left + xFrac * plotRect.width;
        final tp = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              color: palette.textMuted,
              fontSize: 10.0,
              fontFamily: fontFamily,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final dx = (x - tp.width / 2)
            .clamp(
              plotRect.left,
              math.max(plotRect.left, plotRect.right - tp.width),
            )
            .toDouble();
        tp.paint(canvas, Offset(dx, plotRect.bottom + 6));
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sliceCount = math.max(0, endIdx - startIdx + 1);
    if (sliceCount <= 0 || visibleSeriesIndices.isEmpty) {
      return;
    }

    const leftPad = 42.0;
    final rightPad = renderMode == _GraphRenderMode.dualY ? 42.0 : 12.0;
    const topPad = 10.0;
    const bottomPad = 24.0;

    final plotRect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(1.0, size.width - leftPad - rightPad),
      math.max(1.0, size.height - topPad - bottomPad),
    );

    if (renderMode == _GraphRenderMode.stackedBar) {
      var maxSum = 0.0;
      for (var local = 0; local < sliceCount; local++) {
        var sum = 0.0;
        for (final sIdx in visibleSeriesIndices) {
          sum += math.max(0.0, _valAt(sIdx, startIdx + local));
        }
        if (sum > maxSum) maxSum = sum;
      }
      if (maxSum <= 0) maxSum = 1.0;

      _paintGridAndXLabels(
        canvas,
        plotRect,
        leftPad,
        0.0,
        maxSum,
        isPercent: false,
      );

      final slotW = plotRect.width / sliceCount;
      final barW = math.max(2.0, slotW * 0.72);
      for (var local = 0; local < sliceCount; local++) {
        final cx = plotRect.left + (local + 0.5) * slotW;
        var yBottom = plotRect.bottom;
        for (var k = 0; k < visibleSeriesIndices.length; k++) {
          final sIdx = visibleSeriesIndices[k];
          final v = math.max(0.0, _valAt(sIdx, startIdx + local));
          if (v <= 0) continue;
          final h = (v / maxSum) * plotRect.height;
          final isTop = k == visibleSeriesIndices.length - 1;
          final rect = RRect.fromRectAndCorners(
            Rect.fromLTWH(cx - barW / 2, yBottom - h, barW, h),
            topLeft: isTop ? const Radius.circular(3) : Radius.zero,
            topRight: isTop ? const Radius.circular(3) : Radius.zero,
          );
          canvas.drawRRect(rect, Paint()..color = seriesColors[sIdx]);
          yBottom -= h;
        }
      }
      _paintHoverGuide(canvas, plotRect, sliceCount, centeredSlot: true);
      return;
    }

    if (renderMode == _GraphRenderMode.percentageArea) {
      _paintGridAndXLabels(
        canvas,
        plotRect,
        leftPad,
        0.0,
        100.0,
        isPercent: true,
      );
      final totals = List<double>.generate(sliceCount, (local) {
        var sum = 0.0;
        for (final sIdx in visibleSeriesIndices) {
          sum += math.max(0.0, _valAt(sIdx, startIdx + local));
        }
        return sum > 0 ? sum : 1.0;
      });
      final cumLow = List<double>.filled(sliceCount, 0.0);
      for (final sIdx in visibleSeriesIndices) {
        final color = seriesColors[sIdx];
        final path = Path();
        for (var local = 0; local < sliceCount; local++) {
          final share =
              math.max(0.0, _valAt(sIdx, startIdx + local)) / totals[local];
          final yTop = (cumLow[local] + share).clamp(0.0, 1.0);
          final xFrac = sliceCount <= 1 ? 0.5 : local / (sliceCount - 1);
          final x = plotRect.left + xFrac * plotRect.width;
          final y = plotRect.bottom - yTop * plotRect.height;
          if (local == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        for (var local = sliceCount - 1; local >= 0; local--) {
          final xFrac = sliceCount <= 1 ? 0.5 : local / (sliceCount - 1);
          final x = plotRect.left + xFrac * plotRect.width;
          final y = plotRect.bottom - cumLow[local] * plotRect.height;
          path.lineTo(x, y);
          cumLow[local] = (cumLow[local] +
                  math.max(0.0, _valAt(sIdx, startIdx + local)) / totals[local])
              .clamp(0.0, 1.0);
        }
        path.close();
        canvas.drawPath(
          path,
          Paint()
            ..color = color.withValues(alpha: palette.isDark ? 0.72 : 0.78)
            ..style = PaintingStyle.fill,
        );
      }
      _paintHoverGuide(canvas, plotRect, sliceCount);
      return;
    }

    if (renderMode == _GraphRenderMode.dualY &&
        visibleSeriesIndices.length >= 2) {
      final s0 = visibleSeriesIndices[0];
      final s1 = visibleSeriesIndices[1];
      (double, double) boundsFor(int sIdx) {
        var lo = double.infinity;
        var hi = double.negativeInfinity;
        for (var local = 0; local < sliceCount; local++) {
          final v = _valAt(sIdx, startIdx + local);
          if (v < lo) lo = v;
          if (v > hi) hi = v;
        }
        if (!lo.isFinite || !hi.isFinite) return (0.0, 1.0);
        if (lo > 0 && lo < hi * 0.25) lo = 0.0;
        if ((hi - lo).abs() < 1e-6) hi = lo + 1.0;
        return (lo, hi);
      }

      final (lo0, hi0) = boundsFor(s0);
      final (lo1, hi1) = boundsFor(s1);
      _paintGridAndXLabels(
        canvas,
        plotRect,
        leftPad,
        lo0,
        hi0,
        isPercent: false,
        leftLabelColor: seriesColors[s0],
        rightMin: lo1,
        rightMax: hi1,
        rightLabelColor: seriesColors[s1],
      );

      void drawSeries(int sIdx, double lo, double hi) {
        final color = seriesColors[sIdx];
        final pts = <Offset>[];
        for (var local = 0; local < sliceCount; local++) {
          final xFrac = sliceCount <= 1 ? 0.5 : local / (sliceCount - 1);
          final yFrac =
              ((_valAt(sIdx, startIdx + local) - lo) / (hi - lo)).clamp(0.0, 1.0);
          pts.add(Offset(
            plotRect.left + xFrac * plotRect.width,
            plotRect.bottom - yFrac * plotRect.height,
          ));
        }
        final path = Path()..moveTo(pts.first.dx, pts.first.dy);
        for (var i = 0; i < pts.length - 1; i++) {
          final midX = (pts[i].dx + pts[i + 1].dx) * 0.5;
          path.cubicTo(
            midX,
            pts[i].dy,
            midX,
            pts[i + 1].dy,
            pts[i + 1].dx,
            pts[i + 1].dy,
          );
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..strokeWidth = 2.0
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round,
        );
        final hIdx = hoverIndex;
        if (hIdx != null && hIdx >= 0 && hIdx < pts.length) {
          canvas.drawCircle(pts[hIdx], 5.0, Paint()..color = palette.settingsCard);
          canvas.drawCircle(pts[hIdx], 3.5, Paint()..color = color);
        }
      }

      _paintHoverGuide(canvas, plotRect, sliceCount);
      drawSeries(s0, lo0, hi0);
      drawSeries(s1, lo1, hi1);
      return;
    }

    // Default smooth line + gradient area
    var minVal = double.infinity;
    var maxVal = double.negativeInfinity;
    for (final sIdx in visibleSeriesIndices) {
      for (var local = 0; local < sliceCount; local++) {
        final v = _valAt(sIdx, startIdx + local);
        if (v < minVal) minVal = v;
        if (v > maxVal) maxVal = v;
      }
    }
    if (!minVal.isFinite || !maxVal.isFinite) return;
    if (minVal > 0 && minVal < maxVal * 0.25) minVal = 0.0;
    if ((maxVal - minVal).abs() < 1e-6) maxVal = minVal + 1.0;

    _paintGridAndXLabels(
      canvas,
      plotRect,
      leftPad,
      minVal,
      maxVal,
      isPercent: graph.isPercentage,
    );

    Offset pointAt(int local, double value) {
      final xFrac = sliceCount <= 1 ? 0.5 : local / (sliceCount - 1);
      final yFrac = ((value - minVal) / (maxVal - minVal)).clamp(0.0, 1.0);
      return Offset(
        plotRect.left + xFrac * plotRect.width,
        plotRect.bottom - yFrac * plotRect.height,
      );
    }

    for (final sIdx in visibleSeriesIndices) {
      final color = seriesColors[sIdx];
      final linePath = Path();
      final areaPath = Path();
      final pts = <Offset>[
        for (var local = 0; local < sliceCount; local++)
          pointAt(local, _valAt(sIdx, startIdx + local)),
      ];

      if (pts.length == 1) {
        linePath.moveTo(plotRect.left, pts.first.dy);
        linePath.lineTo(plotRect.right, pts.first.dy);
        areaPath.moveTo(plotRect.left, plotRect.bottom);
        areaPath.lineTo(plotRect.left, pts.first.dy);
        areaPath.lineTo(plotRect.right, pts.first.dy);
        areaPath.lineTo(plotRect.right, plotRect.bottom);
        areaPath.close();
      } else {
        linePath.moveTo(pts.first.dx, pts.first.dy);
        areaPath.moveTo(pts.first.dx, plotRect.bottom);
        areaPath.lineTo(pts.first.dx, pts.first.dy);
        for (var i = 0; i < pts.length - 1; i++) {
          final curr = pts[i];
          final next = pts[i + 1];
          final midX = (curr.dx + next.dx) * 0.5;
          linePath.cubicTo(midX, curr.dy, midX, next.dy, next.dx, next.dy);
          areaPath.cubicTo(midX, curr.dy, midX, next.dy, next.dx, next.dy);
        }
        areaPath.lineTo(pts.last.dx, plotRect.bottom);
        areaPath.close();
      }

      canvas.drawPath(
        areaPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              color.withValues(alpha: palette.isDark ? 0.25 : 0.20),
              color.withValues(alpha: 0.0),
            ],
          ).createShader(plotRect)
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        linePath,
        Paint()
          ..color = color
          ..strokeWidth = 2.0
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    _paintHoverGuide(canvas, plotRect, sliceCount);
    final hIdx = hoverIndex;
    if (hIdx != null && hIdx >= 0 && hIdx < sliceCount) {
      for (final sIdx in visibleSeriesIndices) {
        final pt = pointAt(hIdx, _valAt(sIdx, startIdx + hIdx));
        canvas.drawCircle(pt, 5.0, Paint()..color = palette.settingsCard);
        canvas.drawCircle(pt, 3.6, Paint()..color = seriesColors[sIdx]);
      }
    }
  }

  void _paintHoverGuide(
    Canvas canvas,
    Rect plotRect,
    int sliceCount, {
    bool centeredSlot = false,
  }) {
    final hIdx = hoverIndex;
    if (hIdx == null || hIdx < 0 || hIdx >= sliceCount) return;
    final hx = centeredSlot
        ? plotRect.left + ((hIdx + 0.5) / sliceCount) * plotRect.width
        : (sliceCount <= 1
            ? plotRect.center.dx
            : plotRect.left + (hIdx / (sliceCount - 1)) * plotRect.width);
    canvas.drawLine(
      Offset(hx, plotRect.top),
      Offset(hx, plotRect.bottom),
      Paint()
        ..color = palette.accent.withValues(alpha: 0.45)
        ..strokeWidth = 1.0,
    );
  }

  bool _intListEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  bool _colorListEquals(List<Color> a, List<Color> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  bool shouldRepaint(covariant _StatsGraphPainter oldDelegate) {
    return oldDelegate.graph != graph ||
        oldDelegate.renderMode != renderMode ||
        oldDelegate.startIdx != startIdx ||
        oldDelegate.endIdx != endIdx ||
        oldDelegate.hoverIndex != hoverIndex ||
        !_intListEquals(
          oldDelegate.visibleSeriesIndices,
          visibleSeriesIndices,
        ) ||
        !_colorListEquals(oldDelegate.seriesColors, seriesColors) ||
        oldDelegate.palette != palette;
  }
}
