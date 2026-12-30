import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'animated_custom_emoji.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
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
  String _activeTagEmoji = '';
  int _activeTagDocId = 0;
  String _activeTagTitle = '';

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
        widget.store.loadSavedReactionTags();
      }
    });
  }

  void _selectTag(SavedReactionTagItem tag) {
    final isSame = (tag.reactionDocId != 0 &&
            tag.reactionDocId == _activeTagDocId) ||
        (tag.reactionDocId == 0 &&
            tag.reactionEmoji.isNotEmpty &&
            tag.reactionEmoji == _activeTagEmoji);
    if (isSame) {
      _clearTagFilter();
      return;
    }
    setState(() {
      _activeTagEmoji = tag.reactionEmoji;
      _activeTagDocId = tag.reactionDocId;
      _activeTagTitle = tag.title;
    });
    widget.store.searchSavedByTag(
      reactionEmoji: tag.reactionEmoji,
      reactionDocId: tag.reactionDocId,
    );
  }

  void _clearTagFilter() {
    setState(() {
      _activeTagEmoji = '';
      _activeTagDocId = 0;
      _activeTagTitle = '';
    });
    widget.store.clearSavedTagSearch();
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
        final tags = store.savedReactionTags;
        final hasActiveTag =
            _activeTagEmoji.isNotEmpty || _activeTagDocId != 0;
        final animateCe =
            store.coreSettings.isAnimationEnabled(PowerSavingBits.emojiChat);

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
                if (tags.isNotEmpty)
                  Container(
                    height: 40,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: p.divider
                              .withValues(alpha: p.isDark ? 0.28 : 0.56),
                        ),
                      ),
                    ),
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      itemCount: tags.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (context, idx) {
                        final tag = tags[idx];
                        final selected = (tag.reactionDocId != 0 &&
                                tag.reactionDocId == _activeTagDocId) ||
                            (tag.reactionDocId == 0 &&
                                tag.reactionEmoji.isNotEmpty &&
                                tag.reactionEmoji == _activeTagEmoji);
                        return _SavedTagPill(
                          store: store,
                          tag: tag,
                          palette: p,
                          fontFamily: fontFamily,
                          selected: selected,
                          animateEmoji: animateCe,
                          onTap: () => _selectTag(tag),
                        );
                      },
                    ),
                  ),
                if (hasActiveTag)
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
                    decoration: BoxDecoration(
                      color: p.accentSoft.withValues(alpha: 0.35),
                      border: Border(
                        bottom: BorderSide(
                          color: p.divider
                              .withValues(alpha: p.isDark ? 0.28 : 0.56),
                        ),
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        if (_activeTagDocId != 0)
                          AnimatedCustomEmoji(
                            store: store,
                            docId: _activeTagDocId,
                            fallbackEmoji: _activeTagEmoji,
                            size: 16,
                            animate: animateCe,
                          )
                        else
                          AppleEmojiGlyph(
                            emoji: _activeTagEmoji,
                            size: 16,
                          ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _activeTagTitle.isNotEmpty
                                ? (_activeTagTitle.startsWith('#')
                                    ? _activeTagTitle
                                    : '#$_activeTagTitle')
                                : 'Filtered by reaction',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 12.2,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        ExteraSpringTap(
                          pressScale: 0.94,
                          onTap: _clearTagFilter,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: p.searchBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                SolarIcon(
                                  'close',
                                  size: 11,
                                  color: p.textSecondary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Clear',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 11.2,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: hasActiveTag
                      ? _buildTagResults(store, p, cfg, fontFamily)
                      : (sublists.isEmpty
                          ? Center(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 24),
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
                                    item.peerId ==
                                        store.activeSavedSublistPeerId;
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
                                      store.openSavedSublist(item.peerId);
                                    } else {
                                      store.openSavedMessages();
                                    }
                                  },
                                  onContextMenu: (pos) async {
                                    final choice =
                                        await showExteraGlassMenu<String>(
                                      context: context,
                                      anchorGlobal: pos,
                                      palette: p,
                                      surfaceStyle: cfg.glassSurfaceStyle,
                                      outlineStyle: cfg.glassOutlineStyle,
                                      menuStyle: cfg.messageMenuStyle,
                                      fontFamily: fontFamily,
                                      options: <({
                                        String value,
                                        String label,
                                        bool selected,
                                        String? icon,
                                      })>[
                                        if (item.peerId != 0)
                                          (
                                            value: 'open',
                                            label: 'Open Chat',
                                            selected: false,
                                            icon: 'chat_bubble',
                                          ),
                                        (
                                          value: 'pin',
                                          label: item.isPinned ? 'Unpin' : 'Pin',
                                          selected: false,
                                          icon: item.isPinned ? 'unpin' : 'pin',
                                        ),
                                      ],
                                    );
                                    if (choice == 'open' && item.peerId != 0) {
                                      store.openChat(item.peerId);
                                    } else if (choice == 'pin' &&
                                        item.peerId != 0) {
                                      store.pinSavedSublist(
                                        item.peerId,
                                        !item.isPinned,
                                      );
                                    }
                                  },
                                );
                              },
                            )),
                ),
              ],
            ),
          ),
        ),
        );
      },
    );
  }

  Widget _buildTagResults(
    ChatStore store,
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
  ) {
    final msgs = store.savedTagSearchMessages;
    final loading = store.savedTagSearchLoading;
    if (loading && msgs.isEmpty) {
      return Center(
        child: ExteraM3Loader(
          color: p.accent,
          size: 26,
          enabled: cfg.newLoadingStyle,
        ),
      );
    }
    if (msgs.isEmpty) {
      return Center(
        child: Text(
          'No messages for this tag',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 13.0,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      );
    }
    final itemCount = msgs.length + (store.savedTagHasMore ? 1 : 0);
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: itemCount,
      itemBuilder: (context, idx) {
        if (idx >= msgs.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: ExteraSpringTap(
              pressScale: 0.97,
              onTap: loading
                  ? null
                  : () => store.searchSavedByTag(
                        reactionEmoji: _activeTagEmoji,
                        reactionDocId: _activeTagDocId,
                        offsetId: store.savedTagNextOffsetId,
                      ),
              child: Container(
                height: 34,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: loading
                    ? ExteraM3Loader(
                        color: p.accent,
                        size: 16,
                        enabled: cfg.newLoadingStyle,
                      )
                    : Text(
                        'Load more',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 12.4,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
              ),
            ),
          );
        }
        final msg = msgs[idx];
        final preview = msg.text.trim().isNotEmpty
            ? msg.text.replaceAll(RegExp(r'\s+'), ' ').trim()
            : (msg.mediaLabel.isNotEmpty ? msg.mediaLabel : 'Message');
        final title = msg.fromName.isNotEmpty ? msg.fromName : 'Saved Message';
        return ExteraSpringTap(
          pressScale: 0.985,
          onTap: () {
            final targetPeer =
                msg.peerId != 0 ? msg.peerId : store.session.selfId;
            if (targetPeer != 0 && msg.msgId != 0) {
              store.jumpToMessage(targetPeer, msg.msgId);
            } else {
              store.openSavedMessages();
            }
          },
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: p.searchBg.withValues(alpha: 0.52),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.0,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    if (msg.date > 0) ...<Widget>[
                      const SizedBox(width: 6),
                      Text(
                        _formatDate(msg.date),
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 11.2,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  preview,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.2,
                    height: 1.25,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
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

class _SavedTagPill extends StatefulWidget {
  const _SavedTagPill({
    required this.store,
    required this.tag,
    required this.palette,
    required this.fontFamily,
    required this.selected,
    required this.animateEmoji,
    required this.onTap,
  });

  final ChatStore store;
  final SavedReactionTagItem tag;
  final ExteraPalette palette;
  final String fontFamily;
  final bool selected;
  final bool animateEmoji;
  final VoidCallback onTap;

  @override
  State<_SavedTagPill> createState() => _SavedTagPillState();
}

class _SavedTagPillState extends State<_SavedTagPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final tag = widget.tag;
    final label = tag.title.trim().isNotEmpty
        ? (tag.title.trim().startsWith('#')
            ? tag.title.trim()
            : '#${tag.title.trim()}')
        : '';

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.94,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.accentSoft
                : (_hovered ? p.hoverRow : p.searchBg.withValues(alpha: 0.65)),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: widget.selected
                  ? p.accent.withValues(alpha: 0.55)
                  : Colors.transparent,
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (tag.isCustomEmoji)
                AnimatedCustomEmoji(
                  store: widget.store,
                  docId: tag.reactionDocId,
                  fallbackEmoji: tag.reactionEmoji,
                  size: 16,
                  animate: widget.animateEmoji,
                )
              else if (tag.reactionEmoji.isNotEmpty)
                AppleEmojiGlyph(
                  emoji: tag.reactionEmoji,
                  size: 16,
                )
              else
                SolarIcon(
                  'saved',
                  size: 15,
                  color: widget.selected ? p.accent : p.iconSecondary,
                ),
              if (label.isNotEmpty) ...<Widget>[
                const SizedBox(width: 5),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: widget.selected ? p.accent : p.textPrimary,
                      fontSize: 11.8,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
              if (tag.count > 0) ...<Widget>[
                const SizedBox(width: 5),
                Text(
                  '${tag.count}',
                  style: TextStyle(
                    color: widget.selected ? p.accent : p.textMuted,
                    fontSize: 11.0,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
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
    this.onContextMenu,
  });

  final ChatStore store;
  final SavedSublistItem item;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final String dateLabel;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onContextMenu;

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
        onSecondaryTapUp: widget.onContextMenu != null
            ? (details) => widget.onContextMenu!(details.globalPosition)
            : null,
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
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                displayTitle,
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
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
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                displayPreview,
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (item.isPinned) ...<Widget>[
                          const SizedBox(width: 6),
                          SolarIcon('list_pin', size: 12.5, color: metaColor),
                        ],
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
