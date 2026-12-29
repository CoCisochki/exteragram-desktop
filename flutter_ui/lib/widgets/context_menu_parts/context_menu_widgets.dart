part of '../message_context_menu.dart';

class _EmojiSetRef {
  const _EmojiSetRef({
    required this.id,
    required this.accessHash,
    required this.shortName,
    required this.title,
  });

  final int id;
  final int accessHash;
  final String shortName;
  final String title;
}

class _CustomEmojiSetSummary {
  const _CustomEmojiSetSummary({
    required this.docIds,
    required this.matchedSets,
  });

  final List<int> docIds;
  final List<_EmojiSetRef> matchedSets;
}

class _CustomEmojiSetsFooter extends StatefulWidget {
  const _CustomEmojiSetsFooter({
    required this.palette,
    required this.fontFamily,
    required this.setCount,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final int setCount;
  final VoidCallback onTap;

  @override
  State<_CustomEmojiSetsFooter> createState() => _CustomEmojiSetsFooterState();
}

class _CustomEmojiSetsFooterState extends State<_CustomEmojiSetsFooter> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final setLabel =
        widget.setCount == 1 ? '1 set' : '${widget.setCount} sets';
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text.rich(
            TextSpan(
              text: 'This message contains emoji from ',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 11.8,
                fontWeight: FontWeight.w500,
                height: 1.3,
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
              children: <InlineSpan>[
                TextSpan(
                  text: setLabel,
                  style: TextStyle(
                    color: p.accent,
                    fontWeight: FontWeight.w600,
                    decoration: _hovered
                        ? TextDecoration.underline
                        : TextDecoration.none,
                    decorationColor: p.accent,
                  ),
                ),
                const TextSpan(text: '.'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuActionSpec {
  const _MenuActionSpec({
    required this.icon,
    required this.label,
    required this.color,
    required this.hoverColor,
    required this.onTap,
  });

  final String icon;
  final String label;
  final Color color;
  final Color hoverColor;
  final VoidCallback onTap;
}

class _CascadeMenuItem extends StatelessWidget {
  const _CascadeMenuItem({
    required this.controller,
    required this.index,
    required this.totalCount,
    required this.curve,
    required this.child,
  });

  final Animation<double> controller;
  final int index;
  final int totalCount;
  final Curve curve;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final delayMs = math.min(index * 12, 96);
    const totalMs = 300.0;
    final start = (delayMs / totalMs).clamp(0.0, 0.72);
    final end = ((delayMs + 190.0) / totalMs).clamp(start + 0.05, 1.0);
    final span = math.max(0.01, end - start);
    return AnimatedBuilder(
      animation: controller,
      builder: (_, itemChild) {
        final raw = ((controller.value - start) / span).clamp(0.0, 1.0);
        final t = curve.transform(raw).clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * 6.0),
            child: itemChild,
          ),
        );
      },
      child: child,
    );
  }
}

class _StarReactionButton extends StatefulWidget {
  const _StarReactionButton({
    required this.palette,
    required this.active,
    required this.onTap,
  });

  final ExteraPalette palette;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_StarReactionButton> createState() => _StarReactionButtonState();
}

class _StarReactionButtonState extends State<_StarReactionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    const starGold = Color(0xFFF5A623);
    return Tooltip(
      message: 'Star Reaction',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: widget.active
                  ? starGold.withValues(alpha: 0.22)
                  : (_hovered
                      ? starGold.withValues(alpha: 0.14)
                      : Colors.transparent),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const SolarIcon(
              'star',
              size: 24,
              color: starGold,
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuReactionsSummaryRow extends StatefulWidget {
  const _MenuReactionsSummaryRow({
    required this.palette,
    required this.store,
    required this.message,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatStore store;
  final ChatMessage message;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_MenuReactionsSummaryRow> createState() =>
      _MenuReactionsSummaryRowState();
}

class _MenuReactionsSummaryRowState extends State<_MenuReactionsSummaryRow> {
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    final msg = widget.message;
    final current = widget.store.reactionsList;
    if (msg.peerId != 0 &&
        msg.msgId > 0 &&
        msg.canViewReactions &&
        (current.peerId != msg.peerId || current.msgId != msg.msgId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.store.loadMessageReactionsList(msg.peerId, msg.msgId);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final total =
        widget.message.reactions.fold<int>(0, (sum, r) => sum + r.count);
    final preview = widget.message.reactions.take(4).toList(growable: false);
    final animateCe = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);

    return ListenableBuilder(
      listenable: widget.store.messagesTick,
      builder: (context, _) {
        final listState = widget.store.reactionsList;
        final matchingReactors = (listState.peerId == widget.message.peerId &&
                listState.msgId == widget.message.msgId)
            ? listState.items
                .where((r) => r.peerId != 0)
                .take(3)
                .toList(growable: false)
            : const <MessagePeerReactionItem>[];

        return ExteraSpringTap(
          pressScale: 0.97,
          onTap: widget.onTap,
          onHoverChanged: (v) => setState(() => _hovered = v),
          child: Container(
            height: 36,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(100),
            ),
            child: Row(
              children: <Widget>[
                for (final r in preview) ...<Widget>[
                  if (r.customId != 0)
                    AnimatedCustomEmoji(
                      store: widget.store,
                      docId: r.customId,
                      fallbackEmoji:
                          (r.emoji.isNotEmpty && r.emoji != '*') ? r.emoji : '',
                      size: 16,
                      animate: animateCe,
                    )
                  else if (r.emoji == '*' || r.emoji.isEmpty)
                    const SolarIcon(
                      'star',
                      size: 14,
                      color: Color(0xFFF5A623),
                    )
                  else
                    AppleEmojiGlyph(emoji: r.emoji, size: 16),
                  const SizedBox(width: 3),
                ],
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    total == 1 ? '1 Reaction' : '$total Reactions',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                if (matchingReactors.isNotEmpty) ...<Widget>[
                  SizedBox(
                    width: 20.0 + (matchingReactors.length - 1) * 13.0,
                    height: 20.0,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        for (var i = matchingReactors.length - 1;
                            i >= 0;
                            i--)
                          Positioned(
                            right: (matchingReactors.length - 1 - i) * 13.0,
                            top: 0,
                            child: Container(
                              padding: const EdgeInsets.all(1.5),
                              decoration: BoxDecoration(
                                color: p.elevatedBg,
                                shape: BoxShape.circle,
                              ),
                              child: PeerAvatar(
                                size: 17,
                                colorIndex: matchingReactors[i].colorIndex,
                                initials: matchingReactors[i].initials,
                                store: widget.store,
                                peerId: matchingReactors[i].peerId,
                                hasAvatar: matchingReactors[i].hasAvatar,
                                avatarCorners: 28.0,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                SolarIcon('chevron_right', size: 14, color: p.iconSecondary),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ExpandReactionsButton extends StatefulWidget {
  const _ExpandReactionsButton({
    required this.palette,
    required this.onTap,
  });

  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_ExpandReactionsButton> createState() => _ExpandReactionsButtonState();
}

class _ExpandReactionsButtonState extends State<_ExpandReactionsButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: 'More reactions',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : p.textPrimary.withValues(alpha: 0.06),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              'add',
              size: 16,
              color: _hovered ? p.iconPrimary : p.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickReactionButton extends StatefulWidget {
  const _QuickReactionButton({
    required this.store,
    required this.item,
    required this.selected,
    required this.accentSoft,
    required this.hoverColor,
    required this.duration,
    required this.curve,
    required this.onTap,
  });

  final ChatStore store;
  final ReactionOptionItem item;
  final bool selected;
  final Color accentSoft;
  final Color hoverColor;
  final Duration duration;
  final Curve curve;
  final VoidCallback onTap;

  @override
  State<_QuickReactionButton> createState() => _QuickReactionButtonState();
}

class _QuickReactionButtonState extends State<_QuickReactionButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed ? 0.88 : (_hovered ? 1.24 : 1.0);
    final item = widget.item;
    final animateCe = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: widget.selected
                ? widget.accentSoft
                : (_hovered ? widget.hoverColor : Colors.transparent),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: AnimatedScale(
            scale: scale,
            duration: widget.duration,
            curve: widget.curve,
            child: item.customId != 0
                ? AnimatedCustomEmoji(
                    store: widget.store,
                    docId: item.customId,
                    fallbackEmoji: item.emoji,
                    size: 24,
                    animate: animateCe,
                  )
                : AppleEmojiGlyph(
                    emoji: item.emoji,
                    size: 24,
                  ),
          ),
        ),
      ),
    );
  }
}

class _QuickIconButton extends StatefulWidget {
  const _QuickIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.hoverColor,
    required this.onTap,
    this.enabled = true,
  });

  final String icon;
  final String tooltip;
  final Color color;
  final Color hoverColor;
  final VoidCallback onTap;
  final bool enabled;

  @override
  State<_QuickIconButton> createState() => _QuickIconButtonState();
}

class _QuickIconButtonState extends State<_QuickIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = widget.enabled
        ? widget.color
        : widget.color.withValues(alpha: 0.36);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor:
            widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) {
          if (widget.enabled) {
            setState(() => _hovered = true);
          }
        },
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onTap : null,
          child: Container(
            width: 40,
            height: 36,
            decoration: BoxDecoration(
              color: (_hovered && widget.enabled)
                  ? widget.hoverColor
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(100),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 19,
              color: effectiveColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuActionRow extends StatefulWidget {
  const _MenuActionRow({
    required this.icon,
    required this.label,
    required this.color,
    required this.hoverColor,
    required this.fontFamily,
    required this.onTap,
  });

  final String icon;
  final String label;
  final Color color;
  final Color hoverColor;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_MenuActionRow> createState() => _MenuActionRowState();
}

class _MenuActionRowState extends State<_MenuActionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return ExteraSpringTap(
      pressScale: 0.97,
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: Container(
        height: 38,
        margin: const EdgeInsets.symmetric(horizontal: 5),
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: _hovered ? widget.hoverColor : Colors.transparent,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          children: <Widget>[
            SolarIcon(widget.icon, size: 20, color: widget.color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: widget.color,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuCurrencyConversionRow extends StatefulWidget {
  const _MenuCurrencyConversionRow({
    required this.palette,
    required this.match,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final CurrencyMatch match;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_MenuCurrencyConversionRow> createState() =>
      _MenuCurrencyConversionRowState();
}

class _MenuCurrencyConversionRowState
    extends State<_MenuCurrencyConversionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.97,
      onTap: widget.onTap,
      onHoverChanged: (v) => setState(() => _hovered = v),
      child: Container(
        height: 38,
        margin: const EdgeInsets.symmetric(horizontal: 5),
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: _hovered ? p.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          children: <Widget>[
            SolarIcon('filter_money', size: 17, color: p.accent),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                widget.match.formattedResult,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.3,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 84),
              child: Text(
                widget.match.rawText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            const SizedBox(width: 6),
            SolarIcon('copy', size: 14, color: p.iconSecondary),
          ],
        ),
      ),
    );
  }
}
