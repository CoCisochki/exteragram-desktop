part of '../bubble_media.dart';

class BubbleDiceSticker extends StatefulWidget {
  const BubbleDiceSticker({
    super.key,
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
  State<BubbleDiceSticker> createState() => _BubbleDiceStickerState();
}

class _BubbleDiceStickerState extends State<BubbleDiceSticker>
    with SingleTickerProviderStateMixin {
  int _replayCount = 0;
  late final AnimationController _confettiCtrl;
  int _lastCelebratedValue = 0;

  @override
  void initState() {
    super.initState();
    _confettiCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (!widget.forPreview &&
        _isMaxRoll(_emoji, widget.message.diceValue)) {
      _lastCelebratedValue = widget.message.diceValue;
    }
  }

  @override
  void didUpdateWidget(covariant BubbleDiceSticker oldWidget) {
    super.didUpdateWidget(oldWidget);
    final prevVal = oldWidget.message.diceValue;
    final nextVal = widget.message.diceValue;
    if (!widget.forPreview &&
        prevVal == 0 &&
        nextVal > 0 &&
        _isMaxRoll(_emoji, nextVal) &&
        _lastCelebratedValue != nextVal &&
        ExteraMotion.animationsEnabled(context)) {
      _lastCelebratedValue = nextVal;
      _confettiCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _confettiCtrl.dispose();
    super.dispose();
  }

  String get _emoji =>
      widget.message.diceEmoji.isNotEmpty ? widget.message.diceEmoji : '🎲';

  static bool _isMaxRoll(String emoji, int value) {
    if (value <= 0) {
      return false;
    }
    switch (emoji) {
      case '🎰':
        return value == 64;
      case '🏀':
      case '⚽':
        return value == 5;
      default:
        return value == 6;
    }
  }

  static String _describeSlot(int value) {
    // Telegram encodes 3 reels as (value - 1) in base 4: bar, grape, lemon, 7.
    if (value < 1 || value > 64) {
      return 'Slot result: $value';
    }
    if (value == 64) {
      return 'Jackpot! 7-7-7';
    }
    const labels = <String>['BAR', 'Grape', 'Lemon', '7'];
    final v = value - 1;
    final r1 = labels[v & 3];
    final r2 = labels[(v >> 2) & 3];
    final r3 = labels[(v >> 4) & 3];
    return 'Slots: $r1 · $r2 · $r3';
  }

  static String _describeRoll(String emoji, int value) {
    if (value <= 0) {
      return 'Rolling…';
    }
    switch (emoji) {
      case '🎰':
        return _describeSlot(value);
      case '🎯':
        return value == 6 ? 'Bullseye! (6/6)' : 'Dart landed: $value/6';
      case '🎳':
        return value == 6 ? 'Strike! (6/6)' : 'Bowling pins: $value/6';
      case '🏀':
        return value == 5
            ? 'Swish! (5/5)'
            : (value == 4 ? 'Scored! (4/5)' : 'Shot missed ($value/5)');
      case '⚽':
        return value == 5
            ? 'Top corner goal! (5/5)'
            : (value >= 3 ? 'Goal! ($value/5)' : 'Shot missed ($value/5)');
      default:
        return value == 6 ? 'Rolled 6 of 6!' : 'Rolled $value of 6';
    }
  }

  Widget _buildDocThumbFallback(int docId, Widget innerFallback) {
    if (docId == 0) {
      return innerFallback;
    }
    widget.store.ensureDocThumbById(docId);
    return ValueListenableBuilder<int>(
      valueListenable: widget.store.docThumbByIdNotifier(docId),
      builder: (context, _, __) {
        final bytes = widget.store.docThumbById(docId);
        if (bytes == null || bytes.isEmpty) {
          return innerFallback;
        }
        return Image.memory(
          bytes,
          width: 156,
          height: 156,
          cacheWidth: 312,
          fit: BoxFit.contain,
          gaplessPlayback: true,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final emoji = _emoji;
    final isRolling = msg.diceValue == 0;

    final multiDocIds = msg.diceDocIds
        .map(parseUint64Id)
        .where((id) => id != 0)
        .toList(growable: false);
    final singleDocId = parseUint64Id(msg.diceDocId);

    final fallback = Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppleEmojiGlyph(emoji: emoji, size: 72),
          if (msg.diceValue > 0) ...<Widget>[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: p.elevatedBg.withValues(alpha: 0.84),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: p.divider.withValues(alpha: 0.5),
                  width: 0.75,
                ),
              ),
              child: Text(
                '${msg.diceValue}',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    final syncKey = isRolling ? 'roll' : 'v${msg.diceValue}:r$_replayCount';
    Widget stickerVisual;
    if (widget.forPreview) {
      stickerVisual = singleDocId != 0
          ? _buildDocThumbFallback(singleDocId, fallback)
          : fallback;
    } else if (multiDocIds.length > 1) {
      stickerVisual = Stack(
        alignment: Alignment.center,
        children: <Widget>[
          for (var i = 0; i < multiDocIds.length; i++)
            Positioned.fill(
              child: AnimatedMediaFrame(
                key: ValueKey<String>(
                  'slot_layer:${msg.peerId}:${msg.msgId}:$i:$syncKey',
                ),
                store: widget.store,
                streamKey:
                    'dice:${msg.peerId}:${msg.msgId}:$i:${multiDocIds[i]}:$syncKey',
                docId: multiDocIds[i],
                targetSize: 156,
                loop: isRolling,
                enabled: true,
                width: 156,
                height: 156,
                fit: BoxFit.contain,
                placeholder: _buildDocThumbFallback(
                  multiDocIds[i],
                  i == 0 ? fallback : const SizedBox.shrink(),
                ),
              ),
            ),
        ],
      );
    } else if (singleDocId != 0) {
      stickerVisual = AnimatedMediaFrame(
        key: ValueKey<String>(
          'dice_layer:${msg.peerId}:${msg.msgId}:$syncKey',
        ),
        store: widget.store,
        streamKey: 'dice:${msg.peerId}:${msg.msgId}:$singleDocId:$syncKey',
        docId: singleDocId,
        targetSize: 156,
        loop: isRolling,
        enabled: true,
        width: 156,
        height: 156,
        fit: BoxFit.contain,
        placeholder: _buildDocThumbFallback(singleDocId, fallback),
      );
    } else if (!widget.forPreview) {
      final resKey = switch (_emoji) {
        '🎯' => 'dart_idle',
        '🏀' => 'bball_idle',
        '⚽' => 'fball_idle',
        '🎰' => 'slot_pull',
        _ => 'dice_idle',
      };
      stickerVisual = AnimatedMediaFrame(
        key: ValueKey<String>(
          'dice_res:${msg.peerId}:${msg.msgId}:$resKey:$_replayCount',
        ),
        store: widget.store,
        streamKey: 'dice_res:${msg.peerId}:${msg.msgId}:$resKey:r$_replayCount',
        docId: 0,
        targetSize: 156,
        loop: isRolling,
        enabled: true,
        width: 156,
        height: 156,
        fit: BoxFit.contain,
        placeholder: fallback,
      );
    } else {
      stickerVisual = fallback;
    }

    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: widget.forPreview ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.forPreview
              ? null
              : () {
                  setState(() => _replayCount++);
                  if (!isRolling &&
                      _isMaxRoll(emoji, msg.diceValue) &&
                      ExteraMotion.animationsEnabled(context)) {
                    _confettiCtrl.forward(from: 0.0);
                  }
                  widget.store.showToast(_describeRoll(emoji, msg.diceValue));
                },
          child: SizedBox(
            width: 156,
            height: 156,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned.fill(child: stickerVisual),
                if (!widget.forPreview)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _confettiCtrl,
                        builder: (context, _) {
                          if (_confettiCtrl.value <= 0.0 ||
                              _confettiCtrl.value >= 1.0) {
                            return const SizedBox.shrink();
                          }
                          return CustomPaint(
                            painter: _DiceConfettiPainter(
                              progress: _confettiCtrl.value,
                              accent: p.accent,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: BubbleMediaTimePill(
                    message: msg,
                    config: config,
                    store: widget.store,
                    forPreview: widget.forPreview,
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

class _DiceConfettiPainter extends CustomPainter {
  const _DiceConfettiPainter({
    required this.progress,
    required this.accent,
  });

  final double progress;
  final Color accent;

  static const List<Color> _palette = <Color>[
    Color(0xFFFFC107),
    Color(0xFFFF5252),
    Color(0xFF4CAF50),
    Color(0xFF448AFF),
    Color(0xFFE040FB),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final eased = Curves.easeOutCubic.transform(progress);
    final alpha = (1.0 - Curves.easeIn.transform(progress)).clamp(0.0, 1.0);
    if (alpha <= 0.01) {
      return;
    }
    const count = 18;
    for (var i = 0; i < count; i++) {
      final angle = (i / count) * math.pi * 2 + (i.isEven ? 0.14 : -0.11);
      final speed = 56.0 + (i % 4) * 14.0;
      final dist = eased * speed;
      final gravity = progress * progress * 34.0;
      final pos = Offset(
        center.dx + math.cos(angle) * dist,
        center.dy + math.sin(angle) * dist - 14.0 * eased + gravity,
      );
      final color = (i % 6 == 0 ? accent : _palette[i % _palette.length])
          .withValues(alpha: alpha * 0.9);
      final paint = Paint()..color = color;
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(angle + progress * (i.isEven ? 4.2 : -3.8));
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 2.8, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-3.5, -1.8, 7.0, 3.6),
            const Radius.circular(1.2),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _DiceConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.accent != accent;
}
