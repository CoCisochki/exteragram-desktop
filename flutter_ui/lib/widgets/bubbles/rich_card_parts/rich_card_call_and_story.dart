part of '../bubble_rich_cards.dart';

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
                                cacheWidth: 420,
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
