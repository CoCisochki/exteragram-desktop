part of '../composer_bar.dart';

class _PendingAttachmentsStrip extends StatelessWidget {
  const _PendingAttachmentsStrip({
    required this.palette,
    required this.config,
    required this.paths,
    required this.floating,
    this.hasTopDivider = false,
    this.skipBackdropBlur = false,
    this.onRemoveAt,
    this.onClearAll,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final List<String> paths;
  final bool floating;
  final bool hasTopDivider;
  final bool skipBackdropBlur;
  final ValueChanged<int>? onRemoveAt;
  final VoidCallback? onClearAll;

  static bool _isImage(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp');
  }

  static String _basename(String path) {
    final norm = path.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx >= 0 && idx + 1 < norm.length ? norm.substring(idx + 1) : norm;
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final rowContent = Row(
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: <Widget>[
                for (var i = 0; i < paths.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 8),
                  _PendingAttachmentTile(
                    palette: p,
                    path: paths[i],
                    isImage: _isImage(paths[i]),
                    filename: _basename(paths[i]),
                    fontFamily: fontFamily,
                    onRemove: onRemoveAt == null ? null : () => onRemoveAt!(i),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (paths.length > 1 && onClearAll != null) ...<Widget>[
          const SizedBox(width: 6),
          _BannerCloseButton(
            palette: p,
            tooltip: 'Clear attachments',
            onTap: onClearAll,
          ),
        ],
      ],
    );

    if (!floating) {
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
        decoration: BoxDecoration(
          color: p.composerBg,
          border: hasTopDivider
              ? Border(top: BorderSide(color: p.divider, width: 1.0))
              : null,
        ),
        child: rowContent,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GlassSurface(
        palette: p,
        baseColor: p.composerBg,
        surfaceStyle: config.glassSurfaceStyle,
        outlineStyle: config.glassOutlineStyle,
        borderRadius: BorderRadius.circular(18),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        skipBackdropBlur: skipBackdropBlur,
        child: rowContent,
      ),
    );
  }
}

class _PendingAttachmentTile extends StatelessWidget {
  const _PendingAttachmentTile({
    required this.palette,
    required this.path,
    required this.isImage,
    required this.filename,
    required this.fontFamily,
    this.onRemove,
  });

  final ExteraPalette palette;
  final String path;
  final bool isImage;
  final String filename;
  final String? fontFamily;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final file = File(path);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Container(
          height: 52,
          constraints: BoxConstraints(
            minWidth: isImage ? 52 : 112,
            maxWidth: isImage ? 52 : 188,
          ),
          decoration: BoxDecoration(
            color: p.searchBg.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: isImage
              ? Image.file(
                  file,
                  cacheWidth: 104,
                  fit: BoxFit.cover,
                  width: 52,
                  height: 52,
                  errorBuilder: (_, __, ___) => Center(
                    child: SolarIcon('photo', size: 20, color: p.accent),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon('file', size: 18, color: p.accent),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          filename,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 12.5,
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
        if (onRemove != null)
          Positioned(
            top: -5,
            right: -5,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: p.elevatedBg,
                    shape: BoxShape.circle,
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon('close', size: 13, color: p.iconPrimary),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _FormattingToolbar extends StatelessWidget {
  const _FormattingToolbar({
    required this.palette,
    required this.config,
    required this.floating,
    this.skipBackdropBlur = false,
    required this.onBold,
    required this.onItalic,
    required this.onUnderline,
    required this.onStrike,
    required this.onMono,
    required this.onCodeBlock,
    required this.onSpoiler,
    required this.onQuote,
    required this.onCollapsedQuote,
    required this.onLink,
    required this.onClearFormat,
    required this.onClose,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final bool floating;
  final bool skipBackdropBlur;
  final VoidCallback onBold;
  final VoidCallback onItalic;
  final VoidCallback onUnderline;
  final VoidCallback onStrike;
  final VoidCallback onMono;
  final VoidCallback onCodeBlock;
  final VoidCallback onSpoiler;
  final VoidCallback onQuote;
  final VoidCallback onCollapsedQuote;
  final VoidCallback onLink;
  final VoidCallback onClearFormat;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final row = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Bold (**text**) · Ctrl+B',
            label: 'B',
            fontWeight: FontWeight.w800,
            onTap: onBold,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Italic (__text__) · Ctrl+I',
            label: 'I',
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w600,
            onTap: onItalic,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Underline (<u>text</u>) · Ctrl+U',
            label: 'U',
            fontUnderline: true,
            fontWeight: FontWeight.w600,
            onTap: onUnderline,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Strikethrough (~~text~~) · Ctrl+Shift+X',
            label: 'S',
            fontStrike: true,
            fontWeight: FontWeight.w600,
            onTap: onStrike,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Monospace (`text`) · Ctrl+Shift+M',
            icon: 'code',
            onTap: onMono,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Code block (```) · Ctrl+Shift+C',
            label: '{}',
            fontMono: true,
            fontWeight: FontWeight.w700,
            onTap: onCodeBlock,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Spoiler (||text||) · Ctrl+Shift+P',
            icon: 'eye_off',
            onTap: onSpoiler,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Quote (> text) · Ctrl+Shift+.',
            icon: 'mini_quote',
            onTap: onQuote,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Expandable quote (>** text)',
            icon: 'mini_quote',
            subIcon: 'arrow_down',
            onTap: onCollapsedQuote,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Create link ([text](url)) · Ctrl+K',
            icon: 'link',
            onTap: onLink,
          ),
          const SizedBox(width: 2),
          _FormatChip(
            palette: p,
            fontFamily: fontFamily,
            tooltip: 'Clear formatting · Ctrl+Shift+N',
            icon: 'clear',
            onTap: onClearFormat,
          ),
          Container(
            width: 1,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            color: p.divider.withValues(alpha: p.isDark ? 0.45 : 0.75),
          ),
          _BannerCloseButton(
            palette: p,
            tooltip: 'Hide formatting',
            onTap: onClose,
          ),
        ],
      ),
    );

    if (!floating) {
      return Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: p.composerBg,
          border: config.dividerStyle == DividerStyle.line
              ? Border(top: BorderSide(color: p.divider, width: 1.0))
              : null,
        ),
        alignment: Alignment.centerLeft,
        child: row,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: GlassSurface(
          palette: p,
          baseColor: p.composerBg,
          surfaceStyle: config.glassSurfaceStyle,
          outlineStyle: config.glassOutlineStyle,
          borderRadius: BorderRadius.circular(18),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          skipBackdropBlur: skipBackdropBlur,
          child: row,
        ),
      ),
    );
  }
}

class _FormatChip extends StatefulWidget {
  const _FormatChip({
    required this.palette,
    required this.fontFamily,
    required this.tooltip,
    required this.onTap,
    this.label,
    this.icon,
    this.subIcon,
    this.fontWeight = FontWeight.w600,
    this.fontStyle = FontStyle.normal,
    this.fontUnderline = false,
    this.fontStrike = false,
    this.fontMono = false,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String tooltip;
  final VoidCallback onTap;
  final String? label;
  final String? icon;
  final String? subIcon;
  final FontWeight fontWeight;
  final FontStyle fontStyle;
  final bool fontUnderline;
  final bool fontStrike;
  final bool fontMono;

  @override
  State<_FormatChip> createState() => _FormatChipState();
}

class _FormatChipState extends State<_FormatChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fgColor = _hovered ? p.accent : p.textPrimary;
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
            width: 30,
            height: 28,
            decoration: BoxDecoration(
              color: _hovered ? p.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: widget.icon != null
                ? (widget.subIcon != null
                    ? SizedBox(
                        width: 20,
                        height: 18,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: <Widget>[
                            Positioned(
                              left: 1,
                              top: 1,
                              child: SolarIcon(
                                widget.icon!,
                                size: 13,
                                color: fgColor,
                              ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: SolarIcon(
                                widget.subIcon!,
                                size: 10,
                                color: fgColor,
                              ),
                            ),
                          ],
                        ),
                      )
                    : SolarIcon(
                        widget.icon!,
                        size: 16,
                        color: fgColor,
                      ))
                : Text(
                    widget.label ?? '',
                    style: TextStyle(
                      color: fgColor,
                      fontSize: widget.fontMono ? 11.5 : 13.5,
                      fontWeight: widget.fontWeight,
                      fontStyle: widget.fontStyle,
                      decoration: widget.fontStrike
                          ? TextDecoration.lineThrough
                          : (widget.fontUnderline
                              ? TextDecoration.underline
                              : TextDecoration.none),
                      fontFamily: widget.fontMono
                          ? ExteraTypography.monoFamily
                          : widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
