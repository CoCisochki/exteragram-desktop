part of '../chat_view.dart';

class _HeaderIconButton extends StatefulWidget {
  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.active,
    required this.round,
    required this.palette,
    required this.onTap,
  });

  final String tooltip;
  final String icon;
  final bool active;
  final bool round;
  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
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
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: widget.active
                  ? p.accentSoft
                  : (_hovered ? p.hoverRow : Colors.transparent),
              borderRadius: BorderRadius.circular(widget.round ? 17 : 10),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 19,
              color: widget.active
                  ? p.accent
                  : (_hovered
                      ? p.textPrimary
                      : Color.lerp(p.textPrimary, p.textSecondary, 0.32)!),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScrollToBottomButton extends StatefulWidget {
  const _ScrollToBottomButton({
    required this.palette,
    required this.config,
    required this.unreadCount,
    required this.isMuted,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final int unreadCount;
  final bool isMuted;
  final VoidCallback onTap;

  @override
  State<_ScrollToBottomButton> createState() => _ScrollToBottomButtonState();
}

class _ScrollToBottomButtonState extends State<_ScrollToBottomButton> {
  bool _hovered = false;

  String _formatUnread(int count) {
    if (widget.config.disableNumberRounding) {
      return formatGroupedInt(count);
    }
    if (count > 9999) {
      if (count >= 1000000) {
        final m = (count / 1000000.0).toStringAsFixed(1);
        return '${m.endsWith('.0') ? m.substring(0, m.length - 2) : m}M';
      }
      final k = (count / 1000.0).toStringAsFixed(1);
      return '${k.endsWith('.0') ? k.substring(0, k.length - 2) : k}K';
    }
    return '$count';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final radius = widget.config.squareFab ? 16.0 : 28.0;
    final baseColor = _hovered
        ? Color.lerp(p.elevatedBg, p.textPrimary, 0.08)!
        : p.elevatedBg;
    final badgeColor = widget.isMuted
        ? (p.isDark ? const Color(0xFF4F5A66) : const Color(0xFF9EA7B3))
        : p.accent;

    return Tooltip(
      message: 'Scroll to bottom',
      child: ExteraSpringTap(
        pressScale: 0.93,
        onTap: widget.onTap,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: _hovered ? 1.06 : 1.0,
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 140),
          ),
          curve: ExteraSprings.snappy,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: <Widget>[
              GlassSurface(
                palette: p,
                baseColor: baseColor,
                surfaceStyle: widget.config.glassSurfaceStyle,
                outlineStyle: widget.config.glassOutlineStyle,
                borderRadius: BorderRadius.circular(radius),
                width: 44,
                height: 44,
                child: Center(
                  child: SolarIcon(
                    'arrow_down',
                    size: 20,
                    color: p.textPrimary,
                  ),
                ),
              ),
              if (widget.unreadCount > 0)
                Positioned(
                  top: -11,
                  child: ExteraBouncePop(
                    triggerKey: widget.unreadCount,
                    child: Container(
                      height: 21,
                      constraints: const BoxConstraints(minWidth: 22),
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x36000000),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _formatUnread(widget.unreadCount),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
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

class _FilteredMessagesPillOverlay extends StatelessWidget {
  const _FilteredMessagesPillOverlay({
    required this.hiddenCount,
    required this.showingFiltered,
    required this.palette,
    required this.config,
    required this.topOffset,
    required this.onToggle,
  });

  final int hiddenCount;
  final bool showingFiltered;
  final ExteraPalette palette;
  final ExteraConfig config;
  final double topOffset;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    return Positioned(
      top: topOffset,
      left: 24,
      right: 24,
      child: SelectionContainer.disabled(
        child: Center(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggle,
              child: GlassSurface(
                palette: p,
                baseColor: p.elevatedBg,
                surfaceStyle: config.glassSurfaceStyle,
                outlineStyle: config.glassOutlineStyle,
                borderRadius: BorderRadius.circular(999),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SolarIcon(
                      showingFiltered ? 'eye_off' : 'filter',
                      size: 13,
                      color: p.accent,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '$hiddenCount hidden by filter • ${showingFiltered ? 'Hide' : 'Show'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.0,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToastPillOverlay extends StatelessWidget {
  const _ToastPillOverlay({
    required this.message,
    required this.palette,
    required this.config,
    required this.topOffset,
  });

  final String? message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final double topOffset;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 220,
      standardMs: 150,
    );

    return Positioned(
      top: topOffset,
      left: 24,
      right: 24,
      child: IgnorePointer(
        child: SelectionContainer.disabled(
          child: Center(
            child: AnimatedSwitcher(
              duration: duration,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeOutCubic,
              transitionBuilder: (child, animation) {
                return FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.94, end: 1.0)
                        .animate(animation),
                    child: child,
                  ),
                );
              },
              child: message == null
                  ? const SizedBox.shrink(key: ValueKey<String>('toast_empty'))
                  : GlassSurface(
                      key: ValueKey<String>(message!),
                      palette: p,
                      baseColor: p.elevatedBg,
                      surfaceStyle: config.glassSurfaceStyle,
                      outlineStyle: config.glassOutlineStyle,
                      borderRadius: BorderRadius.circular(20),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SolarIcon('info', size: 15, color: p.accent),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              message!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchJumpListOverlay extends StatelessWidget {
  const _SearchJumpListOverlay({
    required this.palette,
    required this.config,
    required this.matches,
    required this.activeIndex,
    required this.serverOnlyCount,
    required this.onSelect,
    required this.onClose,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final List<_SearchMatchEntry> matches;
  final int activeIndex;
  final int serverOnlyCount;
  final ValueChanged<int> onSelect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final headerText = serverOnlyCount > 0
        ? '${matches.length} matches ($serverOnlyCount server)'
        : '${matches.length} matches';

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360, maxHeight: 320),
      child: GlassSurface(
        palette: p,
        baseColor: p.elevatedBg,
        surfaceStyle: config.glassSurfaceStyle == GlassSurfaceStyle.solid
            ? GlassSurfaceStyle.frosted
            : config.glassSurfaceStyle,
        outlineStyle: config.glassOutlineStyle,
        borderRadius: BorderRadius.circular(18),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 8, 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      headerText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  _HeaderIconButton(
                    tooltip: 'Close list',
                    icon: 'close',
                    active: false,
                    round: true,
                    palette: p,
                    onTap: onClose,
                  ),
                ],
              ),
            ),
            Container(
              height: 1.0,
              color: p.divider.withValues(alpha: p.isDark ? 0.35 : 0.7),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  return _SearchJumpRow(
                    palette: p,
                    config: config,
                    entry: matches[index],
                    selected: index == activeIndex,
                    onTap: () => onSelect(index),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchJumpRow extends StatefulWidget {
  const _SearchJumpRow({
    required this.palette,
    required this.config,
    required this.entry,
    required this.selected,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final _SearchMatchEntry entry;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SearchJumpRow> createState() => _SearchJumpRowState();
}

class _SearchJumpRowState extends State<_SearchJumpRow> {
  bool _hovered = false;

  String _formatDate(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return '$hh:$mm';
    }
    return '${dt.day}/${dt.month} $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final msg = widget.entry.message;
    final isServerOnly = widget.entry.localIndex == null;
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final sender = msg.fromName.isNotEmpty
        ? msg.fromName
        : (msg.isOut ? 'You' : 'Message');
    final snippet = msg.text.isNotEmpty
        ? msg.text.replaceAll('\n', ' ')
        : (msg.mediaLabel.isNotEmpty ? msg.mediaLabel : msg.mediaType);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.accentSoft
                : (_hovered ? p.hoverRow : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      sender,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.selected ? p.accent : p.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  if (isServerOnly) ...<Widget>[
                    const SizedBox(width: 6),
                    Text(
                      'Load',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  Text(
                    _formatDate(msg.date),
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 11,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
              if (snippet.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  snippet,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    fontFamily: fontFamily,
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
