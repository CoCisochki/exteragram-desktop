part of '../star_gift_shop_modal.dart';

Color _resolveBgColor(int raw) {
  if ((raw & 0xFF000000) == 0) {
    return Color(0xFF000000 | raw);
  }
  return Color(raw);
}

BoxDecoration _uniqueDecoration(
  StarGiftItem gift,
  ExteraPalette p, {
  double radius = 16,
}) {
  if (gift.isUnique &&
      (gift.backdropCenterColor != 0 ||
          gift.backdropEdgeColor != 0 ||
          gift.backdropCenter != 0 ||
          gift.backdropEdge != 0)) {
    final c = _resolveBgColor(gift.backdropCenterColor != 0
        ? gift.backdropCenterColor
        : (gift.backdropCenter != 0
            ? gift.backdropCenter
            : gift.backdropEdge));
    final e = _resolveBgColor(gift.backdropEdgeColor != 0
        ? gift.backdropEdgeColor
        : (gift.backdropEdge != 0
            ? gift.backdropEdge
            : gift.backdropCenter));
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: RadialGradient(
        center: Alignment.center,
        radius: 0.95,
        colors: <Color>[c, e],
      ),
    );
  }
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    color: p.isDark
        ? Colors.white.withValues(alpha: 0.05)
        : Colors.black.withValues(alpha: 0.035),
  );
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({
    required this.palette,
    required this.fontFamily,
    required this.text,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.danger.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          SolarIcon('info', size: 16, color: palette.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: palette.danger,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShopTabBarHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _ShopTabBarHeaderDelegate({
    required this.palette,
    required this.fontFamily,
    required this.activeTab,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final _ShopTab activeTab;
  final ValueChanged<_ShopTab> onChanged;

  static const double _height = 56.0;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final p = palette;
    final pinned = shrinkOffset > 0.5 || overlapsContent;
    final allowChromeBlur =
        PerformanceController.instance.policy.allowChromeBlur;
    final bar = DecoratedBox(
      decoration: BoxDecoration(
        color: pinned
            ? (allowChromeBlur
                ? p.settingsCanvas.withValues(alpha: 0.90)
                : p.settingsCanvas)
            : p.settingsCanvas,
        border: pinned
            ? Border(
                bottom: BorderSide(
                  color: p.divider.withValues(alpha: p.isDark ? 0.35 : 0.65),
                  width: 0.8,
                ),
              )
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Center(
          child: _ShopSegmentedPillBar(
            palette: p,
            fontFamily: fontFamily,
            activeTab: activeTab,
            onChanged: onChanged,
          ),
        ),
      ),
    );
    if (!pinned || !allowChromeBlur) {
      return bar;
    }
    return ClipRect(
      child: exteraOptionalBlur(
        enabled: allowChromeBlur,
        sigmaX: 12.0,
        sigmaY: 12.0,
        tileMode: TileMode.clamp,
        child: bar,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _ShopTabBarHeaderDelegate oldDelegate) {
    return oldDelegate.palette != palette ||
        oldDelegate.fontFamily != fontFamily ||
        oldDelegate.activeTab != activeTab ||
        oldDelegate.onChanged != onChanged;
  }
}

class _ShopSegmentedPillBar extends StatelessWidget {
  const _ShopSegmentedPillBar({
    required this.palette,
    required this.fontFamily,
    required this.activeTab,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final _ShopTab activeTab;
  final ValueChanged<_ShopTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    const tabs = <ExteraPillTabItem<_ShopTab>>[
      ExteraPillTabItem<_ShopTab>(value: _ShopTab.catalog, label: 'All Gifts'),
      ExteraPillTabItem<_ShopTab>(value: _ShopTab.myGifts, label: 'My Gifts'),
      ExteraPillTabItem<_ShopTab>(
        value: _ShopTab.marketplace,
        label: 'Collectibles',
      ),
      ExteraPillTabItem<_ShopTab>(value: _ShopTab.auctions, label: 'Auctions'),
    ];

    final bar = ExteraSlidingPillBar<_ShopTab>(
      items: tabs,
      selected: activeTab,
      onSelected: onChanged,
      pillColor: p.isDark
          ? Colors.white.withValues(alpha: 0.13)
          : Colors.black.withValues(alpha: 0.08),
      backgroundColor: p.settingsCard,
      activeTextColor: p.textPrimary,
      inactiveTextColor: p.textSecondary,
      height: 40,
      padding: const EdgeInsets.all(4),
      fontFamily: fontFamily,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        const minBarWidth = 380.0;
        if (constraints.maxWidth < minBarWidth) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: minBarWidth, child: bar),
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: bar,
        );
      },
    );
  }
}

class _DualBalancePill extends StatelessWidget {
  const _DualBalancePill({
    required this.palette,
    required this.fontFamily,
    required this.starsBalance,
    required this.tonBalanceNano,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final int starsBalance;
  final int tonBalanceNano;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: p.isDark
            ? Colors.white.withValues(alpha: 0.09)
            : p.settingsCard.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SolarIcon('star', size: 13.5, color: _kStarGold),
              const SizedBox(width: 6),
              Text(
                _StarGiftShopModalState._formatCount(starsBalance),
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const _TonDiamondIcon(size: 13.0, color: _kTonBlue),
              const SizedBox(width: 6),
              Text(
                _StarGiftShopModalState._formatTon(tonBalanceNano),
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TonDiamondIcon extends StatelessWidget {
  const _TonDiamondIcon({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _TonDiamondPainter(color)),
    );
  }
}

class _TonDiamondPainter extends CustomPainter {
  const _TonDiamondPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.22, h * 0.14)
      ..lineTo(w * 0.78, h * 0.14)
      ..lineTo(w * 0.96, h * 0.42)
      ..lineTo(w * 0.50, h * 0.92)
      ..lineTo(w * 0.04, h * 0.42)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _TonDiamondPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _RecipientPeerCard extends StatelessWidget {
  const _RecipientPeerCard({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.peerId,
    required this.title,
    required this.subtitle,
    required this.initials,
    required this.colorIndex,
    required this.avatarCorners,
    required this.selected,
    required this.showMore,
    required this.onTap,
    this.hasAvatar = true,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final int peerId;
  final String title;
  final String subtitle;
  final String initials;
  final int colorIndex;
  final double avatarCorners;
  final bool hasAvatar;
  final bool selected;
  final bool showMore;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? p.accent.withValues(alpha: 0.16)
                : p.settingsCard,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 42,
                colorIndex: colorIndex,
                initials: initials,
                store: store,
                peerId: peerId,
                hasAvatar: hasAvatar,
                avatarCorners: avatarCorners,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          title,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                SolarIcon('check_circle', size: 18, color: p.accent)
              else if (showMore)
                SolarIcon('more', size: 18, color: p.iconSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchOptionRow extends StatelessWidget {
  const _SwitchOptionRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.md3,
    required this.transitionMode,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String title;
  final String subtitle;
  final bool value;
  final bool md3;
  final TransitionMode transitionMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: <Widget>[
            SolarIcon(icon, size: 19, color: p.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 14.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.0,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ExteraM3Switch(
              palette: p,
              value: value,
              md3: md3,
              transitionMode: transitionMode,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleHeaderButton extends StatefulWidget {
  const _CircleHeaderButton({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 40.0,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  State<_CircleHeaderButton> createState() => _CircleHeaderButtonState();
}

class _CircleHeaderButtonState extends State<_CircleHeaderButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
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
            duration: const Duration(milliseconds: 110),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: _hovered
                  ? (p.isDark
                      ? Colors.white.withValues(alpha: 0.16)
                      : Colors.black.withValues(alpha: 0.10))
                  : (p.isDark
                      ? Colors.white.withValues(alpha: 0.09)
                      : p.settingsCard.withValues(alpha: 0.92)),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 18,
              color: p.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Scoped listener that triggers rebuilds ONLY when the selected store slice changes.
class _ShopSliceScope<T> extends StatefulWidget {
  const _ShopSliceScope({
    required this.store,
    required this.selector,
    required this.builder,
  });

  final ChatStore store;
  final T Function(ChatStore store) selector;
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<_ShopSliceScope<T>> createState() => _ShopSliceScopeState<T>();
}

class _ShopSliceScopeState<T> extends State<_ShopSliceScope<T>> {
  late T _lastValue;

  @override
  void initState() {
    super.initState();
    _lastValue = widget.selector(widget.store);
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void didUpdateWidget(covariant _ShopSliceScope<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChanged);
      _lastValue = widget.selector(widget.store);
      widget.store.addListener(_onStoreChanged);
    }
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final next = widget.selector(widget.store);
    if (next != _lastValue) {
      _lastValue = next;
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _lastValue);
}

/// Scoped listener for recipient picker updating on dialogs/search/contacts without root store coupling.
class _RecipientPickerScope extends StatefulWidget {
  const _RecipientPickerScope({
    required this.store,
    required this.builder,
  });

  final ChatStore store;
  final Widget Function() builder;

  @override
  State<_RecipientPickerScope> createState() => _RecipientPickerScopeState();
}

class _RecipientPickerScopeState extends State<_RecipientPickerScope> {
  List<ContactPeerItem> _lastContacts = const <ContactPeerItem>[];

  @override
  void initState() {
    super.initState();
    _lastContacts = widget.store.contacts;
    widget.store.addListener(_onContactsChanged);
  }

  @override
  void didUpdateWidget(covariant _RecipientPickerScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onContactsChanged);
      _lastContacts = widget.store.contacts;
      widget.store.addListener(_onContactsChanged);
    }
  }

  void _onContactsChanged() {
    if (!mounted) {
      return;
    }
    final next = widget.store.contacts;
    if (!identical(next, _lastContacts)) {
      _lastContacts = next;
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onContactsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store.dialogsTick,
      builder: (context, _) => widget.builder(),
    );
  }
}
