part of '../chat_admin_modal.dart';

class _AdminTabStrip extends StatelessWidget {
  const _AdminTabStrip({
    required this.palette,
    required this.fontFamily,
    required this.tabs,
    required this.selectedTab,
    required this.pendingRequestsCount,
    required this.onSelect,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final List<({int value, String label})> tabs;
  final int selectedTab;
  final int pendingRequestsCount;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final items = tabs
        .map(
          (tab) => ExteraPillTabItem<int>(
            value: tab.value,
            label: tab.label,
            badgeCount: tab.value == 6 ? pendingRequestsCount : 0,
          ),
        )
        .toList(growable: false);

    return LayoutBuilder(
      builder: (context, constraints) {
        final duration = ExteraMotion.duration(
          context,
          ExteraSprings.snappyDuration,
        );
        final curve = ExteraMotion.curve(context);
        final textScaler = MediaQuery.textScalerOf(context);
        final tabWidths = <double>[];
        var naturalInnerWidth = 0.0;

        for (final item in items) {
          final labelPainter = TextPainter(
            text: TextSpan(
              text: item.label,
              style: TextStyle(
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            maxLines: 1,
            textDirection: TextDirection.ltr,
            textScaler: textScaler,
          )..layout();

          var width = labelPainter.width.ceilToDouble() + 18.0;
          if (item.badgeCount > 0) {
            final badgePainter = TextPainter(
              text: TextSpan(
                text: '${item.badgeCount}',
                style: TextStyle(
                  fontSize: 10.0,
                  fontWeight: FontWeight.w700,
                  fontFamily: fontFamily,
                ),
              ),
              maxLines: 1,
              textDirection: TextDirection.ltr,
              textScaler: textScaler,
            )..layout();
            width += 5.0 + math.max(18.0, badgePainter.width.ceilToDouble() + 10.0);
          }
          tabWidths.add(width);
          naturalInnerWidth += width;
        }

        const outerPad = 6.0;
        final availableInner = math.max(0.0, constraints.maxWidth - outerPad);
        if (naturalInnerWidth < availableInner && items.isNotEmpty) {
          final extraPerTab = (availableInner - naturalInnerWidth) / items.length;
          for (var i = 0; i < tabWidths.length; i++) {
            tabWidths[i] += extraPerTab;
          }
        }

        final totalInnerWidth = tabWidths.fold<double>(0.0, (a, b) => a + b);
        final selectedIndex = math.max(
          0,
          items.indexWhere((item) => item.value == selectedTab),
        );
        var pillLeft = 0.0;
        for (var i = 0; i < selectedIndex; i++) {
          pillLeft += tabWidths[i];
        }
        final pillWidth = tabWidths[selectedIndex];

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(
            width: totalInnerWidth + outerPad,
            height: 38,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: p.isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Stack(
              children: <Widget>[
                AnimatedPositioned(
                  duration: duration,
                  curve: curve,
                  left: pillLeft,
                  top: 0,
                  bottom: 0,
                  width: pillWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                ),
                Row(
                  children: <Widget>[
                    for (var i = 0; i < items.length; i++)
                      SizedBox(
                        width: tabWidths[i],
                        child: ExteraSpringTap(
                          pressScale: 0.96,
                          onTap: () => onSelect(items[i].value),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  AnimatedDefaultTextStyle(
                                    duration: ExteraMotion.duration(
                                      context,
                                      const Duration(milliseconds: 160),
                                    ),
                                    style: TextStyle(
                                      color: items[i].value == selectedTab
                                          ? p.onAccent
                                          : p.textSecondary,
                                      fontSize: 12.2,
                                      fontWeight: items[i].value == selectedTab
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                    child: Text(
                                      items[i].label,
                                      maxLines: 1,
                                      softWrap: false,
                                    ),
                                  ),
                                  if (items[i].badgeCount > 0) ...<Widget>[
                                    const SizedBox(width: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: items[i].value == selectedTab
                                            ? p.onAccent.withValues(alpha: 0.22)
                                            : p.accent,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '${items[i].badgeCount}',
                                        style: TextStyle(
                                          color: p.onAccent,
                                          fontSize: 10.0,
                                          fontWeight: FontWeight.w700,
                                          fontFamily: fontFamily,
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
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FilterChipPill extends StatefulWidget {
  const _FilterChipPill({
    required this.palette,
    required this.label,
    required this.selected,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String label;
  final bool selected;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_FilterChipPill> createState() => _FilterChipPillState();
}

class _FilterChipPillState extends State<_FilterChipPill> {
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
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.accent
                : (_hovered ? p.hoverRow : p.settingsCard),
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(
              color: widget.selected ? p.onAccent : p.textSecondary,
              fontSize: 12.0,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
              fontFamily: widget.fontFamily,
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactActionPill extends StatefulWidget {
  const _CompactActionPill({
    required this.palette,
    required this.label,
    required this.onTap,
    this.icon,
    this.tooltip,
    this.danger = false,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final String label;
  final String? icon;
  final String? tooltip;
  final bool danger;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_CompactActionPill> createState() => _CompactActionPillState();
}

class _CompactActionPillState extends State<_CompactActionPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = widget.danger ? p.danger : p.accent;
    final bg = fg.withValues(alpha: _hovered ? 0.22 : 0.13);
    final pill = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (widget.icon != null) ...<Widget>[
                SolarIcon(widget.icon!, size: 13.5, color: fg),
                const SizedBox(width: 5),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.0,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return Tooltip(message: widget.tooltip!, child: pill);
    }
    return pill;
  }
}

class _CompactIconAction extends StatefulWidget {
  const _CompactIconAction({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_CompactIconAction> createState() => _CompactIconActionState();
}

class _CompactIconActionState extends State<_CompactIconAction> {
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
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: _hovered ? 0.22 : 0.13),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: SolarIcon(widget.icon, size: 14.5, color: p.accent),
          ),
        ),
      ),
    );
  }
}

class _AdminEmptyState extends StatelessWidget {
  const _AdminEmptyState({
    required this.palette,
    required this.icon,
    required this.message,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final String icon;
  final String message;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: palette.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: SolarIcon(icon, size: 22, color: palette.accent),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 13.4,
                height: 1.35,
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
