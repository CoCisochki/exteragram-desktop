import 'package:flutter/material.dart';

import '../state/chat_store.dart';
import 'animated_custom_emoji.dart';
import 'gift_visual_helpers.dart';
import 'solar_icon.dart';

class PeerBadgesRow extends StatelessWidget {
  const PeerBadgesRow({
    super.key,
    required this.store,
    required this.peerId,
    this.peerTitle = '',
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
    this.emojiStatusKey,
    this.onTapEmojiStatus,
    this.onTapExteraBadge,
  });

  final ChatStore store;
  final int peerId;
  final String peerTitle;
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
  final Key? emojiStatusKey;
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
        final showPremium = emojiStatusDocId == 0 &&
            isPremium &&
            (badge == null || onTapEmojiStatus != null);
        final showCollectibleTrigger = emojiStatusDocId == 0 &&
            !showPremium &&
            onTapEmojiStatus != null &&
            (store.emojiStatuses.collectibles.isNotEmpty ||
                (store.selfProfile?.giftsCount ?? 0) > 0);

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
          if (emojiStatusKey != null) {
            statusGlyph = KeyedSubtree(
              key: emojiStatusKey,
              child: statusGlyph,
            );
          }
          items.add(statusGlyph);
        }
        if (badge != null) {
          Widget glyph = AnimatedCustomEmoji(
            store: store,
            docId: badge.documentId,
            size: size,
            color: effectiveColor,
            animate: true,
            fallbackWidget: SolarIcon(
              'extera_filled',
              size: size,
              color: effectiveColor,
            ),
          );
          if (interactive || onTapExteraBadge != null) {
            final cleanCaption = badge.text
                .replaceAll(
                  '{name}',
                  peerTitle.isNotEmpty ? peerTitle : 'Supporter',
                )
                .replaceAll('**', '')
                .trim();
            final badgeTooltip = badge.number != null && badge.number! > 0
                ? (badge.isCustom
                    ? 'Badge #${badge.number}'
                    : 'Arrow Badge #${badge.number}')
                : (cleanCaption.isNotEmpty ? cleanCaption : badge.title);
            glyph = Tooltip(
              message: badgeTooltip,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTapExteraBadge ??
                      () => showExteraBadgePerksModal(
                            ctx,
                            store,
                            peerId: peerId,
                            peerTitle: peerTitle,
                            isChannel: isChannel,
                          ),
                  child: glyph,
                ),
              ),
            );
          }
          items.add(glyph);
        }
        if (showPremium || showCollectibleTrigger) {
          Widget starGlyph = SolarIcon(
            showPremium ? 'premium' : 'star',
            size: size,
            color: showPremium
                ? effectiveColor
                : effectiveColor.withValues(alpha: 0.72),
          );
          if (onTapEmojiStatus != null) {
            starGlyph = MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTapEmojiStatus,
                child: starGlyph,
              ),
            );
          }
          if (emojiStatusKey != null && emojiStatusDocId == 0) {
            starGlyph = KeyedSubtree(
              key: emojiStatusKey,
              child: starGlyph,
            );
          }
          items.add(starGlyph);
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
