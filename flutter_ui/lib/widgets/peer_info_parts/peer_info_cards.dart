part of '../peer_info_panel.dart';

class _TopicInfoHeaderCard extends StatefulWidget {
  const _TopicInfoHeaderCard({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.forumPeerId,
    required this.groupTitle,
    required this.topic,
    required this.isMuted,
    required this.onToggleMute,
    required this.onViewGroupInfo,
    required this.onOpenGroupModal,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final int forumPeerId;
  final String groupTitle;
  final ForumTopicItem topic;
  final bool isMuted;
  final VoidCallback onToggleMute;
  final VoidCallback onViewGroupInfo;
  final VoidCallback onOpenGroupModal;

  @override
  State<_TopicInfoHeaderCard> createState() => _TopicInfoHeaderCardState();
}

class _TopicInfoHeaderCardState extends State<_TopicInfoHeaderCard> {
  static const List<Color> _topicPalette = <Color>[
    Color(0xFF6FB9F0),
    Color(0xFFFFD67E),
    Color(0xFFCB86DB),
    Color(0xFF8EEE98),
    Color(0xFFFF93B2),
    Color(0xFFFB6F5F),
  ];

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final t = widget.topic;
    final topicColor = t.isGeneral
        ? p.accent
        : _topicPalette[t.colorId.abs() % _topicPalette.length];
    final letter = t.title.trim().isNotEmpty
        ? t.title.trim().characters.first.toUpperCase()
        : '#';

    Widget iconWidget;
    if (t.isGeneral) {
      iconWidget = Text(
        '#',
        style: TextStyle(
          color: topicColor,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          height: 1.0,
          fontFamily: widget.fontFamily,
        ),
      );
    } else if (t.iconId != 0) {
      iconWidget = AnimatedCustomEmoji(
        store: widget.store,
        docId: t.iconId,
        fallbackEmoji: letter,
        size: 26,
        animate: widget.store.coreSettings
            .isAnimationEnabled(PowerSavingBits.emojiChat),
        color: topicColor,
      );
    } else {
      iconWidget = Text(
        letter,
        style: TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          height: 1.0,
          fontFamily: widget.fontFamily,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.settingsCard,
          borderRadius: BorderRadius.circular(widget.cardRadius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: (t.isGeneral || t.iconId != 0)
                        ? topicColor.withValues(alpha: 0.16)
                        : topicColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: iconWidget,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                children: buildAppleEmojiSpans(
                                  t.title.isNotEmpty ? t.title : 'Topic',
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: widget.fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (t.closed) ...<Widget>[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: p.danger.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Closed',
                                style: TextStyle(
                                  color: p.danger,
                                  fontSize: 10.2,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: widget.fontFamily,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.groupTitle.isNotEmpty
                            ? 'Topic in ${widget.groupTitle}'
                            : 'Forum Topic',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.2,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    height: 36,
                    radius: 12,
                    icon: widget.isMuted ? 'unmute' : 'mute',
                    label: widget.isMuted ? 'Unmute' : 'Mute',
                    onTap: widget.onToggleMute,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    height: 36,
                    radius: 12,
                    icon: 'group',
                    label: 'Group',
                    onTap: widget.onViewGroupInfo,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onOpenGroupModal,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      SolarIcon('external', size: 13, color: p.accent),
                      const SizedBox(width: 5),
                      Text(
                        'Open Group Profile',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 12.0,
                          fontWeight: FontWeight.w600,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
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

class _SelectableBioRow extends StatefulWidget {
  const _SelectableBioRow({
    required this.palette,
    required this.label,
    required this.value,
    required this.fontFamily,
    required this.copied,
    required this.onCopy,
    this.onTap,
  });

  final ExteraPalette palette;
  final String label;
  final String value;
  final String fontFamily;
  final bool copied;
  final VoidCallback onCopy;
  final VoidCallback? onTap;

  @override
  State<_SelectableBioRow> createState() => _SelectableBioRowState();
}

class _SelectableBioRowState extends State<_SelectableBioRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          widget.value,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.0,
                            fontWeight: FontWeight.w400,
                            height: 1.34,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        height: 1.2,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (widget.copied)
                Container(
                  key: const ValueKey<String>('bio_copied'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon('check', size: 13, color: p.accent),
                      const SizedBox(width: 4),
                      Text(
                        'Copied',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.0,
                          fontWeight: FontWeight.w600,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                )
              else
                AnimatedOpacity(
                  opacity: _hovered ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 120),
                  child: _InlineActionIconButton(
                    key: const ValueKey<String>('bio_copy_btn'),
                    tooltip: 'Copy ${widget.label.toLowerCase()}',
                    palette: p,
                    onTap: widget.onCopy,
                    child: SolarIcon(
                      'copy',
                      size: 15,
                      color: p.iconSecondary,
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
