import 'package:flutter/material.dart';

import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../theme/extera_theme.dart';
import '../animated_custom_emoji.dart';
import '../forum_topics_pane.dart';

class ForumRowTopicChipData {
  const ForumRowTopicChipData({
    required this.rootId,
    required this.title,
    required this.iconEmojiId,
    required this.iconColor,
    this.unreadCount = 0,
    this.isMuted = false,
    this.unreadReactions = 0,
  });

  final int rootId, iconEmojiId, iconColor, unreadCount, unreadReactions;
  final String title;
  final bool isMuted;
}

bool hasForumRowTopics(ChatStore store, DialogItem dialog) =>
    dialog.isForum &&
    (dialog.recentTopics.isNotEmpty ||
        store.forumTopicsFor(dialog.peerId).any((t) => !t.hidden));

int forumCachedUnreadReactions(ChatStore store, DialogItem dialog) {
  if (!dialog.isForum) return 0;
  var total = 0;
  for (final t in store.forumTopicsFor(dialog.peerId)) {
    if (!t.hidden && t.unreadReactions > 0) total += t.unreadReactions;
  }
  return total;
}

List<ForumRowTopicChipData> resolveForumRowTopics(
  ChatStore store,
  DialogItem dialog,
) {
  if (!dialog.isForum) return const <ForumRowTopicChipData>[];
  final cached = store.forumTopicsFor(dialog.peerId);
  final byRoot = <int, ForumTopicItem>{
    for (final t in cached)
      if (!t.hidden) t.rootId: t,
  };
  if (dialog.recentTopics.isNotEmpty) {
    return dialog.recentTopics.take(3).map((rt) {
      final loaded = byRoot[rt.rootMsgId];
      return ForumRowTopicChipData(
        rootId: rt.rootMsgId,
        title: rt.title.isNotEmpty ? rt.title : (loaded?.title ?? ''),
        iconEmojiId: rt.iconEmojiId != 0 ? rt.iconEmojiId : (loaded?.iconId ?? 0),
        iconColor: rt.iconColor != 0 ? rt.iconColor : (loaded?.colorId ?? 0),
        unreadCount: loaded != null ? loaded.unreadCount : rt.unreadCount,
        isMuted: loaded != null ? loaded.isMuted : rt.isMuted,
        unreadReactions: loaded?.unreadReactions ?? 0,
      );
    }).toList(growable: false);
  }
  return cached.where((t) => !t.hidden).take(3).map((t) {
    return ForumRowTopicChipData(
      rootId: t.rootId,
      title: t.title,
      iconEmojiId: t.iconId,
      iconColor: t.colorId,
      unreadCount: t.unreadCount,
      isMuted: t.isMuted,
      unreadReactions: t.unreadReactions,
    );
  }).toList(growable: false);
}

String _formatChipUnread(int count, bool disableRounding) {
  if (!disableRounding && count >= 10000) {
    final (div, suffix) = count >= 1000000 ? (1000000.0, 'M') : (1000.0, 'K');
    final s = (count / div).toStringAsFixed(1);
    return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}$suffix';
  }
  return '$count';
}

class ForumRowTopicsStrip extends StatelessWidget {
  const ForumRowTopicsStrip({
    super.key,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.topics,
    required this.selectedSolid,
    this.disableNumberRounding = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;
  final List<ForumRowTopicChipData> topics;
  final bool selectedSolid;
  final bool disableNumberRounding;

  @override
  Widget build(BuildContext context) {
    final visible = topics.take(3).toList(growable: false);
    if (visible.isEmpty) return const SizedBox.shrink();
    final animateCe = store.coreSettings.isAnimationEnabled(PowerSavingBits.emojiChat);
    final textColor = selectedSolid ? Colors.white.withValues(alpha: 0.92) : palette.textSecondary;
    final pillBg = selectedSolid
        ? Colors.white.withValues(alpha: 0.16)
        : palette.textSecondary.withValues(alpha: palette.isDark ? 0.12 : 0.08);
    return SizedBox(
      height: 20,
      child: ShaderMask(
        shaderCallback: (b) => const LinearGradient(
          colors: <Color>[Colors.white, Colors.white, Colors.transparent],
          stops: <double>[0.0, 0.72, 1.0],
        ).createShader(b),
        blendMode: BlendMode.dstIn,
        child: ClipRect(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
              for (var i = 0; i < visible.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 4),
                _buildChip(visible[i], pillBg, textColor, animateCe),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildChip(ForumRowTopicChipData chip, Color pillBg, Color textColor, bool animateCe) {
    final iconColor = selectedSolid ? Colors.white : forumTopicColorFor(chip.iconColor);
    final hashIcon = SizedBox(
      width: 14,
      height: 14,
      child: Center(child: Text('#', style: TextStyle(color: iconColor, fontSize: 12.0, fontWeight: FontWeight.w700, height: 1.0, fontFamily: fontFamily))),
    );
    return Container(
      height: 20,
      padding: EdgeInsets.fromLTRB(4, 0, chip.unreadCount > 0 ? 3 : 6, 0),
      decoration: BoxDecoration(color: pillBg, borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (chip.iconEmojiId == 0)
            hashIcon
          else
            SizedBox(
              width: 14,
              height: 14,
              child: Center(
                child: AnimatedCustomEmoji(
                  store: store,
                  docId: chip.iconEmojiId,
                  size: 13,
                  animate: animateCe,
                  color: iconColor,
                  fallbackWidget: hashIcon,
                ),
              ),
            ),
          const SizedBox(width: 3),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 108),
            child: Text(
              chip.title.isEmpty ? 'General' : chip.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: 11.4,
                fontWeight: FontWeight.w500,
                height: 1.0,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          if (chip.unreadCount > 0) ...<Widget>[
            const SizedBox(width: 4),
            Container(
              height: 14,
              constraints: const BoxConstraints(minWidth: 14),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selectedSolid ? Colors.white : (chip.isMuted ? palette.mutedBadge : palette.unreadBadge),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                _formatChipUnread(chip.unreadCount, disableNumberRounding),
                textHeightBehavior: const TextHeightBehavior(applyHeightToFirstAscent: false, applyHeightToLastDescent: false),
                style: TextStyle(
                  color: selectedSolid ? palette.selectedRowSolid : Colors.white,
                  fontSize: 9.2,
                  fontWeight: FontWeight.w600,
                  height: 1.0,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
