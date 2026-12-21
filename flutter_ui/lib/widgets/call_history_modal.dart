import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart';
import 'social_modals.dart';
import 'solar_icon.dart';

enum _CallFilterTab { all, missed }

class CallHistoryModal extends StatefulWidget {
  const CallHistoryModal({
    super.key,
    required this.store,
  });

  final ChatStore store;

  static Future<void> show(BuildContext context, ChatStore store) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => CallHistoryModal(store: store),
    );
  }

  @override
  State<CallHistoryModal> createState() => _CallHistoryModalState();
}

class _CallHistoryModalState extends State<CallHistoryModal> {
  _CallFilterTab _tab = _CallFilterTab.all;

  @override
  void initState() {
    super.initState();
    widget.store.loadCallHistory();
  }

  bool _isMissed(CallHistoryItem item) {
    if (item.isMissed) {
      return true;
    }
    final s = item.reason.toLowerCase();
    return s == 'missed' ||
        s == 'busy' ||
        s == 'discarded' ||
        s == 'declined';
  }

  String _formatDate(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000);
    final now = DateTime.now();
    final sameDay =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (sameDay) {
      return '$hh:$mm';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (dt.year == yesterday.year &&
        dt.month == yesterday.month &&
        dt.day == yesterday.day) {
      return 'Yesterday, $hh:$mm';
    }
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
    return '${months[dt.month - 1]} ${dt.day}, $hh:$mm';
  }

  String _formatDuration(int seconds) {
    if (seconds <= 0) {
      return '';
    }
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0) {
      return '${h}h ${m}m';
    }
    if (m > 0) {
      return '${m}m ${s}s';
    }
    return '${s}s';
  }

  String _statusSubtitle(CallHistoryItem item) {
    final dateText = _formatDate(item.date);
    final durText = _formatDuration(item.duration);
    final missed = _isMissed(item);
    final stateLabel = missed
        ? 'Missed'
        : (item.isOutgoing ? 'Outgoing' : 'Incoming');
    final parts = <String>[
      stateLabel,
      if (durText.isNotEmpty) durText,
      if (dateText.isNotEmpty) dateText,
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final cfg = store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final allItems = store.callHistory;
        final items = _tab == _CallFilterTab.missed
            ? allItems.where(_isMissed).toList(growable: false)
            : allItems;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Recent Calls',
          width: 470,
          maxHeight: 640,
          fontFamily: fontFamily,
          headerActions: <Widget>[
            Tooltip(
              message: 'New Call',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Navigator.of(context).pop();
                    showCallsModal(context, store);
                  },
                  child: GlassSurface(
                    palette: p,
                    surfaceStyle: cfg.glassSurfaceStyle,
                    outlineStyle: cfg.glassOutlineStyle,
                    baseColor: p.isDark
                        ? (Color.lerp(p.settingsCard, Colors.white, 0.09) ??
                            p.settingsCard)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    width: 38,
                    height: 38,
                    child: Center(
                      child: SolarIcon('calls', size: 17, color: p.accent),
                    ),
                  ),
                ),
              ),
            ),
          ],
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                child: ExteraPillSelector<_CallFilterTab>(
                  palette: p,
                  fontFamily: fontFamily,
                  value: _tab,
                  onChanged: (next) => setState(() => _tab = next),
                  options: const <({_CallFilterTab value, String label})>[
                    (value: _CallFilterTab.all, label: 'All'),
                    (value: _CallFilterTab.missed, label: 'Missed'),
                  ],
                ),
              ),
              Expanded(
                child: store.callHistoryLoading && allItems.isEmpty
                    ? Center(
                        child: ExteraM3Loader(
                          color: p.accent,
                          size: 36,
                          enabled: cfg.newLoadingStyle,
                        ),
                      )
                    : items.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  SolarIcon(
                                    'calls',
                                    size: 34,
                                    color: p.textMuted,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    _tab == _CallFilterTab.missed
                                        ? 'No missed calls'
                                        : 'No call history yet',
                                    style: TextStyle(
                                      color: p.textSecondary,
                                      fontSize: 13.5,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.only(bottom: 14),
                            children: <Widget>[
                              ExteraSectionCard(
                                palette: p,
                                radius: cfg.sectionRadius,
                                dividerIndent: 68,
                                margin:
                                    const EdgeInsets.fromLTRB(14, 0, 14, 10),
                                children: items.map((item) {
                                  final missed = _isMissed(item);
                                  final dirIcon = missed
                                      ? 'close'
                                      : (item.isOutgoing
                                          ? 'external'
                                          : 'arrow_down');
                                  final dirColor = missed
                                      ? p.danger
                                      : (item.isOutgoing
                                          ? p.accent
                                          : const Color(0xFF2EA44F));
                                  return _CallHistoryRow(
                                    item: item,
                                    store: store,
                                    palette: p,
                                    avatarCorners: cfg.avatarCorners,
                                    fontFamily: fontFamily,
                                    dirIcon: dirIcon,
                                    dirColor: dirColor,
                                    subtitle: _statusSubtitle(item),
                                    missed: missed,
                                    onOpenChat: () {
                                      if (item.peerId != 0) {
                                        showPeerProfileModal(
                                          context,
                                          store,
                                          peerId: item.peerId,
                                        );
                                      }
                                    },
                                    onCallBack: () {
                                      Navigator.of(context).pop();
                                      if (item.peerId != 0) {
                                        store.startCall(
                                          item.peerId,
                                          video: item.isVideo,
                                        );
                                      }
                                    },
                                  );
                                }).toList(growable: false),
                              ),
                              if (store.callHistoryHasMore)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  child: store.callHistoryLoading
                                      ? Center(
                                          child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: ExteraM3Loader(
                                              color: p.accent,
                                              size: 28,
                                              enabled: cfg.newLoadingStyle,
                                            ),
                                          ),
                                        )
                                      : ExteraTonalButton(
                                          palette: p,
                                          fontFamily: fontFamily,
                                          label: 'Load More',
                                          icon: 'history',
                                          height: 40,
                                          onTap: () => store.loadCallHistory(
                                            offsetId:
                                                store.callHistoryNextOffsetId,
                                          ),
                                        ),
                                ),
                            ],
                          ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CallHistoryRow extends StatefulWidget {
  const _CallHistoryRow({
    required this.item,
    required this.store,
    required this.palette,
    required this.avatarCorners,
    required this.fontFamily,
    required this.dirIcon,
    required this.dirColor,
    required this.subtitle,
    required this.missed,
    required this.onOpenChat,
    required this.onCallBack,
  });

  final CallHistoryItem item;
  final ChatStore store;
  final ExteraPalette palette;
  final double avatarCorners;
  final String fontFamily;
  final String dirIcon;
  final Color dirColor;
  final String subtitle;
  final bool missed;
  final VoidCallback onOpenChat;
  final VoidCallback onCallBack;

  @override
  State<_CallHistoryRow> createState() => _CallHistoryRowState();
}

class _CallHistoryRowState extends State<_CallHistoryRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        color: _hovered ? p.hoverRow : Colors.transparent,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpenChat,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              children: <Widget>[
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onOpenChat,
                    child: PeerAvatar(
                      size: 40,
                      colorIndex: item.colorIndex,
                      initials: item.initials,
                      store: widget.store,
                      peerId: item.peerId,
                      hasAvatar: item.hasAvatar,
                      avatarCorners: widget.avatarCorners,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              item.peerName.isNotEmpty
                                  ? item.peerName
                                  : 'Unknown',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: widget.missed ? p.danger : p.textPrimary,
                                fontSize: 14.2,
                                fontWeight: FontWeight.w500,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          if (item.isVideo) ...<Widget>[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: p.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  SolarIcon('video', size: 11, color: p.accent),
                                  const SizedBox(width: 3),
                                  Text(
                                    'Video',
                                    style: TextStyle(
                                      color: p.accent,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: widget.fontFamily,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: <Widget>[
                          SolarIcon(
                            widget.dirIcon,
                            size: 13,
                            color: widget.dirColor,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              widget.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.2,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: item.isVideo ? 'Video Call' : 'Voice Call',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onCallBack,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.13),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: SolarIcon(
                          item.isVideo ? 'video' : 'calls',
                          size: 17,
                          color: p.accent,
                        ),
                      ),
                    ),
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
