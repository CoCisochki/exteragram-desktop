import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

/// Saved Messages sublists pane rendered inside `DialogsColumn` when viewing
/// Saved Messages grouped by source peer.
class SavedSublistsPane extends StatefulWidget {
  const SavedSublistsPane({
    super.key,
    required this.store,
    required this.onClose,
  });

  final ChatStore store;
  final VoidCallback onClose;

  @override
  State<SavedSublistsPane> createState() => _SavedSublistsPaneState();
}

class _SavedSublistsPaneState extends State<SavedSublistsPane>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enterController;
  late final CurvedAnimation _enterCurve;

  @override
  void initState() {
    super.initState();
    _enterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _enterCurve = CurvedAnimation(
      parent: _enterController,
      curve: ExteraSprings.smooth,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final duration = ExteraMotion.duration(
          context,
          const Duration(milliseconds: 180),
        );
        _enterController.duration = duration;
        if (duration == Duration.zero) {
          _enterController.value = 1.0;
        } else {
          _enterController.forward();
        }
        widget.store.loadSavedSublists();
      }
    });
  }

  @override
  void dispose() {
    _enterCurve.dispose();
    _enterController.dispose();
    super.dispose();
  }

  String _formatDate(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }
    final todayStart = DateTime(now.year, now.month, now.day);
    final dateStart = DateTime(dt.year, dt.month, dt.day);
    final daysAgo = todayStart.difference(dateStart).inDays;
    if (daysAgo > 0 && daysAgo < 7) {
      const weekdays = <String>[
        'Mon',
        'Tue',
        'Wed',
        'Thu',
        'Fri',
        'Sat',
        'Sun',
      ];
      return weekdays[dt.weekday - 1];
    }
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yy = (dt.year % 100).toString().padLeft(2, '0');
    return '$dd.$mm.$yy';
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
        final sublists = store.savedSublists;

        return AnimatedBuilder(
          animation: _enterCurve,
          builder: (context, child) {
            final t = _enterCurve.value;
            return Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset((1.0 - t) * 10.0, 0),
                child: child,
              ),
            );
          },
          child: SelectionContainer.disabled(
          child: Container(
            color: p.windowBg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  height: ExteraTokens.topBarHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: p.headerBg,
                    border: cfg.dividerStyle == DividerStyle.line
                        ? Border(bottom: BorderSide(color: p.divider))
                        : null,
                  ),
                  child: Row(
                    children: <Widget>[
                      _HeaderActionButton(
                        tooltip: 'Back',
                        icon: 'back',
                        palette: p,
                        onTap: widget.onClose,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Saved Messages',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 15.0,
                                fontWeight: FontWeight.w600,
                                height: 1.15,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            if (sublists.isNotEmpty)
                              Text(
                                '${sublists.length} ${sublists.length == 1 ? 'chat' : 'chats'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11.8,
                                  height: 1.15,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      _HeaderActionButton(
                        tooltip: 'Close',
                        icon: 'close',
                        palette: p,
                        onTap: widget.onClose,
                      ),
                    ],
                  ),
                ),
                _ViewAsMessagesBar(
                  palette: p,
                  fontFamily: fontFamily,
                  onTap: () {
                    store.openSavedMessages();
                    widget.onClose();
                  },
                ),
                Expanded(
                  child: sublists.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    color: p.accentSoft,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  alignment: Alignment.center,
                                  child: SolarIcon(
                                    'saved',
                                    size: 26,
                                    color: p.accent,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No saved chats yet',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 13.4,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: sublists.length,
                          itemBuilder: (context, index) {
                            final item = sublists[index];
                            final selected = item.peerId != 0 &&
                                item.peerId == store.activePeerId;
                            return _SavedSublistRow(
                              key: ValueKey<int>(item.peerId),
                              store: store,
                              item: item,
                              palette: p,
                              config: cfg,
                              fontFamily: fontFamily,
                              dateLabel: _formatDate(item.lastDate),
                              selected: selected,
                              onTap: () {
                                if (item.peerId != 0) {
                                  store.openChat(item.peerId);
                                } else {
                                  store.openSavedMessages();
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
        );
      },
    );
  }
}

class _HeaderActionButton extends StatefulWidget {
  const _HeaderActionButton({
    required this.tooltip,
    required this.icon,
    required this.palette,
    required this.onTap,
  });

  final String tooltip;
  final String icon;
  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_HeaderActionButton> createState() => _HeaderActionButtonState();
}

class _HeaderActionButtonState extends State<_HeaderActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: ExteraSpringTap(
          pressScale: 0.92,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 19,
              color: _hovered ? p.iconPrimary : p.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewAsMessagesBar extends StatefulWidget {
  const _ViewAsMessagesBar({
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_ViewAsMessagesBar> createState() => _ViewAsMessagesBarState();
}

class _ViewAsMessagesBarState extends State<_ViewAsMessagesBar> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.985,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : p.accentSoft.withValues(alpha: 0.45),
            border: Border(
              bottom: BorderSide(
                color: p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72),
              ),
            ),
          ),
          child: Row(
            children: <Widget>[
              SolarIcon('chat_bubble', size: 16, color: p.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'View as Messages',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              SolarIcon('chevron_right', size: 15, color: p.accent),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavedSublistRow extends StatefulWidget {
  const _SavedSublistRow({
    super.key,
    required this.store,
    required this.item,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.dateLabel,
    required this.selected,
    required this.onTap,
  });

  final ChatStore store;
  final SavedSublistItem item;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final String dateLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SavedSublistRow> createState() => _SavedSublistRowState();
}

class _SavedSublistRowState extends State<_SavedSublistRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final p = widget.palette;
    final c = widget.config;
    final isSolid = c.selectedRowStyle == SelectedRowStyle.telegramSolid;
    final selectedSolid = widget.selected && isSolid;
    final bg = widget.selected
        ? (isSolid ? p.selectedRowSolid : p.selectedRowSoft)
        : (_hovered ? p.hoverRow : Colors.transparent);

    final titleColor = selectedSolid ? Colors.white : p.textPrimary;
    final previewColor =
        selectedSolid ? Colors.white.withValues(alpha: 0.88) : p.textSecondary;
    final metaColor =
        selectedSolid ? Colors.white.withValues(alpha: 0.85) : p.textMuted;

    final rawTitle = item.title.isNotEmpty
        ? item.title
        : (item.peerId == widget.store.session.selfId
            ? 'My Notes'
            : 'Saved Chat');
    final displayTitle = c.ayuStreamerMode
        ? widget.store.redactForStreamer(rawTitle, fallback: 'Saved Chat')
        : rawTitle;
    final rawPreview = item.lastPreview.replaceAll(RegExp(r'\s+'), ' ').trim();
    final displayPreview = rawPreview.isEmpty
        ? (item.count > 0
            ? '${item.count} ${item.count == 1 ? 'message' : 'messages'}'
            : 'Saved messages')
        : (c.ayuStreamerMode
            ? widget.store
                .redactForStreamer(rawPreview, fallback: 'Message hidden')
            : rawPreview);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.985,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
          margin: isSolid
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: EdgeInsets.symmetric(
            horizontal: isSolid ? 14 : 10,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: isSolid ? BorderRadius.zero : BorderRadius.circular(14),
          ),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 46,
                colorIndex: item.colorIndex,
                initials: item.initials,
                store: widget.store,
                peerId: item.peerId,
                hasAvatar: item.hasAvatar,
                avatarCorners: c.avatarCorners,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: titleColor,
                              fontSize: 14.0,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (item.isPinned) ...<Widget>[
                          const SizedBox(width: 4),
                          SolarIcon('list_pin', size: 12, color: metaColor),
                        ],
                        if (widget.dateLabel.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 6),
                          Text(
                            widget.dateLabel,
                            style: TextStyle(
                              color: metaColor,
                              fontSize: 11.5,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            displayPreview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: previewColor,
                              fontSize: 13.0,
                              height: 1.25,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (item.count > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          ExteraBouncePop(
                            triggerKey: item.count,
                            child: Container(
                              height: 18,
                              constraints: const BoxConstraints(minWidth: 18),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 5.5),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: selectedSolid
                                    ? Colors.white.withValues(alpha: 0.24)
                                    : p.mutedBadge.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${item.count}',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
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
