part of '../premium_stars_pages.dart';

class _StarsOptionTile extends StatefulWidget {
  const _StarsOptionTile({
    required this.palette,
    required this.stars,
    required this.price,
    required this.extended,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final int stars;
  final String price;
  final bool extended;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_StarsOptionTile> createState() => _StarsOptionTileState();
}

class _StarsOptionTileState extends State<_StarsOptionTile> {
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
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : p.settingsCard,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const SolarIcon('star', size: 17, color: _kStarsGold),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${_formatGroupedInt(widget.stars)} Stars',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.price,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 13.0,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  ),
                  if (widget.extended)
                    _BadgePill(
                      label: 'Popular',
                      bg: _kStarsGold.withValues(alpha: 0.16),
                      fg: _kStarsGold,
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

class _PeerPickRow extends StatefulWidget {
  const _PeerPickRow({
    required this.store,
    required this.palette,
    required this.peer,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final DialogItem peer;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_PeerPickRow> createState() => _PeerPickRowState();
}

class _PeerPickRowState extends State<_PeerPickRow> {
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
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 38,
                colorIndex: widget.peer.colorIndex,
                initials: widget.peer.initials,
                avatarCorners: widget.store.config.avatarCorners,
                store: widget.store,
                peerId: widget.peer.peerId,
                hasAvatar: widget.peer.hasAvatar,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.peer.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              SolarIcon('chevron_right', size: 16, color: p.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallIconPillButton extends StatelessWidget {
  const _SmallIconPillButton({
    required this.palette,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: palette.isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: SolarIcon(
              icon,
              size: 14,
              color: enabled
                  ? palette.iconPrimary
                  : palette.textMuted.withValues(alpha: 0.4),
            ),
          ),
        ),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    required this.label,
    required this.bg,
    required this.fg,
    this.fontFamily,
  });

  final String label;
  final Color bg;
  final Color fg;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11.0,
          fontWeight: FontWeight.w500,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
      ),
    );
  }
}

class _InteractiveCardRow extends StatefulWidget {
  const _InteractiveCardRow({
    required this.palette,
    required this.child,
    required this.padding,
    this.onTap,
  });

  final ExteraPalette palette;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  State<_InteractiveCardRow> createState() => _InteractiveCardRowState();
}

class _InteractiveCardRowState extends State<_InteractiveCardRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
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
          color: _hovered ? widget.palette.hoverRow : Colors.transparent,
          padding: widget.padding,
          child: widget.child,
        ),
      ),
    );
  }
}
