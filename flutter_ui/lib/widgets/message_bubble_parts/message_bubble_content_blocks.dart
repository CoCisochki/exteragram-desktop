part of '../message_bubble.dart';

extension _MessageBubbleContentBlocks on _MessageBubbleState {
  Widget _buildSegmentWidget({
    required ChatMessage msg,
    required _MessageSegment segment,
    required ExteraPalette p,
    required ExteraConfig config,
    required Color textColor,
    required bool isOut,
    required double maxInnerWidth,
    required Widget? inlineMeta,
    required bool forPreview,
  }) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    switch (segment) {
      case _TextSegment():
        final textStyle = TextStyle(
          color: textColor,
          fontSize: config.messageFontSize,
          height: 1.26,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        );
        final richText = Text.rich(
          _buildFormattedTextSpan(
            msg,
            p,
            config,
            textColor,
            isOut,
            rangeStart: segment.start,
            rangeEnd: segment.end,
            forPreview: forPreview,
          ),
          style: textStyle,
        );
        final Widget textNode;
        if (inlineMeta == null) {
          textNode = richText;
        } else {
          final slice = msg.text.substring(
            segment.start.clamp(0, msg.text.length),
            segment.end.clamp(0, msg.text.length),
          );
          textNode = BubbleTextWithMeta(
            text: richText,
            meta: inlineMeta,
            maxTextWidth: maxInnerWidth,
            lastLineIntrinsicWidth:
                _measureLastLineIntrinsicWidth(slice, textStyle),
          );
        }
        return textNode;
      case _BlockquoteSegment():
        return BubbleBlockquoteCard(
          quoteText: msg.text.substring(segment.start, segment.end),
          formattedSpan: _buildFormattedTextSpan(
            msg,
            p,
            config,
            textColor,
            isOut,
            rangeStart: segment.start,
            rangeEnd: segment.end,
            forPreview: forPreview,
          ),
          expandable: segment.expandable,
          isExpanded: _expandedBlockquotes.contains(segment.entityIndex),
          palette: p,
          config: config,
          textColor: textColor,
          isOut: isOut,
          maxInnerWidth: maxInnerWidth,
          forPreview: forPreview,
          onToggleExpand: () {
            _setState(() {
              if (!_expandedBlockquotes.add(segment.entityIndex)) {
                _expandedBlockquotes.remove(segment.entityIndex);
              }
            });
          },
        );
      case _CodeBlockSegment():
        final codeText = msg.text.substring(segment.start, segment.end);
        return BubbleCodeBlockCard(
          codeText: codeText,
          language: segment.language,
          isCopied: _copiedCodeBlocks.contains(segment.entityIndex),
          palette: p,
          config: config,
          forPreview: forPreview,
          onCopy: () {
            Clipboard.setData(ClipboardData(text: codeText));
            _copyResetTimers[segment.entityIndex]?.cancel();
            _setState(() {
              _copiedCodeBlocks.add(segment.entityIndex);
            });
            _copyResetTimers[segment.entityIndex] = Timer(
              const Duration(seconds: 2),
              () {
                if (!mounted) {
                  return;
                }
                _setState(() {
                  _copiedCodeBlocks.remove(segment.entityIndex);
                });
              },
            );
          },
        );
    }
  }

  Widget _buildStructuredMediaBlock({
    required ChatMessage msg,
    required ExteraPalette p,
    required ExteraConfig config,
    required Color textColor,
    required bool isOut,
    required bool hasHeaderAbove,
    required bool hasFooterBelow,
    required double metaReserveWidth,
    required bool forPreview,
  }) {
    final isVideoNote =
        msg.mediaType == 'video_note' || msg.mediaType == 'round';
    if (isVideoNote) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 2 : 8,
          10,
          hasFooterBelow ? 6 : 8,
        ),
        // FittedBox keeps intrinsic sizing safe inside message_bubble_core's IntrinsicWidth
        // while scaling the circle down cleanly when the bubble is narrower than 200-300px.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: isOut ? Alignment.centerRight : Alignment.centerLeft,
          child: BubbleVideoNoteCircle(
            message: msg,
            palette: p,
            config: config,
            store: widget.store,
            forPreview: forPreview,
          ),
        ),
      );
    }
    if (msg.mediaType == 'poll' && msg.poll != null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 2 : 8,
          10,
          hasFooterBelow ? 6 : 8,
        ),
        child: PollBubble(
          store: widget.store,
          message: msg,
          poll: msg.poll!,
          palette: p,
          config: config,
          fontFamily: ExteraTypography.fontFamily(config.fontMode),
          isOut: isOut,
        ),
      );
    }
    if (msg.mediaType == 'voice') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 7,
        ),
        child: BubbleVoiceMessage(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          reserveBottomRightMeta: !hasFooterBelow,
          metaReserveWidth: metaReserveWidth,
          forPreview: forPreview,
        ),
      );
    }
    if (msg.mediaType == 'contact') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 18,
        ),
        child: BubbleContactCard(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          forPreview: forPreview,
        ),
      );
    }
    if (msg.mediaType == 'location') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 18,
        ),
        child: BubbleLocationCard(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          forPreview: forPreview,
        ),
      );
    }
    if (msg.mediaType == 'call') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 18,
        ),
        child: BubbleCallCard(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          forPreview: forPreview,
        ),
      );
    }
    if (msg.mediaType == 'audio') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 7,
        ),
        child: BubbleAudioCard(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          reserveBottomRightMeta: !hasFooterBelow,
          metaReserveWidth: metaReserveWidth,
          forPreview: forPreview,
        ),
      );
    }
    if (msg.mediaType == 'document') {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          hasHeaderAbove ? 0 : 7,
          10,
          hasFooterBelow ? 5 : 7,
        ),
        child: BubbleDocumentCard(
          message: msg,
          palette: p,
          config: config,
          store: widget.store,
          textColor: textColor,
          isOut: isOut,
          reserveBottomRightMeta: !hasFooterBelow,
          metaReserveWidth: metaReserveWidth,
          forPreview: forPreview,
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        hasHeaderAbove ? 0 : 7,
        !hasFooterBelow ? metaReserveWidth + 10 : 10,
        hasFooterBelow ? 5 : 7,
      ),
      child: BubbleMediaChip(
        message: msg,
        palette: p,
        config: config,
        textColor: textColor,
        isOut: isOut,
      ),
    );
  }

  Widget _buildSenderHeaderLine(
    BuildContext context, {
    required ChatMessage msg,
    required ExteraPalette p,
    required ExteraConfig config,
    required bool forPreview,
    required double bottomPadding,
    double horizontalPadding = 0.0,
  }) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final rawTag = msg.senderAdminTitle.trim();
    final hasTag = rawTag.isNotEmpty;
    final isPlainAdmin = rawTag.toLowerCase() == 'admin';
    final tagColor = isPlainAdmin
        ? (p.isDark ? const Color(0xFF6DD47E) : const Color(0xFF2E7D32))
        : p.textSecondary;
    final tagBg = isPlainAdmin
        ? const Color(0xFF4CAF50).withValues(alpha: p.isDark ? 0.16 : 0.12)
        : p.textSecondary.withValues(alpha: p.isDark ? 0.14 : 0.10);
    final animateStatus = !forPreview &&
        widget.store.coreSettings.isAnimationEnabled(
          PowerSavingBits.emojiStatus,
        );

    return SelectionContainer.disabled(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          0,
          horizontalPadding,
          bottomPadding,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Flexible(
                    child: MouseRegion(
                      cursor: !forPreview && msg.fromId != 0
                          ? SystemMouseCursors.click
                          : MouseCursor.defer,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: !forPreview && msg.fromId != 0
                            ? () => showPeerProfileModal(
                                  context,
                                  widget.store,
                                  peerId: msg.fromId,
                                )
                            : null,
                        child: Text.rich(
                          TextSpan(
                            children: buildAppleEmojiSpans(
                              config.filterZalgo
                                  ? stripZalgo(msg.fromName)
                                  : msg.fromName,
                              style: TextStyle(
                                color: ExteraTokens.peerColor(
                                  msg.fromColorIndex,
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
                    builder: (ctx) {
                      final senderColor = ExteraTokens.peerColor(
                        msg.fromColorIndex,
                      );
                      final cached = msg.fromId != 0
                          ? widget.store.profileFor(msg.fromId)
                          : null;
                      final statusDocId = msg.senderEmojiStatusDocId != 0
                          ? msg.senderEmojiStatusDocId
                          : (cached?.emojiStatusDocId ?? 0);
                      return Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: TickerMode(
                          enabled: animateStatus,
                          child: PeerBadgesRow(
                            store: widget.store,
                            peerId: msg.fromId,
                            peerTitle: msg.fromName,
                            size: 14,
                            isVerified: cached?.isVerified ?? false,
                            isPremium: cached?.isPremium ?? false,
                            isScam: cached?.isScam ?? false,
                            isFake: cached?.isFake ?? false,
                            isChannel: cached?.peerKind == 'channel',
                            emojiStatusDocId: statusDocId,
                            color: senderColor,
                            interactive: !forPreview,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            if (hasTag) ...<Widget>[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: tagBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  rawTag,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tagColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                    fontFamily: fontFamily,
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

  Widget _buildStandaloneHeader({
    required ChatMessage msg,
    required ExteraPalette p,
    required ExteraConfig config,
    required double maxWidth,
    required bool forPreview,
  }) {
    final isOut = msg.isOut;
    final showSenderName = widget.isGroup &&
        !widget.isChannel &&
        !isOut &&
        widget.isFirstInGroup &&
        msg.fromName.isNotEmpty;
    final hasReply = msg.replyToMsgId > 0;
    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: isOut ? p.outBubble : p.inBubble,
        borderRadius: BorderRadius.circular(12),
      ),
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showSenderName)
              _buildSenderHeaderLine(
                context,
                msg: msg,
                p: p,
                config: config,
                forPreview: forPreview,
                bottomPadding: hasReply ? 4 : 0,
              ),
            if (hasReply)
              BubbleReplyQuote(
                // Clear peer accent index on outgoing bubbles so BubbleReplyQuote
                // uses the high-contrast outReplyLine instead of raw peer purple.
                message: isOut && msg.replyToAccentColorIndex >= 0
                    ? msg.copyWith(replyToAccentColorIndex: -1)
                    : msg,
                palette: p,
                config: config,
                store: widget.store,
                textColor: isOut ? p.outText : p.textPrimary,
                isOut: isOut,
                forPreview: forPreview,
                onTap: widget.onJumpToReply != null
                    ? () => widget.onJumpToReply!(msg.replyToMsgId)
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}
