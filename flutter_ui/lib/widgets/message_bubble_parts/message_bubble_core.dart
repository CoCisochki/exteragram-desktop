part of '../message_bubble.dart';

extension _MessageBubbleCore on _MessageBubbleState {
  Widget _buildBubbleCore(
    ExteraConfig config, {
    required bool forPreview,
    double availableWidth = 760.0,
    double? maxWidthOverride,
  }) {
    final msg = widget.message;
    if (msg.isSticker) {
      return _wrapDeletedOpacity(
        msg,
        _buildStickerBlock(msg, config, forPreview: forPreview),
      );
    }
    final isVideoNote =
        msg.mediaType == 'video_note' || msg.mediaType == 'round';
    if (isVideoNote && msg.text.isEmpty) {
      return _wrapDeletedOpacity(
        msg,
        _buildVideoNoteBlock(msg, config, forPreview: forPreview),
      );
    }
    if (msg.mediaType == 'dice') {
      return _wrapDeletedOpacity(
        msg,
        _buildDiceBlock(msg, config, forPreview: forPreview),
      );
    }

    final p = widget.palette;
    final core = widget.store.coreSettings;
    final isOut = msg.isOut;
    final textColor = isOut ? p.outText : p.textPrimary;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final isPhoto = msg.mediaType == 'photo';
    final isGif = msg.mediaType == 'gif';
    final isVideo = msg.mediaType == 'video';
    final isVisualMedia = isPhoto || isGif || isVideo;
    final hasWebpageBody = msg.webpageTitle.trim().isNotEmpty ||
        msg.webpageSite.trim().isNotEmpty ||
        msg.webpageDescription.trim().isNotEmpty ||
        msg.webPageThumbDocId != 0;
    final hasWebpage = hasWebpageBody ||
        (msg.webPageHasIv && msg.webpageUrl.trim().isNotEmpty);
    final hasTodo = msg.todoList != null;
    final hasPaidMedia = msg.paidMedia != null;
    final hasFactcheck = msg.factcheckText.isNotEmpty;
    final hasInvoice = msg.invoiceTitle.isNotEmpty;
    final hasGiveaway = msg.isGiveaway;
    final hasGiftOffer = msg.giftOfferSlug.isNotEmpty;
    final translatedText = forPreview
        ? null
        : widget.store.translatedTextFor(msg.peerId, msg.msgId);
    final hasTranslation =
        translatedText != null && translatedText.isNotEmpty;
    final hasText = msg.text.isNotEmpty;
    final hasReactions = msg.reactions.isNotEmpty;
    final hasPaidReactions = msg.paidReactionsCount > 0 ||
        msg.myPaidReactions > 0 ||
        msg.topPaidReactors.isNotEmpty;
    final hasAnyReactions = hasReactions || hasPaidReactions;
    final hasOtherMedia = !isVisualMedia &&
        msg.mediaType.isNotEmpty &&
        msg.mediaType != 'none' &&
        msg.mediaType != 'webpage' &&
        !(hasInvoice && msg.mediaType == 'invoice') &&
        !(hasGiveaway &&
            (msg.mediaType == 'giveaway' ||
                msg.mediaType == 'giveaway_results'));
    final hasExtraCards = hasTodo ||
        hasPaidMedia ||
        hasFactcheck ||
        hasInvoice ||
        hasGiveaway ||
        hasGiftOffer;
    final isVisualOnly = isVisualMedia &&
        !hasText &&
        !hasWebpage &&
        !hasTranslation &&
        !hasExtraCards;
    final showSenderName = widget.isGroup &&
        !widget.isChannel &&
        !isOut &&
        widget.isFirstInGroup &&
        msg.fromName.isNotEmpty;
    final showTopicPill = widget.store.activeTopicRootId == 0 &&
        msg.topicTitle.isNotEmpty &&
        !isOut;
    final hasForward = msg.fwdFromName.isNotEmpty;
    final hasReply = msg.replyToMsgId > 0;
    final hasCommentsFooter =
        !forPreview && msg.hasComments && widget.store.activeTopicRootId == 0;
    final hasHeaderAbove =
        showSenderName || showTopicPill || hasForward || hasReply;

    if (!forPreview &&
        core.largeEmoji &&
        !isVisualMedia &&
        !hasOtherMedia &&
        !hasExtraCards &&
        !hasWebpage &&
        !hasTranslation &&
        !hasForward &&
        !showTopicPill &&
        !hasReply &&
        !hasAnyReactions) {
      if (_MessageBubbleState._isPureCustomEmoji(msg)) {
        return _wrapDeletedOpacity(
          msg,
          _buildCustomEmojiBlock(msg, p, config, showSenderName: showSenderName),
        );
      }
      if (msg.entities.isEmpty && _MessageBubbleState._isPureLargeEmoji(msg.text)) {
        return _wrapDeletedOpacity(
          msg,
          _buildLargeEmojiBlock(msg, p, config, showSenderName: showSenderName),
        );
      }
    }

    final showOverlayTimeInBubble = !isVisualOnly;
    final tailsEnabled = !config.removeMessageTail;
    final hasTail = tailsEnabled &&
        widget.isLastInGroup &&
        !(isVisualOnly && !config.photoBorder);

    final metaReserveWidth = _computeMetaReserveWidth(
      config,
      msg,
      hasCommentsFooter: hasCommentsFooter,
    );
    final bubbleRadius = _bubbleBorderRadius(config, isOut, hasTail);
    final photoPad = config.photoBorder ? 2.0 : 0.0;
    final visualSize = isVisualMedia
        ? computeVisualMediaSize(
            msg.mediaWidth,
            msg.mediaHeight,
            maxWidth: math.min(
              _maxVisualMediaWidth(msg, config, availableWidth),
              availableWidth - (photoPad * 2),
            ),
          )
        : null;
    final computedMaxW = _computeBubbleMaxContainerWidth(
      msg,
      config,
      availableWidth: availableWidth,
      visualSize: visualSize,
    );
    final maxContainerWidth = maxWidthOverride != null
        ? math.min(computedMaxW, maxWidthOverride)
        : computedMaxW;
    final maxInnerWidth = maxContainerWidth - 20.0;

    final segments = hasText ? _getOrSegmentMessage(msg) : const <_MessageSegment>[];
    final lastSegmentIsText =
        segments.isNotEmpty && segments.last is _TextSegment;

    final inlineMetaWidget = _buildBubbleInlineMeta(
      msg: msg,
      p: p,
      config: config,
      forPreview: forPreview,
      isOut: isOut,
      fontFamily: fontFamily,
      hasCommentsFooter: hasCommentsFooter,
    );

    // Inline meta inside BubbleTextWithMeta avoids orphan timestamp wrapping.
    final embedMetaInTranslation = showOverlayTimeInBubble &&
        hasTranslation &&
        !hasWebpage &&
        !hasExtraCards &&
        !hasAnyReactions;
    final embedMetaInLastText = showOverlayTimeInBubble &&
        hasText &&
        !hasTranslation &&
        !hasWebpage &&
        !hasExtraCards &&
        !hasAnyReactions &&
        lastSegmentIsText;
    final isPoll = msg.mediaType == 'poll' && msg.poll != null;
    final renderBottomFlowMeta = showOverlayTimeInBubble &&
        !embedMetaInTranslation &&
        !embedMetaInLastText &&
        !hasAnyReactions &&
        (hasWebpage ||
            hasExtraCards ||
            isPoll ||
            isVideoNote ||
            (hasText && !lastSegmentIsText));
    final usePositionedOverlayMeta = showOverlayTimeInBubble &&
        !embedMetaInTranslation &&
        !embedMetaInLastText &&
        !renderBottomFlowMeta;

    final lightIncomingBorder = !isOut && !p.isDark;
    final showOuterBorder = lightIncomingBorder &&
        !(isVisualOnly && !config.photoBorder && !hasHeaderAbove);

    final Widget bodyStack = Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        IntrinsicWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (hasHeaderAbove)
                _buildBubbleHeaderAbove(
                  context,
                  msg: msg,
                  p: p,
                  config: config,
                  forPreview: forPreview,
                  textColor: textColor,
                  fontFamily: fontFamily,
                  isOut: isOut,
                  showSenderName: showSenderName,
                  showTopicPill: showTopicPill,
                  hasForward: hasForward,
                  hasReply: hasReply,
                  isVisualMedia: isVisualMedia,
                  hasOtherMedia: hasOtherMedia,
                  hasText: hasText,
                  hasTranslation: hasTranslation,
                  hasWebpage: hasWebpage,
                ),
              if (isVisualMedia && visualSize != null)
                BubbleVisualMediaFrame(
                  message: msg,
                  palette: p,
                  config: config,
                  store: widget.store,
                  textColor: textColor,
                  isOut: isOut,
                  visualSize: visualSize,
                  photoPad: photoPad,
                  bubbleRadius: bubbleRadius,
                  hasHeaderAbove: hasHeaderAbove,
                  hasFooterBelow: hasText ||
                      hasTranslation ||
                      hasWebpage ||
                      hasExtraCards ||
                      hasAnyReactions ||
                      hasCommentsFooter,
                  showTimePill: isVisualOnly,
                  forPreview: forPreview,
                  onOpenPhoto: widget.onOpenPhoto,
                )
              else if (hasOtherMedia)
                _buildStructuredMediaBlock(
                  msg: msg,
                  p: p,
                  config: config,
                  textColor: textColor,
                  isOut: isOut,
                  hasHeaderAbove: hasHeaderAbove,
                  hasFooterBelow: hasText ||
                      hasTranslation ||
                      hasWebpage ||
                      hasExtraCards ||
                      hasAnyReactions ||
                      hasCommentsFooter,
                  metaReserveWidth: metaReserveWidth,
                  forPreview: forPreview,
                ),
              if (hasPaidMedia)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || isVisualMedia || hasOtherMedia) ? 4 : 7,
                    10,
                    (hasText || hasTodo || hasInvoice || hasGiveaway || hasGiftOffer || hasFactcheck || hasTranslation || hasWebpage || hasAnyReactions)
                        ? 5
                        : 6,
                  ),
                  child: BubblePaidMediaCard(
                    message: msg,
                    paidMedia: msg.paidMedia!,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    forPreview: forPreview,
                  ),
                ),
              if (hasInvoice)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || isVisualMedia || hasOtherMedia || hasPaidMedia) ? 4 : 7,
                    10,
                    (hasText || hasTodo || hasGiveaway || hasGiftOffer || hasFactcheck || hasTranslation || hasWebpage || hasAnyReactions)
                        ? 5
                        : 6,
                  ),
                  child: BubbleInvoiceCard(
                    message: msg,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    forPreview: forPreview,
                  ),
                ),
              if (hasGiveaway)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || isVisualMedia || hasOtherMedia || hasPaidMedia || hasInvoice) ? 4 : 7,
                    10,
                    (hasText || hasTodo || hasGiftOffer || hasFactcheck || hasTranslation || hasWebpage || hasAnyReactions)
                        ? 5
                        : 6,
                  ),
                  child: BubbleGiveawayCard(
                    message: msg,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    forPreview: forPreview,
                  ),
                ),
              if (hasGiftOffer)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || isVisualMedia || hasOtherMedia || hasPaidMedia || hasInvoice || hasGiveaway) ? 4 : 7,
                    10,
                    (hasText || hasTodo || hasFactcheck || hasTranslation || hasWebpage || hasAnyReactions)
                        ? 5
                        : 6,
                  ),
                  child: BubbleGiftOfferCard(
                    message: msg,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    forPreview: forPreview,
                  ),
                ),
              if (hasTodo)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || isVisualMedia || hasOtherMedia || hasPaidMedia || hasInvoice || hasGiveaway || hasGiftOffer) ? 4 : 7,
                    10,
                    (hasText || hasFactcheck || hasTranslation || hasWebpage || hasAnyReactions)
                        ? 5
                        : 6,
                  ),
                  child: BubbleTodoListCard(
                    message: msg,
                    todoList: msg.todoList!,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    forPreview: forPreview,
                  ),
                ),
              if (hasText)
                AnimatedSize(
                  duration: ExteraMotion.duration(
                    context,
                    const Duration(milliseconds: 180),
                  ),
                  curve: ExteraSprings.smooth,
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: isVisualMedia
                        ? EdgeInsets.fromLTRB(
                            10,
                            6,
                            10,
                            (hasTranslation || hasWebpage || hasAnyReactions)
                                ? 5
                                : 6,
                          )
                        : EdgeInsets.fromLTRB(
                            10,
                            (hasHeaderAbove || hasOtherMedia || hasPaidMedia || hasInvoice || hasGiveaway || hasGiftOffer || hasTodo) ? 0 : 7,
                            10,
                            (hasTranslation || hasWebpage || hasAnyReactions)
                                ? 5
                                : 6,
                          ),
                    child: Builder(
                      builder: (_) {
                        final segmentsColumn = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            for (var i = 0; i < segments.length; i++) ...<Widget>[
                              if (i > 0) const SizedBox(height: 5),
                              _buildSegmentWidget(
                                msg: msg,
                                segment: segments[i],
                                p: p,
                                config: config,
                                textColor: textColor,
                                isOut: isOut,
                                maxInnerWidth: maxInnerWidth,
                                inlineMeta: (embedMetaInLastText &&
                                        i == segments.length - 1 &&
                                        segments[i] is _TextSegment)
                                    ? inlineMetaWidget
                                    : null,
                                forPreview: forPreview,
                              ),
                            ],
                          ],
                        );
                        if (forPreview) {
                          return segmentsColumn;
                        }
                        return SelectionArea(
                          onSelectionChanged: (content) {
                            _selectedText = content?.plainText ?? '';
                          },
                          contextMenuBuilder: (_, __) =>
                              const SizedBox.shrink(),
                          child: segmentsColumn,
                        );
                      },
                    ),
                  ),
                ),
              if (hasTranslation)
                AnimatedSize(
                  duration: ExteraMotion.duration(
                    context,
                    const Duration(milliseconds: 180),
                  ),
                  curve: ExteraSprings.smooth,
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      10,
                      hasText ? 1 : 6,
                      10,
                      (hasWebpage || hasFactcheck || hasAnyReactions) ? 5 : 6,
                    ),
                    child: BubbleTranslationCard(
                      translatedText: translatedText,
                      palette: p,
                      config: config,
                      textColor: textColor,
                      isOut: isOut,
                      onClear: () => widget.store.clearTranslation(
                        msg.peerId,
                        msg.msgId,
                      ),
                      inlineMeta:
                          embedMetaInTranslation ? inlineMetaWidget : null,
                    ),
                  ),
                ),
              if (hasFactcheck)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove || hasText || hasTranslation) ? 2 : 6,
                    10,
                    (hasWebpage || hasAnyReactions) ? 5 : 6,
                  ),
                  child: BubbleFactcheckCard(
                    text: msg.factcheckText,
                    country: msg.factcheckCountry,
                    palette: p,
                    config: config,
                    textColor: textColor,
                    isOut: isOut,
                  ),
                ),
              if (hasWebpage)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    (hasHeaderAbove ||
                            isVisualMedia ||
                            hasOtherMedia ||
                            hasText ||
                            hasTranslation)
                        ? 2
                        : 7,
                    10,
                    hasAnyReactions ? 4 : 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (hasWebpageBody)
                        BubbleWebpagePreview(
                          message: msg,
                          palette: p,
                          config: config,
                          store: widget.store,
                          textColor: textColor,
                          isOut: isOut,
                          forPreview: forPreview,
                        ),
                      if (!forPreview &&
                          msg.webPageHasIv &&
                          msg.webpageUrl.trim().isNotEmpty) ...<Widget>[
                        if (hasWebpageBody) const SizedBox(height: 5),
                        SelectionContainer.disabled(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => InstantViewModal.show(
                                context,
                                widget.store,
                                msg.webpageUrl,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: (isOut
                                          ? p.outReplyLine
                                          : p.inReplyLine)
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: (isOut
                                            ? p.outReplyLine
                                            : p.inReplyLine)
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: <Widget>[
                                    SolarIcon(
                                      'link',
                                      size: 13,
                                      color: isOut
                                          ? p.outReplyLine
                                          : p.inReplyLine,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'INSTANT VIEW',
                                      style: TextStyle(
                                        color: isOut
                                            ? p.outReplyLine
                                            : p.inReplyLine,
                                        fontSize: 11.2,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.5,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              if (renderBottomFlowMeta)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 5),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: inlineMetaWidget,
                  ),
                ),
              if (!hasHeaderAbove &&
                  !isVisualMedia &&
                  !hasOtherMedia &&
                  !hasPaidMedia &&
                  !hasInvoice &&
                  !hasGiveaway &&
                  !hasGiftOffer &&
                  !hasTodo &&
                  !hasText &&
                  !hasTranslation &&
                  !hasFactcheck &&
                  !hasWebpage &&
                  !hasAnyReactions)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    7,
                    metaReserveWidth + 10,
                    7,
                  ),
                  child: Text(
                    'Unsupported message',
                    style: TextStyle(
                      color: isOut ? p.outTime : p.textMuted,
                      fontSize: config.messageFontSize - 0.5,
                      fontStyle: FontStyle.italic,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              if (hasReactions)
                TickerMode(
                  enabled: widget.store.coreSettings
                      .isAnimationEnabled(PowerSavingBits.emojiReactions),
                  child: _AnimatedBubbleReactionsRow(
                    message: msg,
                    palette: p,
                    config: config,
                    store: widget.store,
                    textColor: textColor,
                    isOut: isOut,
                    isVisualOnly: isVisualOnly,
                    metaReserveWidth: metaReserveWidth,
                    forPreview: forPreview,
                    padding: hasPaidReactions
                        ? EdgeInsets.fromLTRB(
                            10,
                            isVisualOnly ? 6 : 4,
                            isVisualOnly ? 10 : metaReserveWidth + 10,
                            4,
                          )
                        : null,
                  ),
                ),
              if (hasPaidReactions)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    hasReactions ? 0 : (isVisualOnly ? 6 : 4),
                    isVisualOnly ? 10 : metaReserveWidth + 10,
                    6,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: BubblePaidReactionPill(
                      message: msg,
                      palette: p,
                      config: config,
                      store: widget.store,
                      textColor: textColor,
                      isOut: isOut,
                      forPreview: forPreview,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (usePositionedOverlayMeta)
          Positioned(
            right: 10,
            bottom: 5,
            child: inlineMetaWidget,
          ),
      ],
    );

    final Widget? commentsFooter = hasCommentsFooter
        ? _buildBubbleCommentsFooter(
            msg: msg,
            p: p,
            isOut: isOut,
            fontFamily: fontFamily,
          )
        : null;

    final bubbleContainer = RepaintBoundary(
      child: Container(
        constraints: BoxConstraints(maxWidth: maxContainerWidth),
        decoration: BoxDecoration(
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
          border: showOuterBorder
              ? Border.all(color: p.divider, width: 0.75)
              : null,
        ),
        child: commentsFooter == null
            ? bodyStack
            : IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    bodyStack,
                    commentsFooter,
                  ],
                ),
              ),
      ),
    );

    final wrappedBubble = _wrapEffectOverlay(
      msg: msg,
      p: p,
      forPreview: forPreview,
      child: bubbleContainer,
    );

    if (!tailsEnabled) {
      return _wrapDeletedOpacity(msg, wrappedBubble);
    }

    return _wrapDeletedOpacity(
      msg,
      Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.only(
              left: isOut ? 0.0 : 8.0,
              right: isOut ? 8.0 : 0.0,
            ),
            child: wrappedBubble,
          ),
          if (hasTail)
            Positioned(
              bottom: 0,
              right: isOut ? 0.0 : null,
              left: isOut ? null : 0.0,
              child: CustomPaint(
                size: const Size(13, 20),
                painter: BubbleTailPainter(
                  color: isOut ? p.outBubble : p.inBubble,
                  borderColor: showOuterBorder ? p.divider : null,
                  borderWidth: showOuterBorder ? 0.75 : 0.0,
                  isOut: isOut,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
