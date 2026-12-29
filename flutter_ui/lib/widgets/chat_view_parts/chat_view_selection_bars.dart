part of '../chat_view.dart';

class _SelectableMessageWrapper extends StatefulWidget {
  const _SelectableMessageWrapper({
    required this.palette,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final ExteraPalette palette;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_SelectableMessageWrapper> createState() =>
      _SelectableMessageWrapperState();
}

class _SelectableMessageWrapperState extends State<_SelectableMessageWrapper> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.accentSoft
                : (_hovered
                    ? p.hoverRow.withValues(alpha: 0.5)
                    : Colors.transparent),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: widget.selected ? p.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.selected
                        ? p.accent
                        : p.textSecondary.withValues(alpha: 0.55),
                    width: 1.6,
                  ),
                ),
                alignment: Alignment.center,
                child: widget.selected
                    ? const SolarIcon(
                        'check',
                        size: 13,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IgnorePointer(
                  child: widget.child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionActionBar extends StatelessWidget {
  const _SelectionActionBar({
    required this.palette,
    required this.config,
    required this.selectedCount,
    required this.floating,
    required this.onCopy,
    this.onSaveMedia,
    required this.onForward,
    required this.onDelete,
    required this.onCancel,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final int selectedCount;
  final bool floating;
  final VoidCallback onCopy;
  final VoidCallback? onSaveMedia;
  final VoidCallback onForward;
  final ValueChanged<BuildContext> onDelete;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final enabled = selectedCount > 0;
    final label = selectedCount == 0
        ? 'Select messages'
        : '$selectedCount selected';

    final row = Row(
      children: <Widget>[
        _HeaderIconButton(
          tooltip: 'Cancel selection',
          icon: 'close',
          active: false,
          round: true,
          palette: p,
          onTap: onCancel,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
        if (onSaveMedia != null) ...<Widget>[
          _SelectionBarButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'download',
            label: 'Save Media',
            enabled: enabled,
            onTap: onSaveMedia!,
          ),
          const SizedBox(width: 6),
        ],
        _SelectionBarButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'copy',
          label: 'Copy',
          enabled: enabled,
          onTap: onCopy,
        ),
        const SizedBox(width: 6),
        _SelectionBarButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'forward',
          label: 'Forward',
          enabled: enabled,
          accent: true,
          onTap: onForward,
        ),
        const SizedBox(width: 6),
        Builder(
          builder: (btnCtx) => _SelectionBarButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'delete',
            label: 'Delete',
            enabled: enabled,
            danger: true,
            onTap: () => onDelete(btnCtx),
          ),
        ),
      ],
    );

    if (!floating) {
      return SelectionContainer.disabled(
        child: Container(
          height: ExteraTokens.classicComposerHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: p.composerBg,
            border: config.dividerStyle == DividerStyle.line
                ? Border(top: BorderSide(color: p.divider, width: 1.0))
                : null,
          ),
          child: row,
        ),
      );
    }

    return SelectionContainer.disabled(
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: <Widget>[
          GlassProgressiveFade(
            palette: p,
            height: 86.0,
            isBottom: true,
            surfaceStyle: config.glassSurfaceStyle,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
            child: GlassSurface(
              palette: p,
              baseColor: p.composerBg,
              surfaceStyle: config.glassSurfaceStyle,
              outlineStyle: config.glassOutlineStyle,
              borderRadius: BorderRadius.circular(24),
              height: ExteraTokens.floatingComposerHeight,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              skipBackdropBlur: false,
              child: row,
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectionBarButton extends StatefulWidget {
  const _SelectionBarButton({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
    this.accent = false,
    this.danger = false,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final bool accent;
  final bool danger;

  @override
  State<_SelectionBarButton> createState() => _SelectionBarButtonState();
}

class _SelectionBarButtonState extends State<_SelectionBarButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final baseFg = widget.danger
        ? p.danger
        : (widget.accent ? p.accent : p.textPrimary);
    final fg = widget.enabled ? baseFg : p.textMuted.withValues(alpha: 0.45);
    final bg = !widget.enabled
        ? Colors.transparent
        : (widget.danger
            ? (_hovered
                ? p.danger.withValues(alpha: 0.18)
                : p.danger.withValues(alpha: 0.10))
            : (widget.accent
                ? (_hovered
                    ? p.accent.withValues(alpha: 0.22)
                    : p.accentSoft)
                : (_hovered ? p.hoverRow : p.searchBg.withValues(alpha: 0.55))));

    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 16, color: fg),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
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

class _DoubleClickRowWrapper extends StatefulWidget {
  const _DoubleClickRowWrapper({
    required this.onDoubleTap,
    required this.child,
  });

  final VoidCallback onDoubleTap;
  final Widget child;

  @override
  State<_DoubleClickRowWrapper> createState() => _DoubleClickRowWrapperState();
}

class _DoubleClickRowWrapperState extends State<_DoubleClickRowWrapper> {
  DateTime? _lastTapAt;
  Offset? _lastTapPos;

  bool _hitsInteractiveOrText(PointerDownEvent event) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, event.position, event.viewId);
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderParagraph || target is RenderEditable) {
        return true;
      }
      if (target is RenderMouseRegion &&
          target.cursor == SystemMouseCursors.click) {
        return true;
      }
    }
    return false;
  }

  void _onPointerDown(PointerDownEvent event) {
    final isMouse = event.kind == PointerDeviceKind.mouse;
    if (isMouse && (event.buttons & kPrimaryMouseButton) == 0) {
      return;
    }
    if (_hitsInteractiveOrText(event)) {
      _lastTapAt = null;
      _lastTapPos = null;
      return;
    }
    final now = DateTime.now();
    final prevAt = _lastTapAt;
    final prevPos = _lastTapPos;
    if (prevAt != null &&
        prevPos != null &&
        now.difference(prevAt) <= const Duration(milliseconds: 340) &&
        (event.position - prevPos).distance <= 18.0) {
      _lastTapAt = null;
      _lastTapPos = null;
      widget.onDoubleTap();
      return;
    }
    _lastTapAt = now;
    _lastTapPos = event.position;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      child: widget.child,
    );
  }
}

class _ChannelBottomBar extends StatefulWidget {
  const _ChannelBottomBar({
    required this.palette,
    required this.config,
    required this.isMuted,
    required this.linkedChatId,
    required this.floating,
    required this.onToggleMute,
    required this.onDiscuss,
    required this.onSendGift,
    required this.onSearch,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final bool isMuted;
  final int linkedChatId;
  final bool floating;
  final VoidCallback onToggleMute;
  final VoidCallback? onDiscuss;
  final VoidCallback onSendGift;
  final VoidCallback onSearch;

  @override
  State<_ChannelBottomBar> createState() => _ChannelBottomBarState();
}

class _ChannelBottomBarState extends State<_ChannelBottomBar> {
  String? _hoveredId;

  Widget _buildIconBtn({
    required String id,
    required String icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    final p = widget.palette;
    final hovered = _hoveredId == id;
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hoveredId = id),
        onExit: (_) {
          if (_hoveredId == id) {
            setState(() => _hoveredId = null);
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: hovered ? p.hoverRow : Colors.transparent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              icon,
              size: 19,
              color: hovered ? p.textPrimary : p.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionBtn({
    required String id,
    required String icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    required String fontFamily,
  }) {
    final hovered = _hoveredId == id;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredId = id),
      onExit: (_) {
        if (_hoveredId == id) {
          setState(() => _hoveredId = null);
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: hovered ? color.withValues(alpha: 0.13) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final c = widget.config;
    final fontFamily = ExteraTypography.fontFamily(c.fontMode);
    final muteLabel = widget.isMuted ? 'Unmute' : 'Mute';
    final muteIcon = widget.isMuted ? 'unmute' : 'mute';

    final bar = GlassSurface(
      palette: p,
      baseColor: p.composerBg,
      surfaceStyle: c.glassSurfaceStyle,
      outlineStyle: c.glassOutlineStyle,
      borderRadius: BorderRadius.circular(widget.floating ? 24 : 0),
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      skipBackdropBlur: false,
      child: Row(
        children: <Widget>[
          _buildIconBtn(
            id: 'gift',
            icon: 'gift',
            tooltip: 'Send a Gift',
            onTap: widget.onSendGift,
          ),
          Expanded(
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _buildActionBtn(
                    id: 'mute',
                    icon: muteIcon,
                    label: muteLabel,
                    color: p.accent,
                    fontFamily: fontFamily,
                    onTap: widget.onToggleMute,
                  ),
                  if (widget.linkedChatId != 0 &&
                      widget.onDiscuss != null) ...<Widget>[
                    const SizedBox(width: 6),
                    _buildActionBtn(
                      id: 'discuss',
                      icon: 'chat_bubble',
                      label: 'Discuss',
                      color: p.textPrimary,
                      fontFamily: fontFamily,
                      onTap: widget.onDiscuss!,
                    ),
                  ],
                ],
              ),
            ),
          ),
          _buildIconBtn(
            id: 'search',
            icon: 'search',
            tooltip: 'Search messages',
            onTap: widget.onSearch,
          ),
        ],
      ),
    );

    if (!widget.floating) {
      return SelectionContainer.disabled(child: bar);
    }
    return SelectionContainer.disabled(
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: <Widget>[
          GlassProgressiveFade(
            palette: widget.palette,
            height: 86.0,
            isBottom: true,
            surfaceStyle: widget.config.glassSurfaceStyle,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
            child: bar,
          ),
        ],
      ),
    );
  }
}

class _JoinPeerBottomBar extends StatefulWidget {
  const _JoinPeerBottomBar({
    required this.palette,
    required this.config,
    required this.isChannel,
    required this.floating,
    required this.onJoin,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final bool isChannel;
  final bool floating;
  final VoidCallback onJoin;

  @override
  State<_JoinPeerBottomBar> createState() => _JoinPeerBottomBarState();
}

class _JoinPeerBottomBarState extends State<_JoinPeerBottomBar> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final c = widget.config;
    final fontFamily = ExteraTypography.fontFamily(c.fontMode);
    final label = widget.isChannel ? 'Join Channel' : 'Join Group';

    final pill = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onJoin,
        child: GlassSurface(
          palette: p,
          baseColor: p.composerBg,
          surfaceStyle: c.glassSurfaceStyle,
          outlineStyle: c.glassOutlineStyle,
          borderRadius: BorderRadius.circular(widget.floating ? 24 : 0),
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: _hovered
                    ? p.accent.withValues(alpha: 0.14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                label.toUpperCase(),
                style: TextStyle(
                  color: p.accent,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (!widget.floating) {
      return SelectionContainer.disabled(child: pill);
    }
    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
        child: pill,
      ),
    );
  }
}
