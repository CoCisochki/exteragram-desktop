part of '../bubble_rich_cards.dart';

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
    final hasTextContent = message.webpageSite.trim().isNotEmpty ||
        message.webpageTitle.trim().isNotEmpty ||
        message.webpageDescription.trim().isNotEmpty;
    if (!hasTextContent && message.webPageThumbDocId == 0) {
      return const SizedBox.shrink();
    }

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
                                    if (hasTextContent) ...<Widget>[
                                      buildTextBlock(),
                                      const SizedBox(height: 6),
                                    ],
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: AspectRatio(
                                        aspectRatio: aspect,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: <Widget>[
                                            Image.memory(
                                              bytes,
                                              cacheWidth: 720,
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
                                  if (hasTextContent) ...<Widget>[
                                    Expanded(child: buildTextBlock()),
                                    const SizedBox(width: 8),
                                  ],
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
