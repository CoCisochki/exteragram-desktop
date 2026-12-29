part of '../peer_info_panel.dart';

class _SlidingMediaTabBar extends StatefulWidget {
  const _SlidingMediaTabBar({
    required this.palette,
    required this.tabs,
    required this.activeTab,
    required this.transitionMode,
    required this.fontFamily,
    required this.onSelectTab,
    this.store,
    this.giftThumbDocIds = const <int>[],
  });

  final ExteraPalette palette;
  final List<({ _SharedMediaTab tab, String label, String icon, String emptyTitle })> tabs;
  final _SharedMediaTab activeTab;
  final TransitionMode transitionMode;
  final String fontFamily;
  final ValueChanged<_SharedMediaTab> onSelectTab;
  final ChatStore? store;
  final List<int> giftThumbDocIds;

  @override
  State<_SlidingMediaTabBar> createState() => _SlidingMediaTabBarState();
}

class _SlidingMediaTabBarState extends State<_SlidingMediaTabBar> {
  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _rowKey = GlobalKey();
  final Map<_SharedMediaTab, GlobalKey> _tabKeys =
      <_SharedMediaTab, GlobalKey>{};
  double _pillLeft = 0.0;
  double _pillWidth = 0.0;
  bool _fadeLeft = false;
  bool _fadeRight = false;

  GlobalKey _keyFor(_SharedMediaTab tab) =>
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
  void didUpdateWidget(covariant _SlidingMediaTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTab != widget.activeTab ||
        oldWidget.tabs.length != widget.tabs.length ||
        oldWidget.fontFamily != widget.fontFamily ||
        oldWidget.giftThumbDocIds.length != widget.giftThumbDocIds.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncPill();
        _ensureSelectedVisible();
        _syncFade();
      });
    }
  }

  void _syncFade() {
    if (!mounted || !_scrollCtrl.hasClients) {
      return;
    }
    final pos = _scrollCtrl.position;
    final nextLeft = pos.pixels > 4.0;
    final nextRight = pos.pixels < (pos.maxScrollExtent - 4.0);
    if (nextLeft != _fadeLeft || nextRight != _fadeRight) {
      setState(() {
        _fadeLeft = nextLeft;
        _fadeRight = nextRight;
      });
    }
  }

  void _ensureSelectedVisible() {
    if (!_scrollCtrl.hasClients) {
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
    final pos = _scrollCtrl.position;
    final dx = tabBox.localToGlobal(Offset.zero, ancestor: rowBox).dx;
    final target = (dx + tabBox.size.width * 0.5 - pos.viewportDimension * 0.5)
        .clamp(0.0, pos.maxScrollExtent);
    if ((target - pos.pixels).abs() < 0.5) {
      return;
    }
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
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
                if (i > 0) const SizedBox(width: 2),
                _MediaTabPill(
                  key: _keyFor(widget.tabs[i].tab),
                  palette: p,
                  label: widget.tabs[i].label,
                  selected: widget.tabs[i].tab == widget.activeTab,
                  hasSlidingPill: _pillWidth > 0.0,
                  transitionMode: widget.transitionMode,
                  fontFamily: widget.fontFamily,
                  store: widget.tabs[i].tab == _SharedMediaTab.gifts
                      ? widget.store
                      : null,
                  giftThumbDocIds: widget.tabs[i].tab == _SharedMediaTab.gifts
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

class _MediaTabPill extends StatefulWidget {
  const _MediaTabPill({
    super.key,
    required this.palette,
    required this.label,
    required this.selected,
    this.hasSlidingPill = false,
    required this.transitionMode,
    required this.fontFamily,
    required this.onTap,
    this.store,
    this.giftThumbDocIds = const <int>[],
  });

  final ExteraPalette palette;
  final String label;
  final bool selected;
  final bool hasSlidingPill;
  final TransitionMode transitionMode;
  final String fontFamily;
  final VoidCallback onTap;
  final ChatStore? store;
  final List<int> giftThumbDocIds;

  @override
  State<_MediaTabPill> createState() => _MediaTabPillState();
}

class _MediaTabPillState extends State<_MediaTabPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final selected = widget.selected;
    final bgColor = selected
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
            const Duration(milliseconds: 180),
          ),
          curve: ExteraSprings.snappy,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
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
                  color: selected
                      ? p.accent
                      : (_hovered ? p.textPrimary : p.textSecondary),
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (showGiftThumbs) ...<Widget>[
                const SizedBox(width: 4),
                SizedBox(
                  width: 14.0 + (widget.giftThumbDocIds.length - 1) * 9.0,
                  height: 14.0,
                  child: Stack(
                    children: <Widget>[
                      for (var i = 0; i < widget.giftThumbDocIds.length; i++)
                        Positioned(
                          left: i * 9.0,
                          top: 0,
                          child: TelegramGiftStickerThumb(
                            store: widget.store!,
                            docId: widget.giftThumbDocIds[i],
                            size: 14,
                            animate: false,
                            streamKey:
                                'panel_tab_gift:${widget.giftThumbDocIds[i]}:$i',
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

class _PanelMemberRow extends StatefulWidget {
  const _PanelMemberRow({
    required this.store,
    required this.palette,
    required this.member,
    required this.avatarCorners,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ChatParticipantItem member;
  final double avatarCorners;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_PanelMemberRow> createState() => _PanelMemberRowState();
}

class _PanelMemberRowState extends State<_PanelMemberRow> {
  bool _hovered = false;

  String? _badgeLabel(ChatParticipantItem m) {
    if (m.role == 'creator') {
      return m.rank.isNotEmpty ? m.rank : 'Owner';
    }
    if (m.role == 'admin') {
      return m.rank.isNotEmpty ? m.rank : 'Admin';
    }
    if (m.rank.isNotEmpty) {
      return m.rank;
    }
    return null;
  }

  Color _badgeColor(ChatParticipantItem m, ExteraPalette p) {
    if (m.role == 'creator') {
      return const Color(0xFF8E6CEF);
    }
    if (m.role == 'admin') {
      return const Color(0xFF2A82F0);
    }
    return p.accent;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.member;
    final displayName = m.name.trim().isNotEmpty ? m.name.trim() : 'User';
    final badge = _badgeLabel(m);
    final fallbackSub = m.username.isNotEmpty
        ? '@${m.username}'
        : (m.role == 'creator'
            ? 'Owner'
            : (m.role == 'admin' ? 'Admin' : 'Member'));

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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 38,
                colorIndex: m.colorIndex,
                initials: m.initials,
                store: widget.store,
                peerId: m.peerId,
                hasAvatar: m.hasAvatar,
                avatarCorners: widget.avatarCorners,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          displayName,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.4,
                            fontWeight: FontWeight.w500,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    ValueListenableBuilder<({bool isOnline, String onlineText})>(
                      valueListenable: widget.store.onlineNotifier(m.peerId),
                      builder: (context, _, __) {
                        final isOnline = widget.store.isPeerOnline(m.peerId);
                        final onlineText = widget.store.onlineTextFor(m.peerId);
                        final subtitle = onlineText.isNotEmpty
                            ? onlineText
                            : (isOnline ? 'online' : fallbackSub);
                        final onlineVisual =
                            isOnline || subtitle == 'online';
                        return Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color:
                                onlineVisual ? p.onlineDot : p.textSecondary,
                            fontSize: 11.6,
                            fontWeight: onlineVisual
                                ? FontWeight.w500
                                : FontWeight.w400,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              if (badge != null) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _badgeColor(m, p).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _badgeColor(m, p),
                      fontSize: 10.6,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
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
