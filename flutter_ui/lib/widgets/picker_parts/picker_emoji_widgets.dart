part of '../emoji_sticker_picker.dart';

class _CategoryJumpIcon extends StatefulWidget {
  const _CategoryJumpIcon({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    this.size = 30.0,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final double size;

  @override
  State<_CategoryJumpIcon> createState() => _CategoryJumpIconState();
}

class _CategoryJumpIconState extends State<_CategoryJumpIcon> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final active = widget.selected;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: widget.size,
            height: 28,
            decoration: BoxDecoration(
              color: active
                  ? p.accentSoft
                  : (_hovered ? p.hoverRow : Colors.transparent),
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 18,
              color: active
                  ? p.accent
                  : (_hovered ? p.iconPrimary : p.iconSecondary),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomPackJumpThumb extends StatefulWidget {
  const _CustomPackJumpThumb({
    required this.palette,
    required this.store,
    required this.docId,
    required this.fallbackEmoji,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatStore store;
  final int docId;
  final String fallbackEmoji;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CustomPackJumpThumb> createState() => _CustomPackJumpThumbState();
}

class _CustomPackJumpThumbState extends State<_CustomPackJumpThumb> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final active = widget.selected;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: active
                  ? p.accentSoft
                  : (_hovered ? p.hoverRow : Colors.transparent),
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: (widget.docId != 0 || widget.fallbackEmoji.isNotEmpty)
                ? AnimatedCustomEmoji(
                    store: widget.store,
                    docId: widget.docId,
                    fallbackEmoji: widget.fallbackEmoji,
                    size: 20,
                    animate: false,
                  )
                : SolarIcon(
                    'emoji_custom',
                    size: 16,
                    color: active
                        ? p.accent
                        : (_hovered ? p.iconPrimary : p.iconSecondary),
                  ),
          ),
        ),
      ),
    );
  }
}

class _AppleEmojiCell extends StatefulWidget {
  const _AppleEmojiCell({
    required this.emoji,
    required this.palette,
    required this.onTap,
    this.hasSkinTones = false,
    this.onSecondaryOrLongPress,
  });

  final String emoji;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final bool hasSkinTones;
  final VoidCallback? onSecondaryOrLongPress;

  @override
  State<_AppleEmojiCell> createState() => _AppleEmojiCellState();
}

class _AppleEmojiCellState extends State<_AppleEmojiCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.92,
      onTap: widget.onTap,
      onLongPress: widget.onSecondaryOrLongPress,
      onSecondaryTapUp: widget.onSecondaryOrLongPress != null
          ? (_) => widget.onSecondaryOrLongPress!()
          : null,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Container(
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: AppleEmojiGlyph(
              emoji: widget.emoji,
              size: 26,
            ),
          ),
          if (widget.hasSkinTones)
            Positioned(
              right: 3,
              bottom: 3,
              child: Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: p.textMuted.withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CustomEmojiCell extends StatefulWidget {
  const _CustomEmojiCell({
    required this.store,
    required this.item,
    required this.palette,
    required this.animate,
    required this.onTap,
  });

  final ChatStore store;
  final CustomEmojiEntryItem item;
  final ExteraPalette palette;
  final bool animate;
  final VoidCallback onTap;

  @override
  State<_CustomEmojiCell> createState() => _CustomEmojiCellState();
}

class _CustomEmojiCellState extends State<_CustomEmojiCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.92,
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: Container(
        decoration: BoxDecoration(
          color: _hovered ? p.hoverRow : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: AnimatedCustomEmoji(
          store: widget.store,
          docId: widget.item.docId,
          fallbackEmoji: widget.item.emoji,
          size: 26,
          animate: widget.animate,
        ),
      ),
    );
  }
}

class _CloseIconBtn extends StatefulWidget {
  const _CloseIconBtn({
    required this.palette,
    required this.onTap,
  });

  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_CloseIconBtn> createState() => _CloseIconBtnState();
}

class _CloseIconBtnState extends State<_CloseIconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: 'Close',
      child: ExteraSpringTap(
        pressScale: 0.92,
        onTap: widget.onTap,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: SolarIcon(
            'close',
            size: 15,
            color: _hovered ? p.iconPrimary : p.iconSecondary,
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.title,
    required this.palette,
    required this.fontFamily,
  });

  final String title;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        color: palette.textSecondary,
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        fontFamily: fontFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
      ),
    );
  }
}

class _CustomEmojiPackSection {
  const _CustomEmojiPackSection({
    required this.id,
    required this.accessHash,
    required this.title,
    required this.shortName,
    required this.thumbDocId,
    required this.items,
    required this.isInstalled,
    required this.isFeatured,
  });

  final int id;
  final int accessHash;
  final String title;
  final String shortName;
  final int thumbDocId;
  final List<CustomEmojiEntryItem> items;
  final bool isInstalled;
  final bool isFeatured;
}
