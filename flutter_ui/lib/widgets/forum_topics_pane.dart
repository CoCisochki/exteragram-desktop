import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'animated_custom_emoji.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart';
import 'settings/settings_routes.dart';
import 'smooth_scroll.dart';
import 'solar_icon.dart';

const List<int> _kTopicColorIds = <int>[
  0x6FB9F0,
  0xFFD67E,
  0xCB86DB,
  0x8EEE98,
  0xFF93B2,
  0xFB6F5F,
];

Color forumTopicColorFor(int colorId) => _topicColorFor(colorId);

class ForumTopicIcon extends StatelessWidget {
  const ForumTopicIcon({
    super.key,
    required this.store,
    required this.title,
    required this.colorId,
    this.iconId = 0,
    this.isGeneral = false,
    this.size = 22.0,
    this.animate = true,
    this.colorOverride,
    this.fontFamily,
  });

  final ChatStore store;
  final String title;
  final int colorId;
  final int iconId;
  final bool isGeneral;
  final double size;
  final bool animate;
  final Color? colorOverride;
  final String? fontFamily;

  String _firstLetter() {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      return '#';
    }
    return trimmed.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final resolvedColor = colorOverride ?? _topicColorFor(colorId);
    if (isGeneral) {
      if (size > 28.0) {
        final pillColor = colorOverride ?? store.palette.accent;
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: pillColor.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular((size * 0.32).clamp(8.0, 18.0)),
          ),
          alignment: Alignment.center,
          child: Text(
            '#',
            style: TextStyle(
              color: pillColor,
              fontSize: size * 0.50,
              fontWeight: FontWeight.w700,
              height: 1.0,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        );
      }
      return Text(
        '#',
        style: TextStyle(
          color: colorOverride ?? store.palette.textSecondary,
          fontSize: size * 0.91,
          fontWeight: FontWeight.w600,
          height: 1.0,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
      );
    }
    if (iconId != 0) {
      return AnimatedCustomEmoji(
        store: store,
        docId: iconId,
        fallbackEmoji: _firstLetter(),
        size: size,
        animate: animate,
        fallbackStyle: TextStyle(
          color: resolvedColor,
          fontWeight: FontWeight.w600,
          fontFamily: fontFamily,
          fontFamilyFallback: ExteraTypography.fallbackChain,
        ),
        color: resolvedColor,
      );
    }
    final bubbleSize = size > 28.0 ? size : (size + 4.0);
    return SizedBox(
      width: bubbleSize,
      height: bubbleSize,
      child: CustomPaint(
        painter: _TopicSpeechBubblePainter(color: _topicColorFor(colorId)),
        child: Center(
          child: Padding(
            padding: EdgeInsets.only(bottom: bubbleSize * 0.08),
            child: Text(
              _firstLetter(),
              style: TextStyle(
                color: Colors.white,
                fontSize: bubbleSize * 0.44,
                fontWeight: FontWeight.w700,
                height: 1.0,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Color _topicColorFor(int colorId) {
  switch (colorId) {
    case 0x6FB9F0:
      return const Color(0xFF6FB9F0);
    case 0xFFD67E:
      return const Color(0xFFFFD67E);
    case 0xCB86DB:
      return const Color(0xFFCB86DB);
    case 0x8EEE98:
      return const Color(0xFF8EEE98);
    case 0xFF93B2:
      return const Color(0xFFFF93B2);
    case 0xFB6F5F:
      return const Color(0xFFFB6F5F);
    default:
      return const Color(0xFF6FB9F0);
  }
}

/// Renders text with inline `AnimatedCustomEmoji` spans for custom-emoji entities
/// and Apple emoji atlas glyphs for standard emoji clusters.
List<InlineSpan> buildRichPreviewSpans({
  required ChatStore store,
  required String text,
  required List<MessageEntity> entities,
  required TextStyle style,
  double? emojiSize,
  bool animate = true,
  Color? color,
}) {
  if (text.isEmpty) {
    return const <InlineSpan>[];
  }
  final resolvedSize = emojiSize ?? ((style.fontSize ?? 13.0) * 1.18);
  final valid = entities.where((e) {
    final isCustom = e.type == 'custom_emoji' ||
        e.type == 'customEmoji' ||
        e.type.isEmpty;
    return isCustom &&
        parseUint64Id(e.data) != 0 &&
        e.length > 0 &&
        e.offset >= 0 &&
        e.offset < text.length;
  }).toList(growable: false)
    ..sort((a, b) => a.offset.compareTo(b.offset));

  if (valid.isEmpty) {
    return buildAppleEmojiSpans(text, style: style, emojiSize: resolvedSize);
  }

  final spans = <InlineSpan>[];
  var cursor = 0;
  for (final entity in valid) {
    final start = entity.offset.clamp(0, text.length);
    final end = (entity.offset + entity.length).clamp(start, text.length);
    if (start < cursor || end <= start) {
      continue;
    }
    if (start > cursor) {
      spans.addAll(
        buildAppleEmojiSpans(
          text.substring(cursor, start),
          style: style,
          emojiSize: resolvedSize,
        ),
      );
    }
    final docId = parseUint64Id(entity.data);
    final fallback = text.substring(start, end);
    spans.add(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 0.5),
          child: AnimatedCustomEmoji(
            store: store,
            docId: docId,
            fallbackEmoji: fallback,
            size: resolvedSize,
            animate: animate,
            fallbackStyle: style,
            color: color ?? style.color,
          ),
        ),
      ),
    );
    cursor = end;
  }
  if (cursor < text.length) {
    spans.addAll(
      buildAppleEmojiSpans(
        text.substring(cursor),
        style: style,
        emojiSize: resolvedSize,
      ),
    );
  }
  return spans;
}

class DialogMediaMiniThumb extends StatelessWidget {
  const DialogMediaMiniThumb({
    super.key,
    required this.store,
    required this.palette,
    required this.peerId,
    required this.mediaKind,
    this.docId = 0,
    this.msgId = 0,
    this.size = 16.0,
    this.radius = 4.0,
    this.iconColor,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final int peerId;
  final String mediaKind;
  final int docId;
  final int msgId;
  final double size;
  final double radius;
  final Color? iconColor;

  String _placeholderIcon() => switch (mediaKind) {
        'photo' => 'photo',
        'video' => 'video',
        'gif' => 'gif',
        'sticker' => 'sticker',
        _ => 'photo',
      };

  @override
  Widget build(BuildContext context) {
    if (mediaKind.isEmpty) {
      return const SizedBox.shrink();
    }
    final isPhoto = mediaKind == 'photo';
    final useDocThumb = docId != 0;
    final usePhotoThumb = isPhoto && peerId != 0 && msgId != 0;
    final cachePx = (size * 2.5).round().clamp(32, 96);

    Widget buildFallback() {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: palette.textSecondary.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(radius),
        ),
        alignment: Alignment.center,
        child: SolarIcon(
          _placeholderIcon(),
          size: size * 0.68,
          color: iconColor ?? palette.textSecondary,
        ),
      );
    }

    Widget buildImage(Uint8List? bytes) {
      if (bytes == null) {
        return buildFallback();
      }
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          cacheWidth: cachePx,
          cacheHeight: cachePx,
          fit: mediaKind == 'sticker' ? BoxFit.contain : BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => buildFallback(),
        ),
      );
    }

    if (useDocThumb) {
      return ValueListenableBuilder<int>(
        valueListenable: store.docThumbByIdNotifier(docId),
        builder: (context, _, __) => buildImage(store.docThumbById(docId)),
      );
    }
    if (usePhotoThumb) {
      return ValueListenableBuilder<int>(
        valueListenable: store.photoNotifier(peerId, msgId),
        builder: (context, _, __) =>
            buildImage(store.photoFor(peerId, msgId)),
      );
    }
    return buildFallback();
  }
}

/// Forum Topics sub-pane rendered inside `DialogsColumn` when a forum supergroup
/// is selected. Zero stock Material widgets (`ListTile`, `Icons.*`, etc.).
class ForumTopicsPane extends StatefulWidget {
  const ForumTopicsPane({
    super.key,
    required this.store,
    required this.forumPeerId,
  });

  final ChatStore store;
  final int forumPeerId;

  @override
  State<ForumTopicsPane> createState() => _ForumTopicsPaneState();
}

class _ForumTopicsPaneState extends State<ForumTopicsPane> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _searchOpen = false;
  String _searchQuery = '';
  bool _topicsLoaded = false;
  Timer? _loadTimer;

  ChatStore get store => widget.store;
  int get forumPeerId => widget.forumPeerId;

  @override
  void initState() {
    super.initState();
    _initForum();
  }

  @override
  void didUpdateWidget(covariant ForumTopicsPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.forumPeerId != widget.forumPeerId) {
      _searchCtrl.clear();
      _searchQuery = '';
      _searchOpen = false;
      _initForum();
    }
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    _scrollController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _initForum() {
    _loadTimer?.cancel();
    final existing = store.forumTopicsFor(forumPeerId);
    _topicsLoaded = !identical(existing, const <ForumTopicItem>[]);
    if (!_topicsLoaded) {
      _loadTimer = Timer(const Duration(seconds: 2), () {
        if (mounted && !_topicsLoaded) {
          setState(() => _topicsLoaded = true);
        }
      });
    }
    if (forumPeerId != 0 && store.chatAdmin?.peerId != forumPeerId) {
      store.loadChatAdmin(forumPeerId);
    }
  }

  bool _canManageTopics() {
    final admin = store.chatAdmin;
    if (admin == null || admin.peerId != forumPeerId) {
      return false;
    }
    return admin.canManageTopics ||
        admin.canEditInfo ||
        admin.canManageAdmins;
  }

  String _formatDate(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }
    final todayStart = DateTime(now.year, now.month, now.day);
    final dateStart = DateTime(dt.year, dt.month, dt.day);
    final daysAgo = todayStart.difference(dateStart).inDays;
    if (daysAgo > 0 && daysAgo < 7) {
      const weekdays = <String>[
        'Mon',
        'Tue',
        'Wed',
        'Thu',
        'Fri',
        'Sat',
        'Sun',
      ];
      return weekdays[dt.weekday - 1];
    }
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yy = (dt.year % 100).toString().padLeft(2, '0');
    return '$dd.$mm.$yy';
  }

  Future<void> _showForumHeaderMenu(BuildContext anchorContext) async {
    final p = store.palette;
    final cfg = store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);

    final box = anchorContext.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.of(anchorContext).context.findRenderObject() as RenderBox?;
    if (box == null || overlayBox == null) {
      return;
    }

    final topRight = box.localToGlobal(
      Offset(box.size.width, box.size.height + 4),
      ancestor: overlayBox,
    );

    final topics = store.forumTopicsFor(forumPeerId);
    final generalTopic = topics
        .cast<ForumTopicItem?>()
        .firstWhere((t) => t?.isGeneral == true, orElse: () => null);
    final canManage = _canManageTopics();

    final action = await showExteraGlassMenu<String>(
      context: anchorContext,
      anchorGlobal: topRight,
      palette: p,
      surfaceStyle: cfg.glassSurfaceStyle,
      outlineStyle: cfg.glassOutlineStyle,
      menuStyle: cfg.messageMenuStyle,
      fontFamily: fontFamily,
      width: 210,
      options: <({String value, String label, bool selected, String? icon})>[
        (
          value: 'messages',
          label: 'View as Messages',
          selected: false,
          icon: 'all_chats',
        ),
        if (canManage)
          (
            value: 'new_topic',
            label: 'New Topic',
            selected: false,
            icon: 'add',
          ),
        if (canManage && generalTopic != null)
          (
            value: 'toggle_general',
            label: generalTopic.hidden
                ? 'Show General Topic'
                : 'Hide General Topic',
            selected: false,
            icon: generalTopic.hidden ? 'eye' : 'eye_off',
          ),
      ],
    );

    if (action == null || !anchorContext.mounted) {
      return;
    }
    if (action == 'messages') {
      store.openForumAllMessages(forumPeerId);
    } else if (action == 'new_topic') {
      await _showCreateTopicDialog(anchorContext);
    } else if (action == 'toggle_general' && generalTopic != null) {
      store.editForumTopic(
        forumPeerId,
        generalTopic.rootId,
        hidden: !generalTopic.hidden,
      );
    }
  }

  Future<void> _showCreateTopicDialog(BuildContext context) async {
    final result = await showExteraDialog<({String title, int colorId, int iconEmojiId})>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _TopicEditorDialog(
        store: store,
        palette: store.palette,
        config: store.config,
      ),
    );
    if (result == null) {
      return;
    }
    store.createForumTopic(
      forumPeerId,
      result.title,
      result.colorId,
      iconEmojiId: result.iconEmojiId,
    );
  }

  Future<void> _showTopicContextMenu(
    BuildContext context,
    ForumTopicItem topic,
    Offset globalPosition,
  ) async {
    final p = store.palette;
    final cfg = store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);

    final canManage = _canManageTopics();
    const menuWidth = 206.0;
    final anchor = Offset(globalPosition.dx + menuWidth, globalPosition.dy);

    final action = await showExteraGlassMenu<String>(
      context: context,
      anchorGlobal: anchor,
      palette: p,
      surfaceStyle: cfg.glassSurfaceStyle,
      outlineStyle: cfg.glassOutlineStyle,
      menuStyle: cfg.messageMenuStyle,
      fontFamily: fontFamily,
      width: menuWidth,
      options: <({String value, String label, bool selected, String? icon})>[
        if (canManage)
          (
            value: 'edit',
            label: topic.isGeneral ? 'Edit Title' : 'Edit Topic',
            selected: false,
            icon: 'edit',
          ),
        if (canManage)
          (
            value: 'pin',
            label: topic.isPinned ? 'Unpin Topic' : 'Pin Topic',
            selected: false,
            icon: topic.isPinned ? 'unpin' : 'pin',
          ),
        (
          value: 'mute',
          label: topic.isMuted ? 'Unmute' : 'Mute',
          selected: false,
          icon: topic.isMuted ? 'unmute' : 'mute',
        ),
        (
          value: 'read',
          label: 'Mark as Read',
          selected: false,
          icon: 'check_double',
        ),
        if (canManage)
          (
            value: 'close',
            label: topic.closed ? 'Reopen Topic' : 'Close Topic',
            selected: false,
            icon: topic.closed ? 'check' : 'privacy',
          ),
        if (canManage && topic.isGeneral)
          (
            value: 'toggle_hidden',
            label: topic.hidden
                ? 'Show General Topic'
                : 'Hide General Topic',
            selected: false,
            icon: topic.hidden ? 'eye' : 'eye_off',
          ),
        if (canManage && !topic.isGeneral)
          (
            value: 'delete',
            label: 'Delete Topic',
            selected: false,
            icon: 'delete',
          ),
      ],
    );

    if (action == null || !context.mounted) {
      return;
    }

    switch (action) {
      case 'edit':
        if (topic.isGeneral) {
          final nextTitle = await showExteraTextInputDialog(
            context,
            palette: p,
            config: cfg,
            fontFamily: fontFamily,
            title: 'Edit Topic Title',
            initialValue: topic.title,
            hintText: 'Topic title',
            confirmLabel: 'Save',
          );
          if (nextTitle != null && nextTitle.trim().isNotEmpty) {
            store.editForumTopic(
              forumPeerId,
              topic.rootId,
              title: nextTitle.trim(),
            );
          }
        } else {
          final result = await showExteraDialog<
              ({String title, int colorId, int iconEmojiId})>(
            context: context,
            barrierColor: Colors.black54,
            builder: (_) => _TopicEditorDialog(
              store: store,
              palette: p,
              config: cfg,
              initialTitle: topic.title,
              initialColorId: topic.colorId,
              initialIconEmojiId: topic.iconId,
              isEdit: true,
            ),
          );
          if (result != null) {
            store.bridge.editForumTopic(
              forumPeerId,
              topic.rootId,
              <String, dynamic>{
                'title': result.title,
                'iconEmojiId': '${result.iconEmojiId}',
              },
            );
          }
        }
        break;
      case 'toggle_hidden':
        if (topic.isGeneral) {
          store.editForumTopic(
            forumPeerId,
            topic.rootId,
            hidden: !topic.hidden,
          );
        }
        break;
      case 'pin':
        store.pinForumTopic(forumPeerId, topic.rootId, !topic.isPinned);
        break;
      case 'mute':
        store.setForumTopicMuted(forumPeerId, topic.rootId, !topic.isMuted);
        store.showToast(topic.isMuted ? 'Topic unmuted' : 'Topic muted');
        break;
      case 'read':
        store.markForumTopicRead(forumPeerId, topic.rootId);
        break;
      case 'close':
        store.editForumTopic(
          forumPeerId,
          topic.rootId,
          closed: !topic.closed,
        );
        break;
      case 'delete':
        if (topic.isGeneral) {
          return;
        }
        final displayName = topic.title.isEmpty ? 'this topic' : '"${topic.title}"';
        final confirmed = await showExteraConfirmDialog(
          context,
          palette: p,
          config: cfg,
          fontFamily: fontFamily,
          title: 'Delete Topic',
          message:
              'Delete $displayName and all of its messages? This cannot be undone.',
          confirmLabel: 'Delete',
          destructive: true,
        );
        if (confirmed) {
          store.deleteForumTopic(forumPeerId, topic.rootId);
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = store.palette;
    final config = store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final topics = store.forumTopicsFor(forumPeerId);
    final isLoaded =
        _topicsLoaded || !identical(topics, const <ForumTopicItem>[]);
    final visibleTopics = topics.where((t) => !t.hidden).toList(growable: false);
    final baseTopics = visibleTopics.isNotEmpty ? visibleTopics : topics;
    final query = _searchQuery.trim().toLowerCase();
    final displayTopics = query.isEmpty
        ? baseTopics
        : baseTopics.where((t) {
            final name = (t.title.isEmpty ? 'general' : t.title).toLowerCase();
            return name.contains(query) ||
                t.lastPreview.toLowerCase().contains(query) ||
                t.lastSenderName.toLowerCase().contains(query) ||
                t.lastFromName.toLowerCase().contains(query);
          }).toList(growable: false);
    final membersCount = store.activeForumMembersCount;
    final subtitleText = membersCount > 0
        ? '${formatGroupedInt(membersCount)} ${membersCount == 1 ? 'member' : 'members'}'
        : '${formatGroupedInt(baseTopics.length)} ${baseTopics.length == 1 ? 'topic' : 'topics'}';
    final dialog = store.dialogs
        .cast<DialogItem?>()
        .firstWhere((d) => d?.peerId == forumPeerId, orElse: () => null);
    final title = dialog?.title ??
        (store.peerInfo?.peerId == forumPeerId
            ? store.peerInfo!.title
            : 'Forum');

    Widget _slideFadeTransition(Widget child, Animation<double> animation) {
      return AnimatedBuilder(
        animation: animation,
        builder: (context, child) {
          final t = animation.value;
          return Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset((1.0 - t) * 10.0, 0),
              child: child,
            ),
          );
        },
        child: child,
      );
    }

    final switchDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 240),
    );
    final reverseSwitchDuration = ExteraMotion.duration(
      context,
      ExteraSprings.dismissDuration,
    );

    return ClipRect(
      child: AnimatedSwitcher(
        duration: switchDuration,
        reverseDuration: reverseSwitchDuration,
        switchInCurve: ExteraSprings.smooth,
        switchOutCurve: Curves.easeOutCubic,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          fit: StackFit.expand,
          children: <Widget>[
            for (final prev in previousChildren) IgnorePointer(child: prev),
            if (currentChild != null) currentChild,
          ],
        ),
        transitionBuilder: _slideFadeTransition,
        child: ColoredBox(
          key: ValueKey<int>(forumPeerId),
          color: p.windowBg,
          child: Column(
            children: <Widget>[
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: p.windowBg,
              border: Border(
                bottom: BorderSide(
                  color: p.divider.withValues(alpha: p.isDark ? 0.32 : 0.65),
                  width: 0.75,
                ),
              ),
            ),
            child: Row(
              children: <Widget>[
                _TopicHeaderButton(
                  icon: 'back',
                  palette: p,
                  onTap: store.closeForumPane,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: forumPeerId != 0
                          ? () => showPeerProfileModal(
                                context,
                                store,
                                peerId: forumPeerId,
                              )
                          : null,
                      child: Row(
                        children: <Widget>[
                          if (dialog != null) ...<Widget>[
                            PeerAvatar(
                              size: 30,
                              colorIndex: dialog.colorIndex,
                              initials: dialog.initials,
                              avatarCorners: config.avatarCorners,
                              store: store,
                              peerId: dialog.peerId,
                              hasAvatar: dialog.hasAvatar,
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text.rich(
                                  TextSpan(
                                    children: buildAppleEmojiSpans(
                                      title,
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w500,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  subtitleText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 11.5,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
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
                _TopicHeaderButton(
                  icon: _searchOpen ? 'close' : 'search',
                  palette: p,
                  tooltip: _searchOpen ? 'Close search' : 'Search topics',
                  onTap: () {
                    setState(() {
                      _searchOpen = !_searchOpen;
                      if (!_searchOpen) {
                        _searchCtrl.clear();
                        _searchQuery = '';
                      }
                    });
                  },
                ),
                Builder(
                  builder: (btnCtx) => _TopicHeaderButton(
                    icon: 'more',
                    palette: p,
                    tooltip: 'Forum options',
                    onTap: () => _showForumHeaderMenu(btnCtx),
                  ),
                ),
              ],
            ),
          ),
          if (_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: ExteraSearchBar(
                controller: _searchCtrl,
                palette: p,
                fontFamily: fontFamily,
                hintText: 'Search topics',
                autofocus: true,
                onChanged: (v) => setState(() => _searchQuery = v),
                onClear: () => setState(() {
                  _searchCtrl.clear();
                  _searchQuery = '';
                }),
              ),
            ),
          Expanded(
            child: ClipRect(
              child: AnimatedSwitcher(
                duration: switchDuration,
                reverseDuration: reverseSwitchDuration,
                switchInCurve: ExteraSprings.smooth,
                switchOutCurve: Curves.easeOutCubic,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    for (final prev in previousChildren)
                      IgnorePointer(child: prev),
                    if (currentChild != null) currentChild,
                  ],
                ),
                transitionBuilder: _slideFadeTransition,
                child: displayTopics.isEmpty
                    ? Center(
                        key: ValueKey<String>(
                          'topics_empty_${forumPeerId}_${isLoaded}_${query.isNotEmpty}',
                        ),
                      child: !isLoaded
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                ExteraM3Loader(
                                  color: p.accent,
                                  size: 24,
                                  enabled: config.newLoadingStyle,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Loading topics…',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 13.0,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              query.isNotEmpty
                                  ? 'No matching topics'
                                  : 'No topics',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                              ),
                            ),
                    )
                  : SmoothWheelScroll(
                      key: ValueKey<String>('topics_list_$forumPeerId'),
                      controller: _scrollController,
                      child: ListView.builder(
                        controller: _scrollController,
                        itemCount: displayTopics.length,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemBuilder: (context, idx) {
                        final topic = displayTopics[idx];
                        final rawSenderName = topic.lastSenderName.isNotEmpty
                            ? topic.lastSenderName
                            : topic.lastFromName;
                        final senderPrefix = topic.lastMsgSenderIsSelf
                            ? 'You: '
                            : (rawSenderName.isNotEmpty
                                ? '$rawSenderName: '
                                : '');
                        final resolvedSenderId = topic.lastSenderId != 0
                            ? topic.lastSenderId
                            : (topic.lastMsgSenderIsSelf
                                ? store.session.selfId
                                : 0);
                        return _TopicRow(
                          key: ValueKey<int>(topic.rootId),
                          forumPeerId: forumPeerId,
                          palette: p,
                          config: config,
                          fontFamily: fontFamily,
                          title: topic.title.isEmpty ? 'General' : topic.title,
                          senderPrefix: senderPrefix,
                          senderId: resolvedSenderId,
                          senderName: topic.lastMsgSenderIsSelf
                              ? (store.session.selfName.isNotEmpty
                                  ? store.session.selfName
                                  : 'You')
                              : rawSenderName,
                          preview: topic.lastPreview,
                          lastMessageEntities: topic.lastMessageEntities,
                          lastMediaKind: topic.lastMediaKind,
                          lastMediaDocId: topic.lastMediaDocId,
                          lastMediaMsgId: topic.lastMediaMsgId,
                          timeText: _formatDate(topic.lastDate),
                          color: topic.isGeneral
                              ? p.textSecondary
                              : _topicColorFor(topic.colorId),
                          colorId: topic.colorId,
                          isGeneral: topic.isGeneral,
                          iconDocId: topic.iconId,
                          store: store,
                          selected: store.activePeerId == forumPeerId &&
                              store.activeTopicRootId == topic.rootId,
                          isMuted: topic.isMuted,
                          isPinned: topic.isPinned,
                          closed: topic.closed,
                          lastMsgOut: topic.lastMsgOut,
                          lastMsgRead: topic.lastMsgRead,
                          unreadMentions: topic.unreadMentions,
                          unreadCount: topic.unreadCount,
                          onTap: () => store.openForumTopic(forumPeerId, topic),
                          onContextMenu: (pos) =>
                              _showTopicContextMenu(context, topic, pos),
                        );
                      },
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

class _TopicHeaderButton extends StatefulWidget {
  const _TopicHeaderButton({
    required this.icon,
    required this.palette,
    required this.onTap,
    this.tooltip,
  });

  final String icon;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  State<_TopicHeaderButton> createState() => _TopicHeaderButtonState();
}

class _TopicHeaderButtonState extends State<_TopicHeaderButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final btn = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.92,
        onTap: widget.onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _hovered ? widget.palette.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(17),
          ),
          alignment: Alignment.center,
          child: SolarIcon(
            widget.icon,
            size: 19,
            color: widget.palette.textPrimary,
          ),
        ),
      ),
    );
    return widget.tooltip != null ? Tooltip(message: widget.tooltip!, child: btn) : btn;
  }
}

class _TopicRow extends StatefulWidget {
  const _TopicRow({
    super.key,
    required this.forumPeerId,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.title,
    required this.senderPrefix,
    this.senderId = 0,
    this.senderName = '',
    required this.preview,
    this.lastMessageEntities = const <MessageEntity>[],
    this.lastMediaKind = '',
    this.lastMediaDocId = 0,
    this.lastMediaMsgId = 0,
    required this.timeText,
    required this.color,
    this.colorId = 0,
    required this.isGeneral,
    this.iconDocId = 0,
    required this.store,
    required this.selected,
    required this.isMuted,
    required this.isPinned,
    required this.closed,
    required this.lastMsgOut,
    required this.lastMsgRead,
    required this.unreadMentions,
    required this.unreadCount,
    required this.onTap,
    this.onContextMenu,
  });

  final int forumPeerId;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String title;
  final String senderPrefix;
  final int senderId;
  final String senderName;
  final String preview;
  final List<MessageEntity> lastMessageEntities;
  final String lastMediaKind;
  final int lastMediaDocId;
  final int lastMediaMsgId;
  final String timeText;
  final Color color;
  final int colorId;
  final bool isGeneral;
  final int iconDocId;
  final ChatStore store;
  final bool selected;
  final bool isMuted;
  final bool isPinned;
  final bool closed;
  final bool lastMsgOut;
  final bool lastMsgRead;
  final int unreadMentions;
  final int unreadCount;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onContextMenu;

  @override
  State<_TopicRow> createState() => _TopicRowState();
}

class _TopicRowState extends State<_TopicRow> {
  bool _hovered = false;

  String _firstLetter(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      return '#';
    }
    return trimmed.characters.first.toUpperCase();
  }

  String _formatUnread(int count, bool disableRounding) {
    if (!disableRounding && count > 9999) {
      if (count >= 1000000) {
        final m = (count / 1000000.0).toStringAsFixed(1);
        return '${m.endsWith('.0') ? m.substring(0, m.length - 2) : m}M';
      }
      final k = (count / 1000.0).toStringAsFixed(1);
      return '${k.endsWith('.0') ? k.substring(0, k.length - 2) : k}K';
    }
    return '$count';
  }

  Widget _buildTopicIcon(bool solidSelected) {
    return ForumTopicIcon(
      store: widget.store,
      title: widget.title,
      colorId: widget.colorId,
      iconId: widget.iconDocId,
      isGeneral: widget.isGeneral,
      size: 22.0,
      animate: widget.store.coreSettings
          .isAnimationEnabled(PowerSavingBits.emojiChat),
      colorOverride: solidSelected
          ? Colors.white
          : (widget.isGeneral ? widget.palette.textSecondary : widget.color),
      fontFamily: widget.fontFamily,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final solidSelected =
        widget.selected && widget.config.selectedRowStyle == SelectedRowStyle.telegramSolid;
    final bg = solidSelected
        ? p.selectedRowSolid
        : (widget.selected
            ? p.selectedRowSoft
            : (_hovered ? p.hoverRow : Colors.transparent));
    final titleColor = solidSelected ? Colors.white : p.textPrimary;
    final subColor = solidSelected ? Colors.white70 : p.textSecondary;
    final accentPrefixColor = solidSelected ? Colors.white : p.accent;
    final checkColor = solidSelected
        ? Colors.white
        : (widget.lastMsgRead ? p.accent : p.iconSecondary);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.985,
        onTap: widget.onTap,
        onSecondaryTapUp: widget.onContextMenu != null
            ? (details) => widget.onContextMenu!(details.globalPosition)
            : null,
        child: Container(
          height: 58,
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 30,
                height: 30,
                child: Center(child: _buildTopicIcon(solidSelected)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                widget.title,
                                style: TextStyle(
                                  color: titleColor,
                                  fontSize: 13.8,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.lastMsgOut) ...<Widget>[
                          const SizedBox(width: 6),
                          SolarIcon(
                            widget.lastMsgRead ? 'check_double' : 'check_single',
                            size: 13.5,
                            color: checkColor,
                          ),
                        ],
                        if (widget.closed) ...<Widget>[
                          const SizedBox(width: 5),
                          SolarIcon(
                            'privacy',
                            size: 12.5,
                            color: subColor,
                          ),
                        ],
                        if (widget.timeText.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 4),
                          Text(
                            widget.timeText,
                            style: TextStyle(
                              color: subColor,
                              fontSize: 11.2,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: <Widget>[
                        if (widget.config.senderMiniAvatars &&
                            widget.senderPrefix.isNotEmpty &&
                            widget.senderId != 0) ...<Widget>[
                          PeerAvatar(
                            size: 16,
                            colorIndex: widget.senderId.abs() % 7,
                            initials: _firstLetter(widget.senderName),
                            store: widget.store,
                            peerId: widget.senderId,
                            hasAvatar: true,
                            avatarCorners: widget.config.avatarCorners,
                          ),
                          const SizedBox(width: 4),
                        ],
                        if (widget.lastMediaKind.isNotEmpty) ...<Widget>[
                          DialogMediaMiniThumb(
                            store: widget.store,
                            palette: p,
                            peerId: widget.forumPeerId,
                            mediaKind: widget.lastMediaKind,
                            docId: widget.lastMediaDocId,
                            msgId: widget.lastMediaMsgId,
                            size: 16,
                            radius: 4,
                            iconColor: subColor,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: <InlineSpan>[
                                if (widget.senderPrefix.isNotEmpty)
                                  ...buildAppleEmojiSpans(
                                    widget.senderPrefix,
                                    style: TextStyle(
                                      color: accentPrefixColor,
                                      fontSize: 12.6,
                                      fontFamily: widget.fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ...buildRichPreviewSpans(
                                  store: widget.store,
                                  text: widget.preview,
                                  entities: widget.lastMessageEntities,
                                  animate: widget.store.coreSettings
                                      .isAnimationEnabled(
                                          PowerSavingBits.emojiChat),
                                  style: TextStyle(
                                    color: subColor,
                                    fontSize: 12.6,
                                    height: 1.2,
                                    fontFamily: widget.fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.isPinned && widget.unreadCount <= 0)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: SolarIcon(
                              'list_pin',
                              size: 13,
                              color: subColor,
                            ),
                          ),
                        if (widget.unreadMentions > 0)
                          ExteraBouncePop(
                            triggerKey: widget.unreadMentions,
                            child: Container(
                              margin: const EdgeInsets.only(left: 6),
                              width: 19,
                              height: 19,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: solidSelected ? Colors.white : p.accent,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '@',
                                textHeightBehavior: const TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                ),
                                style: TextStyle(
                                  color: solidSelected ? p.accent : Colors.white,
                                  fontSize: 11.0,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                          ),
                        if (widget.unreadCount > 0)
                          ExteraBouncePop(
                            triggerKey: widget.unreadCount,
                            child: Container(
                              margin: const EdgeInsets.only(left: 6),
                              height: 19,
                              constraints: const BoxConstraints(minWidth: 19),
                              padding: const EdgeInsets.symmetric(horizontal: 5.5),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: solidSelected
                                    ? (widget.isMuted
                                        ? Colors.white.withValues(alpha: 0.34)
                                        : Colors.white)
                                    : (widget.isMuted
                                        ? p.mutedBadge
                                        : p.unreadBadge),
                                borderRadius: BorderRadius.circular(9.5),
                              ),
                              child: Text(
                                _formatUnread(
                                  widget.unreadCount,
                                  widget.config.disableNumberRounding,
                                ),
                                style: TextStyle(
                                  color: solidSelected
                                      ? (widget.isMuted
                                          ? Colors.white
                                          : p.accent)
                                      : Colors.white,
                                  fontSize: 11.0,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_hovered && widget.onContextMenu != null) ...<Widget>[
                const SizedBox(width: 4),
                _TopicMoreButton(
                  color: subColor,
                  hoverBg: solidSelected
                      ? Colors.white.withValues(alpha: 0.16)
                      : p.hoverRow,
                  onOpenMenu: widget.onContextMenu!,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TopicSpeechBubblePainter extends CustomPainter {
  const _TopicSpeechBubblePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bodyRect = Rect.fromLTWH(1.0, 1.5, w - 2.0, h - 5.5);
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.34)),
      )
      ..moveTo(w * 0.18, h - 5.0)
      ..lineTo(w * 0.10, h - 0.8)
      ..lineTo(w * 0.38, h - 4.0)
      ..close();

    final topColor = Color.lerp(color, Colors.white, 0.08) ?? color;
    final bottomColor = Color.lerp(color, Colors.black, 0.12) ?? color;
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[topColor, bottomColor],
      ).createShader(Rect.fromLTWH(0, 0, w, h))
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _TopicSpeechBubblePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _TopicMoreButton extends StatefulWidget {
  const _TopicMoreButton({
    required this.color,
    required this.hoverBg,
    required this.onOpenMenu,
  });

  final Color color;
  final Color hoverBg;
  final ValueChanged<Offset> onOpenMenu;

  @override
  State<_TopicMoreButton> createState() => _TopicMoreButtonState();
}

class _TopicMoreButtonState extends State<_TopicMoreButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Topic options',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) => widget.onOpenMenu(details.globalPosition),
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: _hovered ? widget.hoverBg : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: SolarIcon('more', size: 15, color: widget.color),
          ),
        ),
      ),
    );
  }
}

class _TopicEditorDialog extends StatefulWidget {
  const _TopicEditorDialog({
    required this.store,
    required this.palette,
    required this.config,
    this.initialTitle = '',
    this.initialColorId = 0x6FB9F0,
    this.initialIconEmojiId = 0,
    this.isEdit = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String initialTitle;
  final int initialColorId;
  final int initialIconEmojiId;
  final bool isEdit;

  @override
  State<_TopicEditorDialog> createState() => _TopicEditorDialogState();
}

class _TopicEditorDialogState extends State<_TopicEditorDialog> {
  late final TextEditingController _titleCtrl;
  late int _selectedColorId;
  late int _selectedIconEmojiId;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.initialTitle);
    _selectedColorId = _kTopicColorIds.contains(widget.initialColorId)
        ? widget.initialColorId
        : _kTopicColorIds.first;
    _selectedIconEmojiId = widget.initialIconEmojiId;
    widget.store.addListener(_onStoreChanged);
    if (widget.store.forumDefaultIcons.isEmpty) {
      widget.store.loadForumDefaultIcons();
    }
  }

  void _onStoreChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _titleCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _titleCtrl.text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    Navigator.of(context).pop((
      title: trimmed,
      colorId: _selectedColorId,
      iconEmojiId: _selectedIconEmojiId,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final canSubmit = _titleCtrl.text.trim().isNotEmpty;
    final defaultIcons = widget.store.forumDefaultIcons
        .where((id) => id != 0)
        .toList(growable: false);
    final animateEmoji = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);

    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: widget.isEdit ? 'Edit Topic' : 'New Topic',
      fontFamily: fontFamily,
      width: 430,
      maxHeight: 520,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _titleCtrl,
              palette: p,
              fontFamily: fontFamily,
              labelText: 'Topic Name',
              hintText: 'Enter topic title',
              autofocus: true,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
            if (!widget.isEdit) ...<Widget>[
              const SizedBox(height: 14),
              Text(
                'Icon Color',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: _kTopicColorIds.map((colorId) {
                  final color = _topicColorFor(colorId);
                  final selected = _selectedColorId == colorId;
                  return MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedColorId = colorId),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        width: 36,
                        height: 36,
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? p.accent : Colors.transparent,
                            width: 2.0,
                          ),
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                          child: selected
                              ? const Center(
                                  child: SolarIcon(
                                    'check',
                                    size: 16,
                                    color: Color(0xFF0E1621),
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                  );
                }).toList(growable: false),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              'Topic Icon',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 168),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: p.settingsCard,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: defaultIcons.isEmpty
                    ? Row(
                        children: <Widget>[
                          _TopicIconOptionTile(
                            palette: p,
                            selected: _selectedIconEmojiId == 0,
                            onTap: () =>
                                setState(() => _selectedIconEmojiId = 0),
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CustomPaint(
                                painter: _TopicSpeechBubblePainter(
                                  color: _topicColorFor(_selectedColorId),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Loading topic icons…',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.4,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        ],
                      )
                    : SingleChildScrollView(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            _TopicIconOptionTile(
                              palette: p,
                              selected: _selectedIconEmojiId == 0,
                              onTap: () =>
                                  setState(() => _selectedIconEmojiId = 0),
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CustomPaint(
                                  painter: _TopicSpeechBubblePainter(
                                    color: _topicColorFor(_selectedColorId),
                                  ),
                                ),
                              ),
                            ),
                            for (final docId in defaultIcons)
                              _TopicIconOptionTile(
                                palette: p,
                                selected: _selectedIconEmojiId == docId,
                                onTap: () => setState(
                                    () => _selectedIconEmojiId = docId),
                                child: AnimatedCustomEmoji(
                                  store: widget.store,
                                  docId: docId,
                                  size: 24,
                                  animate: animateEmoji,
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: widget.isEdit ? 'Save' : 'Create',
                    onTap: canSubmit ? _submit : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TopicIconOptionTile extends StatefulWidget {
  const _TopicIconOptionTile({
    required this.palette,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final ExteraPalette palette;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_TopicIconOptionTile> createState() => _TopicIconOptionTileState();
}

class _TopicIconOptionTileState extends State<_TopicIconOptionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: widget.selected
                ? p.accentSoft
                : (_hovered ? p.hoverRow : Colors.transparent),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: widget.selected ? p.accent : Colors.transparent,
              width: 1.6,
            ),
          ),
          alignment: Alignment.center,
          child: widget.child,
        ),
      ),
    );
  }
}
