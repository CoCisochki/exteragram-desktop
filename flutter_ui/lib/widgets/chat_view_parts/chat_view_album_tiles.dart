part of '../chat_view.dart';

class _AlbumCaptionRichText extends StatefulWidget {
  const _AlbumCaptionRichText({
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.searchHighlight,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final String searchHighlight;

  @override
  State<_AlbumCaptionRichText> createState() => _AlbumCaptionRichTextState();
}

class _AlbumCaptionRichTextState extends State<_AlbumCaptionRichText> {
  final Set<int> _revealedSpoilers = <int>{};
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _handleUrlTap(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      return;
    }
    unawaited(
      TelegramDeeplinks.open(context, widget.store, trimmed).then((ok) {
        if (!ok) {
          Clipboard.setData(ClipboardData(text: trimmed));
          widget.store.showToast('Link copied');
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final msg = widget.message;
    final text = msg.text;
    final p = widget.palette;
    final config = widget.config;
    final baseColor = widget.textColor;
    final isOut = widget.isOut;
    final defaultFamily = ExteraTypography.fontFamily(config.fontMode);

    final cuts = <int>{0, text.length};
    final customEmojiRanges = <({int start, int end})>[];
    for (final e in msg.entities) {
      if (e.type == 'custom_emoji' && parseUint64Id(e.data) != 0) {
        final start = e.offset.clamp(0, text.length);
        final end = (e.offset + e.length).clamp(start, text.length);
        if (end > start) {
          customEmojiRanges.add((start: start, end: end));
          cuts.add(start);
          cuts.add(end);
        }
      }
    }
    bool insideCustomEmoji(int pos) {
      for (final ce in customEmojiRanges) {
        if (pos > ce.start && pos < ce.end) {
          return true;
        }
      }
      return false;
    }

    for (final e in msg.entities) {
      final start = e.offset.clamp(0, text.length);
      final end = (e.offset + e.length).clamp(start, text.length);
      if (end > start) {
        if (!insideCustomEmoji(start)) {
          cuts.add(start);
        }
        if (!insideCustomEmoji(end)) {
          cuts.add(end);
        }
      }
    }

    final highlightRanges = <({int start, int end})>[];
    final query = widget.searchHighlight.trim();
    if (query.isNotEmpty) {
      final lower = text.toLowerCase();
      final lowerQ = query.toLowerCase();
      var from = 0;
      while (from < lower.length) {
        final idx = lower.indexOf(lowerQ, from);
        if (idx < 0) {
          break;
        }
        final end = idx + lowerQ.length;
        highlightRanges.add((start: idx, end: end));
        if (!insideCustomEmoji(idx)) {
          cuts.add(idx);
        }
        if (!insideCustomEmoji(end)) {
          cuts.add(end);
        }
        from = end;
      }
    }

    final sortedCuts = cuts.toList()..sort();
    final spans = <InlineSpan>[];
    final animateCe = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);

    for (var i = 0; i < sortedCuts.length - 1; i++) {
      final start = sortedCuts[i];
      final end = sortedCuts[i + 1];
      if (end <= start) {
        continue;
      }
      var weight = FontWeight.normal;
      var fontStyle = FontStyle.normal;
      final decorations = <TextDecoration>[];
      var color = baseColor;
      String? fontFamily;
      double? fontSize;
      double? height;
      Color? bgColor;
      int? spoilerId;
      var hiddenSpoiler = false;
      int? customEmojiDocId;
      String linkTarget = '';
      String interactiveKind = '';
      String interactiveToken = '';

      for (var ei = 0; ei < msg.entities.length; ei++) {
        final e = msg.entities[ei];
        if (e.offset <= start && (e.offset + e.length) >= end) {
          switch (e.type) {
            case 'custom_emoji':
              customEmojiDocId = parseUint64Id(e.data);
              break;
            case 'bold':
              weight = FontWeight.w700;
              break;
            case 'italic':
              fontStyle = FontStyle.italic;
              break;
            case 'underline':
              decorations.add(TextDecoration.underline);
              break;
            case 'strike':
              decorations.add(TextDecoration.lineThrough);
              break;
            case 'code':
              fontFamily = ExteraTypography.monoFamily;
              fontSize = (config.messageFontSize - 0.8).clamp(11.0, 18.0);
              bgColor = baseColor.withValues(alpha: 0.12);
              interactiveKind = 'code';
              final es = e.offset.clamp(0, text.length);
              final ee = (e.offset + e.length).clamp(es, text.length);
              interactiveToken = text.substring(es, ee);
              break;
            case 'pre':
              fontFamily = ExteraTypography.monoFamily;
              fontSize = (config.messageFontSize - 1.0).clamp(11.0, 18.0);
              height = 1.42;
              bgColor = baseColor.withValues(alpha: 0.14);
              break;
            case 'url':
            case 'custom_url':
            case 'text_url':
              color = isOut ? const Color(0xFFBFE6FF) : p.accent;
              final es = e.offset.clamp(0, text.length);
              final ee = (e.offset + e.length).clamp(es, text.length);
              linkTarget = e.data.isNotEmpty ? e.data : text.substring(es, ee);
              break;
            case 'mention_name':
              color = isOut ? const Color(0xFFBFE6FF) : p.accent;
              interactiveKind = 'mention_name';
              interactiveToken = e.data.trim();
              break;
            case 'mention':
            case 'hashtag':
            case 'bot_command':
            case 'cashtag':
            case 'email':
            case 'phone':
              color = isOut ? const Color(0xFFBFE6FF) : p.accent;
              interactiveKind = e.type;
              final es = e.offset.clamp(0, text.length);
              final ee = (e.offset + e.length).clamp(es, text.length);
              interactiveToken = text.substring(es, ee).trim();
              break;
            case 'spoiler':
              spoilerId = ei;
              if (!_revealedSpoilers.contains(ei)) {
                hiddenSpoiler = true;
              }
              break;
          }
        }
      }

      if (!hiddenSpoiler && highlightRanges.isNotEmpty) {
        for (final r in highlightRanges) {
          if (r.start <= start && r.end >= end) {
            bgColor = p.accent.withValues(alpha: 0.35);
            break;
          }
        }
      }

      if (customEmojiDocId != null && customEmojiDocId != 0 && !hiddenSpoiler) {
        final ceSize = (config.messageFontSize * 1.18).clamp(14.0, 24.0);
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: AnimatedCustomEmoji(
              store: widget.store,
              docId: customEmojiDocId,
              fallbackEmoji: text.substring(start, end),
              size: ceSize,
              animate: animateCe,
              color: color,
              fallbackStyle: TextStyle(
                fontSize: fontSize ?? config.messageFontSize,
                fontFamily: fontFamily ?? defaultFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
                color: color,
              ),
            ),
          ),
        );
        continue;
      }

      if (hiddenSpoiler && spoilerId != null) {
        final capturedId = spoilerId;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: BubbleSpoilerParticlesBox(
              text: text.substring(start, end),
              style: TextStyle(
                fontWeight: weight,
                fontStyle: fontStyle,
                color: baseColor,
                fontSize: fontSize ?? config.messageFontSize,
                height: height ?? 1.26,
                fontFamily: fontFamily ?? defaultFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
              particleColor: baseColor.withValues(alpha: 0.76),
              animate: widget.store.coreSettings.isAnimationEnabled(
                PowerSavingBits.chatSpoiler,
              ),
              onReveal: () => setState(() => _revealedSpoilers.add(capturedId)),
            ),
          ),
        );
        continue;
      }

      TapGestureRecognizer? recognizer;
      if (interactiveKind.isNotEmpty) {
        final kind = interactiveKind;
        final token = interactiveToken;
        recognizer = TapGestureRecognizer()
          ..onTap = () {
            if (token.isEmpty) {
              return;
            }
            if (kind == 'mention_name') {
              final uid = parseUint64Id(token);
              if (uid != 0) {
                showPeerProfileModal(context, widget.store, peerId: uid);
              }
            } else if (kind == 'mention') {
              widget.store.resolveUsernameInfo(token);
            } else if (kind == 'hashtag' || kind == 'cashtag') {
              widget.store.openSearchWithQuery(token);
            } else if (kind == 'bot_command') {
              widget.store.sendText(token);
            } else if (kind == 'email') {
              unawaited(openExternalUrl('mailto:$token'));
            } else if (kind == 'phone') {
              Clipboard.setData(ClipboardData(text: token));
              widget.store.showToast('Phone number copied');
            } else if (kind == 'code') {
              Clipboard.setData(ClipboardData(text: token));
              widget.store.showToast('Copied code to clipboard');
            }
          };
        _recognizers.add(recognizer);
      } else if (linkTarget.isNotEmpty) {
        final capturedUrl = linkTarget;
        recognizer = TapGestureRecognizer()
          ..onTap = () => _handleUrlTap(capturedUrl);
        _recognizers.add(recognizer);
      } else if (spoilerId != null) {
        final capturedId = spoilerId;
        recognizer = TapGestureRecognizer()
          ..onTap = () => setState(() => _revealedSpoilers.remove(capturedId));
        _recognizers.add(recognizer);
      }

      final spanStyle = TextStyle(
        fontWeight: weight,
        fontStyle: fontStyle,
        decoration:
            decorations.isEmpty ? null : TextDecoration.combine(decorations),
        color: color,
        fontSize: fontSize ?? config.messageFontSize,
        height: height ?? 1.26,
        fontFamily: fontFamily ?? defaultFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
        backgroundColor: bgColor,
      );
      spans.addAll(
        buildAppleEmojiSpans(
          text.substring(start, end),
          style: spanStyle,
          emojiSize: (fontSize ?? config.messageFontSize) * 1.15,
          recognizer: recognizer,
          mouseCursor: (interactiveKind.isNotEmpty || linkTarget.isNotEmpty)
              ? SystemMouseCursors.click
              : null,
        ),
      );
    }

    return Text.rich(
      TextSpan(children: spans),
      style: TextStyle(
        color: baseColor,
        fontSize: config.messageFontSize,
        height: 1.26,
        fontFamily: defaultFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
      ),
    );
  }
}

class _AlbumPhotoTile extends StatefulWidget {
  const _AlbumPhotoTile({
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.showOverlayTime,
    required this.timeText,
    required this.isOut,
    required this.isEdited,
    required this.isRead,
    this.viewsCount = 0,
    this.isDeleted = false,
    this.disableNumberRounding = false,
    required this.replaceEditedWithIcon,
    required this.fontFamily,
    required this.selectionMode,
    required this.selected,
    required this.onTap,
    required this.onReply,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool showOverlayTime;
  final String timeText;
  final bool isOut;
  final bool isEdited;
  final bool isRead;
  final int viewsCount;
  final bool isDeleted;
  final bool disableNumberRounding;
  final bool replaceEditedWithIcon;
  final String fontFamily;
  final bool selectionMode;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onReply;

  @override
  State<_AlbumPhotoTile> createState() => _AlbumPhotoTileState();
}

class _AlbumPhotoTileState extends State<_AlbumPhotoTile> {
  bool _spoilerRevealed = false;

  String _formatDurationMs(int ms) {
    final totalSec = (ms / 1000).round().clamp(0, 359999);
    final mins = totalSec ~/ 60;
    final secs = totalSec % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  void _openMenu(BuildContext context, TapDownDetails details) {
    final message = widget.message;
    final store = widget.store;
    final renderObj = context.findRenderObject();
    Rect? rect;
    if (renderObj is RenderBox && renderObj.hasSize) {
      rect = renderObj.localToGlobal(Offset.zero) & renderObj.size;
    }
    final isPhoto = message.mediaType == 'photo';
    final previewBytes = isPhoto
        ? store.photoFor(message.peerId, message.msgId)
        : store.docThumbFor(message.peerId, message.msgId);
    final preview = previewBytes != null && rect != null
        ? ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              previewBytes,
              width: rect.width,
              height: rect.height,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          )
        : const SizedBox.shrink();
    final isPinned = store
        .pinnedMessagesFor(message.peerId, topicRootId: message.topicRootId)
        .any((m) => m.msgId == message.msgId);
    showMessageContextMenu(
      context: context,
      globalPosition: details.globalPosition,
      bubbleRect: rect,
      bubblePreview: preview,
      message: message,
      store: store,
      onReply: widget.onReply,
      onEdit: message.isOut ? () => store.setEditingMessage(message) : null,
      onForward: () => showForwardPickerDialog(context, store, message),
      onPin: () => store.pinMessage(message, unpin: isPinned),
      onReact: (emoji) => store.toggleReaction(message, emoji),
      onTranslate: (store.coreSettings.translateButtonEnabled &&
              message.text.isNotEmpty)
          ? () => store.translateMessage(message)
          : null,
      onSaveToDownloads: () => saveMessageMediaWithPrompt(store, message),
      onEditHistory: message.editHistoryCount > 0
          ? () => showEditHistoryModal(context, store, message)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final store = widget.store;
    final p = widget.palette;
    final isPhoto = message.mediaType == 'photo';
    final isVideo = message.mediaType == 'video';
    final showSpoiler = message.hasSpoiler && !_spoilerRevealed;
    final cacheW = math.max(
      128,
      (280.0 * MediaQuery.devicePixelRatioOf(context)).round(),
    );
    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (showSpoiler && !widget.selectionMode) {
              setState(() => _spoilerRevealed = true);
              return;
            }
            widget.onTap();
          },
          onSecondaryTapDown: (details) => _openMenu(context, details),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ValueListenableBuilder<int>(
                valueListenable: isPhoto
                    ? store.photoNotifier(message.peerId, message.msgId)
                    : store.docThumbNotifier(message.peerId, message.msgId),
                builder: (context, _, __) {
                  final bytes = isPhoto
                      ? store.photoFor(message.peerId, message.msgId)
                      : store.docThumbFor(message.peerId, message.msgId);
                  if (bytes != null) {
                    return Image.memory(
                      bytes,
                      cacheWidth: cacheW,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    );
                  }
                  return ColoredBox(
                    color: widget.textColor.withValues(alpha: 0.1),
                    child: Center(
                      child: SolarIcon(
                        isVideo ? 'video' : 'photo',
                        size: 26,
                        color: widget.textColor.withValues(alpha: 0.65),
                      ),
                    ),
                  );
                },
              ),
              if (isVideo) ...<Widget>[
                Center(
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      color: Color(0x88000000),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const SolarIcon(
                      'play',
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
                Positioned(
                  left: 6,
                  top: 6,
                  child: Container(
                    height: 20,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: const Color(0x88000000),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      message.durationMs > 0
                          ? _formatDurationMs(message.durationMs)
                          : 'Video',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
              ],
              if (message.hasSpoiler)
                Positioned.fill(
                  child: BubbleAnimatedSpoilerOverlay(
                    revealed: _spoilerRevealed,
                    animate: store.coreSettings.isAnimationEnabled(
                      PowerSavingBits.chatSpoiler,
                    ),
                    seed: message.msgId ^ message.peerId,
                    fontFamily: widget.fontFamily,
                    showLabel: false,
                  ),
                ),
              if (widget.selectionMode)
                Positioned(
                  right: 6,
                  top: 6,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.selected
                          ? p.accent
                          : Colors.black.withValues(alpha: 0.42),
                      border: Border.all(
                        color: Colors.white,
                        width: 1.6,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: widget.selected
                        ? const SolarIcon(
                            'check',
                            size: 12,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ),
              if (widget.showOverlayTime)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    height: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: const Color(0x88000000),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (widget.isDeleted) ...<Widget>[
                          const SolarIcon(
                            'deleted',
                            size: 11,
                            color: Color(0xFFFF8A80),
                          ),
                          const SizedBox(width: 4),
                        ],
                        if (widget.viewsCount > 0) ...<Widget>[
                          const SolarIcon(
                            'eye',
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            formatCompactViews(
                              widget.viewsCount,
                              widget.disableNumberRounding,
                            ),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 5),
                        ],
                        if (widget.isEdited) ...<Widget>[
                          if (widget.replaceEditedWithIcon)
                            const SolarIcon(
                              'edit',
                              size: 11,
                              color: Colors.white,
                            )
                          else
                            Text(
                              'edited',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          widget.timeText,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        if (widget.isOut) ...<Widget>[
                          const SizedBox(width: 3),
                          SolarIcon(
                            widget.isRead ? 'check_double' : 'check_single',
                            size: 13,
                            color: Colors.white,
                          ),
                        ],
                      ],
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
