part of '../profile_modal.dart';

class _ProfileActionPill extends StatefulWidget {
  const _ProfileActionPill({
    super.key,
    required this.palette,
    required this.transitionMode,
    required this.icon,
    required this.label,
    required this.active,
    required this.fontFamily,
    required this.onTap,
    this.overHero = false,
  });

  final ExteraPalette palette;
  final TransitionMode transitionMode;
  final String icon;
  final String label;
  final bool active;
  final String fontFamily;
  final VoidCallback onTap;
  final bool overHero;

  @override
  State<_ProfileActionPill> createState() => _ProfileActionPillState();
}

class _ProfileActionPillState extends State<_ProfileActionPill> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final curve = widget.transitionMode == TransitionMode.spring
        ? ExteraSprings.snappy
        : Curves.easeOut;
    final duration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 200),
    );
    final Color bg;
    final Color fg;
    final Color labelColor;
    if (widget.overHero) {
      bg = widget.active
          ? Colors.white.withValues(alpha: 0.28)
          : (_hovered
              ? Colors.white.withValues(alpha: 0.22)
              : Colors.black.withValues(alpha: 0.20));
      fg = Colors.white;
      labelColor = Colors.white;
    } else {
      bg = widget.active
          ? p.accentSoft
          : (_hovered
              ? Color.lerp(p.settingsCard, p.accent, p.isDark ? 0.14 : 0.08)!
              : p.settingsCard);
      fg = widget.active ? p.accent : p.iconPrimary;
      labelColor = widget.active ? p.accent : p.textPrimary;
    }
    final radius = _pressed ? 12.0 : 26.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: ExteraSpringTap(
          pressScale: 0.94,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: duration,
            curve: curve,
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(radius),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                SolarIcon(widget.icon, size: 18, color: fg),
                const SizedBox(height: 4),
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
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

class _ProfileClassicTile extends StatefulWidget {
  const _ProfileClassicTile({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.fontFamily,
    required this.onTap,
  });

  final String icon;
  final String label;
  final bool active;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_ProfileClassicTile> createState() => _ProfileClassicTileState();
}

class _ProfileClassicTileState extends State<_ProfileClassicTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.active
        ? Colors.white.withValues(alpha: 0.24)
        : (_hovered
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.transparent);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.96,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          height: 52,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SolarIcon(widget.icon, size: 18, color: Colors.white),
              const SizedBox(height: 4),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11.0,
                  fontWeight: FontWeight.w500,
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

class _ProfileTabBarHeaderDelegate extends SliverPersistentHeaderDelegate {
  _ProfileTabBarHeaderDelegate({
    required this.height,
    required this.backgroundColor,
    required this.dividerColor,
    required this.child,
  });

  final double height;
  final Color backgroundColor;
  final Color dividerColor;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      height: height,
      color: backgroundColor,
      alignment: Alignment.center,
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _ProfileTabBarHeaderDelegate oldDelegate) {
    return oldDelegate.height != height ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.dividerColor != dividerColor ||
        oldDelegate.child != child;
  }
}

class _SlidingProfileTabBar extends StatefulWidget {
  const _SlidingProfileTabBar({
    required this.tabs,
    required this.activeTab,
    required this.palette,
    required this.fontFamily,
    required this.onSelectTab,
    this.store,
    this.giftThumbDocIds = const <int>[],
  });

  final List<({ _ProfileTab tab, String label })> tabs;
  final _ProfileTab activeTab;
  final ExteraPalette palette;
  final String fontFamily;
  final ValueChanged<_ProfileTab> onSelectTab;
  final ChatStore? store;
  final List<int> giftThumbDocIds;

  @override
  State<_SlidingProfileTabBar> createState() => _SlidingProfileTabBarState();
}

class _SlidingProfileTabBarState extends State<_SlidingProfileTabBar> {
  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _rowKey = GlobalKey();
  final Map<_ProfileTab, GlobalKey> _tabKeys = <_ProfileTab, GlobalKey>{};
  double _pillLeft = 0.0;
  double _pillWidth = 0.0;
  bool _fadeLeft = false;
  bool _fadeRight = false;

  GlobalKey _keyFor(_ProfileTab tab) =>
      _tabKeys.putIfAbsent(tab, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_syncFade);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncPill();
      _syncFade();
    });
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_syncFade);
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _SlidingProfileTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTab != widget.activeTab ||
        oldWidget.tabs.length != widget.tabs.length ||
        oldWidget.fontFamily != widget.fontFamily ||
        oldWidget.giftThumbDocIds.length != widget.giftThumbDocIds.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncPill();
        if (_scrollCtrl.hasClients) {
          final rowCtx = _rowKey.currentContext;
          final tabCtx = _keyFor(widget.activeTab).currentContext;
          if (rowCtx != null && tabCtx != null) {
            final rowBox = rowCtx.findRenderObject() as RenderBox?;
            final tabBox = tabCtx.findRenderObject() as RenderBox?;
            if (rowBox != null &&
                tabBox != null &&
                rowBox.hasSize &&
                tabBox.hasSize) {
              final pos = _scrollCtrl.position;
              final dx = tabBox.localToGlobal(Offset.zero, ancestor: rowBox).dx;
              final target = (dx +
                      tabBox.size.width * 0.5 -
                      pos.viewportDimension * 0.5)
                  .clamp(0.0, pos.maxScrollExtent);
              if ((target - pos.pixels).abs() >= 0.5) {
                final dur = ExteraMotion.duration(
                  context,
                  const Duration(milliseconds: 220),
                );
                if (dur == Duration.zero) {
                  _scrollCtrl.jumpTo(target);
                } else {
                  _scrollCtrl.animateTo(
                    target,
                    duration: dur,
                    curve: Curves.easeOutCubic,
                  );
                }
              }
            }
          }
        }
        _syncFade();
      });
    }
  }

  void _syncFade() {
    if (!mounted || !_scrollCtrl.hasClients) {
      return;
    }
    final pos = _scrollCtrl.position;
    final nextLeft = pos.pixels > 2.0;
    final nextRight = pos.pixels < (pos.maxScrollExtent - 2.0);
    if (nextLeft != _fadeLeft || nextRight != _fadeRight) {
      setState(() {
        _fadeLeft = nextLeft;
        _fadeRight = nextRight;
      });
    }
  }

  void _syncPill() {
    if (!mounted) {
      return;
    }
    final rowCtx = _rowKey.currentContext;
    final tabCtx = _keyFor(widget.activeTab).currentContext;
    if (rowCtx == null || tabCtx == null) {
      return;
    }
    final rowBox = rowCtx.findRenderObject() as RenderBox?;
    final tabBox = tabCtx.findRenderObject() as RenderBox?;
    if (rowBox == null || tabBox == null || !rowBox.hasSize || !tabBox.hasSize) {
      return;
    }
    final dx = tabBox.localToGlobal(Offset.zero, ancestor: rowBox).dx;
    final w = tabBox.size.width;
    if ((dx - _pillLeft).abs() > 0.25 || (w - _pillWidth).abs() > 0.25) {
      setState(() {
        _pillLeft = dx;
        _pillWidth = w;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final scrollChild = SingleChildScrollView(
      controller: _scrollCtrl,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Stack(
        children: <Widget>[
          if (_pillWidth > 0.0)
            AnimatedPositioned(
              duration: ExteraMotion.duration(
                context,
                const Duration(milliseconds: 240),
              ),
              curve: ExteraSprings.snappy,
              left: _pillLeft,
              top: 0,
              bottom: 0,
              width: _pillWidth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          Row(
            key: _rowKey,
            children: <Widget>[
              for (var i = 0; i < widget.tabs.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 4),
                _TabPill(
                  key: _keyFor(widget.tabs[i].tab),
                  label: widget.tabs[i].label,
                  selected: widget.activeTab == widget.tabs[i].tab,
                  hasSlidingPill: _pillWidth > 0.0,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  store: widget.tabs[i].tab == _ProfileTab.gifts
                      ? widget.store
                      : null,
                  giftThumbDocIds: widget.tabs[i].tab == _ProfileTab.gifts
                      ? widget.giftThumbDocIds
                      : const <int>[],
                  onTap: () => widget.onSelectTab(widget.tabs[i].tab),
                ),
              ],
            ],
          ),
        ],
      ),
    );
    if (!_fadeLeft && !_fadeRight) {
      return scrollChild;
    }
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: <Color>[
          _fadeLeft ? Colors.transparent : Colors.white,
          Colors.white,
          Colors.white,
          _fadeRight ? Colors.transparent : Colors.white,
        ],
        stops: const <double>[0.0, 0.08, 0.92, 1.0],
      ).createShader(bounds),
      child: scrollChild,
    );
  }
}

class _TabPill extends StatefulWidget {
  const _TabPill({
    super.key,
    required this.label,
    required this.selected,
    this.hasSlidingPill = false,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
    this.store,
    this.giftThumbDocIds = const <int>[],
  });

  final String label;
  final bool selected;
  final bool hasSlidingPill;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;
  final ChatStore? store;
  final List<int> giftThumbDocIds;

  @override
  State<_TabPill> createState() => _TabPillState();
}

class _TabPillState extends State<_TabPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bgColor = widget.selected
        ? (widget.hasSlidingPill ? Colors.transparent : p.accentSoft)
        : (_hovered ? p.hoverRow : Colors.transparent);
    final showGiftThumbs =
        widget.store != null && widget.giftThumbDocIds.isNotEmpty;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.96,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 160),
          ),
          curve: ExteraSprings.snappy,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                widget.label,
                style: TextStyle(
                  color: widget.selected ? p.accent : p.textSecondary,
                  fontSize: 12.5,
                  fontWeight:
                      widget.selected ? FontWeight.w600 : FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (showGiftThumbs) ...<Widget>[
                const SizedBox(width: 5),
                SizedBox(
                  width: 16.0 + (widget.giftThumbDocIds.length - 1) * 13.0,
                  height: 16.0,
                  child: Stack(
                    children: <Widget>[
                      for (var i = 0; i < widget.giftThumbDocIds.length; i++)
                        Positioned(
                          left: i * 13.0,
                          top: 0,
                          child: TelegramGiftStickerThumb(
                            store: widget.store!,
                            docId: widget.giftThumbDocIds[i],
                            size: 16,
                            animate: false,
                            streamKey:
                                'tab_gift:${widget.giftThumbDocIds[i]}:$i',
                            fallbackColor: p.accent,
                          ),
                        ),
                    ],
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

class _TopBarIconButton extends StatefulWidget {
  const _TopBarIconButton({
    required this.icon,
    required this.tooltip,
    required this.iconColor,
    required this.hoverColor,
    required this.onTap,
    this.baseColor = Colors.transparent,
    this.size = 34.0,
  });

  final String icon;
  final String tooltip;
  final Color iconColor;
  final Color hoverColor;
  final VoidCallback onTap;
  final Color baseColor;
  final double size;

  @override
  State<_TopBarIconButton> createState() => _TopBarIconButtonState();
}

class _TopBarIconButtonState extends State<_TopBarIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Tooltip(
          message: widget.tooltip,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: _hovered ? widget.hoverColor : widget.baseColor,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(widget.icon, size: 18, color: widget.iconColor),
          ),
        ),
      ),
    );
  }
}

class _IconActionBtn extends StatelessWidget {
  const _IconActionBtn({
    required this.tooltip,
    required this.palette,
    required this.icon,
    required this.onTap,
    this.iconColor,
  });

  final String tooltip;
  final ExteraPalette palette;
  final String icon;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: SolarIcon(
              icon,
              size: 16,
              color: iconColor ?? palette.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _CopiedBadge extends StatelessWidget {
  const _CopiedBadge({
    required this.palette,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: palette.accentSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolarIcon('check', size: 13, color: palette.accent),
          const SizedBox(width: 4),
          Text(
            'Copied',
            style: TextStyle(
              color: palette.accent,
              fontSize: 11.2,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileMergedEditMorePill extends StatefulWidget {
  const ProfileMergedEditMorePill({
    super.key,
    required this.iconColor,
    required this.hoverColor,
    required this.baseColor,
    required this.onTapEdit,
    required this.onTapMore,
    this.moreKey,
    this.height = 40.0,
  });

  final Color iconColor;
  final Color hoverColor;
  final Color baseColor;
  final VoidCallback onTapEdit;
  final VoidCallback onTapMore;
  final Key? moreKey;
  final double height;

  @override
  State<ProfileMergedEditMorePill> createState() =>
      _ProfileMergedEditMorePillState();
}

class _ProfileMergedEditMorePillState extends State<ProfileMergedEditMorePill> {
  bool _hoverEdit = false;
  bool _hoverMore = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: widget.baseColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: widget.iconColor.withValues(alpha: 0.14),
          width: 0.75,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hoverEdit = true),
            onExit: (_) => setState(() => _hoverEdit = false),
            child: Tooltip(
              message: 'Edit',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTapEdit,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: widget.height,
                  height: widget.height,
                  color: _hoverEdit ? widget.hoverColor : Colors.transparent,
                  alignment: Alignment.center,
                  child: SolarIcon(
                    'edit',
                    size: 17,
                    color: widget.iconColor,
                  ),
                ),
              ),
            ),
          ),
          Container(
            width: 0.75,
            height: widget.height * 0.44,
            color: widget.iconColor.withValues(alpha: 0.24),
          ),
          MouseRegion(
            key: widget.moreKey,
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hoverMore = true),
            onExit: (_) => setState(() => _hoverMore = false),
            child: Tooltip(
              message: 'More actions',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTapMore,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: widget.height,
                  height: widget.height,
                  color: _hoverMore ? widget.hoverColor : Colors.transparent,
                  alignment: Alignment.center,
                  child: SolarIcon(
                    'more',
                    size: 17,
                    color: widget.iconColor,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
