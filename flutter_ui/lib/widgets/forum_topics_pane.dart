import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';

const List<int> _kTopicColorIds = <int>[
  0x6FB9F0,
  0xFFD67E,
  0xCB86DB,
  0x8EEE98,
  0xFF93B2,
  0xFB6F5F,
];

Color _topicColorFor(int colorId) {
  switch (colorId) {
    case 0x6FB9F0:
      return const Color(0xFF6FB9F0);
    case 0xFFD67E:
      return const Color(0xFFFFD67E);
    case 0xCB86DB:
      return const Color(0xFFCB86DB);
    case 0x8EEE98:
      return const Color(0xFF8EEE98);
    case 0xFF93B2:
      return const Color(0xFFFF93B2);
    case 0xFB6F5F:
      return const Color(0xFFFB6F5F);
    default:
      return const Color(0xFF6FB9F0);
  }
}

/// Forum Topics sub-pane rendered inside `DialogsColumn` when a forum supergroup
/// is selected. Zero stock Material widgets (`ListTile`, `Icons.*`, etc.).
class ForumTopicsPane extends StatelessWidget {
  const ForumTopicsPane({
    super.key,
    required this.store,
    required this.forumPeerId,
  });

  final ChatStore store;
  final int forumPeerId;

  String _formatDate(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000);
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }
    return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}';
  }

  Future<void> _showCreateTopicDialog(BuildContext context) async {
    final result = await showDialog<({String title, int colorId})>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _CreateTopicDialog(
        palette: store.palette,
        config: store.config,
      ),
    );
    if (result == null) {
      return;
    }
    store.createForumTopic(forumPeerId, result.title, result.colorId);
  }

  Future<void> _showTopicContextMenu(
    BuildContext context,
    ForumTopicItem topic,
    Offset globalPosition,
  ) async {
    final p = store.palette;
    final cfg = store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);

    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlayBox == null) {
      return;
    }

    final itemCount = topic.isGeneral ? 3 : 4;
    const menuWidth = 196.0;
    final estHeight = itemCount * 38.0 + 16.0;
    final maxLeft = (overlayBox.size.width - menuWidth - 10.0).clamp(10.0, double.infinity);
    final maxTop = (overlayBox.size.height - estHeight - 10.0).clamp(10.0, double.infinity);
    final left = globalPosition.dx.clamp(10.0, maxLeft);
    final top = globalPosition.dy.clamp(10.0, maxTop);

    final action = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss topic menu',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 130),
      pageBuilder: (dialogCtx, _, __) {
        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(dialogCtx).pop(),
                onSecondaryTap: () => Navigator.of(dialogCtx).pop(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              child: Material(
                type: MaterialType.transparency,
                child: GlassSurface(
                  palette: p,
                  surfaceStyle: cfg.glassSurfaceStyle,
                  outlineStyle: cfg.glassOutlineStyle,
                  baseColor: p.settingsCard,
                  borderRadius: BorderRadius.circular(16),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _TopicMenuItem(
                        palette: p,
                        icon: 'edit',
                        label: 'Edit Title',
                        fontFamily: fontFamily,
                        onTap: () => Navigator.of(dialogCtx).pop('edit'),
                      ),
                      _TopicMenuItem(
                        palette: p,
                        icon: topic.isPinned ? 'unpin' : 'pin',
                        label: topic.isPinned ? 'Unpin Topic' : 'Pin Topic',
                        fontFamily: fontFamily,
                        onTap: () => Navigator.of(dialogCtx).pop('pin'),
                      ),
                      _TopicMenuItem(
                        palette: p,
                        icon: topic.closed ? 'check' : 'privacy',
                        label: topic.closed ? 'Reopen Topic' : 'Close Topic',
                        fontFamily: fontFamily,
                        onTap: () => Navigator.of(dialogCtx).pop('close'),
                      ),
                      if (!topic.isGeneral)
                        _TopicMenuItem(
                          palette: p,
                          icon: 'delete',
                          label: 'Delete Topic',
                          danger: true,
                          fontFamily: fontFamily,
                          onTap: () => Navigator.of(dialogCtx).pop('delete'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            alignment: Alignment.topLeft,
            child: child,
          ),
        );
      },
    );

    if (action == null || !context.mounted) {
      return;
    }

    switch (action) {
      case 'edit':
        final nextTitle = await showExteraTextInputDialog(
          context,
          palette: p,
          config: cfg,
          fontFamily: fontFamily,
          title: 'Edit Topic Title',
          initialValue: topic.title,
          hintText: 'Topic title',
          confirmLabel: 'Save',
        );
        if (nextTitle != null && nextTitle.trim().isNotEmpty) {
          store.editForumTopic(
            forumPeerId,
            topic.rootId,
            title: nextTitle.trim(),
          );
        }
        break;
      case 'pin':
        store.pinForumTopic(forumPeerId, topic.rootId, !topic.isPinned);
        break;
      case 'close':
        store.editForumTopic(
          forumPeerId,
          topic.rootId,
          closed: !topic.closed,
        );
        break;
      case 'delete':
        if (topic.isGeneral) {
          return;
        }
        final displayName = topic.title.isEmpty ? 'this topic' : '"${topic.title}"';
        final confirmed = await showExteraConfirmDialog(
          context,
          palette: p,
          config: cfg,
          fontFamily: fontFamily,
          title: 'Delete Topic',
          message:
              'Delete $displayName and all of its messages? This cannot be undone.',
          confirmLabel: 'Delete',
          destructive: true,
        );
        if (confirmed) {
          store.deleteForumTopic(forumPeerId, topic.rootId);
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = store.palette;
    final config = store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final topics = store.forumTopicsFor(forumPeerId);
    final dialog = store.dialogs
        .cast<DialogItem?>()
        .firstWhere((d) => d?.peerId == forumPeerId, orElse: () => null);
    final title = dialog?.title ??
        (store.peerInfo?.peerId == forumPeerId
            ? store.peerInfo!.title
            : 'Forum');

    return Column(
      children: <Widget>[
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: p.windowBg,
            border: Border(
              bottom: BorderSide(
                color: p.divider.withValues(alpha: p.isDark ? 0.32 : 0.65),
                width: 0.75,
              ),
            ),
          ),
          child: Row(
            children: <Widget>[
              _TopicHeaderButton(
                icon: 'back',
                palette: p,
                onTap: store.closeForumPane,
              ),
              const SizedBox(width: 8),
              if (dialog != null) ...<Widget>[
                PeerAvatar(
                  size: 32,
                  colorIndex: dialog.colorIndex,
                  initials: dialog.initials,
                  avatarCorners: config.avatarCorners,
                  store: store,
                  peerId: dialog.peerId,
                  hasAvatar: dialog.hasAvatar,
                ),
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    Text(
                      '${topics.length} topics',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.5,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
              _TopicHeaderButton(
                icon: 'add',
                palette: p,
                tooltip: 'New Topic',
                onTap: () => _showCreateTopicDialog(context),
              ),
            ],
          ),
        ),
        _TopicRow(
          palette: p,
          config: config,
          fontFamily: fontFamily,
          title: 'View as Messages',
          preview: 'All topics combined',
          timeText: '',
          color: p.accent,
          iconName: 'all_chats',
          selected: store.activePeerId == forumPeerId &&
              store.activeTopicRootId == 0,
          isMuted: false,
          isPinned: false,
          closed: false,
          unreadCount: 0,
          onTap: () => store.openForumAllMessages(forumPeerId),
        ),
        Expanded(
          child: topics.isEmpty
              ? Center(
                  child: Text(
                    'Loading topics…',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.0,
                      fontFamily: fontFamily,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: topics.length,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemBuilder: (context, idx) {
                    final topic = topics[idx];
                    final preview = topic.lastFromName.isNotEmpty
                        ? '${topic.lastFromName}: ${topic.lastPreview}'
                        : topic.lastPreview;
                    return _TopicRow(
                      key: ValueKey<int>(topic.rootId),
                      palette: p,
                      config: config,
                      fontFamily: fontFamily,
                      title: topic.title.isEmpty ? 'General' : topic.title,
                      preview: preview,
                      timeText: _formatDate(topic.lastDate),
                      color: topic.isGeneral
                          ? p.textSecondary
                          : _topicColorFor(topic.colorId),
                      iconName: topic.isGeneral ? 'chat_bubble' : 'topic_hash',
                      iconDocId: topic.iconId,
                      store: store,
                      selected: store.activePeerId == forumPeerId &&
                          store.activeTopicRootId == topic.rootId,
                      isMuted: topic.isMuted,
                      isPinned: topic.isPinned,
                      closed: topic.closed,
                      unreadCount: topic.unreadCount,
                      onTap: () => store.openForumTopic(forumPeerId, topic),
                      onContextMenu: (pos) =>
                          _showTopicContextMenu(context, topic, pos),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _TopicHeaderButton extends StatefulWidget {
  const _TopicHeaderButton({
    required this.icon,
    required this.palette,
    required this.onTap,
    this.tooltip,
  });

  final String icon;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  State<_TopicHeaderButton> createState() => _TopicHeaderButtonState();
}

class _TopicHeaderButtonState extends State<_TopicHeaderButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final btn = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _hovered ? widget.palette.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(17),
          ),
          alignment: Alignment.center,
          child: SolarIcon(
            widget.icon,
            size: 19,
            color: widget.palette.textPrimary,
          ),
        ),
      ),
    );
    return widget.tooltip != null ? Tooltip(message: widget.tooltip!, child: btn) : btn;
  }
}

class _TopicRow extends StatefulWidget {
  const _TopicRow({
    super.key,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.title,
    required this.preview,
    required this.timeText,
    required this.color,
    required this.iconName,
    this.iconDocId = 0,
    this.store,
    required this.selected,
    required this.isMuted,
    required this.isPinned,
    required this.closed,
    required this.unreadCount,
    required this.onTap,
    this.onContextMenu,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String title;
  final String preview;
  final String timeText;
  final Color color;
  final String iconName;
  final int iconDocId;
  final ChatStore? store;
  final bool selected;
  final bool isMuted;
  final bool isPinned;
  final bool closed;
  final int unreadCount;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onContextMenu;

  @override
  State<_TopicRow> createState() => _TopicRowState();
}

class _TopicRowState extends State<_TopicRow> {
  bool _hovered = false;

  Widget _buildTopicIcon(bool solidSelected) {
    final fg = solidSelected ? Colors.white : widget.color;
    if (widget.closed) {
      return SolarIcon('privacy', size: 18, color: fg);
    }
    if (widget.iconDocId > 0 && widget.store != null) {
      final png = widget.store!.customEmojiById(widget.iconDocId, sizePx: 22);
      if (png != null) {
        return Image.memory(
          png,
          width: 22,
          height: 22,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => Text(
            '#',
            style: TextStyle(
              color: fg,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              fontFamily: widget.fontFamily,
            ),
          ),
        );
      }
    }
    if (widget.iconName == 'topic_hash') {
      return Text(
        '#',
        style: TextStyle(
          color: fg,
          fontSize: 19,
          fontWeight: FontWeight.w600,
          height: 1.0,
          fontFamily: widget.fontFamily,
        ),
      );
    }
    return SolarIcon(widget.iconName, size: 18, color: fg);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final solidSelected =
        widget.selected && widget.config.selectedRowStyle == SelectedRowStyle.telegramSolid;
    final bg = solidSelected
        ? p.selectedRowSolid
        : (widget.selected
            ? p.selectedRowSoft
            : (_hovered ? p.hoverRow : Colors.transparent));
    final titleColor = solidSelected ? Colors.white : p.textPrimary;
    final subColor = solidSelected ? Colors.white70 : p.textSecondary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTapUp: widget.onContextMenu != null
            ? (details) => widget.onContextMenu!(details.globalPosition)
            : null,
        child: Container(
          height: 58,
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: widget.color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: _buildTopicIcon(solidSelected),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: titleColor,
                              fontSize: 13.8,
                              fontWeight: FontWeight.w500,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (widget.timeText.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 6),
                          Text(
                            widget.timeText,
                            style: TextStyle(
                              color: subColor,
                              fontSize: 11.2,
                              fontFamily: widget.fontFamily,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            widget.preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: subColor,
                              fontSize: 12.6,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (widget.isPinned && widget.unreadCount <= 0)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: SolarIcon(
                              'list_pin',
                              size: 13,
                              color: subColor,
                            ),
                          ),
                        if (widget.unreadCount > 0)
                          Container(
                            margin: const EdgeInsets.only(left: 6),
                            height: 19,
                            constraints: const BoxConstraints(minWidth: 19),
                            padding: const EdgeInsets.symmetric(horizontal: 5.5),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: widget.isMuted
                                  ? p.mutedBadge
                                  : (solidSelected
                                      ? Colors.white
                                      : p.unreadBadge),
                              borderRadius: BorderRadius.circular(9.5),
                            ),
                            child: Text(
                              widget.unreadCount > 9999 &&
                                      !widget.config.disableNumberRounding
                                  ? '${(widget.unreadCount / 1000).toStringAsFixed(1)}K'
                                  : '${widget.unreadCount}',
                              style: TextStyle(
                                color: solidSelected
                                    ? p.accent
                                    : Colors.white,
                                fontSize: 11.0,
                                fontWeight: FontWeight.w500,
                                fontFamily: widget.fontFamily,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_hovered && widget.onContextMenu != null) ...<Widget>[
                const SizedBox(width: 4),
                _TopicMoreButton(
                  color: subColor,
                  hoverBg: solidSelected
                      ? Colors.white.withValues(alpha: 0.16)
                      : p.hoverRow,
                  onOpenMenu: widget.onContextMenu!,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TopicMoreButton extends StatefulWidget {
  const _TopicMoreButton({
    required this.color,
    required this.hoverBg,
    required this.onOpenMenu,
  });

  final Color color;
  final Color hoverBg;
  final ValueChanged<Offset> onOpenMenu;

  @override
  State<_TopicMoreButton> createState() => _TopicMoreButtonState();
}

class _TopicMoreButtonState extends State<_TopicMoreButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Topic options',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) => widget.onOpenMenu(details.globalPosition),
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: _hovered ? widget.hoverBg : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: SolarIcon('more', size: 15, color: widget.color),
          ),
        ),
      ),
    );
  }
}

class _TopicMenuItem extends StatefulWidget {
  const _TopicMenuItem({
    required this.palette,
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final String icon;
  final String label;
  final bool danger;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_TopicMenuItem> createState() => _TopicMenuItemState();
}

class _TopicMenuItemState extends State<_TopicMenuItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = widget.danger ? p.danger : p.textPrimary;
    final iconColor = widget.danger ? p.danger : p.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Row(
            children: <Widget>[
              SolarIcon(widget.icon, size: 16, color: iconColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 13.4,
                    fontWeight: FontWeight.w400,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateTopicDialog extends StatefulWidget {
  const _CreateTopicDialog({
    required this.palette,
    required this.config,
  });

  final ExteraPalette palette;
  final ExteraConfig config;

  @override
  State<_CreateTopicDialog> createState() => _CreateTopicDialogState();
}

class _CreateTopicDialogState extends State<_CreateTopicDialog> {
  final TextEditingController _titleCtrl = TextEditingController();
  int _selectedColorId = _kTopicColorIds.first;

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _titleCtrl.text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    Navigator.of(context).pop((title: trimmed, colorId: _selectedColorId));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final canSubmit = _titleCtrl.text.trim().isNotEmpty;

    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'New Topic',
      fontFamily: fontFamily,
      width: 400,
      maxHeight: 340,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _titleCtrl,
              palette: p,
              fontFamily: fontFamily,
              labelText: 'Topic Name',
              hintText: 'Enter topic title',
              autofocus: true,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            Text(
              'Icon Color',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: _kTopicColorIds.map((colorId) {
                final color = _topicColorFor(colorId);
                final selected = _selectedColorId == colorId;
                return MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedColorId = colorId),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 38,
                      height: 38,
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected ? p.accent : Colors.transparent,
                          width: 2.0,
                        ),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                        child: selected
                            ? const Center(
                                child: SolarIcon(
                                  'check',
                                  size: 16,
                                  color: Color(0xFF0E1621),
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                );
              }).toList(growable: false),
            ),
            const SizedBox(height: 20),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Create',
                    onTap: canSubmit ? _submit : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
