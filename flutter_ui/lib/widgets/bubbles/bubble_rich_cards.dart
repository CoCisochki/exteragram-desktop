import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../../utils/url_launcher.dart';
import '../animated_custom_emoji.dart';
import '../apple_emoji_atlas.dart';
import '../extera_m3_controls.dart';
import '../forum_topics_pane.dart';
import '../invoice_checkout_modal.dart';
import '../media_viewer_dialog.dart';
import '../paid_reaction_sheet.dart';
import '../peer_avatar.dart';
import '../profile_modal.dart';
import '../solar_icon.dart';
import '../story_viewer_dialog.dart';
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
    if (msg.replyToAccentColorIndex >= 0) {
      return ExteraTokens.peerColor(msg.replyToAccentColorIndex);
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
                                    return Text.rich(
                                      TextSpan(
                                        children: buildRichPreviewSpans(
                                          store: widget.store,
                                          text: previewText,
                                          entities: msg.replyToEntities,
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

    final measureSpan = TextSpan(
      style: bodyStyle,
      children: <InlineSpan>[formattedSpan],
    );
    final placeholderDims = <PlaceholderDimensions>[];
    final defaultEmojiSize = (bodyStyle.fontSize ?? 13.0) * 1.18;
    void collectPlaceholders(InlineSpan span) {
      if (span is WidgetSpan) {
        placeholderDims.add(
          PlaceholderDimensions(
            size: Size(defaultEmojiSize, defaultEmojiSize),
            alignment: span.alignment,
            baseline: span.baseline,
          ),
        );
      } else if (span is TextSpan && span.children != null) {
        for (final child in span.children!) {
          collectPlaceholders(child);
        }
      }
    }

    collectPlaceholders(measureSpan);
    final painter = TextPainter(
      text: measureSpan,
      textDirection: TextDirection.ltr,
    );
    if (placeholderDims.isNotEmpty) {
      painter.setPlaceholderDimensions(placeholderDims);
    }
    painter.layout(maxWidth: math.max(120.0, maxInnerWidth - 32.0));
    final lineCount = painter.computeLineMetrics().length;
    painter.dispose();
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
    this.largeMedia,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;
  final bool? largeMedia;

  static final Map<int, ({int w, int h})> _dimCache =
      <int, ({int w, int h})>{};

  static bool _isLargeHeuristic(int docId, Uint8List? bytes, bool? override) {
    if (override != null) return override;
    if (docId == 0 || bytes == null) return false;
    final cached = _dimCache[docId];
    if (cached != null) {
      return cached.w >= 260 && cached.w > cached.h * 1.1;
    }
    return false;
  }

  static void _probeDimensions(int docId, Uint8List bytes, VoidCallback onReady) {
    if (_dimCache.containsKey(docId)) return;
    if (_dimCache.length > 256) {
      _dimCache.remove(_dimCache.keys.first);
    }
    ui.instantiateImageCodec(bytes).then((codec) async {
      final frame = await codec.getNextFrame();
      final w = frame.image.width;
      final h = frame.image.height;
      frame.image.dispose();
      codec.dispose();
      _dimCache[docId] = (w: w, h: h);
      onReady();
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return _BubbleWebpagePreviewBody(
      message: message,
      palette: palette,
      config: config,
      store: store,
      textColor: textColor,
      isOut: isOut,
      forPreview: forPreview,
      largeMedia: largeMedia,
    );
  }
}

class _BubbleWebpagePreviewBody extends StatefulWidget {
  const _BubbleWebpagePreviewBody({
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.forPreview,
    this.largeMedia,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;
  final bool? largeMedia;

  @override
  State<_BubbleWebpagePreviewBody> createState() =>
      _BubbleWebpagePreviewBodyState();
}

class _BubbleWebpagePreviewBodyState extends State<_BubbleWebpagePreviewBody> {
  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final palette = widget.palette;
    final config = widget.config;
    final store = widget.store;
    final textColor = widget.textColor;
    final isOut = widget.isOut;
    final forPreview = widget.forPreview;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final accentColor = isOut ? palette.outReplyLine : palette.inReplyLine;
    final bgColor = accentColor.withValues(alpha: 0.12);
    final isVideoPreview =
        message.webpageSite.toLowerCase().contains('youtube') ||
            message.webpageUrl.toLowerCase().contains('youtu.be') ||
            message.webpageUrl.toLowerCase().contains('vimeo');

    Widget buildTextBlock() {
      return Column(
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
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          if (message.webpageTitle.isNotEmpty) ...<Widget>[
            if (message.webpageSite.isNotEmpty) const SizedBox(height: 1),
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
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
          if (message.webpageDescription.isNotEmpty) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              message.webpageDescription,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor.withValues(alpha: 0.84),
                fontSize: 12.2,
                height: 1.26,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ],
      );
    }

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
                    child: message.webPageThumbDocId == 0
                        ? buildTextBlock()
                        : ValueListenableBuilder<int>(
                            valueListenable: store.docThumbByIdNotifier(
                              message.webPageThumbDocId,
                            ),
                            builder: (context, _, __) {
                              final bytes = store.docThumbById(
                                message.webPageThumbDocId,
                              );
                              if (bytes != null) {
                                BubbleWebpagePreview._probeDimensions(
                                  message.webPageThumbDocId,
                                  bytes,
                                  () {
                                    if (mounted) {
                                      setState(() {});
                                    }
                                  },
                                );
                              }
                              final showLarge =
                                  BubbleWebpagePreview._isLargeHeuristic(
                                message.webPageThumbDocId,
                                bytes,
                                widget.largeMedia,
                              );
                              if (showLarge && bytes != null) {
                                final dims = BubbleWebpagePreview
                                    ._dimCache[message.webPageThumbDocId];
                                final aspect = (dims != null && dims.h > 0)
                                    ? (dims.w / dims.h).clamp(1.1, 2.2)
                                    : 16.0 / 9.0;
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    buildTextBlock(),
                                    const SizedBox(height: 6),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: AspectRatio(
                                        aspectRatio: aspect,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: <Widget>[
                                            Image.memory(
                                              bytes,
                                              fit: BoxFit.cover,
                                              gaplessPlayback: true,
                                            ),
                                            if (isVideoPreview)
                                              Center(
                                                child: Container(
                                                  width: 40,
                                                  height: 40,
                                                  decoration:
                                                      const BoxDecoration(
                                                    color: Colors.black54,
                                                    shape: BoxShape.circle,
                                                  ),
                                                  alignment: Alignment.center,
                                                  child: const SolarIcon(
                                                    'play',
                                                    size: 18,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              }
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Expanded(child: buildTextBlock()),
                                  const SizedBox(width: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: SizedBox(
                                      width: 52,
                                      height: 52,
                                      child: bytes != null
                                          ? Image.memory(
                                              bytes,
                                              width: 52,
                                              height: 52,
                                              cacheWidth: 104,
                                              fit: BoxFit.cover,
                                              gaplessPlayback: true,
                                            )
                                          : ColoredBox(
                                              color: accentColor.withValues(
                                                alpha: 0.16,
                                              ),
                                              child: Center(
                                                child: SolarIcon(
                                                  'link',
                                                  size: 16,
                                                  color: accentColor,
                                                ),
                                              ),
                                            ),
                                    ),
                                  ),
                                ],
                              );
                            },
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

  String _initialsFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(RegExp(r'\s+'));
    final first = String.fromCharCode(parts.first.runes.first);
    if (parts.length >= 2 && parts[1].isNotEmpty) {
      final second = String.fromCharCode(parts[1].runes.first);
      return '$first$second'.toUpperCase();
    }
    return first.toUpperCase();
  }

  String _formatPhone(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.contains(' ') || trimmed.contains('-')) return trimmed;
    final hasPlus = trimmed.startsWith('+');
    final digits = trimmed.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 7) return trimmed;
    final prefix = hasPlus ? '+' : '+';
    if (digits.length == 11) {
      return '$prefix${digits[0]} (${digits.substring(1, 4)}) ${digits.substring(4, 7)}-${digits.substring(7, 9)}-${digits.substring(9)}';
    }
    if (digits.length == 10) {
      return '(${digits.substring(0, 3)}) ${digits.substring(3, 6)}-${digits.substring(6)}';
    }
    final buf = StringBuffer(hasPlus ? '+' : '');
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0 && i < digits.length - 1) {
        buf.write(' ');
      }
      buf.write(digits[i]);
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final name = message.contactName.isNotEmpty
        ? message.contactName
        : (message.mediaLabel.isNotEmpty ? message.mediaLabel : 'Contact');
    final phone = message.contactPhone;
    final formattedPhone = _formatPhone(phone);
    final subColor = isOut
        ? textColor.withValues(alpha: 0.78)
        : palette.textSecondary;
    final accentBg = isOut
        ? Colors.white.withValues(alpha: 0.18)
        : palette.accent.withValues(alpha: 0.14);
    final iconColor = isOut ? Colors.white : palette.accent;
    final pillBg = isOut
        ? Colors.white.withValues(alpha: 0.18)
        : palette.accentSoft;
    final pillFg = isOut ? Colors.white : palette.accent;

    int resolveContactPeerId() {
      if (message.contactUserId != 0) {
        return message.contactUserId;
      }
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

    final contactPeerId = resolveContactPeerId();
    final canInteract =
        !forPreview && (contactPeerId != 0 || phone.isNotEmpty || name.isNotEmpty);

    return SelectionContainer.disabled(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 210, maxWidth: 276),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            MouseRegion(
              cursor: canInteract ? SystemMouseCursors.click : MouseCursor.defer,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: canInteract
                    ? (details) async {
                        if (contactPeerId != 0) {
                          await showPeerProfileModal(
                            context,
                            store,
                            peerId: contactPeerId,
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
                    if (contactPeerId != 0)
                      PeerAvatar(
                        size: 42,
                        colorIndex: (contactPeerId & 0x7FFFFFFF) % 7,
                        initials: _initialsFor(name),
                        avatarCorners: config.avatarCorners,
                        store: store,
                        peerId: contactPeerId,
                        hasAvatar: true,
                      )
                    else
                      Container(
                        width: 42,
                        height: 42,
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
                          if (formattedPhone.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 1.5),
                            Text(
                              formattedPhone,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: subColor,
                                fontSize: 12,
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
            if (!forPreview && contactPeerId != 0) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraSpringTap(
                      pressScale: 0.96,
                      onTap: () => store.openChat(contactPeerId),
                      child: Container(
                        height: 29,
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Message',
                          style: TextStyle(
                            color: pillFg,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ExteraSpringTap(
                      pressScale: 0.96,
                      onTap: () => showPeerProfileModal(
                        context,
                        store,
                        peerId: contactPeerId,
                      ),
                      child: Container(
                        height: 29,
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Profile',
                          style: TextStyle(
                            color: pillFg,
                            fontSize: 12,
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
            ],
          ],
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
      return MouseRegion(
        cursor: forPreview ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: forPreview
              ? null
              : () => showMediaViewerDialog(
                    context,
                    store,
                    initialMessage: message,
                  ),
          child: ClipRRect(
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

class BubbleLocationCard extends StatefulWidget {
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
  State<BubbleLocationCard> createState() => _BubbleLocationCardState();
}

class _BubbleLocationCardState extends State<BubbleLocationCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          !widget.forPreview &&
          ExteraMotion.animationsEnabled(context)) {
        _pulseCtrl.repeat();
      }
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  ({double? lat, double? lon}) _resolveCoords() {
    final msg = widget.message;
    if (msg.locationLat != null && msg.locationLon != null) {
      return (lat: msg.locationLat, lon: msg.locationLon);
    }
    final coordMatch = RegExp(
      r'(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)',
    ).firstMatch('${msg.venueAddress}\n${msg.venueTitle}');
    if (coordMatch != null) {
      return (
        lat: double.tryParse(coordMatch.group(1)!),
        lon: double.tryParse(coordMatch.group(2)!),
      );
    }
    return (lat: null, lon: null);
  }

  void _openInMaps(({double? lat, double? lon}) coords) {
    final msg = widget.message;
    final target = msg.venueAddress.isNotEmpty
        ? msg.venueAddress
        : (msg.venueTitle.isNotEmpty ? msg.venueTitle : msg.mediaLabel);
    if (target.startsWith('http://') || target.startsWith('https://')) {
      unawaited(openExternalUrl(target));
    } else if (coords.lat != null && coords.lon != null) {
      unawaited(
        openExternalUrl(
          'https://maps.google.com/?q=${coords.lat},${coords.lon}',
        ),
      );
    } else if (target.isNotEmpty) {
      unawaited(
        openExternalUrl(
          'https://maps.google.com/?q=${Uri.encodeComponent(target)}',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final p = widget.palette;
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final coords = _resolveCoords();
    final hasCoords = coords.lat != null && coords.lon != null;
    final formattedCoords = hasCoords
        ? '${coords.lat!.toStringAsFixed(5)}, ${coords.lon!.toStringAsFixed(5)}'
        : '';
    final title = msg.venueTitle.isNotEmpty
        ? msg.venueTitle
        : (msg.mediaLabel.isNotEmpty ? msg.mediaLabel : 'Location');
    final subtitle = msg.venueAddress.isNotEmpty && msg.venueAddress != title
        ? msg.venueAddress
        : formattedCoords;
    final subColor = widget.isOut
        ? widget.textColor.withValues(alpha: 0.78)
        : p.textSecondary;
    final accentColor = widget.isOut ? Colors.white : p.accent;
    final pillBg = widget.isOut
        ? Colors.white.withValues(alpha: 0.18)
        : p.accentSoft;

    return SelectionContainer.disabled(
      child: SizedBox(
        width: 244,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraSpringTap(
              enabled: !widget.forPreview,
              pressScale: 0.98,
              onTap: widget.forPreview ? null : () => _openInMaps(coords),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 112,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      CustomPaint(
                        painter: _VectorMapGridPainter(
                          isDark: p.isDark,
                          accent: p.accent,
                          seed: msg.msgId ^
                              (coords.lat?.hashCode ?? 17) ^
                              (coords.lon?.hashCode ?? 31),
                        ),
                      ),
                      Center(
                        child: AnimatedBuilder(
                          animation: _pulseCtrl,
                          builder: (context, _) {
                            final t = _pulseCtrl.value;
                            return Stack(
                              alignment: Alignment.center,
                              children: <Widget>[
                                Container(
                                  width: 24 + t * 24,
                                  height: 24 + t * 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: p.accent.withValues(
                                      alpha: (1.0 - t) * 0.35,
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.2,
                                    ),
                                    boxShadow: const <BoxShadow>[
                                      BoxShadow(
                                        color: Color(0x44000000),
                                        blurRadius: 8,
                                        offset: Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: const SolarIcon(
                                    'pin',
                                    size: 15,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      if (formattedCoords.isNotEmpty)
                        Positioned(
                          left: 8,
                          bottom: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.54),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              formattedCoords,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.textColor,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 1.5),
                        Text(
                          subtitle,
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
                if (!widget.forPreview && formattedCoords.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 6),
                  Tooltip(
                    message: 'Copy coordinates',
                    child: ExteraSpringTap(
                      pressScale: 0.92,
                      onTap: () {
                        Clipboard.setData(
                          ClipboardData(text: formattedCoords),
                        );
                        widget.store.showToast('Coordinates copied');
                      },
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: SolarIcon(
                          'copy',
                          size: 13.5,
                          color: accentColor,
                        ),
                      ),
                    ),
                  ),
                ],
                if (!widget.forPreview) ...<Widget>[
                  const SizedBox(width: 5),
                  Tooltip(
                    message: 'Open in Maps',
                    child: ExteraSpringTap(
                      pressScale: 0.92,
                      onTap: () => _openInMaps(coords),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: SolarIcon(
                          'external',
                          size: 13.5,
                          color: accentColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VectorMapGridPainter extends CustomPainter {
  const _VectorMapGridPainter({
    required this.isDark,
    required this.accent,
    required this.seed,
  });

  final bool isDark;
  final Color accent;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = isDark ? const Color(0xFF1A222C) : const Color(0xFFE7EEF4);
    final blockFill =
        isDark ? const Color(0xFF212B38) : const Color(0xFFD9E3EC);
    final parkFill =
        isDark ? const Color(0xFF1D332B) : const Color(0xFFCDE5D6);
    final minorRoad =
        isDark ? const Color(0xFF2E3A4A) : const Color(0xFFFFFFFF);
    final majorRoad =
        isDark ? const Color(0xFF3E4E63) : const Color(0xFFFDF8E6);

    canvas.drawRect(Offset.zero & size, Paint()..color = bg);

    final rng = math.Random(seed);
    // City blocks & green park blocks
    final blockPaint = Paint()..style = PaintingStyle.fill;
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 6; col++) {
        final bx = col * (size.width / 5.5) + (rng.nextDouble() * 4 - 2);
        final by = row * (size.height / 3.5) + (rng.nextDouble() * 4 - 2);
        final bw = size.width / 6.8;
        final bh = size.height / 4.6;
        blockPaint.color = (row + col + seed) % 5 == 0 ? parkFill : blockFill;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(bx, by, bw, bh),
            const Radius.circular(3),
          ),
          blockPaint,
        );
      }
    }

    // Secondary street grid
    final streetPaint = Paint()
      ..color = minorRoad
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < 6; i++) {
      final x = size.width * (i / 6.0);
      canvas.drawLine(Offset(x, 0), Offset(x + 8, size.height), streetPaint);
    }
    for (var j = 1; j < 4; j++) {
      final y = size.height * (j / 4.0);
      canvas.drawLine(Offset(0, y), Offset(size.width, y - 6), streetPaint);
    }

    // Diagonal arterial avenue
    final avenuePaint = Paint()
      ..color = majorRoad
      ..strokeWidth = 4.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(-8, size.height * 0.78),
      Offset(size.width + 8, size.height * 0.22),
      avenuePaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.25, -8),
      Offset(size.width * 0.68, size.height + 8),
      avenuePaint..strokeWidth = 3.2,
    );

    // Subtle accent radial glow near center pin
    final glowPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(size.width * 0.5, size.height * 0.5),
        size.width * 0.3,
        <Color>[
          accent.withValues(alpha: isDark ? 0.16 : 0.14),
          accent.withValues(alpha: 0.0),
        ],
      );
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.5),
      size.width * 0.3,
      glowPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _VectorMapGridPainter oldDelegate) =>
      oldDelegate.isDark != isDark ||
      oldDelegate.accent != accent ||
      oldDelegate.seed != seed;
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
    final reasonLower = reason.toLowerCase();
    final isMissed = reasonLower.contains('miss') ||
        reasonLower.contains('declin') ||
        reasonLower.contains('cancel') ||
        reasonLower.contains('busy') ||
        reasonLower.contains('no answer');
    final arrowColor = isMissed
        ? (isOut ? const Color(0xFFFF8F96) : palette.danger)
        : (isOut ? const Color(0xFF9BF0B4) : const Color(0xFF34C759));
    final subColor = isOut
        ? textColor.withValues(alpha: 0.78)
        : palette.textSecondary;
    final accentBg = isMissed
        ? (isOut
            ? const Color(0xFFFF3B30).withValues(alpha: 0.24)
            : palette.danger.withValues(alpha: 0.14))
        : (isOut
            ? Colors.white.withValues(alpha: 0.18)
            : palette.accent.withValues(alpha: 0.14));
    final iconColor = isMissed
        ? (isOut ? const Color(0xFFFF8F96) : palette.danger)
        : (isOut ? Colors.white : palette.accent);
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
                    const SizedBox(height: 1.5),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        CustomPaint(
                          size: const Size(12, 12),
                          painter: _CallDirectionArrowPainter(
                            outgoing: isOut,
                            color: arrowColor,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            dur.isNotEmpty
                                ? dur
                                : (isOut ? 'Outgoing' : 'Incoming'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isMissed ? arrowColor : subColor,
                              fontSize: 12,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      ],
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

class _CallDirectionArrowPainter extends CustomPainter {
  const _CallDirectionArrowPainter({
    required this.outgoing,
    required this.color,
  });

  final bool outgoing;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (outgoing) {
      // Diagonal up-right arrow for outgoing calls.
      canvas.drawLine(
        Offset(2.5, size.height - 2.5),
        Offset(size.width - 2.5, 2.5),
        paint,
      );
      final head = Path()
        ..moveTo(size.width - 7.0, 2.5)
        ..lineTo(size.width - 2.5, 2.5)
        ..lineTo(size.width - 2.5, 7.0);
      canvas.drawPath(head, paint);
    } else {
      // Diagonal down-left arrow for incoming calls.
      canvas.drawLine(
        Offset(size.width - 2.5, 2.5),
        Offset(2.5, size.height - 2.5),
        paint,
      );
      final head = Path()
        ..moveTo(7.0, size.height - 2.5)
        ..lineTo(2.5, size.height - 2.5)
        ..lineTo(2.5, size.height - 7.0);
      canvas.drawPath(head, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CallDirectionArrowPainter oldDelegate) =>
      oldDelegate.outgoing != outgoing || oldDelegate.color != color;
}

/// Shared story preview card rendered inside chat bubbles referencing a story.
class BubbleStoryCard extends StatelessWidget {
  const BubbleStoryCard({
    super.key,
    required this.store,
    required this.storyPeerId,
    required this.storyId,
    required this.palette,
    required this.config,
    required this.textColor,
    required this.isOut,
    this.authorName = '',
    this.caption = '',
    this.expired = false,
    this.forPreview = false,
  });

  final ChatStore store;
  final int storyPeerId;
  final int storyId;
  final ExteraPalette palette;
  final ExteraConfig config;
  final Color textColor;
  final bool isOut;
  final String authorName;
  final String caption;
  final bool expired;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final accentColor = isOut ? p.outReplyLine : p.accent;
    final canOpen = !forPreview && !expired && storyPeerId != 0;

    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: canOpen ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canOpen
              ? () => showStoryViewerDialog(context, store, storyPeerId)
              : null,
          child: Container(
            width: 210,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(
                  height: 150,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      if (!expired && storyPeerId != 0 && storyId > 0)
                        ValueListenableBuilder<int>(
                          valueListenable:
                              store.storyMediaNotifier(storyPeerId, storyId),
                          builder: (_, __, ___) {
                            final bytes =
                                store.storyMediaFor(storyPeerId, storyId);
                            if (bytes != null) {
                              return Image.memory(
                                bytes,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              );
                            }
                            return ColoredBox(
                              color: p.accentSoft,
                              child: Center(
                                child: SolarIcon(
                                  'camera',
                                  size: 26,
                                  color: accentColor,
                                ),
                              ),
                            );
                          },
                        )
                      else
                        ColoredBox(
                          color: isOut
                              ? Colors.white.withValues(alpha: 0.08)
                              : p.hoverRow,
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                SolarIcon(
                                  'camera',
                                  size: 24,
                                  color: textColor.withValues(alpha: 0.65),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  expired ? 'Story expired' : 'Story',
                                  style: TextStyle(
                                    color: textColor.withValues(alpha: 0.72),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Positioned(
                        left: 8,
                        top: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            expired ? 'Expired Story' : 'Story',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (authorName.isNotEmpty || caption.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (authorName.isNotEmpty)
                          Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                authorName,
                                style: TextStyle(
                                  color: accentColor,
                                  fontSize: 12.2,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        if (caption.isNotEmpty) ...<Widget>[
                          if (authorName.isNotEmpty) const SizedBox(height: 2),
                          Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                caption,
                                style: TextStyle(
                                  color: textColor.withValues(alpha: 0.88),
                                  fontSize: 12.2,
                                  height: 1.25,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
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
