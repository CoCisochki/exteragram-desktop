part of '../bubble_rich_cards.dart';

class BubbleReplyQuote extends StatefulWidget {
  const BubbleReplyQuote({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
    this.onTap,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;
  final VoidCallback? onTap;

  @override
  State<BubbleReplyQuote> createState() => _BubbleReplyQuoteState();
}

class _BubbleReplyQuoteState extends State<BubbleReplyQuote> {
  bool _hovered = false;

  Color _resolveAccentColor() {
    final msg = widget.message;
    final p = widget.palette;
    if (!widget.config.replyColors) {
      return widget.textColor.withValues(alpha: 0.72);
    }
    if (widget.isOut) {
      return p.outReplyLine;
    }
    if (msg.replyToAccentColorIndex >= 0) {
      return ExteraTokens.peerColor(msg.replyToAccentColorIndex);
    }
    for (final candidate in widget.store.visibleMessages) {
      if (candidate.msgId == msg.replyToMsgId &&
          candidate.peerId == msg.peerId) {
        return ExteraTokens.peerColor(candidate.fromColorIndex);
      }
    }
    if (msg.replyToAuthor.isNotEmpty) {
      var hash = 0;
      for (final unit in msg.replyToAuthor.codeUnits) {
        hash = (hash * 31 + unit) & 0x7fffffff;
      }
      return ExteraTokens.peerColor(hash);
    }
    return p.inReplyLine;
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final config = widget.config;
    final p = widget.palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final accentColor = _resolveAccentColor();
    final barColor = accentColor;
    final Color authorColor;
    if (!config.replyColors) {
      authorColor = widget.textColor.withValues(alpha: 0.90);
    } else if (widget.isOut) {
      authorColor = p.outReplyLine;
    } else if (!p.isDark && accentColor.computeLuminance() > 0.30) {
      authorColor = Color.lerp(accentColor, Colors.black, 0.22)!;
    } else {
      authorColor = accentColor;
    }

    final double bgAlpha;
    if (widget.isOut) {
      bgAlpha = p.isDark
          ? (_hovered ? 0.18 : 0.12)
          : (_hovered ? 0.24 : 0.16);
    } else {
      bgAlpha = p.isDark
          ? (_hovered ? 0.18 : 0.12)
          : (_hovered ? 0.14 : 0.09);
    }
    final Color bgColor;
    if (config.replyBackground) {
      bgColor = config.replyColors
          ? accentColor.withValues(alpha: bgAlpha)
          : widget.textColor.withValues(alpha: _hovered ? 0.15 : 0.10);
    } else {
      bgColor = _hovered
          ? widget.textColor.withValues(alpha: 0.06)
          : Colors.transparent;
    }

    final quoteText = msg.replyQuote.trim();
    final rawPreview = msg.replyToPreview;
    final trimmedPreview = rawPreview.trim();
    final previewText = quoteText.isNotEmpty
        ? quoteText
        : (trimmedPreview.isNotEmpty
            ? trimmedPreview
            : (msg.replyHasPhoto ? 'Photo' : ''));

    if (msg.replyToAuthor.isEmpty && previewText.isEmpty) {
      return const SizedBox.shrink();
    }

    final clickable = !widget.forPreview && widget.onTap != null;

    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: clickable ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: clickable ? (_) => setState(() => _hovered = true) : null,
        onExit: clickable ? (_) => setState(() => _hovered = false) : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: clickable ? widget.onTap : null,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              color: bgColor,
              child: Stack(
                children: <Widget>[
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 3,
                    child: ColoredBox(color: barColor),
                  ),
                  if (msg.replyToBackgroundEmojiId != 0 && config.replyBackground)
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      width: 118,
                      child: IgnorePointer(
                        child: _ReplyBackgroundPattern(
                          store: widget.store,
                          docId: msg.replyToBackgroundEmojiId,
                          tintColor: accentColor,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
                    child: Row(
                      mainAxisSize: MainAxisSize.max,
                      children: <Widget>[
                        if (msg.replyHasPhoto) ...<Widget>[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: SizedBox(
                              width: 32,
                              height: 32,
                              child: ValueListenableBuilder<int>(
                                valueListenable: widget.store.photoNotifier(
                                  msg.peerId,
                                  msg.replyToMsgId,
                                ),
                                builder: (context, _, __) {
                                  final replyPhoto = widget.store.photoFor(
                                    msg.peerId,
                                    msg.replyToMsgId,
                                  );
                                  if (replyPhoto != null) {
                                    return Image.memory(
                                      replyPhoto,
                                      cacheWidth: 64,
                                      cacheHeight: 64,
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                    );
                                  }
                                  return ColoredBox(
                                    color: widget.textColor
                                        .withValues(alpha: 0.12),
                                    child: Center(
                                      child: SolarIcon(
                                        'photo',
                                        size: 15,
                                        color: widget.textColor
                                            .withValues(alpha: 0.45),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text.rich(
                                      TextSpan(
                                        children: buildAppleEmojiSpans(
                                          msg.replyToAuthor.isNotEmpty
                                              ? msg.replyToAuthor
                                              : 'Reply',
                                          style: TextStyle(
                                            color: authorColor,
                                            fontSize: 12.2,
                                            fontWeight: FontWeight.w700,
                                            height: 1.2,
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
                                  if (quoteText.isNotEmpty)
                                    SolarIcon(
                                      'mini_quote',
                                      size: 11,
                                      color: authorColor.withValues(alpha: 0.85),
                                    ),
                                ],
                              ),
                              if (previewText.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 1),
                                Builder(
                                  builder: (context) {
                                    final previewStyle = TextStyle(
                                      color: widget.textColor
                                          .withValues(alpha: 0.85),
                                      fontSize: 12.2,
                                      fontStyle: quoteText.isNotEmpty
                                          ? FontStyle.italic
                                          : FontStyle.normal,
                                      height: 1.2,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    );
                                    final animateCe = !widget.forPreview &&
                                        widget.store.coreSettings
                                            .isAnimationEnabled(
                                          PowerSavingBits.emojiChat,
                                        );
                                    final List<MessageEntity> previewEntities;
                                    if (quoteText.isNotEmpty ||
                                        rawPreview.isEmpty ||
                                        msg.replyToEntities.isEmpty) {
                                      previewEntities = const <MessageEntity>[];
                                    } else {
                                      final leadingTrim = rawPreview.length -
                                          rawPreview.trimLeft().length;
                                      if (leadingTrim == 0) {
                                        previewEntities = msg.replyToEntities;
                                      } else {
                                        previewEntities = <MessageEntity>[
                                          for (final e in msg.replyToEntities)
                                            if (e.offset - leadingTrim + e.length >
                                                    0 &&
                                                e.offset - leadingTrim <
                                                    previewText.length)
                                              MessageEntity(
                                                type: e.type,
                                                offset: (e.offset - leadingTrim)
                                                    .clamp(0, previewText.length),
                                                length: (e.offset -
                                                            leadingTrim +
                                                            e.length)
                                                        .clamp(
                                                            0, previewText.length) -
                                                    (e.offset - leadingTrim)
                                                        .clamp(
                                                            0, previewText.length),
                                                data: e.data,
                                              ),
                                        ];
                                      }
                                    }
                                    return Text.rich(
                                      TextSpan(
                                        children: buildRichPreviewSpans(
                                          store: widget.store,
                                          text: previewText,
                                          entities: previewEntities,
                                          style: previewStyle,
                                          animate: animateCe,
                                        ),
                                      ),
                                      maxLines: quoteText.isNotEmpty ? 2 : 1,
                                      overflow: TextOverflow.ellipsis,
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReplyBackgroundPattern extends StatelessWidget {
  const _ReplyBackgroundPattern({
    required this.store,
    required this.docId,
    required this.tintColor,
  });

  final ChatStore store;
  final int docId;
  final Color tintColor;

  static const List<({double right, double top, double size, double angle, double opacity})>
      _placements = <({double right, double top, double size, double angle, double opacity})>[
    (right: 6, top: -2, size: 15, angle: 0.24, opacity: 0.24),
    (right: 32, top: 10, size: 14, angle: -0.32, opacity: 0.20),
    (right: 14, top: 24, size: 13, angle: 0.14, opacity: 0.22),
    (right: 58, top: 2, size: 13, angle: -0.18, opacity: 0.15),
    (right: 48, top: 23, size: 12, angle: 0.28, opacity: 0.14),
    (right: 84, top: 12, size: 12, angle: -0.22, opacity: 0.09),
  ];

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: <Color>[Colors.transparent, Colors.white, Colors.white],
        stops: <double>[0.0, 0.45, 1.0],
      ).createShader(bounds),
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            for (final spot in _placements)
              Positioned(
                right: spot.right,
                top: spot.top,
                child: Transform.rotate(
                  angle: spot.angle,
                  child: Opacity(
                    opacity: spot.opacity,
                    child: AnimatedCustomEmoji(
                      store: store,
                      docId: docId,
                      size: spot.size,
                      animate: false,
                      color: tintColor,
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

class BubbleBlockquoteCard extends StatelessWidget {
  const BubbleBlockquoteCard({
    super.key,
    required this.quoteText,
    required this.formattedSpan,
    required this.expandable,
    required this.isExpanded,
    required this.palette,
    required this.config,
    required this.textColor,
    required this.isOut,
    required this.maxInnerWidth,
    required this.forPreview,
    required this.onToggleExpand,
  });

  final String quoteText;
  final TextSpan formattedSpan;
  final bool expandable;
  final bool isExpanded;
  final ExteraPalette palette;
  final ExteraConfig config;
  final Color textColor;
  final bool isOut;
  final double maxInnerWidth;
  final bool forPreview;
  final VoidCallback onToggleExpand;

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final accentColor = isOut ? palette.outReplyLine : palette.inReplyLine;
    final bgColor = accentColor.withValues(alpha: 0.13);

    final bodyStyle = TextStyle(
      color: textColor,
      fontSize: (config.messageFontSize - 0.5).clamp(11.5, 19.5),
      height: 1.26,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );

    final animDuration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 220,
      standardMs: 150,
    );
    final animCurve = Material3Tokens.curveFor(config.transitionMode);
    final canCollapse = expandable;
    final quoteBody = AnimatedSize(
      duration: animDuration,
      curve: animCurve,
      alignment: Alignment.topLeft,
      child: Text.rich(
        formattedSpan,
        maxLines: (canCollapse && !isExpanded) ? 3 : null,
        overflow: (canCollapse && !isExpanded)
            ? TextOverflow.ellipsis
            : TextOverflow.visible,
        style: bodyStyle,
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: ColoredBox(
        color: bgColor,
        child: Stack(
          children: <Widget>[
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 3,
              child: ColoredBox(color: accentColor),
            ),
            Positioned(
              top: 5,
              right: 6,
              child: SelectionContainer.disabled(
                child: SolarIcon(
                  'mini_quote',
                  size: 12,
                  color: accentColor.withValues(alpha: 0.85),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 6, 22, 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  quoteBody,
                  if (canCollapse)
                    SelectionContainer.disabled(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: MouseRegion(
                          cursor: forPreview
                              ? MouseCursor.defer
                              : SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: forPreview ? null : onToggleExpand,
                            child: Text(
                              isExpanded ? 'Show less' : 'Show more',
                              style: TextStyle(
                                color: accentColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BubbleCodeBlockCard extends StatelessWidget {
  const BubbleCodeBlockCard({
    super.key,
    required this.codeText,
    required this.language,
    required this.isCopied,
    required this.palette,
    required this.config,
    required this.forPreview,
    required this.onCopy,
  });

  final String codeText;
  final String language;
  final bool isCopied;
  final ExteraPalette palette;
  final ExteraConfig config;
  final bool forPreview;
  final VoidCallback onCopy;

  static final RegExp _codeTokenPattern = RegExp(
    r'(//[^\n]*|#[^\n]*|--[^\n]*|/\*[\s\S]*?\*/)|'
    r'''("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|`(?:\\.|[^`\\])*`)|'''
    r'(\b0[xX][0-9a-fA-F_]+\b|\b\d+(?:\.\d+)?\b)|'
    r'(\b(?:abstract|as|assert|async|await|bool|break|case|catch|class|const|'
    r'continue|covariant|default|def|defer|deferred|do|double|dynamic|elif|'
    r'else|enum|except|export|extends|extension|external|factory|false|final|'
    r'finally|float|fn|for|from|fun|func|function|get|go|if|impl|implements|'
    r'import|in|int|interface|is|lambda|late|let|library|match|mixin|mut|new|'
    r'null|None|on|operator|override|package|part|pass|print|private|protected|'
    r'pub|public|raise|required|rethrow|return|sealed|self|set|show|static|'
    r'String|struct|super|switch|sync|this|throw|true|try|type|typedef|typeof|'
    r'val|var|void|while|with|yield)\b)',
  );

  TextSpan _buildSyntaxHighlightedSpan(String code) {
    final commentColor =
        palette.isDark ? const Color(0xFF8B949E) : const Color(0xFF6E7781);
    final stringColor =
        palette.isDark ? const Color(0xFF7EE787) : const Color(0xFF116329);
    final numberColor =
        palette.isDark ? const Color(0xFFF2CC60) : const Color(0xFF953800);
    final keywordColor =
        palette.isDark ? const Color(0xFFFF7B72) : const Color(0xFFCF222E);

    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final match in _codeTokenPattern.allMatches(code)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: code.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      if (match.group(1) != null) {
        spans.add(
          TextSpan(
            text: token,
            style: TextStyle(
              color: commentColor,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: token,
            style: TextStyle(color: stringColor),
          ),
        );
      } else if (match.group(3) != null) {
        spans.add(
          TextSpan(
            text: token,
            style: TextStyle(color: numberColor),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: token,
            style: TextStyle(
              color: keywordColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      }
      cursor = match.end;
    }

    if (cursor < code.length) {
      spans.add(TextSpan(text: code.substring(cursor)));
    }
    return TextSpan(children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final langLabel = language.trim().isNotEmpty ? language.trim() : 'code';

    final cardBg =
        palette.isDark ? const Color(0xFF131820) : const Color(0xFFF4F6F9);
    final headerBg = palette.isDark
        ? Colors.white.withValues(alpha: 0.06)
        : const Color(0xFFE8ECF1);
    final borderColor = palette.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.08);
    final headerTextColor =
        palette.isDark ? const Color(0xFF9EA7B3) : const Color(0xFF57606A);
    final codeFg =
        palette.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF24292F);
    final copiedColor =
        palette.isDark ? const Color(0xFF7EE787) : const Color(0xFF1A7F37);

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor, width: 0.8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SelectionContainer.disabled(
              child: Container(
                color: headerBg,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: Row(
                  children: <Widget>[
                    SolarIcon('code', size: 12, color: headerTextColor),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        langLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: headerTextColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    MouseRegion(
                      cursor: forPreview
                          ? MouseCursor.defer
                          : SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: forPreview ? null : onCopy,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              SolarIcon(
                                isCopied ? 'check' : 'copy',
                                size: 12,
                                color: isCopied ? copiedColor : headerTextColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isCopied ? 'Copied' : 'Copy',
                                style: TextStyle(
                                  color:
                                      isCopied ? copiedColor : headerTextColor,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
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
                  ],
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
              child: Text.rich(
                _buildSyntaxHighlightedSpan(codeText),
                softWrap: false,
                style: TextStyle(
                  color: codeFg,
                  fontSize: (config.messageFontSize - 1.5).clamp(11.5, 16.0),
                  height: 1.42,
                  fontFamily: ExteraTypography.monoFamily,
                  fontFamilyFallback: const <String>['monospace'],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
