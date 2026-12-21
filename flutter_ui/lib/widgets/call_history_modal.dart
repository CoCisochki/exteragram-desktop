import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart';
import 'settings/settings_routes.dart';
import 'social_modals.dart';
import 'solar_icon.dart';

enum _CallFilterTab { all, missed }

class _CallHistoryGroup {
  const _CallHistoryGroup({
    required this.latest,
    required this.count,
    required this.totalDuration,
    required this.missed,
  });

  final CallHistoryItem latest;
  final int count;
  final int totalDuration;
  final bool missed;
}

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
  final Set<int> _hiddenMsgIds = <int>{};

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

  List<_CallHistoryGroup> _groupItems(List<CallHistoryItem> source) {
    final groups = <_CallHistoryGroup>[];
    for (final item in source) {
      if (_hiddenMsgIds.contains(item.msgId)) {
        continue;
      }
      final missed = _isMissed(item);
      if (groups.isNotEmpty) {
        final prev = groups.last;
        final samePeer = item.peerId != 0 && prev.latest.peerId == item.peerId;
        final sameMissed = prev.missed == missed;
        if (samePeer && sameMissed) {
          groups[groups.length - 1] = _CallHistoryGroup(
            latest: prev.latest,
            count: prev.count + 1,
            totalDuration: prev.totalDuration + (item.duration > 0 ? item.duration : 0),
            missed: prev.missed,
          );
          continue;
        }
      }
      groups.add(
        _CallHistoryGroup(
          latest: item,
          count: 1,
          totalDuration: item.duration > 0 ? item.duration : 0,
          missed: missed,
        ),
      );
    }
    return groups;
  }

  Future<void> _clearHistoryLocally(List<CallHistoryItem> allItems) async {
    if (allItems.isEmpty) {
      return;
    }
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: cfg,
      title: 'Clear Call List',
      message:
          'Hide all loaded calls from this view? Server call history is unchanged.',
      confirmLabel: 'Clear',
      destructive: true,
      fontFamily: fontFamily,
    );
    if (!ok || !mounted) {
      return;
    }
    setState(() {
      for (final item in allItems) {
        _hiddenMsgIds.add(item.msgId);
      }
    });
    widget.store.showToast('Call list cleared locally');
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

  String _statusSubtitle(_CallHistoryGroup group) {
    final item = group.latest;
    final dateText = _formatDate(item.date);
    final durText = _formatDuration(
      group.count > 1 ? group.totalDuration : item.duration,
    );
    final stateLabel = group.missed
        ? (item.isOutgoing ? 'Cancelled' : 'Missed')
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
        final filtered = _tab == _CallFilterTab.missed
            ? allItems.where(_isMissed).toList(growable: false)
            : allItems;
        final groups = _groupItems(filtered);
        final hasVisibleItems =
            allItems.any((e) => !_hiddenMsgIds.contains(e.msgId));

        Widget headerCircleBtn({
          required String tooltip,
          required String icon,
          required Color color,
          required VoidCallback onTap,
        }) {
          return Tooltip(
            message: tooltip,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: GlassSurface(
                  palette: p,
                  surfaceStyle: cfg.glassSurfaceStyle,
                  outlineStyle: cfg.glassOutlineStyle,
                  baseColor: p.isDark
                      ? (Color.lerp(p.settingsCard, Colors.white, 0.09) ??
                          p.settingsCard)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  width: 40,
                  height: 40,
                  child: Center(
                    child: SolarIcon(icon, size: 19, color: color),
                  ),
                ),
              ),
            ),
          );
        }

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Recent Calls',
          width: 470,
          maxHeight: 640,
          fontFamily: fontFamily,
          headerActions: <Widget>[
            if (hasVisibleItems) ...<Widget>[
              headerCircleBtn(
                tooltip: 'Clear List Locally',
                icon: 'delete',
                color: p.danger,
                onTap: () => _clearHistoryLocally(allItems),
              ),
              const SizedBox(width: 8),
            ],
            headerCircleBtn(
              tooltip: 'New Call',
              icon: 'calls',
              color: p.accent,
              onTap: () {
                Navigator.of(context).pop();
                showCallsModal(context, store);
              },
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
                    : groups.isEmpty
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
                                children: groups.map((group) {
                                  final item = group.latest;
                                  final dirColor = group.missed
                                      ? p.danger
                                      : (item.isOutgoing
                                          ? p.accent
                                          : const Color(0xFF2EA44F));
                                  return _CallHistoryRow(
                                    group: group,
                                    store: store,
                                    palette: p,
                                    avatarCorners: cfg.avatarCorners,
                                    fontFamily: fontFamily,
                                    dirColor: dirColor,
                                    subtitle: _statusSubtitle(group),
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
    required this.group,
    required this.store,
    required this.palette,
    required this.avatarCorners,
    required this.fontFamily,
    required this.dirColor,
    required this.subtitle,
    required this.onOpenChat,
    required this.onCallBack,
  });

  final _CallHistoryGroup group;
  final ChatStore store;
  final ExteraPalette palette;
  final double avatarCorners;
  final String fontFamily;
  final Color dirColor;
  final String subtitle;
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
    final group = widget.group;
    final item = group.latest;
    final displayName = item.peerName.isNotEmpty ? item.peerName : 'Unknown';
    final nameStyle = TextStyle(
      color: group.missed ? p.danger : p.textPrimary,
      fontSize: 14.2,
      fontWeight: FontWeight.w500,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );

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
                            child: Text.rich(
                              TextSpan(
                                children: buildAppleEmojiSpans(
                                  displayName,
                                  style: nameStyle,
                                ),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (group.count > 1) ...<Widget>[
                            const SizedBox(width: 5),
                            Text(
                              '(${group.count})',
                              style: TextStyle(
                                color: group.missed ? p.danger : p.textSecondary,
                                fontSize: 13.0,
                                fontWeight: FontWeight.w500,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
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
                          _CallDirectionArrow(
                            outgoing: item.isOutgoing,
                            missed: group.missed,
                            color: widget.dirColor,
                            size: 13,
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

class _CallDirectionArrow extends StatelessWidget {
  const _CallDirectionArrow({
    required this.outgoing,
    required this.missed,
    required this.color,
    this.size = 13.0,
  });

  final bool outgoing;
  final bool missed;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CallDirectionArrowPainter(
          outgoing: outgoing,
          missed: missed,
          color: color,
        ),
      ),
    );
  }
}

class _CallDirectionArrowPainter extends CustomPainter {
  const _CallDirectionArrowPainter({
    required this.outgoing,
    required this.missed,
    required this.color,
  });

  final bool outgoing;
  final bool missed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (outgoing) {
      // Diagonal outgoing arrow (bottom-left -> top-right).
      final start = Offset(w * 0.22, h * 0.78);
      final tip = Offset(w * 0.78, h * 0.22);
      canvas.drawLine(start, tip, paint);
      final head = Path()
        ..moveTo(w * 0.38, h * 0.22)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(w * 0.78, h * 0.62);
      canvas.drawPath(head, paint);
    } else if (missed) {
      // Bounced missed call arrow (top-right -> bottom-left -> top-left).
      final p0 = Offset(w * 0.80, h * 0.22);
      final p1 = Offset(w * 0.44, h * 0.68);
      final tip = Offset(w * 0.20, h * 0.36);
      canvas.drawPath(
        Path()
          ..moveTo(p0.dx, p0.dy)
          ..lineTo(p1.dx, p1.dy)
          ..lineTo(tip.dx, tip.dy),
        paint,
      );
      canvas.drawPath(
        Path()
          ..moveTo(w * 0.20, h * 0.62)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(w * 0.46, h * 0.36),
        paint,
      );
    } else {
      // Diagonal incoming arrow (top-right -> bottom-left).
      final start = Offset(w * 0.78, h * 0.22);
      final tip = Offset(w * 0.22, h * 0.78);
      canvas.drawLine(start, tip, paint);
      final head = Path()
        ..moveTo(w * 0.22, h * 0.38)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(w * 0.62, h * 0.78);
      canvas.drawPath(head, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CallDirectionArrowPainter oldDelegate) {
    return oldDelegate.outgoing != outgoing ||
        oldDelegate.missed != missed ||
        oldDelegate.color != color;
  }
}
