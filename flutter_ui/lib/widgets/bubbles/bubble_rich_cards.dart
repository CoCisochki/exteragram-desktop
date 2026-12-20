import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../../utils/url_launcher.dart';
import '../apple_emoji_atlas.dart';
import '../extera_m3_controls.dart';
import '../invoice_checkout_modal.dart';
import '../paid_reaction_sheet.dart';
import '../profile_modal.dart';
import '../solar_icon.dart';
import 'inline_meta_layout.dart';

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
      return widget.textColor.withValues(alpha: 0.65);
    }
    if (widget.isOut) {
      return p.outReplyLine;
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
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final accentColor = _resolveAccentColor();
    final barColor = accentColor;
    final authorColor = config.replyColors
        ? accentColor
        : widget.textColor.withValues(alpha: 0.88);

    final double bgAlpha = _hovered ? 0.20 : 0.14;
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
    final previewText = quoteText.isNotEmpty
        ? quoteText
        : (msg.replyToPreview.isNotEmpty
            ? msg.replyToPreview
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
                                Text.rich(
                                  TextSpan(
                                    children: buildAppleEmojiSpans(
                                      previewText,
                                      style: TextStyle(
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
                                      ),
                                    ),
                                  ),
                                  maxLines: quoteText.isNotEmpty ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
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

    final painter = TextPainter(
      text: TextSpan(text: quoteText, style: bodyStyle),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(120.0, maxInnerWidth - 32.0));
    final lineCount = painter.computeLineMetrics().length;
    final canCollapse = expandable || lineCount > 3;

    final animDuration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 220,
      standardMs: 150,
    );
    final animCurve = Material3Tokens.curveFor(config.transitionMode);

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
                  AnimatedSize(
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
                  ),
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
        palette.isDark ? const Color(0xFF8B949E) : const Color(0xFF9AA4B2);
    final stringColor =
        palette.isDark ? const Color(0xFF7EE787) : const Color(0xFF8CE99A);
    final numberColor =
        palette.isDark ? const Color(0xFFF2CC60) : const Color(0xFFFFD479);
    final keywordColor =
        palette.isDark ? const Color(0xFFFF7B72) : const Color(0xFFFF8E86);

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
        palette.isDark ? const Color(0xFF131820) : const Color(0xFF1B222C);
    final headerBg = Colors.white.withValues(alpha: 0.06);
    final borderColor =
        Colors.white.withValues(alpha: palette.isDark ? 0.08 : 0.14);
    const headerTextColor = Color(0xFF9EA7B3);
    const copiedColor = Color(0xFF7EE787);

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
                    const SolarIcon('code', size: 12, color: headerTextColor),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
              child: Text.rich(
                _buildSyntaxHighlightedSpan(codeText),
                style: TextStyle(
                  color: const Color(0xFFE6EDF3),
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

class BubbleWebpagePreview extends StatelessWidget {
  const BubbleWebpagePreview({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final accentColor = isOut ? palette.outReplyLine : palette.inReplyLine;
    final bgColor = accentColor.withValues(alpha: 0.12);

    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: (!forPreview && message.webpageUrl.isNotEmpty)
            ? SystemMouseCursors.click
            : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: (!forPreview && message.webpageUrl.isNotEmpty)
              ? () {
                  unawaited(
                    openExternalUrl(message.webpageUrl).then((ok) {
                      if (!ok) {
                        Clipboard.setData(
                          ClipboardData(text: message.webpageUrl),
                        );
                        store.showToast('Link copied');
                      }
                    }),
                  );
                }
              : null,
          child: ClipRRect(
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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(11, 6, 10, 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              if (message.webpageSite.isNotEmpty)
                                Text(
                                  message.webpageSite,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: accentColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              if (message.webpageTitle.isNotEmpty) ...<Widget>[
                                if (message.webpageSite.isNotEmpty)
                                  const SizedBox(height: 1),
                                Text(
                                  message.webpageTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    height: 1.25,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ],
                              if (message.webpageDescription.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 2),
                                Text(
                                  message.webpageDescription,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: textColor.withValues(alpha: 0.84),
                                    fontSize: 12.2,
                                    height: 1.26,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (message.webPageThumbDocId != 0) ...<Widget>[
                          const SizedBox(width: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: SizedBox(
                              width: 52,
                              height: 52,
                              child: ValueListenableBuilder<int>(
                                valueListenable: store.docThumbByIdNotifier(
                                  message.webPageThumbDocId,
                                ),
                                builder: (context, _, __) {
                                  final bytes = store.docThumbById(
                                    message.webPageThumbDocId,
                                  );
                                  if (bytes != null) {
                                    return Image.memory(
                                      bytes,
                                      width: 52,
                                      height: 52,
                                      cacheWidth: 104,
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                    );
                                  }
                                  return ColoredBox(
                                    color: accentColor.withValues(alpha: 0.16),
                                    child: Center(
                                      child: SolarIcon(
                                        'link',
                                        size: 16,
                                        color: accentColor,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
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

/// Native inline translation block displayed cleanly below the original message
/// text with a subtle horizontal divider, translate label, close button, and
/// optional inline metadata on the final line.
class BubbleTranslationCard extends StatefulWidget {
  const BubbleTranslationCard({
    super.key,
    required this.translatedText,
    required this.palette,
    required this.config,
    required this.textColor,
    required this.isOut,
    required this.onClear,
    this.inlineMeta,
  });

  final String translatedText;
  final ExteraPalette palette;
  final ExteraConfig config;
  final Color textColor;
  final bool isOut;
  final VoidCallback onClear;
  final Widget? inlineMeta;

  @override
  State<BubbleTranslationCard> createState() => _BubbleTranslationCardState();
}

class _BubbleTranslationCardState extends State<BubbleTranslationCard> {
  bool _closeHovered = false;

  double? _measureLastLineIfMultiline(String text, TextStyle style) {
    final nl = text.lastIndexOf('\n');
    if (nl < 0) return null;
    final lastLine = text.substring(nl + 1);
    final painter = TextPainter(
      text: TextSpan(text: lastLine, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final accentColor = widget.isOut ? p.outReplyLine : p.accent;
    final bodyStyle = TextStyle(
      color: widget.textColor,
      fontSize: (config.messageFontSize - 0.3).clamp(11.5, 19.0),
      height: 1.28,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );

    final textWidget = Text(
      widget.translatedText,
      style: bodyStyle,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          height: 0.75,
          color: widget.textColor.withValues(alpha: 0.14),
        ),
        const SizedBox(height: 6),
        SelectionContainer.disabled(
          child: Row(
            children: <Widget>[
              SolarIcon('translate', size: 12, color: accentColor),
              const SizedBox(width: 5),
              Text(
                'Translated',
                style: TextStyle(
                  color: accentColor,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(width: 10),
              const Spacer(),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _closeHovered = true),
                onExit: (_) => setState(() => _closeHovered = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onClear,
                  child: Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _closeHovered
                          ? widget.textColor.withValues(alpha: 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: SolarIcon(
                      'close',
                      size: 10.5,
                      color: widget.textColor.withValues(alpha: 0.65),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        if (widget.inlineMeta != null)
          BubbleTextWithMeta(
            text: textWidget,
            meta: widget.inlineMeta!,
            lastLineIntrinsicWidth:
                _measureLastLineIfMultiline(widget.translatedText, bodyStyle),
          )
        else
          textWidget,
      ],
    );
  }
}

class BubbleContactCard extends StatelessWidget {
  const BubbleContactCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final name = message.contactName.isNotEmpty
        ? message.contactName
        : (message.mediaLabel.isNotEmpty ? message.mediaLabel : 'Contact');
    final phone = message.contactPhone;
    final subColor = isOut
        ? textColor.withValues(alpha: 0.78)
        : palette.textSecondary;
    final accentBg = isOut
        ? Colors.white.withValues(alpha: 0.18)
        : palette.accent.withValues(alpha: 0.14);
    final iconColor = isOut ? Colors.white : palette.accent;
    final canInteract = !forPreview && (phone.isNotEmpty || name.isNotEmpty);

    int resolveContactPeerId() {
      final lower = name.trim().toLowerCase();
      if (lower.isEmpty) {
        return 0;
      }
      for (final c in store.contacts) {
        if (c.peerId != 0 && c.name.trim().toLowerCase() == lower) {
          return c.peerId;
        }
      }
      for (final d in store.dialogs) {
        if (d.peerId != 0 &&
            d.peerKind == 'user' &&
            d.title.trim().toLowerCase() == lower) {
          return d.peerId;
        }
      }
      return 0;
    }

    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: canInteract ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: canInteract
              ? (details) async {
                  final peerId = resolveContactPeerId();
                  if (peerId != 0) {
                    await showPeerProfileModal(
                      context,
                      store,
                      peerId: peerId,
                    );
                    return;
                  }
                  if (phone.isEmpty) {
                    return;
                  }
                  final choice = await showExteraGlassMenu<String>(
                    context: context,
                    anchorGlobal: Offset(
                      details.globalPosition.dx + 100,
                      details.globalPosition.dy,
                    ),
                    palette: palette,
                    surfaceStyle: config.glassSurfaceStyle,
                    outlineStyle: config.glassOutlineStyle,
                    menuStyle: config.messageMenuStyle,
                    fontFamily: fontFamily,
                    width: 210.0,
                    options: const <({
                      String value,
                      String label,
                      bool selected,
                      String? icon
                    })>[
                      (
                        value: 'copy',
                        label: 'Copy Phone Number',
                        selected: false,
                        icon: 'copy',
                      ),
                      (
                        value: 'add',
                        label: 'Add to Contacts',
                        selected: false,
                        icon: 'contacts',
                      ),
                    ],
                  );
                  if (choice == 'copy') {
                    await Clipboard.setData(ClipboardData(text: phone));
                    store.showToast('Phone number copied');
                  } else if (choice == 'add') {
                    final parts = name.trim().split(RegExp(r'\s+'));
                    final first = parts.isNotEmpty ? parts.first : phone;
                    final last =
                        parts.length > 1 ? parts.sublist(1).join(' ') : '';
                    store.addContact(
                      phone: phone,
                      firstName: first,
                      lastName: last,
                    );
                    store.showToast('Added $first to contacts');
                  }
                }
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accentBg,
                  shape: BoxShape.circle,
                ),
                child: SolarIcon('contacts', size: 19, color: iconColor),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (phone.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1.5),
                      Text(
                        phone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: subColor,
                          fontSize: 12,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BubbleTodoListCard extends StatelessWidget {
  const BubbleTodoListCard({
    super.key,
    required this.message,
    required this.todoList,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final TodoListData todoList;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final accent = isOut ? Colors.white : p.accent;
    final doneCount = todoList.items.where((i) => i.completed).length;

    return SelectionContainer.disabled(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 220, maxWidth: 340),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                SolarIcon('check_circle', size: 15, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    todoList.title.isNotEmpty ? todoList.title : 'Checklist',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$doneCount/${todoList.items.length}',
                  style: TextStyle(
                    color: textColor.withValues(alpha: 0.72),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
            if (todoList.items.isNotEmpty) const SizedBox(height: 8),
            for (var i = 0; i < todoList.items.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 5),
              _TodoItemRow(
                item: todoList.items[i],
                accent: accent,
                textColor: textColor,
                isOut: isOut,
                bubbleBg: p.outBubble,
                onAccent: p.onAccent,
                fontFamily: fontFamily,
                enabled: !forPreview &&
                    (message.isOut || todoList.othersCanComplete),
                onToggle: () => store.toggleTodoItem(
                  message.peerId,
                  message.msgId,
                  todoList.items[i].id,
                  !todoList.items[i].completed,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TodoItemRow extends StatefulWidget {
  const _TodoItemRow({
    required this.item,
    required this.accent,
    required this.textColor,
    required this.isOut,
    required this.bubbleBg,
    required this.onAccent,
    required this.fontFamily,
    required this.enabled,
    required this.onToggle,
  });

  final TodoItemData item;
  final Color accent;
  final Color textColor;
  final bool isOut;
  final Color bubbleBg;
  final Color onAccent;
  final String? fontFamily;
  final bool enabled;
  final VoidCallback onToggle;

  @override
  State<_TodoItemRow> createState() => _TodoItemRowState();
}

class _TodoItemRowState extends State<_TodoItemRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final done = widget.item.completed;
    return MouseRegion(
      cursor:
          widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: widget.enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: widget.enabled ? (_) => setState(() => _hovered = false) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onToggle : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: _hovered
                ? widget.textColor.withValues(alpha: 0.08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 17,
                  height: 17,
                  decoration: BoxDecoration(
                    color: done ? widget.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: done
                          ? widget.accent
                          : widget.textColor.withValues(alpha: 0.55),
                      width: 1.5,
                    ),
                  ),
                  child: done
                      ? Center(
                          child: SolarIcon(
                            'check',
                            size: 11,
                            color: widget.isOut
                                ? widget.bubbleBg
                                : widget.onAccent,
                          ),
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.item.title,
                  style: TextStyle(
                    color: done
                        ? widget.textColor.withValues(alpha: 0.55)
                        : widget.textColor,
                    fontSize: 13.4,
                    height: 1.28,
                    decoration:
                        done ? TextDecoration.lineThrough : TextDecoration.none,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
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

class BubbleFactcheckCard extends StatelessWidget {
  const BubbleFactcheckCard({
    super.key,
    required this.text,
    required this.country,
    required this.palette,
    required this.config,
    required this.textColor,
    required this.isOut,
  });

  final String text;
  final String country;
  final ExteraPalette palette;
  final ExteraConfig config;
  final Color textColor;
  final bool isOut;

  static const Color _kAmber = Color(0xFFF59E0B);

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final bgColor = _kAmber.withValues(alpha: isOut ? 0.18 : 0.12);
    final labelColor =
        isOut ? const Color(0xFFFDE68A) : const Color(0xFFD97706);

    return SelectionContainer.disabled(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: ColoredBox(
          color: bgColor,
          child: Stack(
            children: <Widget>[
              const Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 3,
                child: ColoredBox(color: _kAmber),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(11, 7, 10, 7),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SolarIcon('info', size: 12.5, color: labelColor),
                        const SizedBox(width: 5),
                        Text(
                          country.isNotEmpty
                              ? 'Fact-check · ${country.toUpperCase()}'
                              : 'Fact-check',
                          style: TextStyle(
                            color: labelColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      text,
                      style: TextStyle(
                        color: textColor.withValues(alpha: 0.92),
                        fontSize: 12.6,
                        height: 1.32,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BubblePaidMediaCard extends StatelessWidget {
  const BubblePaidMediaCard({
    super.key,
    required this.message,
    required this.paidMedia,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final PaidMediaData paidMedia;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ratio = (paidMedia.previewWidth > 0 && paidMedia.previewHeight > 0)
        ? (paidMedia.previewWidth / paidMedia.previewHeight).clamp(0.7, 1.8)
        : 1.33;
    const width = 264.0;
    final height = (width / ratio).clamp(150.0, 260.0);

    if (paidMedia.unlocked) {
      final firstPath =
          paidMedia.localPaths.isNotEmpty ? paidMedia.localPaths.first : '';
      final firstDocId =
          paidMedia.docIds.isNotEmpty ? paidMedia.docIds.first : 0;
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (firstPath.isNotEmpty && File(firstPath).existsSync())
                Image.file(File(firstPath), fit: BoxFit.cover)
              else if (firstDocId != 0)
                ValueListenableBuilder<int>(
                  valueListenable: store.docThumbByIdNotifier(firstDocId),
                  builder: (context, _, __) {
                    final bytes = store.docThumbById(firstDocId);
                    if (bytes != null) {
                      return Image.memory(bytes, fit: BoxFit.cover);
                    }
                    return ColoredBox(
                      color: p.accentSoft,
                      child: Center(
                        child: SolarIcon('photo', size: 28, color: p.accent),
                      ),
                    );
                  },
                )
              else
                ColoredBox(
                  color: p.accentSoft,
                  child: Center(
                    child: SolarIcon('photo', size: 28, color: p.accent),
                  ),
                ),
              Positioned(
                left: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.56),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const SolarIcon(
                        'star',
                        size: 12,
                        color: Color(0xFFFFC107),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        paidMedia.mediaCount > 1
                            ? '${paidMedia.mediaCount} unlocked'
                            : 'Unlocked',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final firstThumbDocId =
        paidMedia.docIds.isNotEmpty ? paidMedia.docIds.first : 0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (firstThumbDocId != 0)
              ValueListenableBuilder<int>(
                valueListenable: store.docThumbByIdNotifier(firstThumbDocId),
                builder: (context, _, __) {
                  final bytes = store.docThumbById(firstThumbDocId);
                  if (bytes != null) {
                    return Image.memory(bytes, fit: BoxFit.cover);
                  }
                  return ColoredBox(color: p.accent.withValues(alpha: 0.25));
                },
              )
            else
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      p.accent.withValues(alpha: 0.35),
                      p.elevatedBg,
                    ],
                  ),
                ),
              ),
            BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                color: Colors.black.withValues(alpha: 0.36),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        paidMedia.mediaCount > 1
                            ? '${paidMedia.mediaCount} Paid Media'
                            : 'Paid Media',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    MouseRegion(
                      cursor: forPreview
                          ? MouseCursor.defer
                          : SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: forPreview
                            ? null
                            : () => store.unlockPaidMedia(
                                  message.peerId,
                                  message.msgId,
                                ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const SolarIcon(
                                'star',
                                size: 15,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Unlock for ${paidMedia.starsAmount} Stars',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w700,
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
          ],
        ),
      ),
    );
  }
}

class BubbleLocationCard extends StatelessWidget {
  const BubbleLocationCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final title = message.venueTitle.isNotEmpty
        ? message.venueTitle
        : (message.mediaLabel.isNotEmpty ? message.mediaLabel : 'Location');
    final address = message.venueAddress;
    final subColor = isOut
        ? textColor.withValues(alpha: 0.78)
        : palette.textSecondary;
    final accentBg = isOut
        ? Colors.white.withValues(alpha: 0.18)
        : palette.accent.withValues(alpha: 0.14);
    final iconColor = isOut ? Colors.white : palette.accent;
    final target = address.isNotEmpty ? address : title;
    final coordMatch = RegExp(
      r'(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)',
    ).firstMatch('$address\n$title');

    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: !forPreview ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: !forPreview
              ? () {
                  if (target.startsWith('http://') ||
                      target.startsWith('https://')) {
                    unawaited(openExternalUrl(target));
                  } else if (coordMatch != null) {
                    final lat = coordMatch.group(1)!;
                    final lng = coordMatch.group(2)!;
                    unawaited(
                      openExternalUrl('https://maps.google.com/?q=$lat,$lng'),
                    );
                  } else if (target.isNotEmpty) {
                    unawaited(
                      openExternalUrl(
                        'https://maps.google.com/?q=${Uri.encodeComponent(target)}',
                      ),
                    );
                  }
                }
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accentBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SolarIcon('pin', size: 19, color: iconColor),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (address.isNotEmpty && address != title) ...<Widget>[
                      const SizedBox(height: 1.5),
                      Text(
                        address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: subColor,
                          fontSize: 12,
                          height: 1.25,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BubbleCallCard extends StatelessWidget {
  const BubbleCallCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  String _formatDuration(int secs) {
    if (secs <= 0) {
      return '';
    }
    final m = secs ~/ 60;
    final s = secs % 60;
    if (m > 0) {
      return '${m}m ${s}s';
    }
    return '${s}s';
  }

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final reason = message.callReason.isNotEmpty
        ? message.callReason
        : (message.callIsVideo ? 'Video Call' : 'Voice Call');
    final dur = _formatDuration(message.callDuration);
    final subColor = isOut
        ? textColor.withValues(alpha: 0.78)
        : palette.textSecondary;
    final accentBg = isOut
        ? Colors.white.withValues(alpha: 0.18)
        : palette.accent.withValues(alpha: 0.14);
    final iconColor = isOut ? Colors.white : palette.accent;
    final canCall = !forPreview && message.peerId != 0;

    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: canCall ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canCall
              ? () => store.startCall(
                    message.peerId,
                    video: message.callIsVideo,
                  )
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accentBg,
                  shape: BoxShape.circle,
                ),
                child: SolarIcon(
                  message.callIsVideo ? 'video' : 'calls',
                  size: 18,
                  color: iconColor,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      reason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (dur.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1.5),
                      Text(
                        dur,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: subColor,
                          fontSize: 12,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const Color _kRichStarsGold = Color(0xFFF5A623);
const Color _kRichGreen = Color(0xFF34C759);
const Color _kRichTonBlue = Color(0xFF0098EA);

String _formatRichInt(int value) {
  final neg = value < 0;
  final s = value.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) {
      buf.write(',');
    }
    buf.write(s[i]);
  }
  return neg ? '-$buf' : buf.toString();
}

String _formatRichCurrency(
  int amount,
  String currency, {
  bool isStars = false,
}) {
  final cur = currency.trim().toUpperCase();
  if (isStars || cur == 'XTR') {
    return '${_formatRichInt(amount)} Stars';
  }
  if (cur.isEmpty) {
    return _formatRichInt(amount);
  }
  const zeroDec = <String>{
    'BIF',
    'CLP',
    'DJF',
    'GNF',
    'HUF',
    'ISK',
    'JPY',
    'KMF',
    'KRW',
    'MGA',
    'PYG',
    'RWF',
    'UGX',
    'VND',
    'VUV',
    'XAF',
    'XOF',
    'XPF',
  };
  if (zeroDec.contains(cur)) {
    return '${_formatRichInt(amount)} $cur';
  }
  final abs = amount.abs();
  final whole = abs ~/ 100;
  final cents = (abs % 100).toString().padLeft(2, '0');
  final symbol = switch (cur) {
    'USD' => '\$',
    'EUR' => '€',
    'GBP' => '£',
    'RUB' => '₽',
    _ => '',
  };
  final numStr = '${_formatRichInt(whole)}.$cents';
  final signed = amount < 0 ? '-$numStr' : numStr;
  return symbol.isNotEmpty ? '$symbol$signed' : '$signed $cur';
}

String _formatRichDate(int unixSeconds) {
  if (unixSeconds <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000).toLocal();
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '${months[dt.month - 1]} ${dt.day} · $hh:$mm';
}

class BubbleInvoiceCard extends StatelessWidget {
  const BubbleInvoiceCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final isStars = message.invoiceIsStars ||
        message.invoiceCurrency.trim().toUpperCase() == 'XTR';
    final hasReceipt = message.invoiceReceiptMsgId != 0;
    final priceLabel = _formatRichCurrency(
      message.invoiceTotalAmount,
      message.invoiceCurrency,
      isStars: isStars,
    );
    final accentColor =
        isStars ? _kRichStarsGold : (isOut ? Colors.white : p.accent);
    final subColor =
        isOut ? textColor.withValues(alpha: 0.80) : p.textSecondary;

    return SelectionContainer.disabled(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 220, maxWidth: 320),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: textColor.withValues(alpha: isOut ? 0.12 : 0.06),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Center(
                      child: SolarIcon(
                        isStars ? 'settings_stars' : 'filter_money',
                        size: 19,
                        color: accentColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                message.invoiceTitle.isNotEmpty
                                    ? message.invoiceTitle
                                    : 'Invoice',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 13.8,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            if (message.invoiceIsTest) ...<Widget>[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      _kRichStarsGold.withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  'TEST',
                                  style: TextStyle(
                                    color: _kRichStarsGold,
                                    fontSize: 10.0,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (message.invoiceDescription.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 3),
                          Text(
                            message.invoiceDescription,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: subColor,
                              fontSize: 12.2,
                              height: 1.28,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              MouseRegion(
                cursor:
                    forPreview ? MouseCursor.defer : SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: forPreview
                      ? null
                      : () {
                          if (hasReceipt) {
                            PaymentReceiptModal.show(
                              context,
                              store,
                              peerId: message.peerId,
                              msgId: message.invoiceReceiptMsgId,
                            );
                          } else {
                            InvoiceCheckoutModal.show(
                              context,
                              store,
                              peerId: message.peerId,
                              msgId: message.msgId,
                              slug: message.invoiceStartParam,
                            );
                          }
                        },
                  child: Container(
                    height: 36,
                    decoration: BoxDecoration(
                      color: hasReceipt
                          ? _kRichGreen.withValues(alpha: 0.18)
                          : (isStars
                              ? _kRichStarsGold
                              : (isOut
                                  ? Colors.white.withValues(alpha: 0.22)
                                  : p.accent)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SolarIcon(
                          hasReceipt
                              ? 'check_circle'
                              : (isStars ? 'star' : 'filter_money'),
                          size: 14.5,
                          color: hasReceipt ? _kRichGreen : Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          hasReceipt ? 'View Receipt' : 'Pay $priceLabel',
                          style: TextStyle(
                            color: hasReceipt ? _kRichGreen : Colors.white,
                            fontSize: 12.8,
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
      ),
    );
  }
}

class BubbleGiveawayCard extends StatelessWidget {
  const BubbleGiveawayCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final isStars = message.giveawayStars > 0;
    final accent =
        isStars ? _kRichStarsGold : (isOut ? Colors.white : p.accent);
    final subColor =
        isOut ? textColor.withValues(alpha: 0.80) : p.textSecondary;
    final title =
        message.giveawayIsResults ? 'Giveaway Results' : 'Telegram Giveaway';
    final prizeLine = isStars
        ? '${_formatRichInt(message.giveawayStars)} Stars'
        : (message.giveawayMonths > 0
            ? '${message.giveawayMonths} ${message.giveawayMonths == 1 ? 'month' : 'months'} Premium'
            : 'Telegram Premium');
    final qtyText = message.giveawayQuantity > 0
        ? '${_formatRichInt(message.giveawayQuantity)} prizes'
        : (message.giveawayWinnersCount > 0
            ? '${_formatRichInt(message.giveawayWinnersCount)} winners'
            : '');
    final untilText = _formatRichDate(message.giveawayUntilDate);

    return SelectionContainer.disabled(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 220, maxWidth: 320),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: textColor.withValues(alpha: isOut ? 0.12 : 0.06),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: SolarIcon(
                        isStars ? 'settings_stars' : 'gift',
                        size: 20,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          qtyText.isNotEmpty
                              ? '$prizeLine · $qtyText'
                              : prizeLine,
                          style: TextStyle(
                            color: accent,
                            fontSize: 12.6,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        if (message.giveawayPrizeDescription.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 2),
                          Text(
                            message.giveawayPrizeDescription,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: subColor,
                              fontSize: 12.0,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                        if (untilText.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 2),
                          Text(
                            message.giveawayIsResults
                                ? 'Ended $untilText'
                                : 'Draw: $untilText',
                            style: TextStyle(
                              color: subColor,
                              fontSize: 11.6,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              MouseRegion(
                cursor:
                    forPreview ? MouseCursor.defer : SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: forPreview
                      ? null
                      : () => GiveawayInfoModal.show(
                            context,
                            store,
                            peerId: message.peerId,
                            msgId: message.msgId,
                          ),
                  child: Container(
                    height: 35,
                    decoration: BoxDecoration(
                      color: isOut
                          ? Colors.white.withValues(alpha: 0.20)
                          : p.accent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'View Giveaway',
                      style: TextStyle(
                        color: isOut ? Colors.white : p.accent,
                        fontSize: 12.8,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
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

class BubbleGiftOfferCard extends StatelessWidget {
  const BubbleGiftOfferCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  String _formatOfferPrice() {
    if (message.giftOfferIsTon) {
      final nano = message.giftOfferNanoTon != 0
          ? message.giftOfferNanoTon
          : message.giftOfferPrice;
      final whole = nano ~/ 1000000000;
      final frac = ((nano % 1000000000) / 1e9)
          .toStringAsFixed(3)
          .substring(1)
          .replaceFirst(RegExp(r'0+$'), '');
      return '${_formatRichInt(whole)}${frac == '.' ? '' : frac} TON';
    }
    final stars = message.giftOfferStars > 0
        ? message.giftOfferStars
        : message.giftOfferPrice;
    return '${_formatRichInt(stars)} Stars';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final accent =
        message.giftOfferIsTon ? _kRichTonBlue : _kRichStarsGold;
    final subColor =
        isOut ? textColor.withValues(alpha: 0.80) : p.textSecondary;
    final title = message.giftOfferTitle.isNotEmpty
        ? message.giftOfferTitle
        : 'Star Gift Offer';
    final isResolved = message.giftOfferAccepted ||
        message.giftOfferDeclined ||
        message.giftOfferCanceled;
    final statusLabel = message.giftOfferAccepted
        ? 'Accepted'
        : (message.giftOfferDeclined
            ? 'Declined'
            : (message.giftOfferCanceled ? 'Canceled' : 'Pending Offer'));
    final statusColor = message.giftOfferAccepted
        ? _kRichGreen
        : ((message.giftOfferDeclined || message.giftOfferCanceled)
            ? p.danger
            : accent);

    return SelectionContainer.disabled(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 220, maxWidth: 320),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: textColor.withValues(alpha: isOut ? 0.12 : 0.06),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Center(
                      child: SolarIcon(
                        'gift',
                        size: 19,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 13.6,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Offer: ${_formatOfferPrice()}',
                          style: TextStyle(
                            color: accent,
                            fontSize: 12.8,
                            fontWeight: FontWeight.w700,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                ],
              ),
              if (message.giftOfferExpiresAt > 0 && !isResolved) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  'Expires ${_formatRichDate(message.giftOfferExpiresAt)}',
                  style: TextStyle(
                    color: subColor,
                    fontSize: 11.4,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
              if (!isResolved && !message.isOut && !forPreview) ...<Widget>[
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => store.starGiftOfferAction(
                            <String, dynamic>{
                              'action': 'decline',
                              'offerMsgId': message.msgId,
                            },
                          ),
                          child: Container(
                            height: 34,
                            decoration: BoxDecoration(
                              color: p.danger.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Decline',
                              style: TextStyle(
                                color: p.danger,
                                fontSize: 12.6,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => store.starGiftOfferAction(
                            <String, dynamic>{
                              'action': 'accept',
                              'offerMsgId': message.msgId,
                            },
                          ),
                          child: Container(
                            height: 34,
                            decoration: BoxDecoration(
                              color: _kRichGreen,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Accept',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.6,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class BubblePaidReactionPill extends StatelessWidget {
  const BubblePaidReactionPill({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final chosen = message.myPaidReactions > 0;
    final bg = chosen
        ? _kRichStarsGold.withValues(alpha: isOut ? 0.34 : 0.22)
        : _kRichStarsGold.withValues(alpha: isOut ? 0.20 : 0.12);
    final fg = isOut && chosen ? Colors.white : _kRichStarsGold;

    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: forPreview ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: forPreview
              ? null
              : () => PaidReactionSheet.show(context, store, message),
          child: Container(
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SolarIcon('star', size: 13.5, color: fg),
                const SizedBox(width: 4),
                Text(
                  message.paidReactionsCount > 0
                      ? _formatRichInt(message.paidReactionsCount)
                      : '+ Paid',
                  style: TextStyle(
                    color: fg,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
