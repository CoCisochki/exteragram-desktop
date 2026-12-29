part of '../composer_bar.dart';

class _MessageEffectTile extends StatefulWidget {
  const _MessageEffectTile({
    required this.palette,
    required this.effect,
    required this.selected,
    required this.locked,
    required this.onTap,
    required this.onSecondaryTap,
  });

  final ExteraPalette palette;
  final MessageEffectItem effect;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;
  final VoidCallback onSecondaryTap;

  @override
  State<_MessageEffectTile> createState() => _MessageEffectTileState();
}

class _MessageEffectTileState extends State<_MessageEffectTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final emoji = widget.effect.emoticon;
    return ExteraSpringTap(
      pressScale: 0.92,
      onTap: widget.onTap,
      onSecondaryTapUp: (_) => widget.onSecondaryTap(),
      onHoverChanged: (h) => setState(() => _hovered = h),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: widget.selected
              ? p.accentSoft
              : (_hovered ? p.hoverRow : p.searchBg.withValues(alpha: 0.55)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: widget.selected
                ? p.accent.withValues(alpha: 0.7)
                : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Opacity(
              opacity: widget.locked ? 0.55 : 1.0,
              child: emoji.isNotEmpty
                  ? AppleEmojiGlyph(emoji: emoji, size: 22)
                  : SolarIcon(
                      'star',
                      size: 18,
                      color: widget.selected ? p.accent : p.iconSecondary,
                    ),
            ),
            if (widget.locked)
              Positioned(
                right: 3,
                bottom: 3,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: p.elevatedBg,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon('premium', size: 9.5, color: p.accent),
                ),
              )
            else if (widget.selected)
              Positioned(
                right: 3,
                top: 3,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: p.accent,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon('check', size: 8, color: p.onAccent),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BotCommandMenuRow extends StatefulWidget {
  const _BotCommandMenuRow({
    required this.palette,
    required this.fontFamily,
    required this.command,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final BotCommandItem command;
  final VoidCallback onTap;

  @override
  State<_BotCommandMenuRow> createState() => _BotCommandMenuRowState();
}

class _BotCommandMenuRowState extends State<_BotCommandMenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.985,
      onTap: widget.onTap,
      onHoverChanged: (h) => setState(() => _hovered = h),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: _hovered ? p.hoverRow : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: <Widget>[
            Text(
              '/${widget.command.command}',
              style: TextStyle(
                color: p.accent,
                fontSize: 12.6,
                fontWeight: FontWeight.w600,
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            if (widget.command.description.isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.command.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.0,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AutocompleteToken {
  const _AutocompleteToken({
    required this.start,
    required this.end,
    required this.trigger,
    required this.query,
  });

  final int start;
  final int end;
  final String trigger;
  final String query;

  String get signature => '$start:$trigger:$query';
}

class _AutocompleteItem {
  const _AutocompleteItem({
    required this.insertText,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String insertText;
  final String title;
  final String subtitle;
  final String icon;
}

class _ComposerAutocompleteHelper {
  static _AutocompleteToken? match(String text, TextSelection selection) {
    if (!selection.isValid || !selection.isCollapsed) {
      return null;
    }
    final cursor = selection.baseOffset.clamp(0, text.length);
    if (cursor == 0) {
      return null;
    }
    var tokenStart = cursor;
    while (tokenStart > 0) {
      final ch = text.codeUnitAt(tokenStart - 1);
      if (ch == 0x20 || ch == 0x0A || ch == 0x09) {
        break;
      }
      tokenStart--;
    }
    if (tokenStart >= cursor) {
      return null;
    }
    final token = text.substring(tokenStart, cursor);
    final trigger = token[0];
    if (trigger != '/' && trigger != '@' && trigger != '#') {
      return null;
    }
    if (trigger == '/' && tokenStart != 0) {
      return null;
    }
    return _AutocompleteToken(
      start: tokenStart,
      end: cursor,
      trigger: trigger,
      query: token.substring(1),
    );
  }
}

class _ComposerAutocompleteOverlay extends StatelessWidget {
  const _ComposerAutocompleteOverlay({
    required this.palette,
    required this.config,
    required this.items,
    required this.selectedIndex,
    required this.onPick,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final List<_AutocompleteItem> items;
  final int selectedIndex;
  final ValueChanged<_AutocompleteItem> onPick;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380, maxHeight: 240),
            child: GlassSurface(
              palette: p,
              baseColor: p.elevatedBg,
              surfaceStyle: config.glassSurfaceStyle,
              outlineStyle: config.glassOutlineStyle,
              borderRadius: BorderRadius.circular(18),
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (var i = 0; i < items.length; i++)
                      _AutocompleteRow(
                        palette: p,
                        fontFamily: fontFamily,
                        item: items[i],
                        selected: i == selectedIndex,
                        onTap: () => onPick(items[i]),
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

class _AutocompleteRow extends StatefulWidget {
  const _AutocompleteRow({
    required this.palette,
    required this.fontFamily,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final _AutocompleteItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_AutocompleteRow> createState() => _AutocompleteRowState();
}

class _AutocompleteRowState extends State<_AutocompleteRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final highlight = widget.selected || _hovered;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: highlight ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              SolarIcon(
                widget.item.icon,
                size: 16,
                color: highlight ? p.accent : p.iconSecondary,
              ),
              const SizedBox(width: 9),
              Text(
                widget.item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (widget.item.subtitle.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.item.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.2,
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

class _ComposerContextMenuItem {
  const _ComposerContextMenuItem({
    this.icon,
    this.subIcon,
    this.glyph,
    this.glyphWeight = FontWeight.w600,
    this.glyphItalic = false,
    this.glyphUnderline = false,
    this.glyphStrike = false,
    this.glyphMono = false,
    required this.label,
    this.shortcut = '',
    required this.onTap,
  });

  final String? icon;
  final String? subIcon;
  final String? glyph;
  final FontWeight glyphWeight;
  final bool glyphItalic;
  final bool glyphUnderline;
  final bool glyphStrike;
  final bool glyphMono;
  final String label;
  final String shortcut;
  final VoidCallback onTap;
}

class _ComposerMenuRow extends StatefulWidget {
  const _ComposerMenuRow({
    required this.palette,
    required this.fontFamily,
    required this.item,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final _ComposerContextMenuItem item;

  @override
  State<_ComposerMenuRow> createState() => _ComposerMenuRowState();
}

class _ComposerMenuRowState extends State<_ComposerMenuRow> {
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
        onTap: item.onTap,
        child: Container(
          height: 30,
          margin: const EdgeInsets.symmetric(horizontal: 5),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 18,
                height: 18,
                child: Center(
                  child: item.icon != null
                      ? (item.subIcon != null
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: <Widget>[
                                  Positioned(
                                    left: 0,
                                    top: 1,
                                    child: SolarIcon(
                                      item.icon!,
                                      size: 13,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: SolarIcon(
                                      item.subIcon!,
                                      size: 9.5,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : SolarIcon(item.icon!, size: 17, color: p.textPrimary))
                      : Text(
                          item.glyph ?? '',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: item.glyphMono ? 11.5 : 13.5,
                            fontWeight: item.glyphWeight,
                            fontStyle: item.glyphItalic
                                ? FontStyle.italic
                                : FontStyle.normal,
                            decoration: item.glyphStrike
                                ? TextDecoration.lineThrough
                                : (item.glyphUnderline
                                    ? TextDecoration.underline
                                    : TextDecoration.none),
                            fontFamily: item.glyphMono
                                ? ExteraTypography.monoFamily
                                : widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w500,
                    decoration: TextDecoration.none,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              if (item.shortcut.isNotEmpty) ...<Widget>[
                const SizedBox(width: 6),
                Text(
                  item.shortcut,
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 11.0,
                    decoration: TextDecoration.none,
                    fontFamily: widget.fontFamily,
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

class _AttachMenuRow extends StatefulWidget {
  const _AttachMenuRow({
    required this.icon,
    required this.label,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final String icon;
  final String label;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_AttachMenuRow> createState() => _AttachMenuRowState();
}

class _AttachMenuRowState extends State<_AttachMenuRow> {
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
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              SolarIcon(
                widget.icon,
                size: 18,
                color: _hovered ? p.accent : p.iconSecondary,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.3,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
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

class _SendAsPeerRow extends StatefulWidget {
  const _SendAsPeerRow({
    required this.item,
    required this.isChosen,
    required this.palette,
    required this.store,
    required this.fontFamily,
    required this.onTap,
  });

  final SendAsPeerItem item;
  final bool isChosen;
  final ExteraPalette palette;
  final ChatStore store;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_SendAsPeerRow> createState() => _SendAsPeerRowState();
}

class _SendAsPeerRowState extends State<_SendAsPeerRow> {
  bool _hovered = false;

  static String _initials(String title) {
    final parts = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .toList();
    if (parts.isEmpty) {
      return '?';
    }
    return parts.map((p) => p[0].toUpperCase()).join();
  }

  static String _formatSubscribers(int count) {
    if (count == 1) {
      return '1 subscriber';
    }
    if (count >= 1000000) {
      final m = count / 1000000.0;
      final str = m >= 10 ? m.toStringAsFixed(0) : m.toStringAsFixed(1);
      return '${str.endsWith('.0') ? str.substring(0, str.length - 2) : str}M subscribers';
    }
    if (count >= 1000) {
      final k = count / 1000.0;
      final str = k >= 10 ? k.toStringAsFixed(0) : k.toStringAsFixed(1);
      return '${str.endsWith('.0') ? str.substring(0, str.length - 2) : str}K subscribers';
    }
    return '$count subscribers';
  }

  String _resolveSubtitle(SendAsPeerItem item) {
    final selfId = widget.store.session.selfId;
    if (selfId != 0 && item.peerId == selfId) {
      return 'Personal account';
    }
    final members = widget.store.profileFor(item.peerId)?.membersCount ?? 0;
    if (members > 0) {
      return _formatSubscribers(members);
    }
    final raw = item.subtitle.trim();
    final lower = raw.toLowerCase();
    if (lower.contains('subscriber') || lower.contains('member')) {
      return raw;
    }
    if (raw.isEmpty || raw.startsWith('@')) {
      return 'Channel';
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final title = item.title.trim().isNotEmpty ? item.title.trim() : 'Account';
    final subtitle = _resolveSubtitle(item);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          color: _hovered ? p.hoverRow : Colors.transparent,
          child: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: widget.isChosen
                      ? Border.all(color: p.accent, width: 1.8)
                      : Border.all(color: Colors.transparent, width: 1.8),
                ),
                child: PeerAvatar(
                  size: 36,
                  colorIndex: item.peerId,
                  initials: _initials(title),
                  avatarCorners: 28.0,
                  store: widget.store,
                  peerId: item.peerId,
                  hasAvatar: item.peerId != 0,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          title,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w500,
                            height: 1.18,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1.5),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.8,
                          height: 1.15,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (item.isPremiumRequired) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: SolarIcon(
                      'premium',
                      size: 12,
                      color: p.accent,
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
