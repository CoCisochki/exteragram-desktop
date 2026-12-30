part of '../message_bubble.dart';

extension _MessageBubbleSpecialBlocks on _MessageBubbleState {
  Widget _buildStickerBlock(
    ChatMessage msg,
    ExteraConfig config, {
    required bool forPreview,
  }) {
    final p = widget.palette;
    final isOut = msg.isOut;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final stickerSize = (110.0 + config.stickerSize * 6.5).clamp(136.0, 240.0);
    final isBubbleShape = config.stickerShape == StickerShape.bubble;
    final cornerRadius = switch (config.stickerShape) {
      StickerShape.sharp => 0.0,
      StickerShape.rounded => 16.0,
      StickerShape.bubble => math.max(8.0, config.bubbleRadius - 3.0),
    };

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
    final hasHeaderAbove =
        showSenderName || showTopicPill || hasForward || hasReply;
    final hasReactions = msg.reactions.isNotEmpty;

    final core = widget.store.coreSettings;
    final isAnimatedSticker =
        msg.mediaType == 'sticker_tgs' || msg.mediaType == 'sticker_webm';
    final animateSticker = isAnimatedSticker &&
        !forPreview &&
        core.isAnimationEnabled(PowerSavingBits.stickersChat);
    final cachePx = math.max(
        64, (stickerSize * MediaQuery.devicePixelRatioOf(context)).round());

    final stickerImage = ClipRRect(
      borderRadius: BorderRadius.circular(cornerRadius),
      child: SizedBox(
        width: stickerSize,
        height: stickerSize,
        child: ValueListenableBuilder<int>(
          valueListenable: widget.store.docThumbNotifier(msg.peerId, msg.msgId),
          builder: (context, _, __) {
            final stickerBytes =
                widget.store.docThumbFor(msg.peerId, msg.msgId);
            if (animateSticker) {
              return AnimatedMediaFrame(
                store: widget.store,
                streamKey: 'msg:${msg.peerId}:${msg.msgId}',
                peerId: msg.peerId,
                msgId: msg.msgId,
                targetSize: stickerSize.round(),
                loop: core.loopAnimatedStickers,
                enabled: true,
                fallbackBytes: stickerBytes,
                width: stickerSize,
                height: stickerSize,
                fit: BoxFit.contain,
                placeholder: Container(
                  color: (isOut ? p.outBubble : p.elevatedBg)
                      .withValues(alpha: 0.34),
                  padding: const EdgeInsets.all(10),
                  child: Center(
                    child: SolarIcon(
                      'sticker',
                      size: (stickerSize * 0.28).clamp(26.0, 44.0),
                      color: p.textSecondary,
                    ),
                  ),
                ),
              );
            }
            if (stickerBytes != null) {
              return Image.memory(
                stickerBytes,
                width: stickerSize,
                height: stickerSize,
                cacheWidth: cachePx,
                cacheHeight: cachePx,
                fit: BoxFit.contain,
                gaplessPlayback: true,
              );
            }
            return Container(
              color:
                  (isOut ? p.outBubble : p.elevatedBg).withValues(alpha: 0.34),
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  SolarIcon(
                    'sticker',
                    size: (stickerSize * 0.28).clamp(26.0, 44.0),
                    color: p.textSecondary,
                  ),
                  if (msg.mediaLabel.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 6),
                    Builder(
                      builder: (_) {
                        final emojiHint = msg.mediaLabel.startsWith('Sticker ')
                            ? msg.mediaLabel.substring(8).trim()
                            : (msg.mediaLabel == 'Sticker'
                                ? ''
                                : msg.mediaLabel.trim());
                        if (emojiHint.isNotEmpty) {
                          return AppleEmojiGlyph(emoji: emojiHint, size: 32);
                        }
                        return Text.rich(
                          TextSpan(
                            children: buildAppleEmojiSpans(
                              msg.mediaLabel,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        );
                      },
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );

    final timePill = BubbleMediaTimePill(
      message: msg,
      config: config,
      store: widget.store,
      forPreview: forPreview,
    );

    final Widget stickerTile;
    if (isBubbleShape) {
      final hasTail = !config.removeMessageTail && widget.isLastInGroup;
      final bubbleRadius = _bubbleBorderRadius(config, isOut, hasTail);
      final showOuterBorder = !isOut && !p.isDark;
      stickerTile = Container(
        padding: const EdgeInsets.all(6),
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
        child: Stack(
          children: <Widget>[
            stickerImage,
            if (config.stickerTimeMode == StickerTimeMode.standard)
              Positioned(right: 4, bottom: 4, child: timePill),
          ],
        ),
      );
    } else {
      stickerTile = Stack(
        children: <Widget>[
          stickerImage,
          if (config.stickerTimeMode == StickerTimeMode.standard)
            Positioned(right: 6, bottom: 6, child: timePill),
        ],
      );
    }

    final hasStickerSet =
        msg.stickerSetId != 0 || msg.stickerSetShortName.isNotEmpty;
    final interactiveStickerTile = (!forPreview && !widget.selectionMode)
        ? MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (hasStickerSet) {
                  showStickerPackPreviewModal(
                    context,
                    widget.store,
                    setId: msg.stickerSetId,
                    accessHash: msg.stickerSetAccessHash,
                    shortName: msg.stickerSetShortName,
                  );
                } else {
                  _showStickerInfoDialog(context, widget.store, msg);
                }
              },
              child: stickerTile,
            ),
          )
        : stickerTile;

    final Widget content;
    if (config.stickerTimeMode == StickerTimeMode.side) {
      final sidePill = Padding(
        padding: EdgeInsets.only(
          left: isOut ? 0 : 6,
          right: isOut ? 6 : 0,
        ),
        child: timePill,
      );
      content = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: isOut
            ? <Widget>[sidePill, interactiveStickerTile]
            : <Widget>[interactiveStickerTile, sidePill],
      );
    } else {
      content = interactiveStickerTile;
    }

    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            isOut ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          if (hasHeaderAbove)
            _buildStandaloneHeader(
              msg: msg,
              p: p,
              config: config,
              maxWidth: stickerSize + 48,
              forPreview: forPreview,
            ),
          _wrapEffectOverlay(
            msg: msg,
            p: p,
            forPreview: forPreview,
            child: content,
          ),
          if (msg.effectId != 0) ...<Widget>[
            const SizedBox(height: 3),
            _MessageEffectBadge(
              emoji: _resolveMessageEffect(msg)?.emoticon ?? '',
              isOut: isOut,
              palette: p,
              animate: !forPreview &&
                  widget.store.coreSettings.isAnimationEnabled(
                    PowerSavingBits.chatEffects,
                  ),
              onTap: forPreview
                  ? null
                  : () => _setState(() => _effectBurstSeq++),
            ),
          ],
          if (hasReactions)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Container(
                constraints: BoxConstraints(maxWidth: stickerSize + 48),
                decoration: BoxDecoration(
                  color: isOut ? p.outBubble : p.inBubble,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: _AnimatedBubbleReactionsRow(
                  message: msg,
                  palette: p,
                  config: config,
                  store: widget.store,
                  textColor: isOut ? p.outText : p.textPrimary,
                  isOut: isOut,
                  isVisualOnly: true,
                  metaReserveWidth: 0,
                  forPreview: forPreview,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVideoNoteBlock(
    ChatMessage msg,
    ExteraConfig config, {
    required bool forPreview,
  }) {
    final p = widget.palette;
    final isOut = msg.isOut;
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
    final hasHeaderAbove =
        showSenderName || showTopicPill || hasForward || hasReply;
    final hasReactions = msg.reactions.isNotEmpty;

    Widget buildCircleStack(double maxDiam) => Stack(
          children: <Widget>[
            BubbleVideoNoteCircle(
              message: msg,
              palette: p,
              config: config,
              store: widget.store,
              forPreview: forPreview,
              maxDiameter: maxDiam,
            ),
            Positioned(
              right: 2,
              bottom: 2,
              child: BubbleMediaTimePill(
                message: msg,
                config: config,
                store: widget.store,
                forPreview: forPreview,
              ),
            ),
          ],
        );

    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            isOut ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          if (hasHeaderAbove)
            _buildStandaloneHeader(
              msg: msg,
              p: p,
              config: config,
              maxWidth: 336,
              forPreview: forPreview,
            ),
          if (forPreview)
            buildCircleStack(200.0)
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final maxDiam = constraints.maxWidth.isFinite
                    ? constraints.maxWidth.clamp(0.0, 300.0).toDouble()
                    : 300.0;
                return buildCircleStack(maxDiam);
              },
            ),
          if (hasReactions)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 336),
                decoration: BoxDecoration(
                  color: isOut ? p.outBubble : p.inBubble,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: _AnimatedBubbleReactionsRow(
                  message: msg,
                  palette: p,
                  config: config,
                  store: widget.store,
                  textColor: isOut ? p.outText : p.textPrimary,
                  isOut: isOut,
                  isVisualOnly: true,
                  metaReserveWidth: 0,
                  forPreview: forPreview,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDiceBlock(
    ChatMessage msg,
    ExteraConfig config, {
    required bool forPreview,
  }) {
    final p = widget.palette;
    final isOut = msg.isOut;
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
    final hasHeaderAbove =
        showSenderName || showTopicPill || hasForward || hasReply;
    final hasReactions = msg.reactions.isNotEmpty;

    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            isOut ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          if (hasHeaderAbove)
            _buildStandaloneHeader(
              msg: msg,
              p: p,
              config: config,
              maxWidth: 204,
              forPreview: forPreview,
            ),
          BubbleDiceSticker(
            message: msg,
            palette: p,
            config: config,
            store: widget.store,
            forPreview: forPreview,
          ),
          if (hasReactions)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 220),
                decoration: BoxDecoration(
                  color: isOut ? p.outBubble : p.inBubble,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: _AnimatedBubbleReactionsRow(
                  message: msg,
                  palette: p,
                  config: config,
                  store: widget.store,
                  textColor: isOut ? p.outText : p.textPrimary,
                  isOut: isOut,
                  isVisualOnly: true,
                  metaReserveWidth: 0,
                  forPreview: forPreview,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCustomEmojiBlock(
    ChatMessage msg,
    ExteraPalette p,
    ExteraConfig config, {
    required bool showSenderName,
  }) {
    final isOut = msg.isOut;
    final count = msg.entities.length.clamp(1, 3);
    final emojiSize = switch (count) {
      1 => 48.0,
      2 => 40.0,
      _ => 34.0,
    };
    final animateCe = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);
    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            isOut ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          if (showSenderName)
            _buildSenderHeaderLine(
              context,
              msg: msg,
              p: p,
              config: config,
              forPreview: false,
              bottomPadding: 4,
              horizontalPadding: 4,
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Wrap(
              spacing: 4,
              children: <Widget>[
                for (final e in msg.entities)
                  AnimatedCustomEmoji(
                    store: widget.store,
                    docId: parseUint64Id(e.data),
                    fallbackEmoji: (e.offset >= 0 &&
                            e.offset + e.length <= msg.text.length)
                        ? msg.text.substring(e.offset, e.offset + e.length)
                        : '',
                    size: emojiSize,
                    animate: animateCe,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          BubbleMediaTimePill(
            message: msg,
            config: config,
            store: widget.store,
            forPreview: false,
          ),
        ],
      ),
    );
  }

  Widget _buildLargeEmojiBlock(
    ChatMessage msg,
    ExteraPalette p,
    ExteraConfig config, {
    required bool showSenderName,
  }) {
    final isOut = msg.isOut;
    final clusters = msg.text
        .trim()
        .characters
        .where((c) => c.trim().isNotEmpty)
        .toList(growable: false);
    final count = clusters.length.clamp(1, 3);
    final emojiSize = switch (count) {
      1 => 44.0,
      2 => 38.0,
      _ => 32.0,
    };
    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            isOut ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          if (showSenderName)
            _buildSenderHeaderLine(
              context,
              msg: msg,
              p: p,
              config: config,
              forPreview: false,
              bottomPadding: 4,
              horizontalPadding: 4,
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Wrap(
              spacing: 4,
              children: <Widget>[
                for (final c in clusters)
                  AppleEmojiGlyph(
                    emoji: c,
                    size: emojiSize,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          BubbleMediaTimePill(
            message: msg,
            config: config,
            store: widget.store,
            forPreview: false,
          ),
        ],
      ),
    );
  }
}
