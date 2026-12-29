part of '../channel_stats_modal.dart';

enum _GraphRenderMode { line, stackedBar, percentageArea, dualY }

_GraphRenderMode _resolveRenderMode(
  ChannelStatsGraph g,
  List<int> visibleIndices,
) {
  final t = g.type.toLowerCase();
  if (g.isPercentage || t == 'area' || t == 'percentage') {
    return _GraphRenderMode.percentageArea;
  }
  if (g.isStacked || t == 'bar' || t == 'stacked_bar') {
    return _GraphRenderMode.stackedBar;
  }
  if (t == 'dual' || t == 'dual_y' || t == 'two_y') {
    return _GraphRenderMode.dualY;
  }
  if (visibleIndices.length == 2) {
    double maxA = 0;
    double maxB = 0;
    for (final v in g.series[visibleIndices[0]].values) {
      if (v.abs() > maxA) maxA = v.abs();
    }
    for (final v in g.series[visibleIndices[1]].values) {
      if (v.abs() > maxB) maxB = v.abs();
    }
    if (maxA > 0 && maxB > 0) {
      final ratio = math.max(maxA / maxB, maxB / maxA);
      if (ratio >= 8.0) {
        return _GraphRenderMode.dualY;
      }
    }
  }
  return _GraphRenderMode.line;
}

class _StatsGraphCard extends StatefulWidget {
  const _StatsGraphCard({
    required this.graph,
    required this.palette,
    required this.fontFamily,
  });

  final ChannelStatsGraph graph;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  State<_StatsGraphCard> createState() => _StatsGraphCardState();
}

class _StatsGraphCardState extends State<_StatsGraphCard> {
  final Set<int> _hiddenSeries = <int>{};
  int? _hoverLocalIndex;
  double _rangeStart = 0.0;
  double _rangeEnd = 1.0;

  static const List<Color> _fallbackColors = <Color>[
    Color(0xFF4CA4F5),
    Color(0xFF66C97E),
    Color(0xFFF0934D),
    Color(0xFFE06C75),
    Color(0xFFB388EB),
    Color(0xFF4ECDC4),
  ];

  @override
  void didUpdateWidget(covariant _StatsGraphCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.graph.id != widget.graph.id) {
      _rangeStart = 0.0;
      _rangeEnd = 1.0;
      _hoverLocalIndex = null;
    }
  }

  Color _seriesColor(int index, ChannelStatsGraphSeries s) {
    final raw = s.color.trim();
    if (raw.isNotEmpty) {
      var hex = raw.startsWith('#') ? raw.substring(1) : raw;
      if (hex.length == 6) {
        hex = 'FF$hex';
      }
      final parsed = int.tryParse(hex, radix: 16);
      if (parsed != null) {
        return Color(parsed);
      }
    }
    return _fallbackColors[index % _fallbackColors.length];
  }

  int get _pointCount {
    var maxLen = widget.graph.xTimestamps.length;
    for (final s in widget.graph.series) {
      if (s.values.length > maxLen) {
        maxLen = s.values.length;
      }
    }
    return maxLen;
  }

  (int, int) _sliceBounds(int total) {
    if (total <= 1 || !widget.graph.hasZoom) {
      return (0, math.max(0, total - 1));
    }
    final start = (_rangeStart * (total - 1)).round().clamp(0, total - 1);
    final end = (_rangeEnd * (total - 1)).round().clamp(start, total - 1);
    return (start, end);
  }

  void _updateHover(
    Offset localPos,
    double width,
    int sliceCount,
    bool hasRightAxis,
  ) {
    if (sliceCount <= 0) {
      return;
    }
    const leftPad = 42.0;
    final rightPad = hasRightAxis ? 42.0 : 12.0;
    final plotWidth = math.max(1.0, width - leftPad - rightPad);
    final t = ((localPos.dx - leftPad) / plotWidth).clamp(0.0, 1.0);
    final idx = sliceCount == 1
        ? 0
        : (t * (sliceCount - 1)).round().clamp(0, sliceCount - 1);
    if (_hoverLocalIndex != idx) {
      setState(() => _hoverLocalIndex = idx);
    }
  }

  String _formatTimestamp(int ts, {bool full = false}) {
    if (ts <= 0) {
      return '';
    }
    final ms = ts > 1000000000000 ? ts : ts * 1000;
    final dt = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    if (full) {
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    }
    return '${dt.day} ${months[dt.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final g = widget.graph;
    final totalCount = _pointCount;
    final visibleIndices = <int>[
      for (var i = 0; i < g.series.length; i++)
        if (!_hiddenSeries.contains(i)) i,
    ];
    final mode = _resolveRenderMode(g, visibleIndices);
    final hasRightAxis = mode == _GraphRenderMode.dualY;
    final (startIdx, endIdx) = _sliceBounds(totalCount);
    final sliceCount = totalCount > 0 ? (endIdx - startIdx + 1) : 0;
    final hoverLocal = _hoverLocalIndex != null && sliceCount > 0
        ? _hoverLocalIndex!.clamp(0, sliceCount - 1)
        : null;
    final hoverGlobal = hoverLocal != null ? startIdx + hoverLocal : null;
    final seriesColors = <Color>[
      for (var i = 0; i < g.series.length; i++) _seriesColor(i, g.series[i]),
    ];

    final modeLabel = switch (mode) {
      _GraphRenderMode.percentageArea => '%',
      _GraphRenderMode.stackedBar => 'Stacked',
      _GraphRenderMode.dualY => 'Dual-Y',
      _GraphRenderMode.line => '',
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  g.title.isNotEmpty ? g.title : 'Chart',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.0,
                    fontWeight: FontWeight.w600,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              if (modeLabel.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    modeLabel,
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 10.6,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                    ),
                  ),
                ),
            ],
          ),
          if (g.error.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            Text(
              g.error,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.5,
                fontFamily: widget.fontFamily,
              ),
            ),
          ] else if (totalCount == 0 || g.series.isEmpty) ...<Widget>[
            const SizedBox(height: 16),
            Text(
              'No data points available.',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.5,
                fontFamily: widget.fontFamily,
              ),
            ),
          ] else ...<Widget>[
            const SizedBox(height: 10),
            SizedBox(
              height: 180,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final xLabel = (hoverGlobal != null &&
                          hoverGlobal >= 0 &&
                          hoverGlobal < g.xTimestamps.length)
                      ? _formatTimestamp(g.xTimestamps[hoverGlobal], full: true)
                      : (hoverGlobal != null ? '#${hoverGlobal + 1}' : '');
                  final showTooltipLeft = hoverLocal != null &&
                      sliceCount > 1 &&
                      hoverLocal > (sliceCount / 2);

                  return MouseRegion(
                    onHover: (ev) => _updateHover(
                      ev.localPosition,
                      constraints.maxWidth,
                      sliceCount,
                      hasRightAxis,
                    ),
                    onExit: (_) => setState(() => _hoverLocalIndex = null),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => _updateHover(
                        d.localPosition,
                        constraints.maxWidth,
                        sliceCount,
                        hasRightAxis,
                      ),
                      onPanUpdate: (d) => _updateHover(
                        d.localPosition,
                        constraints.maxWidth,
                        sliceCount,
                        hasRightAxis,
                      ),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: <Widget>[
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _StatsGraphPainter(
                                palette: p,
                                graph: g,
                                renderMode: mode,
                                startIdx: startIdx,
                                endIdx: endIdx,
                                visibleSeriesIndices: visibleIndices,
                                seriesColors: seriesColors,
                                hoverIndex: hoverLocal,
                                fontFamily: widget.fontFamily,
                                formatTimestamp: (ts) => _formatTimestamp(ts),
                              ),
                            ),
                          ),
                          if (hoverGlobal != null && visibleIndices.isNotEmpty)
                            Positioned(
                              top: 4,
                              left: showTooltipLeft ? 48 : null,
                              right: showTooltipLeft
                                  ? null
                                  : (hasRightAxis ? 48 : 16),
                              child: IgnorePointer(
                                child: Container(
                                  constraints:
                                      const BoxConstraints(maxWidth: 215),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.settingsCanvas.withValues(
                                      alpha: p.isDark ? 0.94 : 0.97,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: p.divider.withValues(alpha: 0.6),
                                      width: 0.8,
                                    ),
                                    boxShadow: <BoxShadow>[
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.18),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      if (xLabel.isNotEmpty) ...<Widget>[
                                        Text(
                                          xLabel,
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontSize: 11.4,
                                            fontWeight: FontWeight.w600,
                                            fontFamily: widget.fontFamily,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                      ],
                                      for (final sIdx in visibleIndices)
                                        if (hoverGlobal <
                                            g.series[sIdx].values.length)
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 1.5,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: <Widget>[
                                                Container(
                                                  width: 7,
                                                  height: 7,
                                                  decoration: BoxDecoration(
                                                    color: seriesColors[sIdx],
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    g.series[sIdx].name
                                                            .isNotEmpty
                                                        ? g.series[sIdx].name
                                                        : 'Series ${sIdx + 1}',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: p.textSecondary,
                                                      fontSize: 11.0,
                                                      fontFamily:
                                                          widget.fontFamily,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  _formatChartValue(
                                                    g.series[sIdx]
                                                        .values[hoverGlobal],
                                                    isPercent: g.isPercentage,
                                                  ),
                                                  style: TextStyle(
                                                    color: p.textPrimary,
                                                    fontSize: 11.2,
                                                    fontWeight: FontWeight.w600,
                                                    fontFamily:
                                                        widget.fontFamily,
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
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            if (g.hasZoom && totalCount > 2) ...<Widget>[
              const SizedBox(height: 8),
              _RangeScrubber(
                palette: p,
                start: _rangeStart,
                end: _rangeEnd,
                leftLabel: startIdx < g.xTimestamps.length
                    ? _formatTimestamp(g.xTimestamps[startIdx])
                    : '',
                rightLabel: endIdx < g.xTimestamps.length
                    ? _formatTimestamp(g.xTimestamps[endIdx])
                    : '',
                fontFamily: widget.fontFamily,
                onChanged: (s, e) {
                  setState(() {
                    _rangeStart = s;
                    _rangeEnd = e;
                    _hoverLocalIndex = null;
                  });
                },
              ),
            ],
            if (g.series.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (var i = 0; i < g.series.length; i++)
                    _SeriesLegendPill(
                      label: g.series[i].name.isNotEmpty
                          ? g.series[i].name
                          : 'Series ${i + 1}',
                      color: seriesColors[i],
                      active: !_hiddenSeries.contains(i),
                      palette: p,
                      fontFamily: widget.fontFamily,
                      onTap: g.series.length > 1
                          ? () {
                              setState(() {
                                if (_hiddenSeries.contains(i)) {
                                  _hiddenSeries.remove(i);
                                } else if (visibleIndices.length > 1) {
                                  _hiddenSeries.add(i);
                                }
                              });
                            }
                          : null,
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _RangeScrubber extends StatelessWidget {
  const _RangeScrubber({
    required this.palette,
    required this.start,
    required this.end,
    required this.leftLabel,
    required this.rightLabel,
    required this.fontFamily,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final double start;
  final double end;
  final String leftLabel;
  final String rightLabel;
  final String fontFamily;
  final void Function(double start, double end) onChanged;

  static const double _minSpan = 0.08;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          height: 22,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = math.max(1.0, constraints.maxWidth);
              final leftPx = (start * w).clamp(0.0, w);
              final rightPx = (end * w).clamp(leftPx, w);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (d) {
                  final x = (d.localPosition.dx / w).clamp(0.0, 1.0);
                  final distStart = (x - start).abs();
                  final distEnd = (x - end).abs();
                  if (distStart < distEnd && distStart < 0.12) {
                    onChanged(x.clamp(0.0, end - _minSpan), end);
                  } else if (distEnd < 0.12) {
                    onChanged(start, x.clamp(start + _minSpan, 1.0));
                  } else if (x > start && x < end) {
                    final span = end - start;
                    final nextStart = (start + d.delta.dx / w)
                        .clamp(0.0, math.max(0.0, 1.0 - span))
                        .toDouble();
                    onChanged(
                      nextStart,
                      (nextStart + span).clamp(0.0, 1.0).toDouble(),
                    );
                  }
                },
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: <Widget>[
                    Container(
                      height: 8,
                      decoration: BoxDecoration(
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.07)
                            : Colors.black.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Positioned(
                      left: leftPx,
                      width: math.max(10.0, rightPx - leftPx),
                      height: 18,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: p.accent.withValues(alpha: 0.72),
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Container(
                              width: 4,
                              height: 10,
                              margin: const EdgeInsets.only(left: 2),
                              decoration: BoxDecoration(
                                color: p.accent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            Container(
                              width: 4,
                              height: 10,
                              margin: const EdgeInsets.only(right: 2),
                              decoration: BoxDecoration(
                                color: p.accent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        if (leftLabel.isNotEmpty || rightLabel.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  leftLabel,
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 10.2,
                    fontFamily: fontFamily,
                  ),
                ),
                Text(
                  rightLabel,
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 10.2,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SeriesLegendPill extends StatelessWidget {
  const _SeriesLegendPill({
    required this.label,
    required this.color,
    required this.active,
    required this.palette,
    required this.fontFamily,
    this.onTap,
  });

  final String label;
  final Color color;
  final bool active;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return MouseRegion(
      cursor: onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 140),
          opacity: active ? 1.0 : 0.42,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: active ? color.withValues(alpha: 0.14) : p.hoverRow,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 11.4,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
