import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../services/extera_badges_service.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'animated_custom_emoji.dart';
import 'solar_icon.dart';

class PeerBadgesRow extends StatelessWidget {
  const PeerBadgesRow({
    super.key,
    required this.store,
    required this.peerId,
    this.size = 15.0,
    this.isVerified = false,
    this.isPremium = false,
    this.isScam = false,
    this.isFake = false,
    this.isChannel = false,
    this.emojiStatusDocId = 0,
    this.color,
    this.interactive = true,
    this.spacing = 3.0,
    this.onTapEmojiStatus,
    this.onTapExteraBadge,
  });

  final ChatStore store;
  final int peerId;
  final double size;
  final bool isVerified;
  final bool isPremium;
  final bool isScam;
  final bool isFake;
  final bool isChannel;
  final int emojiStatusDocId;
  final Color? color;
  final bool interactive;
  final double spacing;
  final VoidCallback? onTapEmojiStatus;
  final VoidCallback? onTapExteraBadge;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? store.palette.accent;
    return ValueListenableBuilder<int>(
      valueListenable: store.badgesTick,
      builder: (ctx, _, __) {
        final badge = store.exteraBadges.badgeForPeer(
          peerId,
          isChannel: isChannel,
        );
        final showPremium =
            emojiStatusDocId == 0 && badge == null && isPremium;

        final items = <Widget>[];
        if (isVerified) {
          items.add(
            SolarIcon('verified', size: size, color: effectiveColor),
          );
        }
        if (emojiStatusDocId != 0) {
          Widget statusGlyph = AnimatedCustomEmoji(
            store: store,
            docId: emojiStatusDocId,
            size: size,
            color: effectiveColor,
          );
          if (onTapEmojiStatus != null) {
            statusGlyph = MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTapEmojiStatus,
                child: statusGlyph,
              ),
            );
          }
          items.add(statusGlyph);
        }
        if (badge != null) {
          Widget glyph = _ExteraBadgeGlyph(
            store: store,
            docId: badge.documentId,
            size: size,
            color: effectiveColor,
          );
          if (interactive || onTapExteraBadge != null) {
            glyph = MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTapExteraBadge ??
                    () => _showBadgeInfoDialog(ctx, store, badge),
                child: glyph,
              ),
            );
          }
          items.add(glyph);
        }
        if (showPremium) {
          items.add(
            SolarIcon('premium', size: size, color: effectiveColor),
          );
        }
        if (isScam) {
          items.add(_FlagPill(label: 'SCAM', size: size));
        } else if (isFake) {
          items.add(_FlagPill(label: 'FAKE', size: size));
        }

        if (items.isEmpty) {
          return const SizedBox.shrink();
        }
        if (items.length == 1) {
          return items.first;
        }
        final children = <Widget>[];
        for (var i = 0; i < items.length; i++) {
          if (i > 0 && spacing > 0) {
            children.add(SizedBox(width: spacing));
          }
          children.add(items[i]);
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: children,
        );
      },
    );
  }

  static Future<void> _showBadgeInfoDialog(
    BuildContext context,
    ChatStore store,
    ExteraBadgeInfo badge,
  ) {
    final p = store.palette;
    final c = store.config;
    final ff = ExteraTypography.fontFamily(c.fontMode);
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogCtx) => ExteraDialogShell(
        palette: p,
        config: c,
        title: badge.title,
        fontFamily: ff,
        width: 340,
        maxHeight: 280,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: _ExteraBadgeGlyph(
                  store: store,
                  docId: badge.documentId,
                  size: 32,
                  color: p.accent,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                badge.text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: ff,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: p.textPrimary,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 18),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: ff,
                label: 'Close',
                height: 40,
                onTap: () => Navigator.of(dialogCtx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExteraBadgeGlyph extends StatefulWidget {
  const _ExteraBadgeGlyph({
    required this.store,
    required this.docId,
    required this.size,
    required this.color,
  });

  final ChatStore store;
  final int docId;
  final double size;
  final Color color;

  @override
  State<_ExteraBadgeGlyph> createState() => _ExteraBadgeGlyphState();
}

class _ExteraBadgeGlyphState extends State<_ExteraBadgeGlyph> {
  void _onFrameTick() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.docId != 0) {
      widget.store.customEmojiNotifier(widget.docId).addListener(_onFrameTick);
    }
  }

  @override
  void didUpdateWidget(covariant _ExteraBadgeGlyph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.docId != widget.docId || oldWidget.store != widget.store) {
      if (oldWidget.docId != 0) {
        oldWidget.store
            .customEmojiNotifier(oldWidget.docId)
            .removeListener(_onFrameTick);
      }
      if (widget.docId != 0) {
        widget.store.customEmojiNotifier(widget.docId).addListener(_onFrameTick);
      }
    }
  }

  @override
  void dispose() {
    if (widget.docId != 0) {
      widget.store.customEmojiNotifier(widget.docId).removeListener(_onFrameTick);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.docId != 0) {
      final targetPx = widget.size <= 28 ? 64 : 128;
      final frame = widget.store.customEmojiFrameFor(
        widget.docId,
        sizePx: targetPx,
      );
      if (frame != null) {
        Widget img = RawImage(
          image: frame,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        );
        if (widget.store.customEmojiIsColored(widget.docId)) {
          img = ColorFiltered(
            colorFilter: ColorFilter.mode(widget.color, BlendMode.srcIn),
            child: img,
          );
        }
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: img,
        );
      }
    }
    return SolarIcon('extera_filled', size: widget.size, color: widget.color);
  }
}

class _FlagPill extends StatelessWidget {
  const _FlagPill({
    required this.label,
    required this.size,
  });

  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fontSize = (size * 0.56).clamp(8.0, 10.5);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
      decoration: BoxDecoration(
        color: const Color(0xFFD9383A),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: fontSize,
          height: 1.1,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          color: Colors.white,
        ),
      ),
    );
  }
}
