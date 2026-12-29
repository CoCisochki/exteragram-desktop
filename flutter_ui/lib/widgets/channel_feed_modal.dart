import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

Future<void> showChannelFeedModal(BuildContext context, ChatStore store) =>
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _ChannelFeedDialog(store: store),
    );

enum _FeedTab { all, unread }

class _ChannelFeedDialog extends StatefulWidget {
  const _ChannelFeedDialog({required this.store});
  final ChatStore store;

  @override
  State<_ChannelFeedDialog> createState() => _ChannelFeedDialogState();
}

class _ChannelFeedDialogState extends State<_ChannelFeedDialog> {
  _FeedTab _tab = _FeedTab.all;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.palette;
        final cfg = store.config;
        final ff = ExteraTypography.fontFamily(cfg.fontMode);
        final all = store.dialogs
            .where((d) => d.peerKind == 'channel')
            .toList(growable: false)
          ..sort((a, b) => b.lastDate.compareTo(a.lastDate));
        final unread = all
            .where((d) =>
                d.unreadCount > 0 ||
                d.unreadMentions > 0 ||
                d.unreadReactionsCount > 0)
            .toList(growable: false);
        final items = _tab == _FeedTab.unread ? unread : all;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Channel Feed',
          fontFamily: ff,
          width: 480,
          maxHeight: 620,
          child: SizedBox(
            height: 520,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: ExteraSlidingPillBar<_FeedTab>(
                  items: <ExteraPillTabItem<_FeedTab>>[
                    ExteraPillTabItem(value: _FeedTab.all, label: 'All', badgeCount: all.length),
                    ExteraPillTabItem(value: _FeedTab.unread, label: 'Unread', badgeCount: unread.length),
                  ],
                  selected: _tab,
                  onSelected: (next) => setState(() => _tab = next),
                  pillColor: p.accent,
                  backgroundColor: p.searchBg,
                  activeTextColor: p.onAccent,
                  inactiveTextColor: p.textSecondary,
                  fontFamily: ff,
                ),
              ),
              Divider(height: 1, thickness: 1, color: p.divider),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SolarIcon('channel', size: 32, color: p.textMuted),
                            const SizedBox(height: 10),
                            Text(
                              _tab == _FeedTab.unread ? 'No unread channels' : 'No subscribed channels',
                              style: TextStyle(color: p.textSecondary, fontSize: 13.5, fontWeight: FontWeight.w500, fontFamily: ff, fontFamilyFallback: ExteraTypography.fallbackChain),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: items.length,
                        itemExtent: 68,
                        itemBuilder: (context, index) {
                          final d = items[index];
                          return _ChannelFeedRow(
                            key: ValueKey<int>(d.peerId),
                            store: store,
                            dialog: d,
                            palette: p,
                            config: cfg,
                            fontFamily: ff,
                            onTap: () {
                              Navigator.of(context).pop();
                              if (d.isForum) {
                                store.openForumPane(d.peerId);
                              } else {
                                store.openChat(d.peerId);
                              }
                            },
                          );
                        },
                      ),
              ),
            ],
            ),
          ),
        );
      },
    );
  }
}

class _ChannelFeedRow extends StatefulWidget {
  const _ChannelFeedRow({
    super.key,
    required this.store,
    required this.dialog,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final DialogItem dialog;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_ChannelFeedRow> createState() => _ChannelFeedRowState();
}

class _ChannelFeedRowState extends State<_ChannelFeedRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.dialog;
    final p = widget.palette;
    final c = widget.config;
    final ff = widget.fontFamily;
    final title = c.filterZalgo ? stripZalgo(d.title) : d.title;
    final rawPreview = d.lastPreview.trim();
    final preview = rawPreview.isEmpty
        ? 'No messages yet'
        : (c.filterZalgo ? stripZalgo(rawPreview) : rawPreview);
    final timeStr = _formatFeedDate(d.lastDate);
    final unreadText = _formatFeedCount(d.unreadCount, c.disableNumberRounding);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 44, colorIndex: d.colorIndex, initials: d.initials,
                avatarCorners: c.avatarCorners, store: widget.store,
                peerId: d.peerId, hasAvatar: d.hasAvatar, isForum: d.isForum,
                squareForumAvatars: !c.singleCornerRadius,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary, fontSize: 13.8,
                                    fontWeight: FontWeight.w600, fontFamily: ff,
                                    fontFamilyFallback: ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              if (d.isVerified) ...<Widget>[
                                const SizedBox(width: 4),
                                SolarIcon('verified', size: 13, color: p.accent),
                              ],
                              if (d.isMuted) ...<Widget>[
                                const SizedBox(width: 4),
                                SolarIcon('mute', size: 12, color: p.textMuted),
                              ],
                            ],
                          ),
                        ),
                        if (timeStr.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 8),
                          Text(timeStr, style: TextStyle(color: d.unreadCount > 0 && !d.isMuted ? p.accent : p.textMuted, fontSize: 11.5, fontFamily: ff)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            preview, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary, fontSize: 12.6, fontFamily: ff,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (d.unreadCount > 0) ...<Widget>[
                          const SizedBox(width: 8),
                          Container(
                            height: 19,
                            constraints: const BoxConstraints(minWidth: 19),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: d.isMuted ? p.mutedBadge : p.unreadBadge,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              unreadText,
                              style: TextStyle(color: Colors.white, fontSize: 11.0, fontWeight: FontWeight.w600, fontFamily: ff),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatFeedCount(int count, bool disableRounding) {
  if (!disableRounding && count > 9999) {
    final val = count >= 1000000 ? count / 1000000.0 : count / 1000.0;
    final s = val.toStringAsFixed(1);
    return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}${count >= 1000000 ? 'M' : 'K'}';
  }
  return '$count';
}

String _formatFeedDate(int unixSec) {
  if (unixSec <= 0) return '';
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
  final now = DateTime.now();
  if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
  final days = DateTime(now.year, now.month, now.day)
      .difference(DateTime(dt.year, dt.month, dt.day))
      .inDays;
  if (days > 0 && days < 7) {
    return const <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][dt.weekday - 1];
  }
  return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}';
}
