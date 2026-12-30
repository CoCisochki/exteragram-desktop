part of '../chat_view.dart';

class _AlbumBubble extends StatelessWidget {
  const _AlbumBubble({
    required this.album,
    required this.isFirstInGroup,
    required this.isLastInGroup,
    required this.isGroup,
    this.isChannel = false,
    required this.palette,
    required this.store,
    required this.searchHighlight,
    required this.selectionMode,
    required this.selectedMsgIds,
    required this.onToggleSelectItem,
    required this.onReply,
    required this.onOpenTile,
    this.onJumpToReply,
    this.onSwitchInline,
  });

  final List<ChatMessage> album;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final bool isGroup;
  final bool isChannel;
  final ExteraPalette palette;
  final ChatStore store;
  final String searchHighlight;
  final bool selectionMode;
  final Set<int> selectedMsgIds;
  final ValueChanged<int> onToggleSelectItem;
  final ValueChanged<ChatMessage> onReply;
  final ValueChanged<ChatMessage> onOpenTile;
  final ValueChanged<int>? onJumpToReply;
  final ValueChanged<String>? onSwitchInline;

  static const double _kAlbumMaxWidth = 344.0;
  static const double _kAlbumGutter = 2.0;

  double _aspectRatio(ChatMessage m) {
    if (m.mediaWidth > 0 && m.mediaHeight > 0) {
      return (m.mediaWidth / m.mediaHeight).clamp(0.45, 2.2);
    }
    return 1.15;
  }

  int _flexFor(ChatMessage m) => (_aspectRatio(m) * 100).round().clamp(45, 220);

  BorderRadius _bubbleCornerRadius(
    ExteraConfig config,
    bool isOut,
    bool hasTail,
  ) {
    final outerValue = config.bubbleRadius;
    final joinedValue = math.min(5.0, outerValue);
    final outer = Radius.circular(outerValue);
    final joined = Radius.circular(joinedValue);
    final senderBottom = hasTail
        ? Radius.zero
        : (isLastInGroup ? outer : joined);
    if (isOut) {
      return BorderRadius.only(
        topLeft: outer,
        bottomLeft: outer,
        topRight: isFirstInGroup ? outer : joined,
        bottomRight: senderBottom,
      );
    }
    return BorderRadius.only(
      topRight: outer,
      bottomRight: outer,
      topLeft: isFirstInGroup ? outer : joined,
      bottomLeft: senderBottom,
    );
  }

  BorderRadius _mediaOuterRadius(
    BorderRadius bubbleRadius, {
    required bool hasHeaderAbove,
    required bool hasFooterBelow,
  }) {
    return BorderRadius.only(
      topLeft: hasHeaderAbove ? Radius.zero : bubbleRadius.topLeft,
      topRight: hasHeaderAbove ? Radius.zero : bubbleRadius.topRight,
      bottomLeft: hasFooterBelow ? Radius.zero : bubbleRadius.bottomLeft,
      bottomRight: hasFooterBelow ? Radius.zero : bubbleRadius.bottomRight,
    );
  }

  String _initialsFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return '?';
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    final first = String.fromCharCode(parts.first.runes.first);
    if (parts.length >= 2 && parts[1].isNotEmpty) {
      final second = String.fromCharCode(parts[1].runes.first);
      return '$first$second'.toUpperCase();
    }
    return first.toUpperCase();
  }

  String _formatTime(int unixSec, bool withSeconds) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (!withSeconds) {
      return '$hh:$mm';
    }
    final ss = dt.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  List<List<ChatMessage>> _partitionMosaicRows() {
    final n = album.length;
    if (n <= 2) {
      final r0 = _aspectRatio(album[0]);
      final r1 = n == 2 ? _aspectRatio(album[1]) : 1.0;
      if (n == 2 && r0 >= 1.25 && r1 >= 1.25) {
        return <List<ChatMessage>>[
          <ChatMessage>[album[0]],
          <ChatMessage>[album[1]],
        ];
      }
      return <List<ChatMessage>>[album];
    }
    if (n == 3) {
      return <List<ChatMessage>>[
        <ChatMessage>[album[0]],
        <ChatMessage>[album[1], album[2]],
      ];
    }
    if (n == 4) {
      if (_aspectRatio(album[0]) >= 1.45) {
        return <List<ChatMessage>>[
          <ChatMessage>[album[0]],
          <ChatMessage>[album[1], album[2], album[3]],
        ];
      }
      return <List<ChatMessage>>[
        <ChatMessage>[album[0], album[1]],
        <ChatMessage>[album[2], album[3]],
      ];
    }
    final rows = <List<ChatMessage>>[];
    var i = 0;
    if (_aspectRatio(album[0]) >= 1.45) {
      rows.add(<ChatMessage>[album[0]]);
      i = 1;
    }
    while (i < n) {
      final rem = n - i;
      if (rem == 3 || rem == 5 || rem >= 6) {
        rows.add(<ChatMessage>[album[i], album[i + 1], album[i + 2]]);
        i += 3;
      } else if (rem >= 2) {
        rows.add(<ChatMessage>[album[i], album[i + 1]]);
        i += 2;
      } else {
        rows.add(<ChatMessage>[album[i]]);
        i += 1;
      }
    }
    return rows;
  }

  double _rowHeightFor(List<ChatMessage> row, int totalRows) {
    final sumRatio = row.fold<double>(0.0, (s, m) => s + _aspectRatio(m));
    final natural = (_kAlbumMaxWidth - (_kAlbumGutter * (row.length - 1))) /
        math.max(0.5, sumRatio);
    if (totalRows == 1) {
      return natural.clamp(144.0, 260.0);
    }
    if (row.length == 1) {
      return natural.clamp(130.0, 210.0);
    }
    if (row.length == 2) {
      return natural.clamp(112.0, 178.0);
    }
    return natural.clamp(92.0, 142.0);
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final config = store.config;
    final first = album.first;
    final last = album.last;
    final isOut = first.isOut;
    final textColor = isOut ? p.outText : p.textPrimary;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final captionMessages = album
        .where((m) => m.text.isNotEmpty)
        .toList(growable: false);
    final hasCaption = captionMessages.isNotEmpty;
    ChatMessage? fwdMsg;
    ChatMessage? replyMsg;
    ChatMessage? buttonsMsg;
    ChatMessage? commentMsg;
    ChatMessage? deletedMsg;
    ChatMessage? metaCandidate;
    for (final m in album) {
      if (fwdMsg == null && m.fwdFromName.isNotEmpty) {
        fwdMsg = m;
      }
      if (replyMsg == null && m.replyToMsgId > 0) {
        replyMsg = m;
      }
      if (buttonsMsg == null && m.inlineButtons.isNotEmpty) {
        buttonsMsg = m;
      }
      if (commentMsg == null && m.hasComments && store.activeTopicRootId == 0) {
        commentMsg = m;
      }
      if (deletedMsg == null && m.isDeletedLocally) {
        deletedMsg = m;
      }
      if (metaCandidate == null &&
          (m.viewsCount > 0 ||
              m.editHistoryCount > 0 ||
              m.postAuthor.isNotEmpty)) {
        metaCandidate = m;
      }
    }
    final metaMsg = deletedMsg ?? metaCandidate ?? last;
    final reactionSource = album.firstWhere(
      (m) =>
          m.reactions.isNotEmpty ||
          m.paidReactionsCount > 0 ||
          m.myPaidReactions > 0,
      orElse: () => last,
    );
    final hasReactions = reactionSource.reactions.isNotEmpty;
    final hasPaidReactions = reactionSource.paidReactionsCount > 0 ||
        reactionSource.myPaidReactions > 0 ||
        reactionSource.topPaidReactors.isNotEmpty;
    final hasAnyReactions = hasReactions || hasPaidReactions;

    final showSenderName = isGroup &&
        !isChannel &&
        !isOut &&
        isFirstInGroup &&
        first.fromName.isNotEmpty;
    final hasHeaderAbove =
        showSenderName || fwdMsg != null || replyMsg != null;
    final hasFooterBelow = hasCaption || hasAnyReactions || commentMsg != null;
    final tailsEnabled = !config.removeMessageTail;
    final hasTail = tailsEnabled && isLastInGroup && hasFooterBelow;
    final bubbleRadius = _bubbleCornerRadius(config, isOut, hasTail);
    final mediaRadius = _mediaOuterRadius(
      bubbleRadius,
      hasHeaderAbove: hasHeaderAbove,
      hasFooterBelow: hasFooterBelow,
    );
    final timeStr = _formatTime(metaMsg.date, config.formatTimeWithSeconds);

    Widget buildTile(ChatMessage item, {required bool showOverlayTime}) {
      return _AlbumPhotoTile(
        message: item,
        palette: p,
        config: config,
        store: store,
        textColor: textColor,
        showOverlayTime: showOverlayTime,
        timeText: timeStr,
        isOut: isOut,
        isEdited: metaMsg.editDate > 0,
        isRead: metaMsg.isRead,
        viewsCount: metaMsg.viewsCount,
        isDeleted: metaMsg.isDeletedLocally,
        disableNumberRounding: config.disableNumberRounding,
        replaceEditedWithIcon: config.replaceEditedWithIcon,
        fontFamily: fontFamily,
        selectionMode: selectionMode,
        selected: selectedMsgIds.contains(item.msgId),
        onTap: selectionMode
            ? () => onToggleSelectItem(item.msgId)
            : () => onOpenTile(item),
        onReply: () => onReply(item),
      );
    }

    final Widget collageBody;
    if (album.length == 3 && _aspectRatio(album[0]) < 0.95) {
      final heroFlex = _flexFor(album[0]).clamp(55, 130);
      collageBody = SizedBox(
        height: 248.0,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              flex: heroFlex,
              child: buildTile(album[0], showOverlayTime: false),
            ),
            const SizedBox(width: _kAlbumGutter),
            Expanded(
              flex: 100,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: buildTile(album[1], showOverlayTime: false),
                  ),
                  const SizedBox(height: _kAlbumGutter),
                  Expanded(
                    child: buildTile(
                      album[2],
                      showOverlayTime: !hasFooterBelow,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      final rows = _partitionMosaicRows();
      collageBody = Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var r = 0; r < rows.length; r++) ...<Widget>[
            if (r > 0) const SizedBox(height: _kAlbumGutter),
            SizedBox(
              height: _rowHeightFor(rows[r], rows.length),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var c = 0; c < rows[r].length; c++) ...<Widget>[
                    if (c > 0) const SizedBox(width: _kAlbumGutter),
                    Expanded(
                      flex: _flexFor(rows[r][c]),
                      child: buildTile(
                        rows[r][c],
                        showOverlayTime: !hasFooterBelow &&
                            r == rows.length - 1 &&
                            c == rows[r].length - 1,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    }

    final mosaic = ClipRRect(
      borderRadius: mediaRadius,
      child: collageBody,
    );

    final showBubbleBox = hasHeaderAbove || hasFooterBelow;
    final lightIncomingBorder = !isOut && !p.isDark && showBubbleBox;
    final bubbleContent = Container(
      constraints: const BoxConstraints(maxWidth: _kAlbumMaxWidth),
      decoration: showBubbleBox
          ? BoxDecoration(
              color: isOut && p.outBubbleGradientTop != null
                  ? null
                  : (isOut ? p.outBubble : p.inBubble),
              gradient: isOut && p.outBubbleGradientTop != null
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[p.outBubbleGradientTop!, p.outBubble],
                    )
                  : null,
              borderRadius: bubbleRadius,
              border: lightIncomingBorder
                  ? Border.all(color: p.divider, width: 0.75)
                  : null,
            )
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (hasHeaderAbove)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (showSenderName)
                    SelectionContainer.disabled(
                      child: Padding(
                        padding: EdgeInsets.only(
                          bottom: (fwdMsg != null || replyMsg != null) ? 4 : 0,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            Flexible(
                              child: MouseRegion(
                                cursor: first.fromId != 0
                                    ? SystemMouseCursors.click
                                    : MouseCursor.defer,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: first.fromId != 0
                                      ? () => showPeerProfileModal(
                                            context,
                                            store,
                                            peerId: first.fromId,
                                          )
                                      : null,
                                  child: Text.rich(
                                    TextSpan(
                                      children: buildAppleEmojiSpans(
                                        first.fromName,
                                        style: TextStyle(
                                          color: ExteraTokens.peerColor(
                                            first.fromColorIndex,
                                          ),
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                            Builder(
                              builder: (_) {
                                final senderColor = ExteraTokens.peerColor(
                                  first.fromColorIndex,
                                );
                                final cached = first.fromId != 0
                                    ? store.profileFor(first.fromId)
                                    : null;
                                final statusDocId =
                                    first.senderEmojiStatusDocId != 0
                                        ? first.senderEmojiStatusDocId
                                        : (cached?.emojiStatusDocId ?? 0);
                                return Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: PeerBadgesRow(
                                    store: store,
                                    peerId: first.fromId,
                                    peerTitle: first.fromName,
                                    size: 14,
                                    isVerified: cached?.isVerified ?? false,
                                    isPremium: cached?.isPremium ?? false,
                                    isScam: cached?.isScam ?? false,
                                    isFake: cached?.isFake ?? false,
                                    isChannel: cached?.peerKind == 'channel',
                                    emojiStatusDocId: statusDocId,
                                    color: senderColor,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (fwdMsg != null)
                    Builder(
                      builder: (_) {
                        final resolvedFwd = fwdMsg!;
                        return SelectionContainer.disabled(
                          child: Padding(
                            padding: EdgeInsets.only(
                              bottom: replyMsg != null ? 4 : 0,
                            ),
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  if (resolvedFwd.fwdFromPeerId != 0) {
                                    showPeerProfileModal(
                                      context,
                                      store,
                                      peerId: resolvedFwd.fwdFromPeerId,
                                    );
                                  } else {
                                    store.showToast(
                                      'Sender profile is hidden by privacy settings',
                                    );
                                  }
                                },
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    SolarIcon(
                                      'forward',
                                      size: 12,
                                      color: isOut
                                          ? Colors.white.withValues(alpha: 0.85)
                                          : p.accent,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text.rich(
                                        TextSpan(
                                          children: buildAppleEmojiSpans(
                                            'Forwarded from ${resolvedFwd.fwdFromName}',
                                            style: TextStyle(
                                              color: isOut
                                                  ? Colors.white
                                                      .withValues(alpha: 0.9)
                                                  : p.accent,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              fontFamily: fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                          ),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  if (replyMsg != null)
                    BubbleReplyQuote(
                      message: replyMsg,
                      palette: p,
                      config: config,
                      store: store,
                      textColor: textColor,
                      isOut: isOut,
                      forPreview: false,
                      onTap: onJumpToReply != null
                          ? () => onJumpToReply!(replyMsg!.replyToMsgId)
                          : null,
                    ),
                ],
              ),
            ),
          mosaic,
          if (hasCaption)
            Padding(
              padding: EdgeInsets.fromLTRB(
                10,
                6,
                10,
                (hasAnyReactions || commentMsg != null) ? 4 : 6,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SelectionArea(
                    contextMenuBuilder: (context, selectableRegionState) =>
                        const SizedBox.shrink(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (var ci = 0; ci < captionMessages.length; ci++) ...<Widget>[
                          if (ci > 0) const SizedBox(height: 3),
                          _AlbumCaptionRichText(
                            message: captionMessages[ci],
                            palette: p,
                            config: config,
                            store: store,
                            textColor: textColor,
                            isOut: isOut,
                            searchHighlight: searchHighlight,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Align(
                    alignment: Alignment.centerRight,
                    child: BubbleInlineMeta(
                      message: metaMsg,
                      palette: p,
                      config: config,
                      store: store,
                      forPreview: false,
                    ),
                  ),
                ],
              ),
            ),
          if (!hasCaption && (hasAnyReactions || commentMsg != null))
            Padding(
              padding: EdgeInsets.fromLTRB(
                10,
                5,
                10,
                hasAnyReactions ? 0 : 5,
              ),
              child: Align(
                alignment: Alignment.centerRight,
                child: BubbleInlineMeta(
                  message: metaMsg,
                  palette: p,
                  config: config,
                  store: store,
                  forPreview: false,
                ),
              ),
            ),
          if (hasReactions)
            BubbleReactionsRow(
              message: reactionSource,
              palette: p,
              config: config,
              store: store,
              textColor: textColor,
              isOut: isOut,
              isVisualOnly: true,
              metaReserveWidth: 0,
              forPreview: false,
              padding: EdgeInsets.fromLTRB(
                10,
                hasCaption ? 2 : 4,
                10,
                hasPaidReactions ? 4 : 6,
              ),
            ),
          if (hasPaidReactions)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: BubblePaidReactionPill(
                  message: reactionSource,
                  palette: p,
                  config: config,
                  store: store,
                  textColor: textColor,
                  isOut: isOut,
                  forPreview: false,
                ),
              ),
            ),
          if (commentMsg != null)
            Builder(
              builder: (_) {
                final resolvedComment = commentMsg!;
                return SelectionContainer.disabled(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => store.openDiscussion(resolvedComment),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: (isOut ? Colors.white : p.divider)
                                  .withValues(alpha: isOut ? 0.16 : 0.7),
                              width: 0.75,
                            ),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            SolarIcon(
                              'chat_bubble',
                              size: 14,
                              color: isOut
                                  ? Colors.white.withValues(alpha: 0.9)
                                  : p.accent,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                resolvedComment.repliesCount > 0
                                    ? '${formatGroupedInt(resolvedComment.repliesCount)} ${resolvedComment.repliesCount == 1 ? 'Comment' : 'Comments'}'
                                    : 'Leave a comment',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isOut
                                      ? Colors.white.withValues(alpha: 0.95)
                                      : p.accent,
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SolarIcon(
                              'chevron_right',
                              size: 14,
                              color: isOut
                                  ? Colors.white.withValues(alpha: 0.7)
                                  : p.accent,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );

    final Widget bubbleWithButtons;
    if (buttonsMsg != null) {
      final resolvedButtons = buttonsMsg;
      bubbleWithButtons = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _kAlbumMaxWidth),
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              bubbleContent,
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: InlineButtonsStrip(
                  rows: resolvedButtons.inlineButtons,
                  store: store,
                  chatPeerId: resolvedButtons.peerId,
                  botPeerId: resolvedButtons.viaBotId != 0
                      ? resolvedButtons.viaBotId
                      : (resolvedButtons.fromId != 0
                          ? resolvedButtons.fromId
                          : resolvedButtons.peerId),
                  msgId: resolvedButtons.msgId,
                  palette: p,
                  fontFamily: fontFamily,
                  onSwitchInline: onSwitchInline,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      bubbleWithButtons = bubbleContent;
    }

    final topPadding = isFirstInGroup ? 4.0 : 1.25;
    final bottomPadding = isLastInGroup ? 4.0 : 1.25;

    return Padding(
      padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
      child: Align(
        alignment: isOut ? Alignment.centerRight : Alignment.centerLeft,
        child: isGroup && !isChannel && !isOut
            ? Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  SelectionContainer.disabled(
                    child: SizedBox(
                      width: 38,
                      child: isLastInGroup
                          ? Align(
                              alignment: Alignment.bottomLeft,
                              child: MouseRegion(
                                cursor: first.fromId != 0
                                    ? SystemMouseCursors.click
                                    : MouseCursor.defer,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: first.fromId != 0
                                      ? () => showPeerProfileModal(
                                            context,
                                            store,
                                            peerId: first.fromId,
                                          )
                                      : null,
                                  child: PeerAvatar(
                                    size: 32,
                                    colorIndex: first.fromColorIndex,
                                    initials: _initialsFor(first.fromName),
                                    store: store,
                                    peerId: first.fromId,
                                    hasAvatar: first.fromHasAvatar,
                                    avatarCorners: config.avatarCorners,
                                  ),
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
                  Flexible(child: bubbleWithButtons),
                ],
              )
            : bubbleWithButtons,
      ),
    );
  }
}
