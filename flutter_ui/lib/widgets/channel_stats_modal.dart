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

part 'channel_stats_parts/channel_stats_overview_tab.dart';
part 'channel_stats_parts/channel_stats_boosts_tab.dart';
part 'channel_stats_parts/channel_stats_monetization_tab.dart';
part 'channel_stats_parts/channel_stats_graph_card.dart';
part 'channel_stats_parts/channel_stats_graph_painter.dart';
part 'channel_stats_parts/channel_stats_widgets.dart';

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
      1 => ColoredBox(
          key: const ValueKey<int>(1),
          color: p.settingsCanvas,
          child: _buildBoostsTab(p, fontFamily),
        ),
      2 => ColoredBox(
          key: const ValueKey<int>(2),
          color: p.settingsCanvas,
          child: _buildMonetizationTab(p, fontFamily),
        ),
      _ => ColoredBox(
          key: const ValueKey<int>(0),
          color: p.settingsCanvas,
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
              switchOutCurve: Curves.easeOutCubic,
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: Alignment.topCenter,
                children: <Widget>[
                  for (final prev in previousChildren)
                    IgnorePointer(child: prev),
                  if (currentChild != null) currentChild,
                ],
              ),
              child: tabContent,
            ),
          ),
        ],
      ),
    );
  }

  void _setState(VoidCallback fn) => setState(fn);
}
