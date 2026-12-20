import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../../utils/url_launcher.dart';
import '../extera_m3_controls.dart';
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

    final previewText = msg.replyToPreview.isNotEmpty
        ? msg.replyToPreview
        : (msg.replyHasPhoto ? 'Photo' : '');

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
                              Text(
                                msg.replyToAuthor.isNotEmpty
                                    ? msg.replyToAuthor
                                    : 'Reply',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
                              if (previewText.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 1),
                                Text(
                                  previewText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color:
                                        widget.textColor.withValues(alpha: 0.85),
                                    fontSize: 12.2,
                                    height: 1.2,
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
