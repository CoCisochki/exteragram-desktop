part of '../message_bubble.dart';

class _AyuDeletedInlineMeta extends StatelessWidget {
  const _AyuDeletedInlineMeta({
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final isOut = message.isOut;
    final timeColor = isOut ? palette.outTime : palette.inTime;
    final checkColor = isOut ? palette.outCheck : palette.inTime;
    final deletedColor = isOut
        ? Colors.white.withValues(alpha: 0.72)
        : (Color.lerp(palette.textMuted, palette.danger, 0.35) ??
            palette.textMuted);
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final viewsText = formatCompactViews(
      message.viewsCount,
      config.disableNumberRounding,
    );

    return SelectionContainer.disabled(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          SolarIcon('delete', size: 11, color: deletedColor),
          const SizedBox(width: 2.5),
          Text(
            'deleted',
            style: TextStyle(
              color: deletedColor,
              fontSize: 10.8,
              fontWeight: FontWeight.w500,
              fontStyle: FontStyle.italic,
              height: 1.0,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(width: 5),
          if (message.editHistoryCount > 0) ...<Widget>[
            MouseRegion(
              cursor:
                  forPreview ? MouseCursor.defer : SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: forPreview
                    ? null
                    : () => showEditHistoryModal(context, store, message),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4.5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: timeColor.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon('history', size: 10, color: timeColor),
                      const SizedBox(width: 2),
                      Text(
                        '${message.editHistoryCount}',
                        style: TextStyle(
                          color: timeColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          height: 1.0,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          if (viewsText.isNotEmpty) ...<Widget>[
            SolarIcon('eye', size: 11.5, color: timeColor),
            const SizedBox(width: 3),
            Text(
              viewsText,
              style: TextStyle(
                color: timeColor,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                height: 1.0,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(width: 5),
          ],
          if (message.postAuthor.isNotEmpty) ...<Widget>[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: Text(
                '${message.postAuthor},',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: timeColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.0,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          if (message.editDate > 0) ...<Widget>[
            if (config.replaceEditedWithIcon)
              SolarIcon('edit', size: 11, color: timeColor)
            else
              Text(
                'edited',
                style: TextStyle(
                  color: timeColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.0,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            const SizedBox(width: 4),
          ],
          Text(
            formatBubbleTime(message.date, config.formatTimeWithSeconds),
            style: TextStyle(
              color: timeColor,
              fontSize: 11.2,
              fontWeight: FontWeight.w500,
              height: 1.0,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          if (isOut) ...<Widget>[
            const SizedBox(width: 3.5),
            SolarIcon(
              message.isRead ? 'check_double' : 'check_single',
              size: 13.5,
              color: checkColor,
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> _showStickerInfoDialog(
  BuildContext context,
  ChatStore store,
  ChatMessage msg,
) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final emojiHint = msg.mediaLabel.startsWith('Sticker ')
      ? msg.mediaLabel.substring(8).trim()
      : (msg.mediaLabel == 'Sticker' ? '' : msg.mediaLabel.trim());
  final kindLabel = switch (msg.mediaType) {
    'sticker_tgs' => 'Animated Sticker (TGS)',
    'sticker_webm' => 'Video Sticker (WEBM)',
    _ => 'Static Sticker (WebP)',
  };
  final isAnimated =
      msg.mediaType == 'sticker_tgs' || msg.mediaType == 'sticker_webm';

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return ExteraDialogShell(
        palette: p,
        config: cfg,
        fontFamily: ff,
        title: 'Sticker',
        width: 340,
        maxHeight: 460,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: SizedBox(
                  width: 148,
                  height: 148,
                  child: ValueListenableBuilder<int>(
                    valueListenable:
                        store.docThumbNotifier(msg.peerId, msg.msgId),
                    builder: (context, _, __) {
                      final bytes = store.docThumbFor(msg.peerId, msg.msgId);
                      if (isAnimated) {
                        return AnimatedMediaFrame(
                          store: store,
                          streamKey: 'st_dlg:${msg.peerId}:${msg.msgId}',
                          peerId: msg.peerId,
                          msgId: msg.msgId,
                          targetSize: 148,
                          loop: true,
                          enabled: true,
                          fallbackBytes: bytes,
                          width: 148,
                          height: 148,
                          fit: BoxFit.contain,
                        );
                      }
                      if (bytes != null) {
                        return Image.memory(
                          bytes,
                          width: 148,
                          height: 148,
                          cacheWidth: 296,
                          fit: BoxFit.contain,
                        );
                      }
                      return Center(
                        child: SolarIcon(
                          'sticker',
                          size: 48,
                          color: p.iconSecondary,
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ExteraSectionCard(
                palette: p,
                radius: cfg.sectionRadius,
                dividerIndent: 16.0,
                children: <Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: ff,
                    title: 'Format',
                    trailing: Text(
                      kindLabel,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  if (emojiHint.isNotEmpty)
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: ff,
                      title: 'Emoji',
                      trailing: AppleEmojiGlyph(emoji: emojiHint, size: 22),
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: emojiHint));
                        store.showToast('Emoji copied');
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Save',
                      onTap: () {
                        saveMessageMediaWithPrompt(store, msg);
                        Navigator.of(dialogCtx).pop();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: p,
                      fontFamily: ff,
                      label: (msg.stickerSetId != 0 ||
                              msg.stickerSetShortName.isNotEmpty)
                          ? 'View Pack'
                          : 'Sticker Packs',
                      onTap: () {
                        Navigator.of(dialogCtx).pop();
                        if (msg.stickerSetId != 0 ||
                            msg.stickerSetShortName.isNotEmpty) {
                          showStickerPackPreviewModal(
                            context,
                            store,
                            setId: msg.stickerSetId,
                            accessHash: msg.stickerSetAccessHash,
                            shortName: msg.stickerSetShortName,
                          );
                        } else {
                          showExteraSettingsModal(
                            context,
                            store,
                            initialPage: 'stickers',
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _AnimatedBubbleReactionsRow extends StatelessWidget {
  const _AnimatedBubbleReactionsRow({
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.isVisualOnly,
    required this.metaReserveWidth,
    required this.forPreview,
    this.padding,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool isVisualOnly;
  final double metaReserveWidth;
  final bool forPreview;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final animateCe = !forPreview &&
        store.coreSettings.isAnimationEnabled(PowerSavingBits.emojiChat);

    return SelectionContainer.disabled(
      child: Padding(
        padding: padding ??
            EdgeInsets.fromLTRB(
              10,
              isVisualOnly ? 6 : 4,
              isVisualOnly ? 10 : metaReserveWidth + 10,
              6,
            ),
        child: Wrap(
          spacing: 5,
          runSpacing: 4,
          children: <Widget>[
            for (final r in message.reactions)
              ExteraBouncePop(
                key: ValueKey<String>(
                  'rxn:${r.customId != 0 ? r.customId : r.emoji}',
                ),
                triggerKey: '${r.chosen}:${r.count}',
                child: ExteraSpringTap(
                  enabled: !forPreview,
                  pressScale: 0.93,
                  onTap: forPreview
                      ? null
                      : () => store.toggleReaction(
                            message,
                            r.customId != 0 ? 'custom:${r.customId}' : r.emoji,
                          ),
                  onLongPress: (forPreview ||
                          message.msgId <= 0 ||
                          !message.canViewReactions)
                      ? null
                      : () => showMessageReactionsModal(
                            context,
                            store,
                            message,
                            initialEmoji: r.customId != 0 ? '' : r.emoji,
                            initialDocId: r.customId,
                          ),
                  onSecondaryTapUp: (forPreview ||
                          message.msgId <= 0 ||
                          !message.canViewReactions)
                      ? null
                      : (_) => showMessageReactionsModal(
                            context,
                            store,
                            message,
                            initialEmoji: r.customId != 0 ? '' : r.emoji,
                            initialDocId: r.customId,
                          ),
                  child: Container(
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: r.chosen
                          ? (isOut
                              ? Colors.white.withValues(alpha: 0.25)
                              : p.accentSoft)
                          : textColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (r.customId != 0) ...<Widget>[
                          AnimatedCustomEmoji(
                            store: store,
                            docId: r.customId,
                            fallbackEmoji:
                                (r.emoji.isNotEmpty && r.emoji != '*')
                                    ? r.emoji
                                    : '',
                            size: 18,
                            animate: animateCe,
                            color: textColor,
                            fallbackStyle: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ] else if (r.emoji == '*' || r.emoji.isEmpty) ...<Widget>[
                          SolarIcon(
                            'star',
                            size: 14.5,
                            color: r.chosen
                                ? (isOut
                                    ? Colors.white
                                    : const Color(0xFFFFB74D))
                                : const Color(0xFFFFB74D),
                          ),
                          const SizedBox(width: 3.5),
                        ] else ...<Widget>[
                          AppleEmojiGlyph(
                            emoji: r.emoji,
                            size: 18,
                            style: TextStyle(
                              color: textColor,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          '${r.count}',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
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
