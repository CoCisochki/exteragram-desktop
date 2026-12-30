import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'forum_topics_pane.dart';
import 'media_viewer_dialog.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart';
import 'settings/settings_routes.dart';
import 'smooth_scroll.dart';
import 'solar_icon.dart';

Future<void> showTopicInfoModal(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required int topicRootId,
}) {
  if (peerId == 0 || topicRootId <= 0) {
    return Future<void>.value();
  }
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => _TopicInfoModal(
      parentContext: context,
      dialogContext: dialogCtx,
      store: store,
      peerId: peerId,
      topicRootId: topicRootId,
    ),
  );
}

typedef _MediaCategorySpec = ({
  String kind,
  String title,
  String icon,
  String singular,
  String plural,
  bool placeholderWhenUnknown,
});

const List<_MediaCategorySpec> _kMediaCategories = <_MediaCategorySpec>[
  (
    kind: 'photos',
    title: 'Photos',
    icon: 'photo',
    singular: 'photo',
    plural: 'photos',
    placeholderWhenUnknown: true,
  ),
  (
    kind: 'videos',
    title: 'Videos',
    icon: 'video',
    singular: 'video',
    plural: 'videos',
    placeholderWhenUnknown: false,
  ),
  (
    kind: 'files',
    title: 'Files',
    icon: 'file',
    singular: 'file',
    plural: 'files',
    placeholderWhenUnknown: true,
  ),
  (
    kind: 'links',
    title: 'Links',
    icon: 'link',
    singular: 'link',
    plural: 'links',
    placeholderWhenUnknown: true,
  ),
  (
    kind: 'gifs',
    title: 'GIFs',
    icon: 'gif',
    singular: 'GIF',
    plural: 'GIFs',
    placeholderWhenUnknown: false,
  ),
  (
    kind: 'music',
    title: 'Music',
    icon: 'settings_sounds',
    singular: 'music track',
    plural: 'music',
    placeholderWhenUnknown: false,
  ),
  (
    kind: 'voice',
    title: 'Voice',
    icon: 'voice',
    singular: 'voice message',
    plural: 'voice messages',
    placeholderWhenUnknown: false,
  ),
];

class _TopicSnapshot {
  const _TopicSnapshot({
    required this.hasTopicInfo,
    required this.title,
    required this.colorId,
    required this.iconId,
    required this.isGeneral,
    required this.messagesCount,
    required this.unreadCount,
    required this.isMuted,
    required this.isClosed,
    required this.isPinned,
    required this.isHidden,
    required this.topicLink,
    required this.creatorId,
    required this.creatorName,
    required this.creationDate,
    required this.canEdit,
    required this.canTogglePinned,
    required this.canToggleClosed,
    required this.canDelete,
    required this.groupTitle,
    required this.groupColorIndex,
    required this.groupInitials,
    required this.groupHasAvatar,
    required this.topicInfo,
  });

  final bool hasTopicInfo;
  final String title;
  final int colorId;
  final int iconId;
  final bool isGeneral;
  final int messagesCount;
  final int unreadCount;
  final bool isMuted;
  final bool isClosed;
  final bool isPinned;
  final bool isHidden;
  final String topicLink;
  final int creatorId;
  final String creatorName;
  final int creationDate;
  final bool canEdit;
  final bool canTogglePinned;
  final bool canToggleClosed;
  final bool canDelete;
  final String groupTitle;
  final int groupColorIndex;
  final String groupInitials;
  final bool groupHasAvatar;
  final PeerInfo? topicInfo;
}

class _TopicInfoModal extends StatefulWidget {
  const _TopicInfoModal({
    required this.parentContext,
    required this.dialogContext,
    required this.store,
    required this.peerId,
    required this.topicRootId,
  });

  final BuildContext parentContext;
  final BuildContext dialogContext;
  final ChatStore store;
  final int peerId;
  final int topicRootId;

  @override
  State<_TopicInfoModal> createState() => _TopicInfoModalState();
}

class _TopicInfoModalState extends State<_TopicInfoModal> {
  final ScrollController _mainScrollCtrl = ScrollController();
  final ScrollController _mediaScrollCtrl = ScrollController();
  final GlobalKey _moreBtnKey = GlobalKey();
  final Set<String> _prefetchedKinds = <String>{};
  final Set<String> _loadingMediaKinds = <String>{};

  String? _activeMediaKind;
  bool? _mutedOverride;
  bool? _pinnedOverride;
  bool? _closedOverride;
  String? _copiedField;
  Timer? _copyTimer;
  Timer? _mediaLoadTimer;
  StreamSubscription<dynamic>? _bridgeSub;

  ChatStore get store => widget.store;
  int get peerId => widget.peerId;
  int get topicRootId => widget.topicRootId;

  @override
  void initState() {
    super.initState();
    _bridgeSub = store.bridge.jsonStream.listen((event) {
      if (!mounted) {
        return;
      }
      if (event.kind == 'forum_topics') {
        if (parseUint64Id(event.payload['peerId']) == peerId &&
            (_mutedOverride != null ||
                _closedOverride != null ||
                _pinnedOverride != null)) {
          setState(() {
            _mutedOverride = null;
            _closedOverride = null;
            _pinnedOverride = null;
          });
        }
      } else if (event.kind == 'topic_info') {
        final evPeerId = parseUint64Id(event.payload['peerId']);
        final evRootId = parseUint64Id(event.payload['topicRootId']);
        if (evPeerId == peerId &&
            evRootId == topicRootId &&
            (_mutedOverride != null || _closedOverride != null)) {
          setState(() {
            _mutedOverride = null;
            _closedOverride = null;
          });
        }
      } else if (event.kind == 'wave4_action_result' &&
          !(event.payload['ok'] as bool? ?? false)) {
        final action = event.payload['action'] as String? ?? '';
        if (action == 'edit_topic' && _closedOverride != null) {
          setState(() => _closedOverride = null);
        } else if (action == 'pin_topic' && _pinnedOverride != null) {
          setState(() => _pinnedOverride = null);
        } else if (action == 'topic_mute' && _mutedOverride != null) {
          setState(() => _mutedOverride = null);
        }
      }
    });
    store.loadTopicInfo(peerId, topicRootId);
    if (store.chatAdmin?.peerId != peerId) {
      store.loadChatAdmin(peerId);
    }
  }

  @override
  void dispose() {
    _bridgeSub?.cancel();
    _copyTimer?.cancel();
    _mediaLoadTimer?.cancel();
    _mainScrollCtrl.dispose();
    _mediaScrollCtrl.dispose();
    super.dispose();
  }

  void _copyValue(String text, String fieldKey, String toast) {
    Clipboard.setData(ClipboardData(text: text));
    store.showToast(toast);
    _copyTimer?.cancel();
    setState(() => _copiedField = fieldKey);
    _copyTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() => _copiedField = null);
      }
    });
  }

  void _openParentGroupProfile() {
    Navigator.of(widget.dialogContext).pop();
    if (widget.parentContext.mounted) {
      showPeerProfileModal(widget.parentContext, store, peerId: peerId);
    }
  }

  void _openCreatorProfile(int creatorId) {
    if (creatorId == 0) {
      return;
    }
    Navigator.of(widget.dialogContext).pop();
    if (widget.parentContext.mounted) {
      showPeerProfileModal(widget.parentContext, store, peerId: creatorId);
    }
  }

  void _jumpToTopic({int? msgId}) {
    Navigator.of(widget.dialogContext).pop();
    store.openForumTopic(peerId, topicRootId);
    if (msgId != null && msgId > 0) {
      store.jumpToMessage(peerId, msgId);
    }
  }

  void _openMediaCategory(String kind) {
    _mediaLoadTimer?.cancel();
    setState(() {
      _activeMediaKind = kind;
      _loadingMediaKinds.add(kind);
    });
    store.loadTopicSharedMedia(peerId, topicRootId, kind);
    _mediaLoadTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() => _loadingMediaKinds.remove(kind));
      }
    });
    if (_mediaScrollCtrl.hasClients) {
      _mediaScrollCtrl.jumpTo(0);
    }
  }

  bool _adminCanManageTopics() {
    final admin = store.chatAdmin;
    if (admin == null || admin.peerId != peerId) {
      return false;
    }
    return admin.canManageTopics ||
        admin.canEditInfo ||
        admin.canManageAdmins;
  }

  _TopicSnapshot _resolveSnapshot() {
    final rawTopicInfo = store.topicInfo;
    final hasTopicInfo = rawTopicInfo != null &&
        rawTopicInfo.peerId == peerId &&
        rawTopicInfo.topicRootId == topicRootId;
    final ti = hasTopicInfo ? rawTopicInfo : null;

    final peerInfo = store.profileFor(peerId) ??
        (store.peerInfo?.peerId == peerId ? store.peerInfo : null);

    ForumTopicItem? listTopic;
    for (final t in store.forumTopicsFor(peerId)) {
      if (t.rootId == topicRootId) {
        listTopic = t;
        break;
      }
    }

    DialogItem? dialog;
    for (final d in store.dialogs) {
      if (d.peerId == peerId) {
        dialog = d;
        break;
      }
    }

    final isActive =
        store.activePeerId == peerId && store.activeTopicRootId == topicRootId;
    final isGeneral =
        ti?.topicIsGeneral ?? listTopic?.isGeneral ?? (topicRootId == 1);

    var title = ti?.topicTitle.trim() ?? '';
    if (title.isEmpty) {
      title = listTopic?.title.trim() ?? '';
    }
    if (title.isEmpty && isActive) {
      title = store.activeTopicTitle.trim();
    }
    if (title.isEmpty) {
      title = isGeneral ? 'General' : 'Topic';
    }

    final colorId = (ti != null && ti.topicColorId != 0)
        ? ti.topicColorId
        : (listTopic != null && listTopic.colorId != 0
            ? listTopic.colorId
            : (isActive ? store.activeTopicColorId : 0));

    final iconId = (ti != null && ti.topicIconId != 0)
        ? ti.topicIconId
        : (listTopic?.iconId ?? 0);

    final messagesCount = ti?.topicMessagesCount ?? -1;
    final unreadCount = ti?.topicUnreadCount ?? listTopic?.unreadCount ?? 0;

    final serverMuted = ti?.topicIsMuted ?? listTopic?.isMuted ?? false;
    final isMuted = _mutedOverride ?? serverMuted;
    final serverClosed = ti?.topicClosed ?? listTopic?.closed ?? false;
    final isClosed = _closedOverride ?? serverClosed;
    final isPinned = _pinnedOverride ?? listTopic?.isPinned ?? false;
    final isHidden = ti?.topicHidden ?? listTopic?.hidden ?? false;

    final groupTitle = (ti != null && ti.title.trim().isNotEmpty)
        ? ti.title.trim()
        : (peerInfo != null && peerInfo.title.trim().isNotEmpty
            ? peerInfo.title.trim()
            : (dialog != null && dialog.title.trim().isNotEmpty
                ? dialog.title.trim()
                : 'Group'));

    var topicLink = ti?.topicLink.trim() ?? '';
    if (topicLink.isEmpty) {
      final uname = (ti?.username.trim().isNotEmpty == true
              ? ti!.username.trim()
              : (peerInfo?.username.trim() ?? ''))
          .replaceFirst(RegExp(r'^@+'), '');
      if (uname.isNotEmpty) {
        topicLink = 'https://t.me/$uname/$topicRootId';
      }
    }

    final fallbackManage = _adminCanManageTopics();
    final canEdit = ti?.topicCanEdit ?? fallbackManage;
    final canTogglePinned = ti?.topicCanTogglePinned ?? fallbackManage;
    final canToggleClosed = ti?.topicCanToggleClosed ?? fallbackManage;
    final canDelete = (ti?.topicCanDelete ?? fallbackManage) && !isGeneral;

    return _TopicSnapshot(
      hasTopicInfo: hasTopicInfo,
      title: title,
      colorId: colorId,
      iconId: iconId,
      isGeneral: isGeneral,
      messagesCount: messagesCount,
      unreadCount: unreadCount,
      isMuted: isMuted,
      isClosed: isClosed,
      isPinned: isPinned,
      isHidden: isHidden,
      topicLink: topicLink,
      creatorId: ti?.topicCreatorId ?? 0,
      creatorName: ti?.topicCreatorName.trim() ?? '',
      creationDate: ti?.topicCreationDate ?? 0,
      canEdit: canEdit,
      canTogglePinned: canTogglePinned,
      canToggleClosed: canToggleClosed,
      canDelete: canDelete,
      groupTitle: groupTitle,
      groupColorIndex:
          ti?.colorIndex ?? peerInfo?.colorIndex ?? dialog?.colorIndex ?? 0,
      groupInitials: ti?.initials ??
          peerInfo?.initials ??
          dialog?.initials ??
          (groupTitle.isNotEmpty
              ? groupTitle.characters.first.toUpperCase()
              : 'G'),
      groupHasAvatar:
          ti?.hasAvatar ?? peerInfo?.hasAvatar ?? dialog?.hasAvatar ?? false,
      topicInfo: ti,
    );
  }

  int _resolveMediaCount(_TopicSnapshot snap, String kind) {
    final direct = store.topicSharedMediaCountFor(peerId, topicRootId, kind);
    if (direct >= 0) {
      return direct;
    }
    final ti = snap.topicInfo;
    if (ti == null) {
      return -1;
    }
    return switch (kind) {
      'files' => ti.sharedFilesCount,
      'links' => ti.sharedLinksCount,
      'gifs' => ti.sharedGifsCount,
      'music' => ti.sharedMusicCount,
      'voice' => ti.sharedVoiceCount,
      'photos' || 'videos' => ti.sharedMediaCount == 0 ? 0 : -1,
      _ => -1,
    };
  }

  void _maybePrefetchPhotoVideoCounts(_TopicSnapshot snap) {
    final ti = snap.topicInfo;
    if (ti == null || ti.sharedMediaCount <= 0) {
      return;
    }
    for (final kind in const <String>['photos', 'videos']) {
      if (store.topicSharedMediaCountFor(peerId, topicRootId, kind) < 0 &&
          _prefetchedKinds.add(kind)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            store.loadTopicSharedMedia(peerId, topicRootId, kind);
          }
        });
      }
    }
  }

  Future<void> _showMoreMenu(_TopicSnapshot snap) async {
    final p = store.palette;
    final cfg = store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final box = _moreBtnKey.currentContext?.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.of(widget.dialogContext).context.findRenderObject() as RenderBox?;
    final anchor = (box != null && overlayBox != null)
        ? box.localToGlobal(
            Offset(box.size.width, box.size.height),
            ancestor: overlayBox,
          )
        : Offset(MediaQuery.sizeOf(widget.dialogContext).width * 0.5 + 160, 260);

    final isActive =
        store.activePeerId == peerId && store.activeTopicRootId == topicRootId;

    final action = await showExteraGlassMenu<String>(
      context: widget.dialogContext,
      anchorGlobal: anchor,
      palette: p,
      surfaceStyle: cfg.glassSurfaceStyle,
      outlineStyle: cfg.glassOutlineStyle,
      menuStyle: cfg.messageMenuStyle,
      fontFamily: fontFamily,
      width: 204.0,
      options: <({String value, String label, bool selected, String? icon})>[
        if (!isActive)
          (
            value: 'open',
            label: 'Open Topic',
            selected: false,
            icon: 'chat_bubble',
          ),
        (
          value: 'read',
          label: 'Mark as Read',
          selected: false,
          icon: 'check_double',
        ),
        if (snap.topicLink.isNotEmpty)
          (
            value: 'copy_link',
            label: 'Copy Link',
            selected: false,
            icon: 'copy',
          ),
        (
          value: 'copy_id',
          label: 'Copy Topic ID',
          selected: false,
          icon: 'info',
        ),
        if (snap.canTogglePinned)
          (
            value: 'pin',
            label: snap.isPinned ? 'Unpin Topic' : 'Pin Topic',
            selected: false,
            icon: snap.isPinned ? 'unpin' : 'pin',
          ),
        if (snap.canToggleClosed)
          (
            value: 'close',
            label: snap.isClosed ? 'Reopen Topic' : 'Close Topic',
            selected: false,
            icon: snap.isClosed ? 'check' : 'privacy',
          ),
        if (snap.canDelete && !snap.isGeneral)
          (
            value: 'delete',
            label: 'Delete Topic',
            selected: false,
            icon: 'delete',
          ),
      ],
    );

    if (action == null || !mounted) {
      return;
    }

    switch (action) {
      case 'open':
        _jumpToTopic();
        break;
      case 'read':
        store.markForumTopicRead(peerId, topicRootId);
        store.showToast('Topic marked as read');
        break;
      case 'copy_link':
        _copyValue(snap.topicLink, 'link', 'Link copied');
        break;
      case 'copy_id':
        _copyValue('$topicRootId', 'topic_id', 'Topic ID copied');
        break;
      case 'pin':
        final nextPinned = !snap.isPinned;
        setState(() => _pinnedOverride = nextPinned);
        store.pinForumTopic(peerId, topicRootId, nextPinned);
        store.showToast(nextPinned ? 'Topic pinned' : 'Topic unpinned');
        break;
      case 'close':
        final nextClosed = !snap.isClosed;
        setState(() => _closedOverride = nextClosed);
        store.editForumTopic(peerId, topicRootId, closed: nextClosed);
        store.showToast(nextClosed ? 'Topic closed' : 'Topic reopened');
        break;
      case 'delete':
        if (snap.isGeneral) {
          return;
        }
        final confirmed = await showExteraConfirmDialog(
          widget.dialogContext,
          palette: p,
          config: cfg,
          fontFamily: fontFamily,
          title: 'Delete Topic',
          message:
              'Delete "${snap.title}" and all of its messages? This cannot be undone.',
          confirmLabel: 'Delete',
          destructive: true,
        );
        if (confirmed && mounted) {
          store.deleteForumTopic(peerId, topicRootId);
          Navigator.of(widget.dialogContext).pop();
        }
        break;
    }
  }

  String _formatDateTime(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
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
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year} · $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final p = store.palette;
        final cfg = store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final snap = _resolveSnapshot();
        _maybePrefetchPhotoVideoCounts(snap);

        final activeCategory = _activeMediaKind == null
            ? null
            : _kMediaCategories.firstWhere(
                (c) => c.kind == _activeMediaKind,
                orElse: () => _kMediaCategories.first,
              );

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: activeCategory == null ? 'Topic' : activeCategory.title,
          fontFamily: fontFamily,
          width: 404,
          maxHeight: 620,
          onClose: () => Navigator.of(widget.dialogContext).pop(),
          child: ClipRect(
            child: AnimatedSwitcher(
              duration: ExteraMotion.duration(
                context,
                const Duration(milliseconds: 210),
              ),
              switchInCurve: ExteraMotion.curve(context, smooth: true),
              switchOutCurve: Curves.easeOutCubic,
              layoutBuilder: (currentChild, previousChildren) {
                return Stack(
                  alignment: Alignment.topCenter,
                  children: <Widget>[
                    for (final prev in previousChildren)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(child: prev),
                      ),
                    if (currentChild != null) currentChild,
                  ],
                );
              },
              child: activeCategory == null
                  ? ColoredBox(
                      key: const ValueKey<String>('topic_overview'),
                      color: p.settingsCanvas.withValues(alpha: 1.0),
                      child: _buildOverview(context, p, cfg, fontFamily, snap),
                    )
                  : ColoredBox(
                      key: ValueKey<String>(
                        'topic_media_${activeCategory.kind}',
                      ),
                      color: p.settingsCanvas.withValues(alpha: 1.0),
                      child: _buildMediaListPage(
                        context,
                        p,
                        cfg,
                        fontFamily,
                        activeCategory,
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildOverview(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
    _TopicSnapshot snap,
  ) {
    final animateEmoji =
        store.coreSettings.isAnimationEnabled(PowerSavingBits.emojiChat);
    final showLineDivider = cfg.dividerStyle == DividerStyle.line;
    final cardRadius = cfg.sectionRadius.clamp(12.0, 24.0);
    final isActiveTopic =
        store.activePeerId == peerId && store.activeTopicRootId == topicRootId;

    final subtitleText = snap.messagesCount >= 0
        ? '${formatGroupedInt(snap.messagesCount)} ${snap.messagesCount == 1 ? 'message' : 'messages'}'
        : 'Forum topic';

    final visibleMedia = <({_MediaCategorySpec spec, int count})>[];
    for (final spec in _kMediaCategories) {
      final count = _resolveMediaCount(snap, spec.kind);
      if (count > 0 || (count < 0 && spec.placeholderWhenUnknown)) {
        visibleMedia.add((spec: spec, count: count));
      }
    }

    return SmoothWheelScroll(
      key: const ValueKey<String>('topic_overview'),
      controller: _mainScrollCtrl,
      child: ListView(
        controller: _mainScrollCtrl,
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(0, 2, 0, 16),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
            child: Column(
              children: <Widget>[
                SizedBox(
                  width: 58,
                  height: 58,
                  child: Center(
                    child: ForumTopicIcon(
                      store: store,
                      title: snap.title,
                      colorId: snap.colorId,
                      iconId: snap.iconId,
                      isGeneral: snap.isGeneral,
                      size: 52.0,
                      animate: animateEmoji,
                      colorOverride: snap.isGeneral
                          ? p.accent
                          : forumTopicColorFor(snap.colorId),
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Flexible(
                      child: Text.rich(
                        TextSpan(
                          children: buildAppleEmojiSpans(
                            snap.title,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 19.5,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (snap.isClosed) ...<Widget>[
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: p.danger.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SolarIcon('privacy', size: 11, color: p.danger),
                            const SizedBox(width: 3),
                            Text(
                              'Closed',
                              style: TextStyle(
                                color: p.danger,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  snap.unreadCount > 0
                      ? '$subtitleText · ${formatGroupedInt(snap.unreadCount)} unread'
                      : subtitleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.0,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 10),
                _ParentGroupPill(
                  store: store,
                  palette: p,
                  fontFamily: fontFamily,
                  peerId: peerId,
                  title: snap.groupTitle,
                  colorIndex: snap.groupColorIndex,
                  initials: snap.groupInitials,
                  hasAvatar: snap.groupHasAvatar,
                  avatarCorners: cfg.avatarCorners,
                  onTap: _openParentGroupProfile,
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _TopicActionButton(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: snap.isMuted ? 'unmute' : 'mute',
                        label: snap.isMuted ? 'Unmute' : 'Mute',
                        active: snap.isMuted,
                        onTap: () {
                          final nextMuted = !snap.isMuted;
                          setState(() => _mutedOverride = nextMuted);
                          store.setForumTopicMuted(
                            peerId,
                            topicRootId,
                            nextMuted,
                          );
                          store.showToast(
                            nextMuted ? 'Topic muted' : 'Topic unmuted',
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _TopicActionButton(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: isActiveTopic && snap.unreadCount > 0
                            ? 'check_double'
                            : 'chat_bubble',
                        label: isActiveTopic && snap.unreadCount > 0
                            ? 'Mark Read'
                            : 'Open',
                        onTap: () {
                          if (isActiveTopic && snap.unreadCount > 0) {
                            store.markForumTopicRead(peerId, topicRootId);
                            store.showToast('Topic marked as read');
                          } else {
                            _jumpToTopic();
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: KeyedSubtree(
                        key: _moreBtnKey,
                        child: _TopicActionButton(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: 'more',
                          label: 'More',
                          onTap: () => _showMoreMenu(snap),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ExteraSectionCard(
            palette: p,
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            radius: cardRadius,
            showDividers: showLineDivider,
            dividerIndent: 58.0,
            children: <Widget>[
              if (snap.topicLink.isNotEmpty)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'link',
                  title: snap.topicLink,
                  subtitle: _copiedField == 'link' ? 'Copied' : 'Topic Link',
                  subtitleColor: _copiedField == 'link' ? p.accent : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (_copiedField == 'link')
                        SolarIcon('check', size: 15, color: p.accent),
                      const SizedBox(width: 4),
                      _InlineMiniButton(
                        palette: p,
                        tooltip: 'Open link',
                        icon: 'external',
                        onTap: () => store.openTelegramUrl(snap.topicLink),
                      ),
                    ],
                  ),
                  onTap: () => _copyValue(
                    snap.topicLink,
                    'link',
                    'Link copied',
                  ),
                ),
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'info',
                title: '$topicRootId',
                subtitle: _copiedField == 'topic_id' ? 'Copied' : 'Topic ID',
                subtitleColor: _copiedField == 'topic_id' ? p.accent : null,
                trailing: _copiedField == 'topic_id'
                    ? SolarIcon('check', size: 15, color: p.accent)
                    : SolarIcon('copy', size: 15, color: p.iconSecondary),
                onTap: () => _copyValue(
                  '$topicRootId',
                  'topic_id',
                  'Topic ID copied',
                ),
              ),
              if (snap.creatorName.isNotEmpty)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'profile',
                  title: snap.creatorName,
                  subtitle: 'Created by',
                  showChevron: snap.creatorId != 0,
                  onTap: snap.creatorId != 0
                      ? () => _openCreatorProfile(snap.creatorId)
                      : null,
                ),
              if (snap.creationDate > 0)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'history',
                  title: _formatDateTime(snap.creationDate),
                  subtitle: 'Created',
                ),
            ],
          ),
          if (visibleMedia.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Shared Media',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
            ),
            ExteraSectionCard(
              palette: p,
              margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              radius: cardRadius,
              showDividers: showLineDivider,
              dividerIndent: 58.0,
              children: <Widget>[
                for (final entry in visibleMedia)
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: entry.spec.icon,
                    iconColor: p.accent,
                    title: entry.count > 0
                        ? '${formatGroupedInt(entry.count)} ${entry.count == 1 ? entry.spec.singular : entry.spec.plural}'
                        : entry.spec.title,
                    subtitle: entry.count < 0 ? 'Loading…' : null,
                    showChevron: true,
                    onTap: () => _openMediaCategory(entry.spec.kind),
                  ),
              ],
            ),
          ] else if (snap.hasTopicInfo)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Text(
                'No shared media in this topic',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textMuted,
                  fontSize: 12.5,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMediaListPage(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
    _MediaCategorySpec category,
  ) {
    final kind = category.kind;
    final items = store.topicSharedMediaFor(peerId, topicRootId, kind);
    final totalCount = store.topicSharedMediaCountFor(peerId, topicRootId, kind);
    final isLoading = items.isEmpty && _loadingMediaKinds.contains(kind);
    final countLabel = totalCount >= 0
        ? '${formatGroupedInt(totalCount)} ${totalCount == 1 ? category.singular : category.plural}'
        : '${formatGroupedInt(items.length)} ${items.length == 1 ? category.singular : category.plural}';

    return SizedBox(
      key: ValueKey<String>('topic_media_$kind'),
      width: double.infinity,
      height: 460,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Row(
                children: <Widget>[
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: ExteraSpringTap(
                      pressScale: 0.95,
                      onTap: () => setState(() => _activeMediaKind = null),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: p.settingsCard,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SolarIcon('back', size: 15, color: p.accent),
                            const SizedBox(width: 5),
                            Text(
                              'Topic',
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 12.6,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (items.isNotEmpty || totalCount >= 0)
                    Text(
                      countLabel,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.4,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (isLoading) ...<Widget>[
                              ExteraM3Loader(
                                color: p.accent,
                                size: 28,
                                enabled: cfg.newLoadingStyle,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Loading ${category.plural}…',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13.0,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ] else ...<Widget>[
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: p.accentSoft,
                                  borderRadius: BorderRadius.circular(15),
                                ),
                                alignment: Alignment.center,
                                child: SolarIcon(
                                  category.icon,
                                  size: 23,
                                  color: p.accent,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No ${category.plural}',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 14.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  : SmoothWheelScroll(
                      controller: _mediaScrollCtrl,
                      child: _buildMediaListContent(
                        context,
                        p,
                        cfg,
                        fontFamily,
                        kind,
                        items,
                        totalCount,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMediaListContent(
    BuildContext context,
    ExteraPalette p,
    ExteraConfig cfg,
    String fontFamily,
    String kind,
    List<ChatMessage> items,
    int totalCount,
  ) {
    final canLoadMore = totalCount > items.length && items.isNotEmpty;
    if (kind == 'photos' || kind == 'videos' || kind == 'gifs') {
      return ListView(
        controller: _mediaScrollCtrl,
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 16),
        children: <Widget>[
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 5,
              mainAxisSpacing: 5,
              childAspectRatio: 1.0,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final msg = items[index];
              return _TopicMediaThumbTile(
                store: store,
                palette: p,
                message: msg,
                isVideo: kind == 'videos' ||
                    msg.mediaType == 'video' ||
                    msg.mediaType == 'round',
                isGif: kind == 'gifs' || msg.mediaType == 'gif',
                fontFamily: fontFamily,
                onTap: () => showMediaViewerDialog(
                  widget.dialogContext,
                  store,
                  initialMessage: msg,
                  galleryMessages: items,
                ),
                onJumpToMessage: () => _jumpToTopic(msgId: msg.msgId),
              );
            },
          ),
          if (canLoadMore) ...<Widget>[
            const SizedBox(height: 12),
            ExteraTonalButton(
              palette: p,
              fontFamily: fontFamily,
              height: 36,
              label: 'Load More',
              onTap: () => store.loadTopicSharedMedia(
                peerId,
                topicRootId,
                kind,
                offsetId: items.last.msgId,
              ),
            ),
          ],
        ],
      );
    }

    return ListView.builder(
      controller: _mediaScrollCtrl,
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 16),
      itemCount: items.length + (canLoadMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= items.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ExteraTonalButton(
              palette: p,
              fontFamily: fontFamily,
              height: 36,
              label: 'Load More',
              onTap: () => store.loadTopicSharedMedia(
                peerId,
                topicRootId,
                kind,
                offsetId: items.last.msgId,
              ),
            ),
          );
        }
        final msg = items[index];
        return _TopicMediaListRow(
          store: store,
          palette: p,
          config: cfg,
          fontFamily: fontFamily,
          kind: kind,
          message: msg,
          onJumpToMessage: () => _jumpToTopic(msgId: msg.msgId),
        );
      },
    );
  }
}

class _ParentGroupPill extends StatefulWidget {
  const _ParentGroupPill({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.peerId,
    required this.title,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    required this.avatarCorners,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final int peerId;
  final String title;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final double avatarCorners;
  final VoidCallback onTap;

  @override
  State<_ParentGroupPill> createState() => _ParentGroupPillState();
}

class _ParentGroupPillState extends State<_ParentGroupPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.96,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.fromLTRB(6, 4, 10, 4),
          decoration: BoxDecoration(
            color: _hovered ? p.accentSoft : p.settingsCard,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              PeerAvatar(
                size: 20,
                colorIndex: widget.colorIndex,
                initials: widget.initials,
                avatarCorners: math.min(widget.avatarCorners, 10.0),
                store: widget.store,
                peerId: widget.peerId,
                hasAvatar: widget.hasAvatar,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: buildAppleEmojiSpans(
                      widget.title,
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 12.6,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 3),
              SolarIcon('chevron_right', size: 13, color: p.accent),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopicActionButton extends StatefulWidget {
  const _TopicActionButton({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  State<_TopicActionButton> createState() => _TopicActionButtonState();
}

class _TopicActionButtonState extends State<_TopicActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.active
        ? p.accentSoft
        : (_hovered ? p.hoverRow : p.settingsCard);
    final fg = widget.active ? p.accent : p.textPrimary;
    final iconCol = widget.active ? p.accent : p.iconPrimary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.96,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SolarIcon(widget.icon, size: 18, color: iconCol),
              const SizedBox(height: 4),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontSize: 11.4,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineMiniButton extends StatefulWidget {
  const _InlineMiniButton({
    required this.palette,
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String tooltip;
  final String icon;
  final VoidCallback onTap;

  @override
  State<_InlineMiniButton> createState() => _InlineMiniButtonState();
}

class _InlineMiniButtonState extends State<_InlineMiniButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _hovered ? p.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: SolarIcon(widget.icon, size: 15, color: p.accent),
          ),
        ),
      ),
    );
  }
}

class _TopicMediaThumbTile extends StatefulWidget {
  const _TopicMediaThumbTile({
    required this.store,
    required this.palette,
    required this.message,
    required this.isVideo,
    required this.isGif,
    required this.fontFamily,
    required this.onTap,
    required this.onJumpToMessage,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ChatMessage message;
  final bool isVideo;
  final bool isGif;
  final String fontFamily;
  final VoidCallback onTap;
  final VoidCallback onJumpToMessage;

  @override
  State<_TopicMediaThumbTile> createState() => _TopicMediaThumbTileState();
}

class _TopicMediaThumbTileState extends State<_TopicMediaThumbTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ValueListenableBuilder<int>(
                valueListenable: widget.store.photoNotifier(m.peerId, m.msgId),
                builder: (context, _, __) {
                  return ValueListenableBuilder<int>(
                    valueListenable:
                        widget.store.docThumbNotifier(m.peerId, m.msgId),
                    builder: (context, _, __) {
                      final bytes = widget.store.photoFor(m.peerId, m.msgId) ??
                          widget.store.docThumbFor(m.peerId, m.msgId);
                      if (bytes != null) {
                        return Image.memory(
                          bytes,
                          cacheWidth: 200,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.medium,
                          gaplessPlayback: true,
                        );
                      }
                      return ColoredBox(
                        color: p.settingsCard,
                        child: Center(
                          child: SolarIcon(
                            widget.isGif
                                ? 'gif'
                                : (widget.isVideo ? 'video' : 'photo'),
                            size: 22,
                            color: p.iconSecondary,
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              if (widget.isGif)
                Positioned(
                  left: 5,
                  bottom: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x99000000),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'GIF',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  ),
                )
              else if (widget.isVideo)
                Positioned(
                  left: 5,
                  bottom: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x99000000),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const SolarIcon('play', size: 12, color: Colors.white),
                        if (m.durationMs > 0) ...<Widget>[
                          const SizedBox(width: 3),
                          Text(
                            _formatDuration(m.durationMs),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (_hovered) ...<Widget>[
                ColoredBox(color: Colors.black.withValues(alpha: 0.14)),
                Positioned(
                  top: 4,
                  right: 4,
                  child: Tooltip(
                    message: 'Show in chat',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onJumpToMessage,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.56),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        alignment: Alignment.center,
                        child: const SolarIcon(
                          'chat_bubble',
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TopicMediaListRow extends StatefulWidget {
  const _TopicMediaListRow({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.kind,
    required this.message,
    required this.onJumpToMessage,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final String kind;
  final ChatMessage message;
  final VoidCallback onJumpToMessage;

  @override
  State<_TopicMediaListRow> createState() => _TopicMediaListRowState();
}

class _TopicMediaListRowState extends State<_TopicMediaListRow> {
  bool _hovered = false;

  String _extractLinkUrl(ChatMessage m) {
    var url = m.webpageUrl.trim();
    if (url.isEmpty) {
      for (final e in m.entities) {
        if (e.type == 'url' || e.type == 'text_url' || e.type == 'custom_url') {
          if (e.data.isNotEmpty) {
            url = e.data.trim();
            break;
          }
          if (e.offset >= 0 && e.offset + e.length <= m.text.length) {
            url = m.text.substring(e.offset, e.offset + e.length).trim();
            break;
          }
        }
      }
    }
    return url.isNotEmpty ? url : m.text.trim();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;

    if (widget.kind == 'music' || widget.kind == 'voice') {
      return ValueListenableBuilder<VoicePlaybackState?>(
        valueListenable: widget.store.voicePlaybackNotifier,
        builder: (context, vp, _) {
          final isCurrent = vp != null &&
              !vp.stopped &&
              vp.peerId == m.peerId &&
              vp.msgId == m.msgId;
          final isPlaying = isCurrent && vp.playing && !vp.paused;
          final totalMs =
              (isCurrent && vp.durationMs > 0) ? vp.durationMs : m.durationMs;
          final durText = totalMs > 0 ? _formatDuration(totalMs) : '';
          final title = widget.kind == 'music'
              ? (m.audioTitle.trim().isNotEmpty
                  ? m.audioTitle.trim()
                  : (m.fileName.trim().isNotEmpty
                      ? m.fileName.trim()
                      : 'Audio Track'))
              : (m.fromName.trim().isNotEmpty
                  ? m.fromName.trim()
                  : (m.isOut ? 'You' : 'Voice message'));
          final sub = widget.kind == 'music'
              ? [
                  if (m.audioPerformer.trim().isNotEmpty)
                    m.audioPerformer.trim(),
                  if (durText.isNotEmpty) durText,
                ].join(' · ')
              : (isCurrent
                  ? '${_formatDuration(vp.positionMs)} / $durText'
                  : durText);

          return _buildRowShell(
            p: p,
            leading: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (widget.kind == 'music') {
                  widget.store.playAudioFromPlaylist(m);
                } else {
                  widget.store.toggleVoicePlayPause(m);
                }
              },
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isPlaying ? p.accent : p.accentSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  isPlaying ? 'pause' : 'play',
                  size: 16,
                  color: isPlaying ? Colors.white : p.accent,
                ),
              ),
            ),
            title: title,
            subtitle: sub,
            subtitleColor: isCurrent ? p.accent : p.textSecondary,
            trailing: _hovered
                ? SolarIcon('chevron_right', size: 16, color: p.iconSecondary)
                : null,
          );
        },
      );
    }

    if (widget.kind == 'links') {
      final url = _extractLinkUrl(m);
      final title = m.webpageTitle.trim().isNotEmpty
          ? m.webpageTitle.trim()
          : (m.webpageSite.trim().isNotEmpty
              ? m.webpageSite.trim()
              : (url.isNotEmpty ? url : 'Link'));
      final sub = url != title ? url : m.fromName.trim();
      return _buildRowShell(
        p: p,
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: p.accentSoft,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: SolarIcon('link', size: 18, color: p.accent),
        ),
        title: title,
        subtitle: sub,
        subtitleColor: url != title ? p.accent : p.textSecondary,
        trailing: url.isNotEmpty
            ? _InlineMiniButton(
                palette: p,
                tooltip: 'Open link',
                icon: 'external',
                onTap: () => unawaited(
                  openExternalUrl(url).then((ok) {
                    if (!ok) {
                      Clipboard.setData(ClipboardData(text: url));
                      widget.store.showToast('Link copied');
                    }
                  }),
                ),
              )
            : null,
      );
    }

    final fileName = m.fileName.trim().isNotEmpty
        ? m.fileName.trim()
        : (m.mediaLabel.trim().isNotEmpty ? m.mediaLabel.trim() : 'Document');
    final sizeText = _formatFileSize(m.fileSize);
    final fileSub = m.isDownloading
        ? (sizeText.isNotEmpty
            ? '$sizeText · ${(m.downloadProgress * 100).round()}%'
            : '${(m.downloadProgress * 100).round()}%')
        : (sizeText.isNotEmpty
            ? sizeText
            : (m.mimeType.isNotEmpty ? m.mimeType : 'Document'));
    return _buildRowShell(
      p: p,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: p.accentSoft,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: SolarIcon('file', size: 18, color: p.accent),
      ),
      title: fileName,
      subtitle: fileSub,
      trailing: m.isDownloading
          ? ExteraM3Loader(
              color: p.accent,
              size: 18,
              enabled: widget.config.newLoadingStyle,
            )
          : _InlineMiniButton(
              palette: p,
              tooltip: m.localFilePath.isNotEmpty ? 'Save file' : 'Download',
              icon: m.localFilePath.isNotEmpty ? 'save' : 'download',
              onTap: () {
                if (m.localFilePath.isNotEmpty) {
                  widget.store.saveMediaToDownloads(m);
                } else {
                  widget.store.downloadMedia(m);
                }
              },
            ),
    );
  }

  Widget _buildRowShell({
    required ExteraPalette p,
    required Widget leading,
    required String title,
    required String subtitle,
    Color? subtitleColor,
    Widget? trailing,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onJumpToMessage,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : p.settingsCard,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: <Widget>[
              leading,
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          title,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.2,
                            fontWeight: FontWeight.w500,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: subtitleColor ?? p.textSecondary,
                          fontSize: 11.6,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...<Widget>[
                const SizedBox(width: 6),
                trailing,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _formatDuration(int durationMs) {
  final totalSeconds = (durationMs / 1000).round().clamp(0, 86400);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = hours > 0 ? minutes.toString().padLeft(2, '0') : '$minutes';
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}

String _formatFileSize(int bytes) {
  if (bytes <= 0) {
    return '';
  }
  if (bytes < 1024) {
    return '$bytes B';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
