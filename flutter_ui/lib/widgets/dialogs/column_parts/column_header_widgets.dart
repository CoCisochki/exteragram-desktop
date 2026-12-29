part of '../../dialogs_column.dart';

class _PillStackBar extends StatelessWidget {
  const _PillStackBar({
    required this.palette,
    required this.fontFamily,
    required this.selected,
    required this.onToggle,
  });

  static const List<({String id, String label, String icon})> _items =
      <({String id, String label, String icon})>[
    (id: 'unread', label: 'Unread', icon: 'filter_unread'),
    (id: 'groups', label: 'Groups', icon: 'filter_group'),
    (id: 'channels', label: 'Channels', icon: 'filter_channels'),
  ];

  final ExteraPalette palette;
  final String fontFamily;
  final String? selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return SizedBox(
      height: 36,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Row(
          children: <Widget>[
            for (var i = 0; i < _items.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 6),
              _QuickFilterPill(
                label: _items[i].label,
                icon: _items[i].icon,
                active: selected == _items[i].id,
                palette: p,
                fontFamily: fontFamily,
                onTap: () => onToggle(_items[i].id),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _QuickFilterPill extends StatefulWidget {
  const _QuickFilterPill({
    required this.label,
    required this.icon,
    required this.active,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final String icon;
  final bool active;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_QuickFilterPill> createState() => _QuickFilterPillState();
}

class _QuickFilterPillState extends State<_QuickFilterPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = widget.active
        ? p.onAccent
        : (_hovered ? p.textPrimary : p.textSecondary);
    final bg = widget.active
        ? p.accent
        : (_hovered ? p.hoverRow : p.searchBg);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 13, color: fg),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: TextStyle(
                  color: fg,
                  fontSize: 11.8,
                  fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterArchiveHeader extends StatefulWidget {
  const _FilterArchiveHeader({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.title,
    required this.count,
    required this.disableRounding,
    required this.leadingBack,
    required this.onAction,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String title;
  final int count;
  final bool disableRounding;
  final bool leadingBack;
  final VoidCallback onAction;

  @override
  State<_FilterArchiveHeader> createState() => _FilterArchiveHeaderState();
}

class _FilterArchiveHeaderState extends State<_FilterArchiveHeader> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: p.searchBg.withValues(alpha: p.isDark ? 0.58 : 0.72),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: <Widget>[
            if (widget.leadingBack) ...<Widget>[
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hovered = true),
                onExit: (_) => setState(() => _hovered = false),
                child: Tooltip(
                  message: 'Back to All Chats',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onAction,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: _hovered ? p.hoverRow : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'back',
                        size: 16,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ] else
              const SizedBox(width: 4),
            SolarIcon(widget.icon, size: 15, color: p.accent),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.8,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            if (widget.count > 0) ...<Widget>[
              const SizedBox(width: 6),
              Container(
                height: 18,
                constraints: const BoxConstraints(minWidth: 18),
                padding: const EdgeInsets.symmetric(horizontal: 5.5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.mutedBadge,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  _formatUnreadCount(widget.count, widget.disableRounding),
                  textHeightBehavior: const TextHeightBehavior(
                    applyHeightToFirstAscent: false,
                    applyHeightToLastDescent: false,
                  ),
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
            if (!widget.leadingBack) ...<Widget>[
              const SizedBox(width: 4),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hovered = true),
                onExit: (_) => setState(() => _hovered = false),
                child: Tooltip(
                  message: 'Show All Chats',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onAction,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: _hovered ? p.hoverRow : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'close',
                        size: 13.5,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ArchiveShortcutRow extends StatefulWidget {
  const _ArchiveShortcutRow({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.unreadCount,
    required this.unmutedCount,
    required this.collapsed,
    required this.onToggleCollapse,
    required this.onHideArchive,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final int unreadCount;
  final int unmutedCount;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final VoidCallback onHideArchive;
  final VoidCallback onTap;

  @override
  State<_ArchiveShortcutRow> createState() => _ArchiveShortcutRowState();
}

class _ArchiveShortcutRowState extends State<_ArchiveShortcutRow> {
  bool _hovered = false;

  Future<void> _openArchiveContextMenu(
    BuildContext context,
    Offset globalPos,
  ) async {
    final p = widget.palette;
    final c = widget.config;
    final choice = await showExteraGlassMenu<String>(
      context: context,
      anchorGlobal: globalPos,
      palette: p,
      surfaceStyle: c.glassSurfaceStyle,
      outlineStyle: c.glassOutlineStyle,
      menuStyle: c.messageMenuStyle,
      fontFamily: widget.fontFamily,
      width: 196.0,
      options: <({String value, String label, bool selected, String? icon})>[
        const (
          value: 'open',
          label: 'Open Archive',
          selected: false,
          icon: 'archive',
        ),
        (
          value: 'toggle',
          label: widget.collapsed ? 'Expand Banner' : 'Collapse Banner',
          selected: false,
          icon: widget.collapsed ? 'arrow_down' : 'minimize',
        ),
        const (
          value: 'hide',
          label: 'Move to Main Menu',
          selected: false,
          icon: 'eye_off',
        ),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'open':
        widget.onTap();
        break;
      case 'toggle':
        widget.onToggleCollapse();
        break;
      case 'hide':
        widget.onHideArchive();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final c = widget.config;
    final isSolid = c.selectedRowStyle == SelectedRowStyle.telegramSolid;
    final badgeCount = c.tabCounterMode == TabCounterMode.hidden
        ? 0
        : (c.tabCounterMode == TabCounterMode.unmuted
            ? widget.unmutedCount
            : widget.unreadCount);
    final badgeColor =
        widget.unmutedCount > 0 ? p.unreadBadge : p.mutedBadge;
    final radius = c.avatarCorners.clamp(0.0, 20.0);
    final animDuration = ExteraMotion.duration(
      context,
      ExteraSprings.smoothDuration,
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: (details) {
          final vx = details.primaryVelocity ?? 0.0;
          if (vx.abs() > 140) {
            widget.onToggleCollapse();
          }
        },
        child: ExteraSpringTap(
          pressScale: 0.988,
          onTap: widget.onTap,
          onSecondaryTapUp: (d) =>
              _openArchiveContextMenu(context, d.globalPosition),
          child: AnimatedSize(
            duration: animDuration,
            curve: ExteraSprings.smooth,
            alignment: Alignment.topCenter,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              curve: Curves.easeOut,
              height: widget.collapsed ? 32 : 54,
              margin: isSolid
                  ? EdgeInsets.zero
                  : const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              padding: EdgeInsets.symmetric(horizontal: isSolid ? 14 : 10),
              decoration: BoxDecoration(
                color: _hovered
                    ? p.hoverRow
                    : (widget.collapsed
                        ? p.searchBg.withValues(alpha: p.isDark ? 0.42 : 0.62)
                        : Colors.transparent),
                borderRadius:
                    isSolid ? BorderRadius.zero : BorderRadius.circular(12),
              ),
              child: widget.collapsed
                  ? Row(
                      children: <Widget>[
                        SolarIcon(
                          'archive',
                          size: 14.5,
                          color: p.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Archived Chats',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.2,
                              fontWeight: FontWeight.w500,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (badgeCount > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            height: 17,
                            constraints: const BoxConstraints(minWidth: 17),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 5),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: badgeColor,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              _formatUnreadCount(
                                badgeCount,
                                c.disableNumberRounding,
                              ),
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
                        ],
                        const SizedBox(width: 4),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onToggleCollapse,
                          child: Tooltip(
                            message: 'Expand Archived Chats',
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: SolarIcon(
                                'arrow_down',
                                size: 13,
                                color: p.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: <Widget>[
                        SizedBox(
                          width: ExteraTokens.dialogAvatarSize,
                          child: Center(
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: p.mutedBadge.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(radius),
                              ),
                              alignment: Alignment.center,
                              child: const SolarIcon(
                                'archive',
                                size: 20,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Archived Chats',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w500,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (badgeCount > 0) ...<Widget>[
                          const SizedBox(width: 8),
                          ExteraBouncePop(
                            triggerKey: badgeCount,
                            child: Container(
                              height: 20,
                              constraints: const BoxConstraints(minWidth: 20),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: badgeColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _formatUnreadCount(
                                  badgeCount,
                                  c.disableNumberRounding,
                                ),
                                textHeightBehavior: const TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                ),
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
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
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatefulWidget {
  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.palette,
    required this.onTap,
    this.compact = false,
  });

  final String tooltip;
  final String icon;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final boxSize = widget.compact ? 34.0 : 40.0;
    final iconSize = widget.compact ? 19.0 : 22.0;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            width: boxSize,
            height: boxSize,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(widget.compact ? 10 : 12),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: iconSize,
              color: _hovered ? p.textPrimary : p.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectionStatusPill extends StatelessWidget {
  const _ConnectionStatusPill({
    required this.connectionState,
    required this.palette,
    required this.fontFamily,
  });

  final String connectionState;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final (label, dotColor) = switch (connectionState) {
      'connecting' => ('Connecting', palette.accent),
      'waiting' => ('Waiting', palette.danger),
      'disconnected' => ('Offline', palette.danger),
      _ => (connectionState, palette.textMuted),
    };

    return Tooltip(
      message: label,
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: palette.searchBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
