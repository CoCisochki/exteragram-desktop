import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

/// Displays channel or supergroup statistics in an exteraGram glass modal.
class ChannelStatsModal {
  const ChannelStatsModal._();

  static Future<void> show(
    BuildContext context,
    ChatStore store,
    int peerId,
  ) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _ChannelStatsDialog(store: store, peerId: peerId),
    );
  }
}

Future<void> showChannelStatsModal(
  BuildContext context,
  ChatStore store,
  int peerId,
) {
  return ChannelStatsModal.show(context, store, peerId);
}

class _ChannelStatsDialog extends StatefulWidget {
  const _ChannelStatsDialog({
    required this.store,
    required this.peerId,
  });

  final ChatStore store;
  final int peerId;

  @override
  State<_ChannelStatsDialog> createState() => _ChannelStatsDialogState();
}

class _ChannelStatsDialogState extends State<_ChannelStatsDialog> {
  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
    widget.store.loadChannelStats(widget.peerId);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  String _formatDateRange(int fromSec, int toSec) {
    if (fromSec <= 0 && toSec <= 0) {
      return '';
    }
    String fmt(int ts) {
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
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    }

    final a = fmt(fromSec);
    final b = fmt(toSec);
    if (a.isNotEmpty && b.isNotEmpty) {
      return '$a – $b';
    }
    return a.isNotEmpty ? a : b;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final rawStats = widget.store.channelStats;
    final stats =
        (rawStats != null && rawStats.peerId == widget.peerId) ? rawStats : null;

    final title = (stats?.isMegagroup ?? false)
        ? 'Group Statistics'
        : 'Channel Statistics';

    return ExteraDialogShell(
      palette: p,
      config: config,
      title: title,
      fontFamily: fontFamily,
      width: 700,
      maxHeight: 740,
      child: _buildBody(stats, p, fontFamily),
    );
  }

  Widget _buildBody(
    ChannelStatsData? stats,
    ExteraPalette p,
    String fontFamily,
  ) {
    if (stats == null || stats.loading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ExteraM3Loader(
                color: p.accent,
                size: 30,
                enabled: widget.store.config.newLoadingStyle,
              ),
              const SizedBox(height: 14),
              Text(
                'Loading statistics…',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.4,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (stats.error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: p.danger.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: SolarIcon('info', size: 22, color: p.danger),
              ),
              const SizedBox(height: 12),
              Text(
                stats.error,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.4,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 14),
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: 'Retry',
                expanded: false,
                onTap: () => widget.store.loadChannelStats(widget.peerId),
              ),
            ],
          ),
        ),
      );
    }

    final rangeText = _formatDateRange(stats.periodFrom, stats.periodTo);
    final kpis = _buildKpiSpecs(stats);
    final hasAnyData = kpis.isNotEmpty ||
        stats.graphs.isNotEmpty ||
        stats.recentPosts.isNotEmpty ||
        stats.topPosters.isNotEmpty;

    if (!hasAnyData) {
      return Center(
        child: Text(
          'No statistics available yet.',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 13.4,
            fontFamily: fontFamily,
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (rangeText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
              child: Row(
                children: <Widget>[
                  SolarIcon('history', size: 14, color: p.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      rangeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.4,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (kpis.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Overview',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 520 ? 3 : 2;
                const spacing = 8.0;
                final cardWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: kpis
                      .map(
                        (kpi) => SizedBox(
                          width: cardWidth,
                          child: _KpiCard(
                            spec: kpi,
                            palette: p,
                            fontFamily: fontFamily,
                          ),
                        ),
                      )
                      .toList(growable: false),
                );
              },
            ),
            const SizedBox(height: 14),
          ],
          if (stats.graphs.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Trends',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            ),
            for (var i = 0; i < stats.graphs.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 10),
              _StatsGraphCard(
                graph: stats.graphs[i],
                palette: p,
                fontFamily: fontFamily,
              ),
            ],
            const SizedBox(height: 14),
          ],
          if (stats.recentPosts.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Recent Posts',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            ),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              showDividers: true,
              dividerIndent: 16,
              children: stats.recentPosts
                  .map(
                    (post) => _RecentPostRow(
                      post: post,
                      palette: p,
                      fontFamily: fontFamily,
                      onTap: !post.isStory && post.msgId != 0
                          ? () {
                              Navigator.of(context).pop();
                              widget.store.jumpToMessage(
                                widget.peerId,
                                post.msgId,
                              );
                            }
                          : null,
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: 14),
          ],
          if (stats.topPosters.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Top Posters',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            ),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              showDividers: true,
              dividerIndent: 60,
              children: stats.topPosters
                  .map(
                    (poster) => _TopPosterRow(
                      poster: poster,
                      store: widget.store,
                      palette: p,
                      fontFamily: fontFamily,
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }

  List<_KpiSpec> _buildKpiSpecs(ChannelStatsData stats) {
    final notifPct = stats.enabledNotificationsTotal > 0
        ? (stats.enabledNotificationsPart /
                stats.enabledNotificationsTotal *
                100.0)
            .clamp(0.0, 100.0)
        : (stats.enabledNotificationsPart > 0
            ? stats.enabledNotificationsPart.clamp(0.0, 100.0)
            : 0.0);

    if (stats.isMegagroup) {
      return <_KpiSpec>[
        _KpiSpec(
          label: 'Members',
          icon: 'group',
          current: stats.followersCurrent,
          previous: stats.followersPrevious,
        ),
        _KpiSpec(
          label: 'Messages',
          icon: 'chat_bubble',
          current: stats.messagesCurrent,
          previous: stats.messagesPrevious,
        ),
        _KpiSpec(
          label: 'Viewers',
          icon: 'eye',
          current: stats.viewersCurrent,
          previous: stats.viewersPrevious,
        ),
        _KpiSpec(
          label: 'Posters',
          icon: 'profile',
          current: stats.postersCurrent,
          previous: stats.postersPrevious,
        ),
      ];
    }

    return <_KpiSpec>[
      _KpiSpec(
        label: 'Followers',
        icon: 'group',
        current: stats.followersCurrent,
        previous: stats.followersPrevious,
      ),
      _KpiSpec(
        label: 'Views/post',
        icon: 'eye',
        current: stats.viewsPerPostCurrent,
        previous: stats.viewsPerPostPrevious,
      ),
      _KpiSpec(
        label: 'Shares/post',
        icon: 'forward',
        current: stats.sharesPerPostCurrent,
        previous: stats.sharesPerPostPrevious,
      ),
      _KpiSpec(
        label: 'Reactions/post',
        icon: 'reactions',
        current: stats.reactionsPerPostCurrent,
        previous: stats.reactionsPerPostPrevious,
      ),
      _KpiSpec(
        label: 'Enabled notifications %',
        icon: 'notifications',
        current: notifPct,
        previous: 0,
        isPercent: true,
        subtitleOverride: stats.enabledNotificationsTotal > 0
            ? '${_formatCompactNumber(stats.enabledNotificationsPart)} / '
                '${_formatCompactNumber(stats.enabledNotificationsTotal)}'
            : null,
      ),
    ];
  }
}

class _KpiSpec {
  const _KpiSpec({
    required this.label,
    required this.icon,
    required this.current,
    required this.previous,
    this.isPercent = false,
    this.subtitleOverride,
  });

  final String label;
  final String icon;
  final double current;
  final double previous;
  final bool isPercent;
  final String? subtitleOverride;
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.spec,
    required this.palette,
    required this.fontFamily,
  });

  final _KpiSpec spec;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final hasDelta = !spec.isPercent && spec.previous > 0;
    final delta = spec.current - spec.previous;
    final pct = hasDelta ? (delta / spec.previous) * 100.0 : 0.0;
    final isPositive = delta >= 0;
    final badgeColor = delta == 0
        ? p.textSecondary
        : (isPositive ? p.onlineDot : p.danger);

    final valueText = spec.isPercent
        ? '${spec.current.toStringAsFixed(1)}%'
        : _formatCompactNumber(spec.current);

    final deltaPrefix = delta > 0 ? '+' : '';
    final deltaText = hasDelta
        ? '$deltaPrefix${_formatCompactNumber(delta)} '
            '($deltaPrefix${pct.toStringAsFixed(1)}%)'
        : (spec.subtitleOverride ?? '');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              SolarIcon(spec.icon, size: 14.5, color: p.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  spec.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            valueText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 20.0,
              fontWeight: FontWeight.w700,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          if (deltaText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                deltaText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: badgeColor,
                  fontSize: 10.8,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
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
  int? _hoverIndex;

  static const List<Color> _fallbackColors = <Color>[
    Color(0xFF4CA4F5),
    Color(0xFF66C97E),
    Color(0xFFF0934D),
    Color(0xFFE06C75),
    Color(0xFFB388EB),
    Color(0xFF4ECDC4),
  ];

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

  void _updateHover(Offset localPos, double width) {
    final count = _pointCount;
    if (count <= 0) {
      return;
    }
    const leftPad = 42.0;
    const rightPad = 12.0;
    final plotWidth = math.max(1.0, width - leftPad - rightPad);
    final t = ((localPos.dx - leftPad) / plotWidth).clamp(0.0, 1.0);
    final idx = count == 1 ? 0 : (t * (count - 1)).round().clamp(0, count - 1);
    if (_hoverIndex != idx) {
      setState(() => _hoverIndex = idx);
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
    final count = _pointCount;
    final visibleIndices = <int>[
      for (var i = 0; i < g.series.length; i++)
        if (!_hiddenSeries.contains(i)) i,
    ];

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
              if (g.isPercentage)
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
                    '%',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 10.8,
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
          ] else if (count == 0 || g.series.isEmpty) ...<Widget>[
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
              height: 176,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final hoverIdx = _hoverIndex;
                  final xLabel = (hoverIdx != null &&
                          hoverIdx >= 0 &&
                          hoverIdx < g.xTimestamps.length)
                      ? _formatTimestamp(g.xTimestamps[hoverIdx], full: true)
                      : (hoverIdx != null ? '#${hoverIdx + 1}' : '');

                  final showTooltipLeft = hoverIdx != null &&
                      count > 1 &&
                      hoverIdx > (count / 2);

                  return MouseRegion(
                    onHover: (ev) =>
                        _updateHover(ev.localPosition, constraints.maxWidth),
                    onExit: (_) => setState(() => _hoverIndex = null),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) =>
                          _updateHover(d.localPosition, constraints.maxWidth),
                      onPanUpdate: (d) =>
                          _updateHover(d.localPosition, constraints.maxWidth),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: <Widget>[
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _StatsGraphPainter(
                                palette: p,
                                graph: g,
                                visibleSeriesIndices: visibleIndices,
                                seriesColors: <Color>[
                                  for (var i = 0; i < g.series.length; i++)
                                    _seriesColor(i, g.series[i]),
                                ],
                                hoverIndex: hoverIdx,
                                fontFamily: widget.fontFamily,
                                formatTimestamp: (ts) => _formatTimestamp(ts),
                              ),
                            ),
                          ),
                          if (hoverIdx != null && visibleIndices.isNotEmpty)
                            Positioned(
                              top: 4,
                              left: showTooltipLeft ? 48 : null,
                              right: showTooltipLeft ? null : 16,
                              child: IgnorePointer(
                                child: Container(
                                  constraints: const BoxConstraints(maxWidth: 210),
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
                                        if (hoverIdx <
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
                                                    color: _seriesColor(
                                                      sIdx,
                                                      g.series[sIdx],
                                                    ),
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
                                                        .values[hoverIdx],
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
                      color: _seriesColor(i, g.series[i]),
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
              color: active
                  ? color.withValues(alpha: 0.14)
                  : p.hoverRow,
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

class _StatsGraphPainter extends CustomPainter {
  const _StatsGraphPainter({
    required this.palette,
    required this.graph,
    required this.visibleSeriesIndices,
    required this.seriesColors,
    required this.hoverIndex,
    required this.fontFamily,
    required this.formatTimestamp,
  });

  final ExteraPalette palette;
  final ChannelStatsGraph graph;
  final List<int> visibleSeriesIndices;
  final List<Color> seriesColors;
  final int? hoverIndex;
  final String fontFamily;
  final String Function(int ts) formatTimestamp;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 42.0;
    const rightPad = 12.0;
    const topPad = 10.0;
    const bottomPad = 24.0;

    final plotRect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(1.0, size.width - leftPad - rightPad),
      math.max(1.0, size.height - topPad - bottomPad),
    );

    var minVal = double.infinity;
    var maxVal = double.negativeInfinity;
    var maxLen = graph.xTimestamps.length;

    for (final sIdx in visibleSeriesIndices) {
      final vals = graph.series[sIdx].values;
      if (vals.length > maxLen) {
        maxLen = vals.length;
      }
      for (final v in vals) {
        if (v < minVal) minVal = v;
        if (v > maxVal) maxVal = v;
      }
    }

    if (!minVal.isFinite || !maxVal.isFinite || maxLen <= 0) {
      return;
    }
    if (minVal > 0 && minVal < maxVal * 0.25) {
      minVal = 0.0;
    }
    if ((maxVal - minVal).abs() < 1e-6) {
      maxVal = minVal + 1.0;
    }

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
      final label = _formatChartValue(val, isPercent: graph.isPercentage);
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
      )..layout(maxWidth: leftPad - 6);
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    // X-axis boundary labels
    if (graph.xTimestamps.isNotEmpty) {
      final idxs = <int>{
        0,
        if (graph.xTimestamps.length > 2) graph.xTimestamps.length ~/ 2,
        graph.xTimestamps.length - 1,
      }.toList()
        ..sort();
      for (final idx in idxs) {
        final label = formatTimestamp(graph.xTimestamps[idx]);
        if (label.isEmpty) continue;
        final xFrac = graph.xTimestamps.length == 1
            ? 0.5
            : idx / (graph.xTimestamps.length - 1);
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

    Offset pointAt(int idx, double value, int count) {
      final xFrac = count <= 1 ? 0.5 : idx / (count - 1);
      final yFrac = ((value - minVal) / (maxVal - minVal)).clamp(0.0, 1.0);
      return Offset(
        plotRect.left + xFrac * plotRect.width,
        plotRect.bottom - yFrac * plotRect.height,
      );
    }

    for (final sIdx in visibleSeriesIndices) {
      final vals = graph.series[sIdx].values;
      if (vals.isEmpty) continue;
      final color = seriesColors[sIdx];
      final count = math.max(maxLen, vals.length);

      final linePath = Path();
      final areaPath = Path();
      final pts = <Offset>[
        for (var i = 0; i < vals.length; i++) pointAt(i, vals[i], count),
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

      final areaPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            color.withValues(alpha: palette.isDark ? 0.25 : 0.20),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(plotRect)
        ..style = PaintingStyle.fill;
      canvas.drawPath(areaPath, areaPaint);

      final linePaint = Paint()
        ..color = color
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(linePath, linePaint);
    }

    final hIdx = hoverIndex;
    if (hIdx != null && hIdx >= 0 && hIdx < maxLen) {
      final hx = maxLen <= 1
          ? plotRect.center.dx
          : plotRect.left + (hIdx / (maxLen - 1)) * plotRect.width;
      final guidePaint = Paint()
        ..color = palette.accent.withValues(alpha: 0.45)
        ..strokeWidth = 1.0;
      canvas.drawLine(
        Offset(hx, plotRect.top),
        Offset(hx, plotRect.bottom),
        guidePaint,
      );

      for (final sIdx in visibleSeriesIndices) {
        final vals = graph.series[sIdx].values;
        if (hIdx >= vals.length) continue;
        final pt = pointAt(hIdx, vals[hIdx], math.max(maxLen, vals.length));
        final color = seriesColors[sIdx];
        canvas.drawCircle(
          pt,
          5.0,
          Paint()..color = palette.settingsCard,
        );
        canvas.drawCircle(
          pt,
          3.6,
          Paint()..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StatsGraphPainter oldDelegate) {
    return oldDelegate.graph != graph ||
        oldDelegate.hoverIndex != hoverIndex ||
        oldDelegate.visibleSeriesIndices.length !=
            visibleSeriesIndices.length ||
        oldDelegate.palette != palette;
  }
}

class _RecentPostRow extends StatefulWidget {
  const _RecentPostRow({
    required this.post,
    required this.palette,
    required this.fontFamily,
    this.onTap,
  });

  final ChannelStatsPostItem post;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback? onTap;

  @override
  State<_RecentPostRow> createState() => _RecentPostRowState();
}

class _RecentPostRowState extends State<_RecentPostRow> {
  bool _hovered = false;

  String _formatDate(int sec) {
    if (sec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(sec * 1000).toLocal();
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
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} · $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final post = widget.post;
    final title = post.preview.trim().isNotEmpty
        ? post.preview.trim()
        : (post.isStory ? 'Story #${post.msgId}' : 'Post #${post.msgId}');
    final dateText = _formatDate(post.date);

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: (_hovered && widget.onTap != null)
              ? p.hoverRow
              : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  post.isStory ? 'play' : 'channel',
                  size: 16,
                  color: p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (dateText.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        dateText,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.4,
                          fontFamily: widget.fontFamily,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _PostStatPill(
                    icon: 'eye',
                    value: _formatCompactNumber(post.views.toDouble()),
                    palette: p,
                    fontFamily: widget.fontFamily,
                  ),
                  const SizedBox(width: 6),
                  _PostStatPill(
                    icon: 'forward',
                    value: _formatCompactNumber(post.forwards.toDouble()),
                    palette: p,
                    fontFamily: widget.fontFamily,
                  ),
                  const SizedBox(width: 6),
                  _PostStatPill(
                    icon: 'reactions',
                    value: _formatCompactNumber(post.reactions.toDouble()),
                    palette: p,
                    fontFamily: widget.fontFamily,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PostStatPill extends StatelessWidget {
  const _PostStatPill({
    required this.icon,
    required this.value,
    required this.palette,
    required this.fontFamily,
  });

  final String icon;
  final String value;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: palette.hoverRow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolarIcon(icon, size: 12.5, color: palette.textSecondary),
          const SizedBox(width: 4),
          Text(
            value,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 11.2,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
            ),
          ),
        ],
      ),
    );
  }
}

class _TopPosterRow extends StatelessWidget {
  const _TopPosterRow({
    required this.poster,
    required this.store,
    required this.palette,
    required this.fontFamily,
  });

  final ChannelStatsPosterItem poster;
  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: <Widget>[
          PeerAvatar(
            size: 36,
            colorIndex: poster.colorIndex,
            initials: poster.initials,
            avatarCorners: store.config.avatarCorners,
            store: store,
            peerId: poster.peerId,
            hasAvatar: poster.peerId != 0,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  poster.name.isNotEmpty
                      ? poster.name
                      : 'User ${poster.peerId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.4,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${poster.messagesCount} messages · ${poster.avgChars} avg chars',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.6,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _formatCompactNumber(double value) {
  final abs = value.abs();
  if (abs >= 1000000) {
    final v = (value / 1000000.0).toStringAsFixed(1);
    return '${v.endsWith('.0') ? v.substring(0, v.length - 2) : v}M';
  }
  if (abs >= 1000) {
    final v = (value / 1000.0).toStringAsFixed(1);
    return '${v.endsWith('.0') ? v.substring(0, v.length - 2) : v}K';
  }
  if (value == value.roundToDouble()) {
    return '${value.round()}';
  }
  return value.toStringAsFixed(1);
}

String _formatChartValue(double value, {required bool isPercent}) {
  if (isPercent) {
    return '${value.toStringAsFixed(1)}%';
  }
  return _formatCompactNumber(value);
}
