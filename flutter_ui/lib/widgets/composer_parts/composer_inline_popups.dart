part of '../composer_bar.dart';

class _InlineBotPopup extends StatelessWidget {
  const _InlineBotPopup({
    super.key,
    required this.palette,
    required this.config,
    required this.store,
    required this.state,
    required this.onPick,
    this.onLoadMore,
    required this.onClose,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final InlineBotResultsState state;
  final ValueChanged<InlineBotResultItem> onPick;
  final VoidCallback? onLoadMore;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280),
        child: GlassSurface(
          palette: p,
          baseColor: p.elevatedBg,
          surfaceStyle: surfaceStyle,
          outlineStyle: outlineStyle,
          borderRadius: BorderRadius.circular(18),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          shadows: <BoxShadow>[
            BoxShadow(
              color: p.isDark
                  ? const Color(0x42000000)
                  : const Color(0x1E000000),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  SolarIcon('bot', size: 15, color: p.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      state.botUsername.isNotEmpty
                          ? '@${state.botUsername}'
                          : 'Inline Bot',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  if (state.loading) ...<Widget>[
                    ExteraM3Loader(
                      color: p.accent,
                      size: 14,
                      enabled: config.newLoadingStyle,
                    ),
                    const SizedBox(width: 8),
                  ],
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onClose,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: SolarIcon(
                          'close',
                          size: 14,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (state.switchPmText.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (state.botId != 0) {
                      store.openChat(state.botId);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      state.switchPmText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              if (state.results.isEmpty && !state.loading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No results',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontFamily: fontFamily,
                    ),
                  ),
                )
              else if (state.isGallery)
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                      childAspectRatio: 1.0,
                    ),
                    itemCount: state.results.length,
                    itemBuilder: (context, idx) {
                      final item = state.results[idx];
                      return _InlineGalleryTile(
                        palette: p,
                        store: store,
                        item: item,
                        fontFamily: fontFamily,
                        onTap: () => onPick(item),
                      );
                    },
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: state.results.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 4),
                    itemBuilder: (context, idx) {
                      final item = state.results[idx];
                      return _InlineListRow(
                        palette: p,
                        store: store,
                        item: item,
                        fontFamily: fontFamily,
                        onTap: () => onPick(item),
                      );
                    },
                  ),
                ),
              if (onLoadMore != null && !state.loading) ...<Widget>[
                const SizedBox(height: 6),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onLoadMore,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: BoxDecoration(
                        color: p.searchBg.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Load more',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                        ),
                      ),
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

class _InlineGalleryTile extends StatefulWidget {
  const _InlineGalleryTile({
    required this.palette,
    required this.store,
    required this.item,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatStore store;
  final InlineBotResultItem item;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_InlineGalleryTile> createState() => _InlineGalleryTileState();
}

class _InlineGalleryTileState extends State<_InlineGalleryTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              color: p.searchBg.withValues(alpha: 0.7),
              border: Border.all(
                color: _hovered ? p.accent : Colors.transparent,
                width: 1.5,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: item.docId != 0
                ? ValueListenableBuilder<int>(
                    valueListenable:
                        widget.store.docThumbByIdNotifier(item.docId),
                    builder: (context, _, __) {
                      final bytes = widget.store.docThumbById(item.docId);
                      if (bytes != null) {
                        return Image.memory(
                          bytes,
                          cacheWidth: 240,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        );
                      }
                      return Center(
                        child: SolarIcon(
                          item.type == 'gif' ? 'gif' : 'photo',
                          size: 20,
                          color: p.textSecondary,
                        ),
                      );
                    },
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        item.title.isNotEmpty ? item.title : item.type,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 11,
                          fontFamily: widget.fontFamily,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _InlineListRow extends StatefulWidget {
  const _InlineListRow({
    required this.palette,
    required this.store,
    required this.item,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatStore store;
  final InlineBotResultItem item;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_InlineListRow> createState() => _InlineListRowState();
}

class _InlineListRowState extends State<_InlineListRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final title = item.title.isNotEmpty
        ? item.title
        : (item.sendText.isNotEmpty ? item.sendText : item.type);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              if (item.docId != 0) ...<Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: ValueListenableBuilder<int>(
                      valueListenable:
                          widget.store.docThumbByIdNotifier(item.docId),
                      builder: (context, _, __) {
                        final bytes = widget.store.docThumbById(item.docId);
                        if (bytes != null) {
                          return Image.memory(
                            bytes,
                            cacheWidth: 80,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          );
                        }
                        return ColoredBox(
                          color: p.accentSoft,
                          child: Center(
                            child: SolarIcon(
                              'photo',
                              size: 16,
                              color: p.accent,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (item.description.isNotEmpty)
                      Text(
                        item.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.8,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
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

class _InlineCurrencyEvalBanner extends StatefulWidget {
  const _InlineCurrencyEvalBanner({
    required this.palette,
    required this.config,
    required this.result,
    required this.floating,
    required this.onApply,
    required this.onDismiss,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final InlineEvalResult result;
  final bool floating;
  final VoidCallback onApply;
  final VoidCallback onDismiss;

  @override
  State<_InlineCurrencyEvalBanner> createState() =>
      _InlineCurrencyEvalBannerState();
}

class _InlineCurrencyEvalBannerState extends State<_InlineCurrencyEvalBanner> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final surfaceStyle = cfg.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : cfg.glassSurfaceStyle;
    final outlineStyle = cfg.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : cfg.glassOutlineStyle;

    final pill = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onApply,
        child: GlassSurface(
          palette: p,
          baseColor: _hovered
              ? Color.lerp(p.elevatedBg, p.accent, 0.12)!
              : p.elevatedBg,
          surfaceStyle: surfaceStyle,
          outlineStyle: outlineStyle,
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.fromLTRB(11, 6, 8, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('filter_money', size: 15, color: p.accent),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  '= ${widget.result.formattedResult}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w600,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Space / Click to insert',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 11.4,
                  fontWeight: FontWeight.w500,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onDismiss,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: SolarIcon('close', size: 13, color: p.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return SelectionContainer.disabled(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          widget.floating ? 14 : 10,
          0,
          widget.floating ? 14 : 10,
          6,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: pill,
        ),
      ),
    );
  }
}

class _InlineCalcResultBanner extends StatefulWidget {
  const _InlineCalcResultBanner({
    required this.palette,
    required this.config,
    required this.results,
    required this.floating,
    required this.onApply,
    required this.onDismiss,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final List<InlineCalcResult> results;
  final bool floating;
  final ValueChanged<InlineCalcResult> onApply;
  final VoidCallback onDismiss;

  @override
  State<_InlineCalcResultBanner> createState() =>
      _InlineCalcResultBannerState();
}

class _InlineCalcResultBannerState extends State<_InlineCalcResultBanner> {
  int _hoveredIndex = -1;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final surfaceStyle = cfg.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : cfg.glassSurfaceStyle;
    final outlineStyle = cfg.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : cfg.glassOutlineStyle;

    return SelectionContainer.disabled(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          widget.floating ? 14 : 10,
          0,
          widget.floating ? 14 : 10,
          6,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var i = 0; i < widget.results.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 6),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) => setState(() => _hoveredIndex = i),
                    onExit: (_) => setState(() {
                      if (_hoveredIndex == i) _hoveredIndex = -1;
                    }),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.onApply(widget.results[i]),
                      child: GlassSurface(
                        palette: p,
                        baseColor: _hoveredIndex == i
                            ? Color.lerp(p.elevatedBg, p.accent, 0.12)!
                            : p.elevatedBg,
                        surfaceStyle: surfaceStyle,
                        outlineStyle: outlineStyle,
                        borderRadius: BorderRadius.circular(16),
                        padding: const EdgeInsets.fromLTRB(11, 6, 8, 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SolarIcon(
                              widget.results[i].icon,
                              size: 15,
                              color: p.accent,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              widget.results[i].label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13.0,
                                fontWeight: FontWeight.w600,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Click to replace',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.4,
                                fontWeight: FontWeight.w500,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            if (i == widget.results.length - 1) ...<Widget>[
                              const SizedBox(width: 6),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: widget.onDismiss,
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: SolarIcon(
                                    'close',
                                    size: 13,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ],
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
    );
  }
}
