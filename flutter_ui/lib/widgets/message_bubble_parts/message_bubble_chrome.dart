part of '../message_bubble.dart';

extension _MessageBubbleChrome on _MessageBubbleState {
  Widget _buildServicePill(ChatMessage msg, ExteraPalette p, ExteraConfig config) {
    final isSolid = config.glassSurfaceStyle == GlassSurfaceStyle.solid;
    final radius = BorderRadius.circular(999);
    final bgColor = isSolid
        ? p.serviceBg
        : p.serviceBg.withValues(alpha: p.isDark ? 0.78 : 0.84);

    final serviceStyle = TextStyle(
      color: p.serviceText,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      fontFamily: ExteraTypography.fontFamily(config.fontMode),
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    final Widget pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      color: bgColor,
      child: Text.rich(
        TextSpan(
          children: buildAppleEmojiSpans(
            msg.text,
            style: serviceStyle,
          ),
        ),
        textAlign: TextAlign.center,
      ),
    );

    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: radius,
              child: CustomPaint(
                foregroundPainter: GlassRimPainter(
                  borderRadius: radius,
                  outlineStyle: config.glassOutlineStyle,
                  isDark: p.isDark,
                  topWidth: 0.5,
                  bottomWidth: 0.45,
                ),
                child: IntrinsicWidth(child: pill),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionIndicator(ExteraPalette p, ExteraConfig config) {
    final animDuration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 180,
      standardMs: 120,
    );
    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.only(right: 10),
        child: AnimatedContainer(
          duration: animDuration,
          curve: Material3Tokens.curveFor(config.transitionMode),
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.selected ? p.accent : Colors.transparent,
            border: Border.all(
              color: widget.selected
                  ? p.accent
                  : p.textSecondary.withValues(alpha: 0.55),
              width: 1.6,
            ),
          ),
          child: widget.selected
              ? const SolarIcon('check', size: 12, color: Colors.white)
              : null,
        ),
      ),
    );
  }

  Widget _wrapEntranceAnimation(Widget child, {required bool isOut}) {
    if (_enterCtrl.value >= 1.0 || !ExteraMotion.animationsEnabled(context)) {
      return child;
    }
    final curved = CurvedAnimation(
      parent: _enterCtrl,
      curve: ExteraSprings.snappy,
    );
    return AnimatedBuilder(
      animation: _enterCtrl,
      builder: (context, animChild) {
        final t = curved.value;
        final opacity = (_enterCtrl.value * 1.35).clamp(0.0, 1.0);
        final dy = (1.0 - t) * 14.0;
        final scale = 0.96 + 0.04 * t;
        return Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(
              scale: scale,
              alignment: isOut ? Alignment.bottomRight : Alignment.bottomLeft,
              child: animChild,
            ),
          ),
        );
      },
      child: child,
    );
  }

  MessageEffectItem? _resolveMessageEffect(ChatMessage msg) {
    if (msg.effectId == 0) {
      return null;
    }
    for (final e in widget.store.availableEffects) {
      if (e.effectId == msg.effectId) {
        return e;
      }
    }
    return null;
  }

  Widget _wrapEffectOverlay({
    required ChatMessage msg,
    required ExteraPalette p,
    required bool forPreview,
    required Widget child,
  }) {
    if (msg.effectId == 0 || forPreview) {
      return child;
    }
    final effectItem = _resolveMessageEffect(msg);
    final emoji = effectItem?.emoticon ?? '';
    final animate = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.chatEffects);
    return _MessageEffectBurstOverlay(
      burstSeq: _effectBurstSeq,
      emoji: emoji,
      accent: p.accent,
      animate: animate,
      child: child,
    );
  }

  Widget _buildBubbleInlineMeta({
    required ChatMessage msg,
    required ExteraPalette p,
    required ExteraConfig config,
    required bool forPreview,
    required bool isOut,
    required String fontFamily,
    required bool hasCommentsFooter,
  }) {
    final baseInlineMeta = msg.isDeletedLocally
        ? _AyuDeletedInlineMeta(
            message: msg,
            palette: p,
            config: config,
            store: widget.store,
            forPreview: forPreview,
          )
        : BubbleInlineMeta(
            message: msg,
            palette: p,
            config: config,
            store: widget.store,
            forPreview: forPreview,
          );
    final showMetaReplies = msg.repliesCount > 0 && !hasCommentsFooter;
    final showMetaStars = msg.starsPaid > 0;
    final metaAccentColor = isOut ? p.outTime : p.inTime;
    final metaCountStyle = TextStyle(
      color: metaAccentColor,
      fontSize: 11.0,
      fontWeight: FontWeight.w500,
      height: 1.0,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    final effectItem = _resolveMessageEffect(msg);
    return (msg.effectId != 0 || showMetaReplies || showMetaStars)
        ? SelectionContainer.disabled(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                if (msg.effectId != 0) ...<Widget>[
                  _MessageEffectBadge(
                    emoji: effectItem?.emoticon ?? '',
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
                  const SizedBox(width: 4),
                ],
                if (showMetaReplies) ...<Widget>[
                  MouseRegion(
                    cursor: forPreview
                        ? MouseCursor.defer
                        : SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: forPreview
                          ? null
                          : () => widget.store.openDiscussion(msg),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 5),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SolarIcon(
                              'reply',
                              size: 10.5,
                              color: metaAccentColor,
                            ),
                            const SizedBox(width: 2),
                            Text('${msg.repliesCount}', style: metaCountStyle),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                if (showMetaStars) ...<Widget>[
                  SolarIcon('star', size: 10.5, color: metaAccentColor),
                  const SizedBox(width: 2),
                  Text('${msg.starsPaid}', style: metaCountStyle),
                  const SizedBox(width: 5),
                ],
                baseInlineMeta,
              ],
            ),
          )
        : baseInlineMeta;
  }

  Widget _buildBubbleHeaderAbove(
    BuildContext context, {
    required ChatMessage msg,
    required ExteraPalette p,
    required ExteraConfig config,
    required bool forPreview,
    required Color textColor,
    required String fontFamily,
    required bool isOut,
    required bool showSenderName,
    required bool showTopicPill,
    required bool hasForward,
    required bool hasReply,
    required bool isVisualMedia,
    required bool hasOtherMedia,
    required bool hasText,
    required bool hasTranslation,
    required bool hasWebpage,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        7,
        10,
        (isVisualMedia ||
                hasOtherMedia ||
                hasText ||
                hasTranslation ||
                hasWebpage)
            ? 5
            : 6,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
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
          if (showTopicPill)
            SelectionContainer.disabled(
              child: Padding(
                padding: EdgeInsets.only(
                  top: showSenderName ? 3 : 0,
                  bottom: hasReply ? 4 : 1,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          '# ${msg.topicTitle}',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 11.2,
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
            ),
          if (hasForward)
            SelectionContainer.disabled(
              child: Padding(
                padding:
                    EdgeInsets.only(bottom: hasReply ? 4 : 2),
                child: MouseRegion(
                  cursor: !forPreview
                      ? SystemMouseCursors.click
                      : MouseCursor.defer,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: !forPreview
                        ? () {
                            if (msg.fwdFromPeerId != 0) {
                              showPeerProfileModal(
                                context,
                                widget.store,
                                peerId: msg.fwdFromPeerId,
                              );
                            } else {
                              widget.store.showToast(
                                'Sender profile is hidden by privacy settings',
                              );
                            }
                          }
                        : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SolarIcon(
                          'forward',
                          size: 12,
                          color: isOut
                              ? Colors.white
                                  .withValues(alpha: 0.85)
                              : p.accent,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                'Forwarded from ${msg.fwdFromName}',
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
            ),
          if (hasReply)
            BubbleReplyQuote(
              message: msg,
              palette: p,
              config: config,
              store: widget.store,
              textColor: textColor,
              isOut: isOut,
              forPreview: forPreview,
              onTap: widget.onJumpToReply != null
                  ? () => widget.onJumpToReply!(msg.replyToMsgId)
                  : null,
            ),
        ],
      ),
    );
  }

  Widget _buildBubbleCommentsFooter({
    required ChatMessage msg,
    required ExteraPalette p,
    required bool isOut,
    required String fontFamily,
  }) {
    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.store.openDiscussion(msg),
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
                    msg.repliesCount > 0
                        ? '${formatGroupedInt(msg.repliesCount)} ${msg.repliesCount == 1 ? 'Comment' : 'Comments'}'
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
                      fontFamilyFallback: ExteraTypography.fallbackChain,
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
  }
}
