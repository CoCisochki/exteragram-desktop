part of '../emoji_sticker_picker.dart';

class _StickerTile extends StatefulWidget {
  const _StickerTile({
    required this.palette,
    required this.config,
    required this.bytes,
    required this.onTap,
    this.animatedChild,
    this.isFaved = false,
    this.onToggleFaved,
    this.onPreviewStart,
    this.onPreviewImmediate,
    this.onPreviewEnd,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final Uint8List? bytes;
  final VoidCallback onTap;
  final Widget? animatedChild;
  final bool isFaved;
  final VoidCallback? onToggleFaved;
  final VoidCallback? onPreviewStart;
  final VoidCallback? onPreviewImmediate;
  final VoidCallback? onPreviewEnd;

  @override
  State<_StickerTile> createState() => _StickerTileState();
}

class _StickerTileState extends State<_StickerTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final showBadge =
        widget.onToggleFaved != null && (_hovered || widget.isFaved);
    return ExteraSpringTap(
      pressScale: 0.94,
      onTap: widget.onTap,
      onLongPress: widget.onPreviewImmediate,
      onSecondaryTapUp: widget.onToggleFaved != null
          ? (_) => widget.onToggleFaved!()
          : null,
      onHoverChanged: (hovered) {
        setState(() => _hovered = hovered);
        if (hovered) {
          widget.onPreviewStart?.call();
        } else {
          widget.onPreviewEnd?.call();
        }
      },
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: _hovered ? p.hoverRow : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            widget.animatedChild != null
                ? widget.animatedChild!
                : (widget.bytes != null
                    ? Image.memory(
                        widget.bytes!,
                        cacheWidth: 160,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                        gaplessPlayback: true,
                      )
                    : Center(
                        child: ExteraM3Loader(
                          color: p.accent,
                          size: 18,
                          enabled: widget.config.newLoadingStyle,
                        ),
                      )),
            if (showBadge)
              Positioned(
                top: 1,
                right: 1,
                child: Tooltip(
                  message: widget.isFaved
                      ? 'Remove from Favorites'
                      : 'Add to Favorites',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onToggleFaved,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: p.elevatedBg.withValues(alpha: 0.9),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: widget.isFaved
                              ? p.accent.withValues(alpha: 0.45)
                              : p.divider,
                          width: 0.8,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'star',
                        size: 11,
                        color: widget.isFaved ? p.accent : p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StickerSearchResultRow extends StatefulWidget {
  const _StickerSearchResultRow({
    required this.store,
    required this.item,
    required this.palette,
    required this.fontFamily,
    required this.onPreview,
    required this.onToggleInstall,
  });

  final ChatStore store;
  final StickerSetSearchResultItem item;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onPreview;
  final VoidCallback onToggleInstall;

  @override
  State<_StickerSearchResultRow> createState() =>
      _StickerSearchResultRowState();
}

class _StickerSearchResultRowState extends State<_StickerSearchResultRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final thumbDocId = item.covers.isNotEmpty
        ? item.covers.first.docId
        : item.thumbDocId;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.985,
        onTap: widget.onPreview,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          margin: const EdgeInsets.only(bottom: 5),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: _hovered
                ? p.hoverRow
                : p.searchBg.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: p.searchBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: thumbDocId != 0
                    ? ValueListenableBuilder<int>(
                        valueListenable:
                            widget.store.docThumbByIdNotifier(thumbDocId),
                        builder: (context, _, __) {
                          final bytes = widget.store.docThumbById(thumbDocId);
                          if (bytes != null) {
                            return Image.memory(
                              bytes,
                              cacheWidth: 64,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            );
                          }
                          return Center(
                            child: SolarIcon(
                              'sticker',
                              size: 18,
                              color: p.iconSecondary,
                            ),
                          );
                        },
                      )
                    : Center(
                        child: SolarIcon(
                          'sticker',
                          size: 18,
                          color: p.iconSecondary,
                        ),
                      ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.title.isNotEmpty ? item.title : item.shortName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.6,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${item.count} ${item.isEmoji ? 'emojis' : 'stickers'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.0,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ExteraSpringTap(
                pressScale: 0.94,
                onTap: widget.onToggleInstall,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: item.isInstalled ? p.searchBg : p.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    item.isInstalled ? 'Added' : 'Add',
                    style: TextStyle(
                      color: item.isInstalled ? p.textSecondary : p.accent,
                      fontSize: 11.4,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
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

class _GifTile extends StatefulWidget {
  const _GifTile({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.bytes,
    required this.onTap,
    this.animatedChild,
    this.isSaved = false,
    this.onToggleSaved,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final Uint8List? bytes;
  final VoidCallback onTap;
  final Widget? animatedChild;
  final bool isSaved;
  final VoidCallback? onToggleSaved;

  @override
  State<_GifTile> createState() => _GifTileState();
}

class _GifTileState extends State<_GifTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.94,
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: p.searchBg.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
          border: _hovered
              ? Border.all(color: p.accent.withValues(alpha: 0.65), width: 1.5)
              : null,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (widget.animatedChild != null)
              widget.animatedChild!
            else if (widget.bytes != null)
              Image.memory(
                widget.bytes!,
                cacheWidth: 360,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
              )
            else
              Center(
                child: SolarIcon(
                  'gif',
                  size: 22,
                  color: p.textSecondary,
                ),
              ),
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xAA000000),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'GIF',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ),
            if (_hovered && widget.onToggleSaved != null)
              Positioned(
                top: 6,
                right: 6,
                child: Tooltip(
                  message: widget.isSaved ? 'Remove GIF' : 'Save GIF',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onToggleSaved,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: const Color(0xCC000000),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        widget.isSaved ? 'delete' : 'save',
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PackRailTile extends StatefulWidget {
  const _PackRailTile({
    required this.palette,
    required this.title,
    required this.selected,
    required this.thumbBytes,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String title;
  final bool selected;
  final Uint8List? thumbBytes;
  final VoidCallback onTap;

  @override
  State<_PackRailTile> createState() => _PackRailTileState();
}

class _PackRailTileState extends State<_PackRailTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: widget.title,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 38,
            height: 38,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: widget.selected
                  ? p.accentSoft
                  : (_hovered
                      ? p.hoverRow
                      : p.searchBg.withValues(alpha: 0.55)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: widget.thumbBytes != null
                ? Image.memory(
                    widget.thumbBytes!,
                    cacheWidth: 64,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  )
                : Center(
                    child: SolarIcon(
                      'sticker',
                      size: 16,
                      color: widget.selected ? p.accent : p.iconSecondary,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _ActionPill extends StatefulWidget {
  const _ActionPill({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_ActionPill> createState() => _ActionPillState();
}

class _ActionPillState extends State<_ActionPill> {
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
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _hovered ? p.accent.withValues(alpha: 0.22) : p.accentSoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 13, color: p.accent),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: TextStyle(
                  color: p.accent,
                  fontSize: 11,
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

class _EmptyMediaTab extends StatelessWidget {
  const _EmptyMediaTab({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.loading = false,
    this.newLoadingStyle = true,
    this.actionLabel,
    this.onAction,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String title;
  final String subtitle;
  final bool loading;
  final bool newLoadingStyle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: p.accentSoft,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: loading
                  ? ExteraM3Loader(
                      color: p.accent,
                      size: 24,
                      enabled: newLoadingStyle,
                    )
                  : SolarIcon(icon, size: 22, color: p.accent),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12,
                height: 1.35,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(height: 12),
              _ActionPill(
                palette: p,
                fontFamily: fontFamily,
                icon: icon,
                label: actionLabel!,
                onTap: onAction!,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
