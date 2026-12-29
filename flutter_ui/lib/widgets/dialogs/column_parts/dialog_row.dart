part of '../../dialogs_column.dart';

class _DialogRow extends StatefulWidget {
  const _DialogRow({
    super.key,
    required this.store,
    required this.dialog,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.selected,
    required this.onTap,
  });

  final ChatStore store;
  final DialogItem dialog;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_DialogRow> createState() => _DialogRowState();
}

class _DialogRowState extends State<_DialogRow> {
  static String _formatDialogTtlBadge(int seconds) {
    if (seconds <= 0) return '';
    if (seconds >= 365 * 86400) {
      return '${(seconds / (365 * 86400)).round()}y';
    }
    if (seconds >= 86400) return '${(seconds / 86400).round()}d';
    if (seconds >= 3600) return '${(seconds / 3600).round()}h';
    if (seconds >= 60) return '${(seconds / 60).round()}m';
    return '${seconds}s';
  }
  bool _hovered = false;
  double _rawSwipeDx = 0.0;
  double _swipeOffset = 0.0;
  bool _swipeDragging = false;
  bool _swipeThresholdHit = false;

  static final RegExp _invisibleSenderChars = RegExp(
    r'[\p{Z}\p{Cf}\p{Cc}\u2800\u3164\u115F\u1160\u034F\uFE00-\uFE0F\uFFA0]+',
    unicode: true,
  );

  bool _hasVisibleSenderName(String name) =>
      name.replaceAll(_invisibleSenderChars, '').isNotEmpty;

  String _initialsFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return '?';
    }
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  static const double _kSwipeTrigger = 56.0;

  @override
  Widget build(BuildContext context) {
    final d = widget.dialog;
    final p = widget.palette;
    final c = widget.config;
    final kindIcon = c.showChatTypeIcons ? _peerKindIcon(d.peerKind) : null;
    final showInlineBotIcon = d.peerKind == 'bot' && !c.showChatTypeIcons;
    final isSolid = c.selectedRowStyle == SelectedRowStyle.telegramSolid;
    final selectedSolid = widget.selected && isSolid;

    final bg = widget.selected
        ? (isSolid ? p.selectedRowSolid : p.selectedRowSoft)
        : (_hovered ? p.hoverRow : Colors.transparent);

    final titleColor = selectedSolid ? Colors.white : p.textPrimary;
    final previewColor =
        selectedSolid ? Colors.white.withValues(alpha: 0.90) : p.textSecondary;
    final senderColor = selectedSolid ? Colors.white : p.textPrimary;
    final bool hasUnmutedUnread = d.unreadCount > 0 && !d.isMuted;
    final Color metaColor;
    final FontWeight timeWeight;
    if (selectedSolid) {
      metaColor = Colors.white.withValues(alpha: 0.88);
      timeWeight = d.unreadCount > 0 ? FontWeight.w500 : FontWeight.w400;
    } else if (d.unreadCount > 0) {
      metaColor = hasUnmutedUnread ? p.accent : p.textMuted;
      timeWeight = FontWeight.w500;
    } else {
      metaColor = p.textMuted;
      timeWeight = FontWeight.w400;
    }
    final kindIconColor =
        selectedSolid ? Colors.white.withValues(alpha: 0.92) : p.textSecondary;
    final checkColor =
        selectedSolid ? Colors.white : (d.lastRead ? p.accent : p.textMuted);

    final forumTopics = resolveForumRowTopics(widget.store, d);
    final isThreeLineForum = d.isForum && forumTopics.isNotEmpty;
    final unreadReactions = d.unreadReactionsCount > 0
        ? d.unreadReactionsCount
        : forumCachedUnreadReactions(widget.store, d);
    final previewMaxLines =
        isThreeLineForum ? 1 : (c.useThreeLinesLayout ? 2 : 1);
    final isGroup =
        d.peerKind == 'group' && d.peerId != widget.store.session.selfId;
    final hasSender = isGroup && _hasVisibleSenderName(d.lastSenderName);
    final showYouPrefix = isGroup && d.lastOut;
    final showPeerSender = hasSender && !d.lastOut;
    final senderPrefixText = showYouPrefix
        ? 'You: '
        : (showPeerSender
            ? '${c.filterZalgo ? stripZalgo(d.lastSenderName) : d.lastSenderName}: '
            : '');
    final showMiniAvatar = showPeerSender && c.senderMiniAvatars;
    final animateCe = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);
    final showMediaThumb = !c.ayuStreamerMode && d.lastMediaKind.isNotEmpty;
    final rawDraft = d.draftText.replaceAll(RegExp(r'\s+'), ' ').trim();
    final draftSnippet = rawDraft.isEmpty
        ? ''
        : (c.ayuStreamerMode
            ? widget.store.redactForStreamer(
                rawDraft,
                fallback: 'Draft hidden',
              )
            : (c.filterZalgo ? stripZalgo(rawDraft) : rawDraft));
    final previewText = c.ayuStreamerMode
        ? widget.store.redactForStreamer(
            d.lastPreview,
            fallback: 'Message hidden',
          )
        : (c.filterZalgo ? stripZalgo(d.lastPreview) : d.lastPreview);

    final previewStyle = TextStyle(
      color: previewColor,
      fontSize: 13.2,
      height: 1.26,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    final senderPrefixStyle = previewStyle.copyWith(
      color: senderColor,
      fontWeight: FontWeight.w500,
    );

    Widget buildStaticPreview() {
      if (draftSnippet.isNotEmpty) {
        return Text.rich(
          TextSpan(
            children: <InlineSpan>[
              TextSpan(
                text: 'Draft: ',
                style: previewStyle.copyWith(
                  color: selectedSolid ? Colors.white : p.danger,
                  fontWeight: FontWeight.w500,
                ),
              ),
              ...buildAppleEmojiSpans(
                draftSnippet,
                style: previewStyle,
              ),
            ],
          ),
          maxLines: previewMaxLines,
          overflow: TextOverflow.ellipsis,
        );
      }
      final richPreviewSpans = c.ayuStreamerMode
          ? buildAppleEmojiSpans(previewText, style: previewStyle)
          : buildRichPreviewSpans(
              store: widget.store,
              text: previewText,
              entities: d.lastMessageEntities,
              style: previewStyle,
              animate: animateCe,
            );
      final miniThumb = showMediaThumb
          ? Padding(
              padding: const EdgeInsets.only(right: 4),
              child: DialogMediaMiniThumb(
                store: widget.store,
                palette: p,
                peerId: d.peerId,
                mediaKind: d.lastMediaKind,
                docId: d.lastMediaDocId,
                msgId: d.lastMediaMsgId,
                size: 16,
                radius: 4,
                iconColor: previewColor,
              ),
            )
          : null;
      final inlineThumbSpan = miniThumb != null
          ? WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: miniThumb,
            )
          : null;
      if (showMiniAvatar) {
        final miniSize = isThreeLineForum ? 16.0 : 18.0;
        return Row(
          crossAxisAlignment: isThreeLineForum
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: EdgeInsets.only(top: isThreeLineForum ? 0 : 1),
              child: PeerAvatar(
                size: miniSize,
                colorIndex: d.lastSenderColorIndex,
                initials: _initialsFor(d.lastSenderName),
                store: widget.store,
                peerId: d.lastSenderId,
                hasAvatar: d.lastSenderHasAvatar,
                avatarCorners: c.avatarCorners,
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    ...buildAppleEmojiSpans(
                      senderPrefixText,
                      style: senderPrefixStyle,
                    ),
                    if (inlineThumbSpan != null) inlineThumbSpan,
                    ...richPreviewSpans,
                  ],
                ),
                maxLines: previewMaxLines,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      } else if (senderPrefixText.isNotEmpty) {
        return Text.rich(
          TextSpan(
            children: <InlineSpan>[
              ...buildAppleEmojiSpans(
                senderPrefixText,
                style: senderPrefixStyle,
              ),
              if (inlineThumbSpan != null) inlineThumbSpan,
              ...richPreviewSpans,
            ],
          ),
          maxLines: previewMaxLines,
          overflow: TextOverflow.ellipsis,
        );
      }
      if (inlineThumbSpan != null) {
        return Text.rich(
          TextSpan(
            children: <InlineSpan>[
              inlineThumbSpan,
              ...richPreviewSpans,
            ],
          ),
          maxLines: previewMaxLines,
          overflow: TextOverflow.ellipsis,
        );
      }
      return Text.rich(
        TextSpan(children: richPreviewSpans),
        maxLines: previewMaxLines,
        overflow: TextOverflow.ellipsis,
      );
    }

    final Widget previewWidget = ValueListenableBuilder<String>(
      valueListenable: widget.store.typingNotifier(d.peerId),
      builder: (context, liveTyping, staticChild) {
        final effectiveTyping =
            widget.store.typingFor(d.peerId, fallback: d.typingText).trim();
        if (effectiveTyping.isNotEmpty) {
          return _LiveTypingPreview(
            text: effectiveTyping,
            color: selectedSolid ? Colors.white : p.accent,
            fontFamily: widget.fontFamily,
          );
        }
        return staticChild!;
      },
      child: buildStaticPreview(),
    );

    final formattedTime = _formatDialogDate(d.lastDate);
    final Widget timeWidget = Text(
      formattedTime,
      style: TextStyle(
        color: metaColor,
        fontSize: 11.5,
        fontWeight: timeWeight,
        fontFamily: widget.fontFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
      ),
    );

    final Widget trailingTimeCluster = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (d.lastOut) ...<Widget>[
          SolarIcon(
            d.lastRead ? 'check_double' : 'check_single',
            size: 13,
            color: checkColor,
          ),
          const SizedBox(width: 3),
        ],
        if (d.isPinned)
          Container(
            height: 17,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              color: metaColor.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(8.5),
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SolarIcon(
                  'list_pin',
                  size: 11.5,
                  color: metaColor,
                ),
                if (formattedTime.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 3),
                  timeWidget,
                ],
              ],
            ),
          )
        else
          timeWidget,
      ],
    );

    // Hug the avatar corner smoothly from square (-1.5px) to full circle (+0.5px).
    final cornerFraction =
        c.avatarCorners.clamp(0.0, ExteraTokens.dialogAvatarSize / 2) /
            (ExteraTokens.dialogAvatarSize / 2);
    final dotOffset = -1.5 + 2.0 * cornerFraction;
    final ringColor = Color.alphaBlend(bg, p.windowBg);
    final dotColor = selectedSolid ? Colors.white : p.onlineDot;

    final isSaved = _isSelfPeer(d.peerId, d.isSelf, widget.store);
    final ttlLabel = !isSaved ? _formatDialogTtlBadge(d.ttlPeriod) : '';
    final displayTitle = isSaved
        ? 'Saved Messages'
        : (c.filterZalgo ? stripZalgo(d.title) : d.title);
    final rowCard = Container(
      margin: isSolid
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      padding: EdgeInsets.symmetric(
        horizontal: isSolid ? 14 : 10,
        vertical: c.useThreeLinesLayout ? 8 : 7,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: isSolid ? BorderRadius.zero : BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: ExteraTokens.dialogAvatarSize,
            height: ExteraTokens.dialogAvatarSize,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                if (isSaved)
                  _savedMessagesBadge(
                    size: ExteraTokens.dialogAvatarSize,
                    palette: p,
                    selectedSolid: selectedSolid,
                  )
                else
                  TickerMode(
                    enabled: widget.store.coreSettings
                        .isAnimationEnabled(PowerSavingBits.chatUserpics),
                    child: d.hasStories && !isSaved
                        ? Container(
                            padding: const EdgeInsets.all(2.0),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                d.isForum && !c.singleCornerRadius
                                    ? (c.avatarCorners * 0.42 + 2.0)
                                    : (ExteraTokens.dialogAvatarSize * 0.5 + 2.0),
                              ),
                              border: Border.all(
                                color: d.hasUnreadStories
                                    ? (selectedSolid ? Colors.white : p.accent)
                                    : p.textSecondary.withValues(alpha: 0.42),
                                width: 1.8,
                              ),
                            ),
                            child: PeerAvatar(
                              size: ExteraTokens.dialogAvatarSize - 7.6,
                              colorIndex: d.colorIndex,
                              initials: d.initials,
                              store: widget.store,
                              peerId: d.peerId,
                              hasAvatar: d.hasAvatar,
                              avatarCorners: c.avatarCorners,
                              isForum: d.isForum,
                              squareForumAvatars: !c.singleCornerRadius,
                            ),
                          )
                        : PeerAvatar(
                            size: ExteraTokens.dialogAvatarSize,
                            colorIndex: d.colorIndex,
                            initials: d.initials,
                            store: widget.store,
                            peerId: d.peerId,
                            hasAvatar: d.hasAvatar,
                            avatarCorners: c.avatarCorners,
                            isForum: d.isForum,
                            squareForumAvatars: !c.singleCornerRadius,
                          ),
                  ),
                    if (ttlLabel.isNotEmpty)
                      Positioned(
                        right: dotOffset - 2,
                        bottom: dotOffset - 2,
                        child: Container(
                          height: 17,
                          constraints: const BoxConstraints(minWidth: 17),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selectedSolid
                                ? Colors.white
                                : const Color(0xE6222B35),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: ringColor,
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            ttlLabel,
                            textHeightBehavior: const TextHeightBehavior(
                              applyHeightToFirstAscent: false,
                              applyHeightToLastDescent: false,
                            ),
                            style: TextStyle(
                              color: selectedSolid
                                  ? p.selectedRowSolid
                                  : Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              height: 1.0,
                              letterSpacing: -0.2,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      )
                    else if (d.peerKind == 'user' && !isSaved)
                      ValueListenableBuilder<
                          ({bool isOnline, String onlineText})>(
                        valueListenable: widget.store.onlineNotifier(d.peerId),
                        builder: (context, onlineState, _) {
                          final isOnline = widget.store.isPeerOnline(
                            d.peerId,
                            fallback: d.isOnline,
                          );
                          if (!isOnline) {
                            return const SizedBox.shrink();
                          }
                          return Positioned(
                            right: dotOffset,
                            bottom: dotOffset,
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: ringColor,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: dotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Row(
                            children: <Widget>[
                              if (kindIcon != null && !isSaved) ...<Widget>[
                                SolarIcon(
                                  kindIcon,
                                  size: 15,
                                  color: kindIconColor,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: Text.rich(
                                  TextSpan(
                                    children: buildAppleEmojiSpans(
                                      displayTitle,
                                      style: TextStyle(
                                        color: titleColor,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w500,
                                        fontFamily: widget.fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (showInlineBotIcon && !isSaved) ...<Widget>[
                                const SizedBox(width: 4),
                                SolarIcon(
                                  'bot',
                                  size: 13.5,
                                  color: kindIconColor,
                                ),
                              ],
                              if (!isSaved)
                                ValueListenableBuilder<int>(
                                  valueListenable: widget.store.badgesTick,
                                  builder: (_, __, ___) {
                                    final hasAny = d.isVerified ||
                                        d.isPremium ||
                                        d.isScam ||
                                        d.isFake ||
                                        d.emojiStatusDocId != 0 ||
                                        widget.store.exteraBadges.badgeForPeer(
                                              d.peerId,
                                              isChannel: d.peerKind == 'channel',
                                            ) !=
                                            null;
                                    if (!hasAny) {
                                      return const SizedBox.shrink();
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(left: 4),
                                      child: PeerBadgesRow(
                                        store: widget.store,
                                        peerId: d.peerId,
                                        size: 14,
                                        isVerified: d.isVerified,
                                      isPremium: d.isPremium,
                                      isScam: d.isScam,
                                      isFake: d.isFake,
                                      isChannel: d.peerKind == 'channel',
                                      emojiStatusDocId: d.emojiStatusDocId,
                                      color:
                                          selectedSolid ? Colors.white : p.accent,
                                      interactive: false,
                                    ),
                                  );
                                },
                              ),
                              if (d.isMuted) ...<Widget>[
                                const SizedBox(width: 4),
                                SolarIcon(
                                  'list_mute',
                                  size: 12.5,
                                  color: metaColor,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        trailingTimeCluster,
                      ],
                    ),
                    if (isThreeLineForum) ...<Widget>[
                      const SizedBox(height: 3),
                      ForumRowTopicsStrip(
                        store: widget.store,
                        palette: p,
                        fontFamily: widget.fontFamily,
                        topics: forumTopics,
                        selectedSolid: selectedSolid,
                        disableNumberRounding: c.disableNumberRounding,
                      ),
                      const SizedBox(height: 3),
                    ] else
                      SizedBox(height: c.useThreeLinesLayout ? 4 : 5),
                    Row(
                      crossAxisAlignment: (!isThreeLineForum && c.useThreeLinesLayout)
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: <Widget>[
                        Expanded(child: previewWidget),
                        if (d.unreadMentions > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selectedSolid ? Colors.white : p.accent,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '@',
                              textHeightBehavior: const TextHeightBehavior(
                                applyHeightToFirstAscent: false,
                                applyHeightToLastDescent: false,
                              ),
                              style: TextStyle(
                                color: selectedSolid
                                    ? p.selectedRowSolid
                                    : Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                        if (unreadReactions > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selectedSolid ? Colors.white : p.danger,
                              shape: BoxShape.circle,
                            ),
                            child: SolarIcon(
                              'filter_love',
                              size: 11.5,
                              color: selectedSolid
                                  ? p.selectedRowSolid
                                  : Colors.white,
                            ),
                          ),
                        ],
                        if (d.unreadCount > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          ExteraBouncePop(
                            triggerKey: d.unreadCount,
                            child: Container(
                              height: 20,
                              constraints: const BoxConstraints(minWidth: 20),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.5,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: selectedSolid
                                    ? Colors.white
                                    : (d.isMuted ? p.mutedBadge : p.unreadBadge),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _formatUnreadCount(
                                  d.unreadCount,
                                  c.disableNumberRounding,
                                ),
                                textHeightBehavior: const TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                ),
                                style: TextStyle(
                                  color: selectedSolid
                                      ? p.selectedRowSolid
                                      : Colors.white,
                                  fontSize: 11.8,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
    );

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            if ((event.buttons & kMiddleMouseButton) != 0 &&
                widget.config.swipeChatAction != 'none') {
              _performQuickChatAction();
            }
          },
          child: _wrapChatSwipe(
            context,
            ExteraSpringTap(
              pressScale: 0.988,
              onTap: widget.onTap,
              onSecondaryTapUp: (details) =>
                  _openContextMenu(context, details.globalPosition),
              child: rowCard,
            ),
          ),
        ),
      ),
    );
  }

  void _setState(VoidCallback fn) => setState(fn);
}
