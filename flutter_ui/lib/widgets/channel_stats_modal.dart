import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'boosts_modal.dart';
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
  static const List<Color> _kBoostGradient = <Color>[
    Color(0xFF8B5CF6),
    Color(0xFFD946EF),
    Color(0xFFEC4899),
  ];

  int _tab = 0; // 0 = Overview, 1 = Boosts, 2 = Monetization
  bool _revenueIsTon = false;
  bool _boostsRequested = false;
  bool _revenueRequested = false;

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

  void _selectTab(int nextTab) {
    if (_tab == nextTab) {
      return;
    }
    setState(() => _tab = nextTab);
    if (nextTab == 1 && !_boostsRequested) {
      _boostsRequested = true;
      widget.store.loadBoosts(widget.peerId);
    } else if (nextTab == 2 && !_revenueRequested) {
      _revenueRequested = true;
      widget.store.loadStarsRevenue(widget.peerId, isTon: _revenueIsTon);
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

    final tabContent = switch (_tab) {
      1 => KeyedSubtree(
          key: const ValueKey<int>(1),
          child: _buildBoostsTab(p, fontFamily),
        ),
      2 => KeyedSubtree(
          key: const ValueKey<int>(2),
          child: _buildMonetizationTab(p, fontFamily),
        ),
      _ => KeyedSubtree(
          key: const ValueKey<int>(0),
          child: _buildOverviewTab(stats, p, fontFamily),
        ),
    };

    return ExteraDialogShell(
      palette: p,
      config: config,
      title: title,
      fontFamily: fontFamily,
      width: 720,
      maxHeight: 760,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: ExteraPillSelector<int>(
              palette: p,
              fontFamily: fontFamily,
              options: const <({int value, String label})>[
                (value: 0, label: 'Overview'),
                (value: 1, label: 'Boosts'),
                (value: 2, label: 'Monetization'),
              ],
              value: _tab,
              onChanged: _selectTab,
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: ExteraMotion.duration(
                context,
                const Duration(milliseconds: 200),
              ),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: tabContent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewTab(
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

  Widget _buildBoostsTab(ExteraPalette p, String fontFamily) {
    final bs = widget.store.boostsFor(widget.peerId);
    if (bs == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ExteraM3Loader(
                color: const Color(0xFFEC4899),
                size: 30,
                enabled: widget.store.config.newLoadingStyle,
              ),
              const SizedBox(height: 14),
              Text(
                'Loading boosts…',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.4,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (bs.error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('info', size: 28, color: p.danger),
              const SizedBox(height: 10),
              Text(
                bs.error,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.2,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(height: 14),
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: 'Retry',
                expanded: false,
                onTap: () => widget.store.loadBoosts(widget.peerId),
              ),
            ],
          ),
        ),
      );
    }

    final isMax = bs.nextLevelBoosts <= 0 && bs.level > 0;
    final progress = isMax
        ? 1.0
        : (bs.nextLevelBoosts > bs.currentLevelBoosts
            ? ((bs.boosts - bs.currentLevelBoosts) /
                    (bs.nextLevelBoosts - bs.currentLevelBoosts))
                .clamp(0.0, 1.0)
            : (bs.nextLevelBoosts > 0
                ? (bs.boosts / bs.nextLevelBoosts).clamp(0.0, 1.0)
                : 0.0));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            showDividers: false,
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: _kBoostGradient),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Center(
                      child: SolarIcon('premium', size: 22, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Boost Level ${bs.level}',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 16.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isMax
                              ? '${bs.boosts} active boosts · Max level'
                              : '${bs.boosts} / ${bs.nextLevelBoosts} boosts to Level ${bs.level + 1}',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.6,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Manage',
                    icon: 'premium',
                    height: 34,
                    radius: 10,
                    expanded: false,
                    onTap: () => showBoostsModal(
                      context,
                      widget.store,
                      widget.peerId,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: Container(
                  height: 11,
                  color: p.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.07),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: progress,
                    heightFactor: 1.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: _kBoostGradient),
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (bs.boostUrl.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              showDividers: false,
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    SolarIcon('link', size: 17, color: p.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        bs.boostUrl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.0,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ExteraTonalButton(
                      palette: p,
                      fontFamily: fontFamily,
                      label: 'Copy Link',
                      icon: 'copy',
                      height: 32,
                      radius: 10,
                      expanded: false,
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: bs.boostUrl));
                        widget.store.showToast('Boost link copied');
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            showDividers: false,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'premium',
                title: 'Your boosts on this chat',
                trailingText: '${bs.myBoostsHere}',
              ),
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'group',
                title: 'Available boost slots',
                trailingText: '${bs.slots.where((s) => s.isFree).length}',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMonetizationTab(ExteraPalette p, String fontFamily) {
    final raw = widget.store.starsRevenueStats;
    final data = (raw != null &&
            raw.peerId == widget.peerId &&
            raw.isTon == _revenueIsTon)
        ? raw
        : null;
    final unit = _revenueIsTon ? 'TON' : 'Stars';

    Widget content;
    if (data == null) {
      content = Center(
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
                'Loading monetization data…',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.4,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (data.error.isNotEmpty) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('info', size: 28, color: p.danger),
              const SizedBox(height: 10),
              Text(
                data.error,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.2,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(height: 14),
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: 'Retry',
                expanded: false,
                onTap: () => widget.store.loadStarsRevenue(
                  widget.peerId,
                  isTon: _revenueIsTon,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      String usdHint(int amount) {
        if (data.usdRate <= 0) return '';
        final usd = amount * data.usdRate;
        return '~\$${usd.toStringAsFixed(2)}';
      }

      content = SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 8.0;
                final cardWidth = (constraints.maxWidth - spacing * 2) / 3;
                final specs = <({String label, String val, String sub})>[
                  (
                    label: 'Current Balance',
                    val: '${_formatCompactNumber(data.currentBalance.toDouble())} $unit',
                    sub: usdHint(data.currentBalance),
                  ),
                  (
                    label: 'Available',
                    val: '${_formatCompactNumber(data.availableBalance.toDouble())} $unit',
                    sub: data.withdrawalEnabled
                        ? 'Eligible for withdrawal'
                        : 'Withdrawal locked',
                  ),
                  (
                    label: 'Total Revenue',
                    val: '${_formatCompactNumber(data.overallRevenue.toDouble())} $unit',
                    sub: usdHint(data.overallRevenue),
                  ),
                ];
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: specs.map((s) {
                    return SizedBox(
                      width: cardWidth,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: p.settingsCard,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              s.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.4,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              s.val,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 17.0,
                                fontWeight: FontWeight.w700,
                                fontFamily: fontFamily,
                              ),
                            ),
                            if (s.sub.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 3),
                              Text(
                                s.sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11.0,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }).toList(growable: false),
                );
              },
            ),
            if (data.graphs.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              for (var i = 0; i < data.graphs.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(height: 10),
                _StatsGraphCard(
                  graph: data.graphs[i],
                  palette: p,
                  fontFamily: fontFamily,
                ),
              ],
            ],
            if (data.transactions.isNotEmpty) ...<Widget>[
              ExteraSectionHeader(
                title: 'Recent Transactions',
                palette: p,
                fontFamily: fontFamily,
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
              ),
              ExteraSectionCard(
                palette: p,
                margin: EdgeInsets.zero,
                showDividers: true,
                dividerIndent: 16,
                children: data.transactions.take(15).map((tx) {
                  final prefix = tx.incoming ? '+' : '-';
                  final color = tx.failed
                      ? p.danger
                      : (tx.incoming ? p.onlineDot : p.textPrimary);
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                tx.title.isNotEmpty
                                    ? tx.title
                                    : (tx.description.isNotEmpty
                                        ? tx.description
                                        : 'Transaction'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.2,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: fontFamily,
                                ),
                              ),
                              if (tx.description.isNotEmpty &&
                                  tx.title.isNotEmpty)
                                Text(
                                  tx.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 11.4,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$prefix${tx.amount} ${tx.isTon ? 'TON' : 'Stars'}',
                          style: TextStyle(
                            color: color,
                            fontSize: 13.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(growable: false),
              ),
            ] else if (data.graphs.isEmpty) ...<Widget>[
              const SizedBox(height: 18),
              Center(
                child: Text(
                  'No monetization transactions recorded yet.',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.0,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: ExteraPillSelector<bool>(
            palette: p,
            fontFamily: fontFamily,
            options: const <({bool value, String label})>[
              (value: false, label: 'Telegram Stars'),
              (value: true, label: 'TON Ad Revenue'),
            ],
            value: _revenueIsTon,
            onChanged: (isTon) {
              if (_revenueIsTon == isTon) return;
              setState(() => _revenueIsTon = isTon);
              widget.store.loadStarsRevenue(widget.peerId, isTon: isTon);
            },
          ),
        ),
        Expanded(child: content),
      ],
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
