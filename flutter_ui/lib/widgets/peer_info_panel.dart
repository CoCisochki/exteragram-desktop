import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_custom_emoji.dart';
import 'apple_emoji_atlas.dart';
import 'boosts_modal.dart';
import 'channel_stats_modal.dart';
import 'chat_admin_modal.dart';
import 'chat_export_modal.dart';
import 'csd_window_frame.dart';
import 'emoji_status_picker.dart';
import 'extera_m3_controls.dart';
import 'gift_visual_helpers.dart';
import 'media_viewer_dialog.dart';
import 'mini_app_launcher.dart';
import 'peer_avatar.dart';
import 'peer_badges_row.dart';
import 'profile_modal.dart';
import 'qr_code_modal.dart';
import 'scheduled_messages_modal.dart';
import 'settings/premium_stars_pages.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';
import 'star_gift_detail_modal.dart';
import 'star_gift_shop_modal.dart';
import 'wallet_modal.dart';
import 'window_caption_controls.dart';

enum _CopyTarget {
  username,
  bio,
  phone,
  peerId,
  location,
}

enum _SharedMediaTab {
  members,
  media,
  files,
  links,
  music,
  voice,
  gifs,
  gifts,
}

class PeerInfoPanel extends StatefulWidget {
  const PeerInfoPanel({
    super.key,
    required this.store,
  });

  final ChatStore store;

  @override
  State<PeerInfoPanel> createState() => _PeerInfoPanelState();
}

class _PeerInfoPanelState extends State<PeerInfoPanel> {
  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _moreActionKey = GlobalKey();
  final GlobalKey _headerMoreKey = GlobalKey();
  final GlobalKey _mutePillKey = GlobalKey();
  final GlobalKey _bioRowKey = GlobalKey();
  final GlobalKey _phoneRowKey = GlobalKey();
  final GlobalKey _regDateKey = GlobalKey();
  final GlobalKey _heroStackKey = GlobalKey();
  final GlobalKey _nameBadgesKey = GlobalKey();
  final GlobalKey _statusBadgeKey = GlobalKey();
  final Set<String> _requestedMediaKeys = <String>{};
  final Map<int, bool> _blockedOverrides = <int, bool>{};

  _CopyTarget? _copiedTarget;
  int _copiedPeerId = 0;
  int _activePeerId = 0;
  int _requestedAdminPeerId = 0;
  int _requestedParticipantsPeerId = 0;
  int _requestedSimilarPeerId = 0;
  int _requestedGiftsPeerId = 0;
  int _requestedCommonGroupsPeerId = 0;
  int _requestedWalletSelfId = 0;
  int _requestedTopicsPeerId = 0;
  int _lastTopicRootId = 0;
  int _groupInfoForTopicId = 0;
  List<ForumTopicItem> _lastTopicsSnapshot = const <ForumTopicItem>[];
  final Map<int, bool> _topicMuteOverrides = <int, bool>{};
  int _selectedGiftCollectionId = 0;
  bool _wasPanelOpen = false;
  bool _revealSensitive = false;
  bool _avatarExpanded = false;
  Timer? _copyFeedbackTimer;
  Timer? _muteTickTimer;
  _SharedMediaTab _mediaTab = _SharedMediaTab.media;
  int _tabSwitchDir = 1;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onPanelScroll);
    widget.store.addListener(_onStoreTopicChanged);
  }

  @override
  void didUpdateWidget(covariant PeerInfoPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreTopicChanged);
      widget.store.addListener(_onStoreTopicChanged);
    }
  }

  void _onStoreTopicChanged() {
    if (!mounted || !widget.store.infoPanelOpen) {
      return;
    }
    final pid = widget.store.peerInfo?.peerId ?? _activePeerId;
    if (pid == 0) {
      return;
    }
    final topics = widget.store.forumTopicsFor(pid);
    final topicId = widget.store.activeTopicRootId;
    if (topicId != _lastTopicRootId ||
        !identical(topics, _lastTopicsSnapshot)) {
      _lastTopicsSnapshot = topics;
      setState(() {});
    }
  }

  void _onPanelScroll() {
    if (_avatarExpanded && _scrollCtrl.hasClients && _scrollCtrl.offset > 28.0) {
      setState(() => _avatarExpanded = false);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreTopicChanged);
    _scrollCtrl.removeListener(_onPanelScroll);
    _scrollCtrl.dispose();
    _copyFeedbackTimer?.cancel();
    _muteTickTimer?.cancel();
    super.dispose();
  }

  void _syncMuteTicker(int muteUntil) {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final remaining = muteUntil - nowSec;
    final needsTicker = remaining > 0 && remaining <= 365 * 86400;
    if (needsTicker) {
      _muteTickTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) {
          setState(() {});
        }
      });
    } else {
      _muteTickTimer?.cancel();
      _muteTickTimer = null;
    }
  }

  static String _tabKey(_SharedMediaTab tab) {
    return switch (tab) {
      _SharedMediaTab.members => 'members',
      _SharedMediaTab.media => 'media',
      _SharedMediaTab.files => 'files',
      _SharedMediaTab.links => 'links',
      _SharedMediaTab.music => 'music',
      _SharedMediaTab.voice => 'voice',
      _SharedMediaTab.gifs => 'gifs',
      _SharedMediaTab.gifts => 'gifts',
    };
  }

  static String _formatPeerKind(String kind) {
    return switch (kind.toLowerCase()) {
      'user' => 'User',
      'bot' => 'Bot',
      'group' => 'Group',
      'channel' => 'Channel',
      _ => kind.isEmpty
          ? 'Chat'
          : '${kind[0].toUpperCase()}${kind.substring(1)}',
    };
  }

  void _requestSharedMediaIfNeeded(
    int peerId,
    String tabKey, {
    bool forceIfUnrequested = false,
    bool deferToPostFrame = false,
  }) {
    if (peerId == 0 || tabKey == 'members') {
      return;
    }
    if (!forceIfUnrequested &&
        widget.store.sharedMediaFor(peerId, tabKey).isNotEmpty) {
      return;
    }
    final cacheKey = '$peerId:$tabKey';
    if (!_requestedMediaKeys.add(cacheKey)) {
      return;
    }
    if (deferToPostFrame) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        if (widget.store.infoPanelOpen &&
            widget.store.peerInfo?.peerId == peerId) {
          widget.store.loadSharedMedia(peerId, tabKey);
        }
      });
    } else {
      widget.store.loadSharedMedia(peerId, tabKey);
    }
  }

  Future<void> _copyText(
    String value, {
    required int peerId,
    required _CopyTarget target,
  }) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) {
      return;
    }
    _copyFeedbackTimer?.cancel();
    setState(() {
      _copiedTarget = target;
      _copiedPeerId = peerId;
    });
    _copyFeedbackTimer = Timer(const Duration(milliseconds: 1400), () {
      if (!mounted) {
        return;
      }
      setState(() {
        _copiedTarget = null;
        _copiedPeerId = 0;
      });
    });
  }

  bool _isPeerBlocked(int peerId) {
    final override = _blockedOverrides[peerId];
    if (override != null) {
      return override;
    }
    return widget.store.blockedPeers.any((b) => b.peerId == peerId);
  }

  void _togglePeerBlocked(PeerInfo info) {
    final nextBlocked = !_isPeerBlocked(info.peerId);
    setState(() => _blockedOverrides[info.peerId] = nextBlocked);
    widget.store.setPeerBlocked(info.peerId, nextBlocked);
    widget.store.showToast(nextBlocked ? 'User blocked' : 'User unblocked');
  }

  Future<void> _confirmAndLeaveChat(
    BuildContext context,
    PeerInfo info,
  ) async {
    final store = widget.store;
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final isChannel = info.peerKind == 'channel';
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: cfg,
      title: isChannel ? 'Leave Channel' : 'Leave Group',
      message: 'Leave "${info.title}"?',
      confirmLabel: 'Leave',
      destructive: true,
      fontFamily: ff,
    );
    if (!ok || !mounted) {
      return;
    }
    store.deleteOrLeaveChat(info.peerId);
  }

  Future<void> _openMoreMenu(
    BuildContext context,
    PeerInfo info,
    bool isMuted,
    String copyableId, {
    GlobalKey? anchorKey,
  }) async {
    final store = widget.store;
    final isSelfPeer = info.peerId == store.session.selfId || info.isSelf;
    final isPrivateUser = info.peerKind == 'user' && !isSelfPeer;
    final isGroup = info.peerKind == 'group';
    final isChannel = info.peerKind == 'channel';
    final rawAdmin = store.chatAdmin;
    final admin =
        (rawAdmin != null && rawAdmin.peerId == info.peerId) ? rawAdmin : null;
    final canEditChat = info.canEditInfo || (admin?.canEditInfo ?? false);
    final isBlocked = _isPeerBlocked(info.peerId);
    final effectiveKey = anchorKey ?? _moreActionKey;

    final items = <({
      String icon,
      String label,
      bool destructive,
      bool trailingChevron,
      VoidCallback onTap,
    })>[
      if (isSelfPeer) ...<({
        String icon,
        String label,
        bool destructive,
        bool trailingChevron,
        VoidCallback onTap,
      })>[
        (
          icon: 'palette',
          label: 'Change profile color',
          destructive: false,
          trailingChevron: false,
          onTap: () => showChangeProfileColorDialog(context, store),
        ),
        (
          icon: 'profile',
          label: 'Change username',
          destructive: false,
          trailingChevron: false,
          onTap: () => showChangeUsernameDialog(context, store),
        ),
        (
          icon: 'link',
          label: 'Copy link to profile',
          destructive: false,
          trailingChevron: false,
          onTap: () {
            final cleanU = info.username.trim().replaceFirst(RegExp(r'^@+'), '');
            final url = cleanU.isNotEmpty
                ? 'https://t.me/$cleanU'
                : 'tg://user?id=${info.bareId.isNotEmpty ? info.bareId : info.peerId}';
            Clipboard.setData(ClipboardData(text: url));
            store.showToast('Profile link copied');
          },
        ),
        (
          icon: 'gift',
          label: 'Send Gift to Myself',
          destructive: false,
          trailingChevron: false,
          onTap: () => showSendStarGiftModal(
            context,
            store,
            peerId: info.peerId,
            peerTitle: info.title,
          ),
        ),
        (
          icon: 'folder',
          label: 'Manage Collections',
          destructive: false,
          trailingChevron: false,
          onTap: () => showStarGiftCollectionsDialog(
            context,
            store,
            peerId: info.peerId,
            fontFamily: ExteraTypography.fontFamily(store.config.fontMode),
            selectedCollectionId: _selectedGiftCollectionId,
            onCollectionDeleted: () =>
                setState(() => _selectedGiftCollectionId = 0),
          ),
        ),
      ] else if (isPrivateUser) ...<({
        String icon,
        String label,
        bool destructive,
        bool trailingChevron,
        VoidCallback onTap,
      })>[
        (
          icon: 'autodelete',
          label: 'Auto-Delete',
          destructive: false,
          trailingChevron: true,
          onTap: () => showAutoDeleteTtlDialog(
            context,
            store,
            peerId: info.peerId,
            currentTtl: admin?.historyTtl ?? 0,
          ),
        ),
        (
          icon: 'download',
          label: 'Export Chat History',
          destructive: false,
          trailingChevron: false,
          onTap: () =>
              showChatExportModal(context, store, info.peerId, info.title),
        ),
        if (!info.isContact)
          (
            icon: 'contacts',
            label: 'Add to contacts',
            destructive: false,
            trailingChevron: false,
            onTap: () => showPeerContactEditorDialog(
              context,
              store,
              peerTitle: info.title,
              phone: info.phone,
              isEdit: false,
            ),
          ),
        (
          icon: 'share',
          label: 'Share contact',
          destructive: false,
          trailingChevron: false,
          onTap: () => showShareContactModal(
            context,
            store,
            peerId: info.peerId,
            title: info.title,
            phone: info.phone,
            username: info.username,
            colorIndex: info.colorIndex,
            initials: info.initials,
            hasAvatar: info.hasAvatar,
          ),
        ),
        (
          icon: 'block',
          label: isBlocked ? 'Unblock user' : 'Block user',
          destructive: false,
          trailingChevron: false,
          onTap: () => _togglePeerBlocked(info),
        ),
        (
          icon: 'gift',
          label: 'Send a Gift',
          destructive: false,
          trailingChevron: false,
          onTap: () => showSendStarGiftModal(
            context,
            store,
            peerId: info.peerId,
            peerTitle: info.title,
          ),
        ),
        (
          icon: 'folder',
          label: 'Add to folder',
          destructive: false,
          trailingChevron: false,
          onTap: () => showAddPeerToFolderDialog(
            context,
            store,
            peerId: info.peerId,
            title: info.title,
          ),
        ),
        (
          icon: 'stop_hand',
          label: 'Report',
          destructive: true,
          trailingChevron: false,
          onTap: () => showReportPeerDialog(
            context,
            store,
            peerId: info.peerId,
            title: info.title,
          ),
        ),
      ] else if (isGroup) ...<({
        String icon,
        String label,
        bool destructive,
        bool trailingChevron,
        VoidCallback onTap,
      })>[
        (
          icon: 'autodelete',
          label: 'Auto-Delete',
          destructive: false,
          trailingChevron: true,
          onTap: () => showAutoDeleteTtlDialog(
            context,
            store,
            peerId: info.peerId,
            currentTtl: admin?.historyTtl ?? 0,
          ),
        ),
        (
          icon: 'search',
          label: 'Search Members',
          destructive: false,
          trailingChevron: false,
          onTap: () => showSearchMembersDialog(
            context,
            store,
            peerId: info.peerId,
            title: info.title,
          ),
        ),
        (
          icon: 'download',
          label: 'Export Chat History',
          destructive: false,
          trailingChevron: false,
          onTap: () =>
              showChatExportModal(context, store, info.peerId, info.title),
        ),
        (
          icon: 'folder',
          label: 'Add to folder',
          destructive: false,
          trailingChevron: false,
          onTap: () => showAddPeerToFolderDialog(
            context,
            store,
            peerId: info.peerId,
            title: info.title,
          ),
        ),
        (
          icon: 'delete',
          label: 'Delete My Messages',
          destructive: false,
          trailingChevron: false,
          onTap: () => confirmAndDeleteMyMessages(
            context,
            store,
            peerId: info.peerId,
            title: info.title,
          ),
        ),
        (
          icon: 'logout',
          label: 'Delete and Leave Group',
          destructive: true,
          trailingChevron: false,
          onTap: () => _confirmAndLeaveChat(context, info),
        ),
      ] else if (isChannel) ...<({
        String icon,
        String label,
        bool destructive,
        bool trailingChevron,
        VoidCallback onTap,
      })>[
        if (canEditChat) ...<({
          String icon,
          String label,
          bool destructive,
          bool trailingChevron,
          VoidCallback onTap,
        })>[
          (
            icon: 'edit',
            label: 'Edit Channel',
            destructive: false,
            trailingChevron: false,
            onTap: () => showChatAdminModal(context, store, info.peerId),
          ),
          (
            icon: 'autodelete',
            label: 'Auto-Delete',
            destructive: false,
            trailingChevron: true,
            onTap: () => showAutoDeleteTtlDialog(
              context,
              store,
              peerId: info.peerId,
              currentTtl: admin?.historyTtl ?? 0,
            ),
          ),
        ],
        if (admin != null && admin.canGetStatistics)
          (
            icon: 'settings_data',
            label: 'Statistics',
            destructive: false,
            trailingChevron: false,
            onTap: () => ChannelStatsModal.show(context, store, info.peerId),
          ),
        (
          icon: 'settings_premium',
          label: 'Boosts',
          destructive: false,
          trailingChevron: false,
          onTap: () => showBoostsModal(context, store, info.peerId),
        ),
        if (info.linkedChatId != 0)
          (
            icon: 'chat_bubble',
            label: 'Open Discussion',
            destructive: false,
            trailingChevron: false,
            onTap: () => store.openChat(info.linkedChatId),
          ),
        (
          icon: 'gift',
          label: 'Send a Gift',
          destructive: false,
          trailingChevron: false,
          onTap: () => showSendStarGiftModal(
            context,
            store,
            peerId: info.peerId,
            peerTitle: info.title,
          ),
        ),
        (
          icon: 'download',
          label: 'Export Chat History',
          destructive: false,
          trailingChevron: false,
          onTap: () =>
              showChatExportModal(context, store, info.peerId, info.title),
        ),
        (
          icon: 'folder',
          label: 'Add to folder',
          destructive: false,
          trailingChevron: false,
          onTap: () => showAddPeerToFolderDialog(
            context,
            store,
            peerId: info.peerId,
            title: info.title,
          ),
        ),
        (
          icon: 'stop_hand',
          label: 'Report',
          destructive: true,
          trailingChevron: false,
          onTap: () => showReportPeerDialog(
            context,
            store,
            peerId: info.peerId,
            title: info.title,
          ),
        ),
        (
          icon: info.canJoin ? 'add' : 'logout',
          label: info.canJoin ? 'Join Channel' : 'Leave Channel',
          destructive: !info.canJoin,
          trailingChevron: false,
          onTap: () {
            if (info.canJoin) {
              store.joinPeer(info.peerId);
            } else {
              _confirmAndLeaveChat(context, info);
            }
          },
        ),
      ] else ...<({
        String icon,
        String label,
        bool destructive,
        bool trailingChevron,
        VoidCallback onTap,
      })>[
        if (info.peerKind == 'bot' &&
            (info.hasMainApp || info.botMenuButtonUrl.isNotEmpty))
          (
            icon: 'external',
            label: 'Open App',
            destructive: false,
            trailingChevron: false,
            onTap: () {
              if (info.botMenuButtonUrl.isNotEmpty) {
                launchInlineWebApp(
                  store,
                  botPeerId: info.peerId,
                  chatPeerId: info.peerId,
                  url: info.botMenuButtonUrl,
                );
              } else {
                launchBotMainWebApp(
                  store,
                  botPeerId: info.peerId,
                  chatPeerId: info.peerId,
                );
              }
            },
          ),
        (
          icon: 'search',
          label: 'Search in Chat',
          destructive: false,
          trailingChevron: false,
          onTap: () {
            if (!store.inChatSearchOpen) {
              store.toggleInChatSearch();
            }
          },
        ),
        (
          icon: 'settings_gift',
          label: 'Star Gifts',
          destructive: false,
          trailingChevron: false,
          onTap: () =>
              showPeerStarGiftsModal(context, store, info.peerId, info.title),
        ),
        (
          icon: 'history',
          label: 'Scheduled Messages',
          destructive: false,
          trailingChevron: false,
          onTap: () => showScheduledMessagesModal(context, store, info.peerId),
        ),
        (
          icon: 'download',
          label: 'Export Chat History',
          destructive: false,
          trailingChevron: false,
          onTap: () =>
              showChatExportModal(context, store, info.peerId, info.title),
        ),
        (
          icon: 'copy',
          label: 'Copy Peer ID',
          destructive: false,
          trailingChevron: false,
          onTap: () {
            _copyText(
              copyableId,
              peerId: info.peerId,
              target: _CopyTarget.peerId,
            );
            store.showToast('Peer ID copied');
          },
        ),
      ],
    ];

    await showAnchoredGlassPopup(
      context,
      store,
      anchorKey: effectiveKey,
      width: 224.0,
      items: items,
    );
  }

  List<_ProfileActionSpec> _buildActionSpecs(
    BuildContext context,
    PeerInfo info,
    bool isMuted,
    String copyableId,
    bool canEditChat,
  ) {
    final store = widget.store;
    final isSelfPeer = info.peerId == store.session.selfId || info.isSelf;
    final isPrivateUser = info.peerKind == 'user' && !isSelfPeer;
    final isGroupOrChannel =
        info.peerKind == 'group' || info.peerKind == 'channel';
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final effectivelyMuted = isMuted || info.muteUntil > nowSec;

    void handleMutePillTap() {
      if (effectivelyMuted) {
        store.setPeerMuteDuration(info.peerId, mode: 'unmute', silent: false);
        store.showToast('Notifications enabled');
        return;
      }
      showAnchoredMutePopup(
        context,
        store,
        anchorKey: _mutePillKey,
        peerId: info.peerId,
        peerTitle: info.title,
        isMuted: isMuted,
        muteUntil: info.muteUntil,
        silentPosts: info.silentPosts,
        soundId: info.soundId,
      );
    }

    if (isPrivateUser) {
      return <_ProfileActionSpec>[
        _ProfileActionSpec(
          icon: 'calls',
          label: 'Call',
          onTap: () => store.startCall(info.peerId),
        ),
        _ProfileActionSpec(
          key: _mutePillKey,
          icon: effectivelyMuted ? 'unmute' : 'mute',
          label: formatPeerMutePillLabel(
            isMuted: isMuted,
            muteUntil: info.muteUntil,
          ),
          active: effectivelyMuted,
          onTap: handleMutePillTap,
        ),
        _ProfileActionSpec(
          icon: 'gift',
          label: 'Gift',
          onTap: () => showSendStarGiftModal(
            context,
            store,
            peerId: info.peerId,
            peerTitle: info.title,
          ),
        ),
        _ProfileActionSpec(
          key: _moreActionKey,
          icon: 'more',
          label: 'More',
          onTap: () => _openMoreMenu(context, info, isMuted, copyableId),
        ),
      ];
    }

    if (isGroupOrChannel) {
      return <_ProfileActionSpec>[
        _ProfileActionSpec(
          key: _mutePillKey,
          icon: effectivelyMuted ? 'unmute' : 'mute',
          label: formatPeerMutePillLabel(
            isMuted: isMuted,
            muteUntil: info.muteUntil,
          ),
          active: effectivelyMuted,
          onTap: handleMutePillTap,
        ),
        if (canEditChat)
          _ProfileActionSpec(
            icon: 'edit',
            label: 'Edit',
            onTap: () => showChatAdminModal(context, store, info.peerId),
          )
        else if (info.canJoin)
          _ProfileActionSpec(
            icon: 'add',
            label: 'Join',
            onTap: () => store.joinPeer(info.peerId),
          )
        else if (info.linkedChatId != 0)
          _ProfileActionSpec(
            icon: 'chat_bubble',
            label: 'Discuss',
            onTap: () => store.openChat(info.linkedChatId),
          )
        else if (info.peerKind == 'channel')
          _ProfileActionSpec(
            icon: 'settings_premium',
            label: 'Boost',
            onTap: () => showBoostsModal(context, store, info.peerId),
          )
        else
          _ProfileActionSpec(
            icon: 'settings_premium',
            label: 'Boost',
            onTap: () => showBoostsModal(context, store, info.peerId),
          ),
        if (info.peerKind == 'channel')
          _ProfileActionSpec(
            icon: 'gift',
            label: 'Gift',
            onTap: () => showSendStarGiftModal(
              context,
              store,
              peerId: info.peerId,
              peerTitle: info.title,
            ),
          )
        else
          _ProfileActionSpec(
            icon: 'search',
            label: 'Search',
            active: store.inChatSearchOpen,
            onTap: () {
              if (!store.inChatSearchOpen) {
                store.toggleInChatSearch();
              }
            },
          ),
        _ProfileActionSpec(
          key: _moreActionKey,
          icon: 'more',
          label: 'More',
          onTap: () => _openMoreMenu(context, info, isMuted, copyableId),
        ),
      ];
    }

    return <_ProfileActionSpec>[
      _ProfileActionSpec(
        key: _mutePillKey,
        icon: effectivelyMuted ? 'unmute' : 'mute',
        label: formatPeerMutePillLabel(
          isMuted: isMuted,
          muteUntil: info.muteUntil,
        ),
        active: effectivelyMuted,
        onTap: handleMutePillTap,
      ),
      if (isSelfPeer)
        _ProfileActionSpec(
          icon: 'gift',
          label: 'Gift',
          onTap: () => showSendStarGiftModal(
            context,
            store,
            peerId: info.peerId,
            peerTitle: info.title,
          ),
        ),
      _ProfileActionSpec(
        icon: 'search',
        label: 'Search',
        active: store.inChatSearchOpen,
        onTap: () {
          if (!store.inChatSearchOpen) {
            store.toggleInChatSearch();
          }
        },
      ),
      _ProfileActionSpec(
        key: _moreActionKey,
        icon: 'more',
        label: 'More',
        onTap: () => _openMoreMenu(context, info, isMuted, copyableId),
      ),
    ];
  }

  Widget _buildCopiedBadge(ExteraPalette p, String fontFamily) {
    return Container(
      key: const ValueKey<String>('copied_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: p.accentSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolarIcon('check', size: 13, color: p.accent),
          const SizedBox(width: 4),
          Text(
            'Copied',
            style: TextStyle(
              color: p.accent,
              fontSize: 11.0,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final config = store.config;
    final p = store.palette;
    final info = store.peerInfo;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    if (info == null || !store.infoPanelOpen) {
      _copiedTarget = null;
      _copiedPeerId = 0;
      _copyFeedbackTimer?.cancel();
      _wasPanelOpen = false;
      _revealSensitive = false;
      _avatarExpanded = false;
      _requestedMediaKeys.clear();
      _requestedAdminPeerId = 0;
      _requestedParticipantsPeerId = 0;
      _requestedSimilarPeerId = 0;
      _requestedTopicsPeerId = 0;
      _lastTopicRootId = 0;
      _groupInfoForTopicId = 0;
      _topicMuteOverrides.clear();
    } else {
      if (_copiedPeerId != 0 && _copiedPeerId != info.peerId) {
        _copiedTarget = null;
        _copiedPeerId = 0;
        _copyFeedbackTimer?.cancel();
      }
      final peerChanged = _activePeerId != info.peerId;
      final panelJustOpened = !_wasPanelOpen;
      if (peerChanged) {
        _activePeerId = info.peerId;
        _mediaTab = info.peerKind == 'group'
            ? _SharedMediaTab.members
            : _SharedMediaTab.media;
        _tabSwitchDir = 1;
        _revealSensitive = false;
        _avatarExpanded = false;
        _requestedMediaKeys.clear();
        _requestedAdminPeerId = 0;
        _requestedParticipantsPeerId = 0;
        _requestedSimilarPeerId = 0;
        _requestedCommonGroupsPeerId = 0;
        _requestedTopicsPeerId = 0;
        _lastTopicRootId = 0;
        _groupInfoForTopicId = 0;
        _topicMuteOverrides.clear();
        _selectedGiftCollectionId = 0;
      } else if (panelJustOpened &&
          info.peerKind == 'group' &&
          _mediaTab == _SharedMediaTab.media) {
        _mediaTab = _SharedMediaTab.members;
      }
      if (_lastTopicRootId != store.activeTopicRootId) {
        _lastTopicRootId = store.activeTopicRootId;
        _groupInfoForTopicId = 0;
      }
      if (info.isForum &&
          store.activeTopicRootId != 0 &&
          _requestedTopicsPeerId != info.peerId &&
          store.forumTopicsFor(info.peerId).isEmpty) {
        _requestedTopicsPeerId = info.peerId;
        final pid = info.peerId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              widget.store.infoPanelOpen &&
              widget.store.peerInfo?.peerId == pid) {
            widget.store.bridge.loadForumTopics(pid);
          }
        });
      }
      _wasPanelOpen = true;
      if (peerChanged || panelJustOpened) {
        _requestSharedMediaIfNeeded(
          info.peerId,
          _tabKey(_mediaTab),
          forceIfUnrequested: peerChanged,
          deferToPostFrame: true,
        );
      }
      if ((info.peerKind == 'group' || info.peerKind == 'channel') &&
          _requestedAdminPeerId != info.peerId) {
        _requestedAdminPeerId = info.peerId;
        final pid = info.peerId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              widget.store.infoPanelOpen &&
              widget.store.peerInfo?.peerId == pid) {
            widget.store.loadChatAdmin(pid);
          }
        });
      }
      if (info.peerKind == 'channel' && _requestedSimilarPeerId != info.peerId) {
        _requestedSimilarPeerId = info.peerId;
        final pid = info.peerId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              widget.store.infoPanelOpen &&
              widget.store.peerInfo?.peerId == pid) {
            widget.store.loadSimilarChannels(pid);
          }
        });
      }
      if (_requestedGiftsPeerId != info.peerId &&
          (info.peerKind == 'user' || info.peerKind == 'channel')) {
        _requestedGiftsPeerId = info.peerId;
        final pid = info.peerId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              widget.store.infoPanelOpen &&
              widget.store.peerInfo?.peerId == pid) {
            widget.store.loadStarGifts(peerId: pid);
            widget.store.starGiftCollectionsAction(<String, dynamic>{
              'action': 'load',
              'peerId': pid.toString(),
            });
          }
        });
      }
      if (_requestedCommonGroupsPeerId != info.peerId &&
          info.peerKind == 'user' &&
          !info.isSelf &&
          info.peerId != widget.store.session.selfId) {
        _requestedCommonGroupsPeerId = info.peerId;
        final pid = info.peerId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              widget.store.infoPanelOpen &&
              widget.store.peerInfo?.peerId == pid) {
            widget.store.loadCommonGroups(pid);
          }
        });
      }
      if (info.peerId == store.session.selfId &&
          _requestedWalletSelfId != info.peerId) {
        _requestedWalletSelfId = info.peerId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.store.infoPanelOpen) {
            widget.store.loadWalletState();
          }
        });
      }
    }

    final rawAdmin = store.chatAdmin;
    final admin =
        (info != null && rawAdmin != null && rawAdmin.peerId == info.peerId)
            ? rawAdmin
            : null;
    final isGroupOrChannel =
        info != null && (info.peerKind == 'group' || info.peerKind == 'channel');
    final activeTopicId =
        (info != null && info.isForum) ? store.activeTopicRootId : 0;
    ForumTopicItem? activeTopic;
    if (info != null && activeTopicId != 0) {
      for (final t in store.forumTopicsFor(info.peerId)) {
        if (t.rootId == activeTopicId) {
          activeTopic = t;
          break;
        }
      }
      if (activeTopic == null && store.activeTopicTitle.trim().isNotEmpty) {
        activeTopic = ForumTopicItem(
          rootId: activeTopicId,
          title: store.activeTopicTitle.trim(),
          colorId: store.activeTopicColorId,
          iconId: 0,
          isGeneral: activeTopicId == 1,
          closed: false,
          isPinned: false,
          unreadCount: 0,
          isMuted: false,
          lastPreview: '',
          lastDate: 0,
          lastFromName: '',
        );
      }
    }
    final inTopicMode =
        activeTopic != null && _groupInfoForTopicId != activeTopic.rootId;

    final isGroupOrChannelAdmin = admin != null &&
        (admin.canEditInfo ||
            admin.canManageAdmins ||
            admin.canBanUsers ||
            admin.canInvite);
    final showMembersTabBase = info != null &&
        !inTopicMode &&
        (info.peerKind == 'group' ||
            (info.peerKind == 'channel' &&
                (isGroupOrChannelAdmin || (admin?.isMegagroup ?? false))));
    if (info != null &&
        store.infoPanelOpen &&
        showMembersTabBase &&
        _requestedParticipantsPeerId != info.peerId) {
      _requestedParticipantsPeerId = info.peerId;
      final pid = info.peerId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            widget.store.infoPanelOpen &&
            widget.store.peerInfo?.peerId == pid) {
          widget.store.loadChatParticipants(pid, 'recent');
        }
      });
    }
    final participants = (info != null && showMembersTabBase)
        ? store.chatParticipantsFor(info.peerId, 'recent')
        : const <ChatParticipantItem>[];
    final showMembersTab = showMembersTabBase &&
        (participants.isNotEmpty || info.membersCount != 0);
    final peerGifts = info != null
        ? store.starGiftsFor(info.peerId)
        : const <StarGiftItem>[];
    final showGiftsTab = info != null &&
        !inTopicMode &&
        (peerGifts.isNotEmpty ||
            (info.giftsCount != 0 &&
                (info.giftsCount > 0 ||
                    info.peerKind == 'user' ||
                    info.peerKind == 'channel')));

    List<ChatMessage> mediaItemsFor(String kind) {
      if (info == null) {
        return const <ChatMessage>[];
      }
      final raw = store.sharedMediaFor(info.peerId, kind);
      if (!inTopicMode || activeTopic == null) {
        return raw;
      }
      return raw
          .where((m) =>
              m.topicRootId == activeTopic!.rootId ||
              (activeTopic.isGeneral && m.topicRootId == 0))
          .toList(growable: false);
    }

    final showMediaTab = info != null &&
        (mediaItemsFor('media').isNotEmpty || info.sharedMediaCount != 0);
    final showFilesTab = info != null &&
        (mediaItemsFor('files').isNotEmpty || info.sharedFilesCount != 0);
    final showLinksTab = info != null &&
        (mediaItemsFor('links').isNotEmpty || info.sharedLinksCount != 0);
    final showMusicTab = info != null &&
        (mediaItemsFor('music').isNotEmpty || info.sharedMusicCount != 0);
    final showVoiceTab = info != null &&
        (mediaItemsFor('voice').isNotEmpty || info.sharedVoiceCount != 0);
    final showGifsTab = info != null &&
        (mediaItemsFor('gifs').isNotEmpty || info.sharedGifsCount != 0);

    final visibleTabOrder = <_SharedMediaTab>[
      if (showMembersTab) _SharedMediaTab.members,
      if (showMediaTab) _SharedMediaTab.media,
      if (showFilesTab) _SharedMediaTab.files,
      if (showLinksTab) _SharedMediaTab.links,
      if (showMusicTab) _SharedMediaTab.music,
      if (showVoiceTab) _SharedMediaTab.voice,
      if (showGifsTab) _SharedMediaTab.gifs,
      if (showGiftsTab) _SharedMediaTab.gifts,
    ];
    if (visibleTabOrder.isNotEmpty && !visibleTabOrder.contains(_mediaTab)) {
      _mediaTab = visibleTabOrder.first;
      if (info != null &&
          _mediaTab != _SharedMediaTab.members &&
          _mediaTab != _SharedMediaTab.gifts) {
        _requestSharedMediaIfNeeded(
          info.peerId,
          _tabKey(_mediaTab),
          deferToPostFrame: true,
        );
      }
    }
    final canEditChat = (info?.canEditInfo ?? false) || (admin?.canEditInfo ?? false);
    final similarChannels = info != null && info.peerKind == 'channel'
        ? store.similarChannelsFor(info.peerId)
        : const <SimilarChannelItem>[];

    final showLineDivider = config.dividerStyle == DividerStyle.line;
    final cardRadius = config.sectionRadius.clamp(12.0, 28.0);
    final rawDisplayId = switch (config.showIdMode) {
      ShowIdMode.hidden => null,
      ShowIdMode.telegramApi => info?.bareId,
      ShowIdMode.botApi => info?.botApiId,
    };
    final copyableId = (rawDisplayId != null && rawDisplayId.isNotEmpty)
        ? rawDisplayId
        : (info?.bareId ?? '');
    final isMuted = info?.isMuted ?? false;
    _syncMuteTicker(info?.muteUntil ?? 0);
    final isSelfPeer = info != null && info.peerId == store.session.selfId;
    final canBlockPeer = info != null &&
        info.peerKind == 'user' &&
        !isSelfPeer;
    final isBlocked = info != null && _isPeerBlocked(info.peerId);
    final maskSensitive =
        (config.hidePhoneNumber || config.ayuStreamerMode) && !_revealSensitive;
    final maskId = config.ayuStreamerMode && !_revealSensitive;

    final infoRows = <Widget>[];
    if (info != null) {
      final rawPhoneSource = info.phone.trim().isNotEmpty
          ? info.phone.trim()
          : (isSelfPeer ? store.session.selfPhone.trim() : '');
      if (rawPhoneSource.isNotEmpty) {
        final formattedPhone = formatPhoneNumber(rawPhoneSource);
        final isCopied = _copiedTarget == _CopyTarget.phone &&
            _copiedPeerId == info.peerId;
        infoRows.add(
          KeyedSubtree(
            key: _phoneRowKey,
            child: ProfileHoverCopyRow(
              palette: p,
              fontFamily: fontFamily,
              title: maskSensitive ? '••••••••••' : formattedPhone,
              subtitle: maskSensitive ? 'Phone · Tap to reveal' : 'Mobile',
              copied: isCopied,
              showCopyOnHover:
                  !(config.hidePhoneNumber || config.ayuStreamerMode),
              onTap: () {
                if (maskSensitive) {
                  setState(() => _revealSensitive = true);
                } else {
                  showAnchoredPhonePopup(
                    context,
                    store,
                    anchorKey: _phoneRowKey,
                    phone: formattedPhone,
                    isSelf: isSelfPeer,
                    onCopy: () {
                      _copyText(
                        formattedPhone,
                        peerId: info.peerId,
                        target: _CopyTarget.phone,
                      );
                      store.showToast('Mobile copied');
                    },
                  );
                }
              },
              persistentTrailing:
                  (config.hidePhoneNumber || config.ayuStreamerMode)
                      ? _InlineActionIconButton(
                          key: ValueKey<bool>(_revealSensitive),
                          tooltip: _revealSensitive ? 'Hide' : 'Reveal',
                          palette: p,
                          onTap: () => setState(
                            () => _revealSensitive = !_revealSensitive,
                          ),
                          child: SolarIcon(
                            _revealSensitive ? 'eye_off' : 'eye',
                            size: 16,
                            color: p.textSecondary,
                          ),
                        )
                      : null,
            ),
          ),
        );
      }

      if (info.about.isNotEmpty) {
        infoRows.add(
          KeyedSubtree(
            key: _bioRowKey,
            child: _SelectableBioRow(
              palette: p,
              label: info.peerKind == 'user' ? 'Bio' : 'About',
              value: info.about,
              fontFamily: fontFamily,
              copied: _copiedTarget == _CopyTarget.bio &&
                  _copiedPeerId == info.peerId,
              onTap: () => showAnchoredBioPopup(
                context,
                store,
                anchorKey: _bioRowKey,
                bio: info.about,
                isSelf: isSelfPeer,
                onCopy: () {
                  _copyText(
                    info.about,
                    peerId: info.peerId,
                    target: _CopyTarget.bio,
                  );
                  store.showToast('Bio copied');
                },
              ),
              onCopy: () => _copyText(
                info.about,
                peerId: info.peerId,
                target: _CopyTarget.bio,
              ),
            ),
          ),
        );
      }

      if (info.username.isNotEmpty) {
        final cleanPrimary =
            info.username.trim().replaceFirst(RegExp(r'^@+'), '');
        final formattedUsername = '@$cleanPrimary';
        final secondary = secondaryUsernamesFor(info, info.username);
        final isCopied = _copiedTarget == _CopyTarget.username &&
            _copiedPeerId == info.peerId;
        infoRows.add(
          ProfileUsernameRow(
            palette: p,
            fontFamily: fontFamily,
            primaryUsername: formattedUsername,
            secondaryUsernames: secondary,
            copied: isCopied,
            onTap: () => _copyText(
              formattedUsername,
              peerId: info.peerId,
              target: _CopyTarget.username,
            ),
            onTapSecondaryUsername: (u) {
              final clean = u.replaceFirst(RegExp(r'^@+'), '');
              store.requestCollectibleInfo(info.peerId, clean);
              showFragmentCollectibleUsernameSheet(
                context,
                store,
                username: clean,
                peerId: info.peerId,
                peerTitle: info.title,
                colorIndex: info.colorIndex,
                initials: info.initials,
                hasAvatar: info.hasAvatar,
              );
            },
            onTapQr: !isSelfPeer
                ? () => showProfileQrModal(
                      context,
                      store,
                      title: info.title,
                      url: 'https://t.me/$cleanPrimary',
                      subtitle: formattedUsername,
                      peerId: info.peerId,
                      colorIndex: info.colorIndex,
                    )
                : null,
          ),
        );
      } else if (isGroupOrChannel &&
          !isSelfPeer &&
          admin != null &&
          admin.inviteLinks.isNotEmpty &&
          admin.inviteLinks.first.link.trim().isNotEmpty) {
        final inviteUrl = admin.inviteLinks.first.link.trim();
        final isCopied = _copiedTarget == _CopyTarget.username &&
            _copiedPeerId == info.peerId;
        infoRows.add(
          ProfileHoverCopyRow(
            palette: p,
            fontFamily: fontFamily,
            title: inviteUrl,
            subtitle: 'Invite link',
            copied: isCopied,
            onTap: () => _copyText(
              inviteUrl,
              peerId: info.peerId,
              target: _CopyTarget.username,
            ),
            persistentTrailing: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Tooltip(
                message: 'QR Code',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showProfileQrModal(
                    context,
                    store,
                    title: info.title,
                    url: inviteUrl,
                    subtitle: 'Invite link',
                    peerId: info.peerId,
                    colorIndex: info.colorIndex,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: SolarIcon('qr', size: 22, color: p.accent),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      final peerKindLabel = _formatPeerKind(info.peerKind);
      final idTitlePrefix = info.peerKind == 'user' ? 'User ID' : 'Peer ID';
      final hasVisibleId = rawDisplayId != null && rawDisplayId.isNotEmpty;
      final isIdCopied =
          _copiedTarget == _CopyTarget.peerId && _copiedPeerId == info.peerId;

      if (hasVisibleId) {
        final dcLoc = info.dcLocation.trim();
        final baseIdSub = dcLoc.isNotEmpty
            ? dcLoc
            : '$idTitlePrefix · $peerKindLabel';
        final parsedRegId =
            int.tryParse(info.bareId.isNotEmpty ? info.bareId : rawDisplayId) ??
                0;
        infoRows.add(
          ProfileHoverCopyRow(
            palette: p,
            fontFamily: fontFamily,
            title: maskId ? '••••••••' : rawDisplayId,
            subtitle: maskId ? '$baseIdSub · Tap to reveal' : baseIdSub,
            copied: isIdCopied,
            showCopyOnHover: !config.ayuStreamerMode,
            onTap: () {
              if (maskId) {
                setState(() => _revealSensitive = true);
              } else {
                _copyText(
                  rawDisplayId,
                  peerId: info.peerId,
                  target: _CopyTarget.peerId,
                );
              }
            },
            persistentTrailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (info.peerKind == 'user' && !maskId && parsedRegId > 0)
                  KeyedSubtree(
                    key: _regDateKey,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Tooltip(
                        message: 'Estimated registration date',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => showAnchoredRegDateTooltip(
                            context,
                            store,
                            anchorKey: _regDateKey,
                            userId: parsedRegId,
                            isSelf: isSelfPeer,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: CalendarOutlineIcon(
                              size: 16,
                              color: p.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (config.ayuStreamerMode)
                  _InlineActionIconButton(
                    key: ValueKey<bool>(_revealSensitive),
                    tooltip: _revealSensitive ? 'Hide ID' : 'Reveal ID',
                    palette: p,
                    onTap: () => setState(
                      () => _revealSensitive = !_revealSensitive,
                    ),
                    child: SolarIcon(
                      _revealSensitive ? 'eye_off' : 'eye',
                      size: 16,
                      color: p.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        );
      } else {
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            title: peerKindLabel,
            subtitle: 'Peer Kind',
          ),
        );
      }

      final birthdayLabel = formatPeerBirthday(info);
      if (birthdayLabel.isNotEmpty) {
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            title: birthdayLabel,
            subtitle: 'Birthday',
          ),
        );
      }

      final commonGroupsList = store.commonGroupsFor(info.peerId);
      final rawCommonCount = info.commonGroupsCount >= 0
          ? info.commonGroupsCount
          : info.commonChatsCount;
      final commonCount = math.max(rawCommonCount, commonGroupsList.length);
      if (!isSelfPeer && info.peerKind == 'user' && commonCount > 0) {
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'group',
            title: commonCount == 1
                ? '1 Group in Common'
                : '${formatGroupedInt(commonCount)} Groups in Common',
            subtitle: 'View shared groups',
            trailing: SolarIcon(
              'chevron_right',
              size: 17,
              color: p.iconSecondary,
            ),
            onTap: () => showPeerProfileModal(
              context,
              store,
              peerId: info.peerId,
              initialTab: 'groups',
            ),
          ),
        );
      }

      if (info.peerKind == 'user' &&
          (info.businessWorkHoursSummary.trim().isNotEmpty ||
              info.businessHoursWeek.isNotEmpty)) {
        infoRows.add(
          ProfileBusinessHoursRow(
            palette: p,
            fontFamily: fontFamily,
            summary: info.businessWorkHoursSummary.trim(),
            isOpen: info.businessIsOpen,
            weekLines: info.businessHoursWeek,
          ),
        );
      }

      if (info.businessLocationAddress.trim().isNotEmpty) {
        final addr = info.businessLocationAddress.trim();
        final lat = info.businessLocationLat;
        final lon = info.businessLocationLon;
        final isLocCopied =
            _copiedTarget == _CopyTarget.location && _copiedPeerId == info.peerId;
        infoRows.add(
          ProfileHoverCopyRow(
            palette: p,
            fontFamily: fontFamily,
            title: addr,
            subtitle: 'Location',
            copied: isLocCopied,
            showCopyOnHover: false,
            persistentTrailing: _InlineActionIconButton(
              tooltip: 'Copy location',
              palette: p,
              onTap: () {
                _copyText(
                  addr,
                  peerId: info.peerId,
                  target: _CopyTarget.location,
                );
                store.showToast('Location copied');
              },
              child: SolarIcon('copy', size: 15, color: p.iconSecondary),
            ),
            onTap: () {
              final mapUrl = (lat != null && lon != null)
                  ? 'https://www.openstreetmap.org/?mlat=$lat&mlon=$lon#map=15/$lat/$lon'
                  : 'https://www.openstreetmap.org/search?query=${Uri.encodeComponent(addr)}';
              unawaited(
                openExternalUrl(mapUrl).then((ok) {
                  if (!ok) {
                    _copyText(
                      addr,
                      peerId: info.peerId,
                      target: _CopyTarget.location,
                    );
                    store.showToast('Location copied');
                  }
                }),
              );
            },
          ),
        );
      }

      infoRows.add(
        ExteraSettingsRow(
          palette: p,
          fontFamily: fontFamily,
          icon: 'notifications',
          title: 'Notifications',
          subtitle: formatPeerMuteStatus(
            isMuted: isMuted,
            muteUntil: info.muteUntil,
            silentPosts: info.silentPosts,
          ),
          switchValue: !isMuted,
          splitSwitch: true,
          md3Controls: config.md3Controls,
          transitionMode: config.transitionMode,
          onTap: () => showPeerMuteDurationDialog(
            context,
            store,
            peerId: info.peerId,
            peerTitle: info.title,
            isMuted: isMuted,
            muteUntil: info.muteUntil,
            silentPosts: info.silentPosts,
            soundId: info.soundId,
          ),
          onSwitchChanged: (enabled) {
            if (enabled) {
              store.bridge.peerNotifyAction(<String, dynamic>{
                'action': 'set_mute',
                'peerId': formatUint64Id(info.peerId),
                'mode': 'unmute',
              });
            } else {
              showPeerMuteDurationDialog(
                context,
                store,
                peerId: info.peerId,
                peerTitle: info.title,
                isMuted: isMuted,
                muteUntil: info.muteUntil,
                silentPosts: info.silentPosts,
                soundId: info.soundId,
              );
            }
          },
        ),
      );
      if (isGroupOrChannel && canEditChat) {
        final isChannel = info.peerKind == 'channel';
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'edit',
            iconColor: p.accent,
            title: isChannel ? 'Edit Channel' : 'Manage Group',
            titleColor: p.accent,
            subtitle: isChannel
                ? 'Info, admins, invite links & permissions'
                : 'Info, members, permissions & invites',
            trailing: SolarIcon(
              'chevron_right',
              size: 17,
              color: p.iconSecondary,
            ),
            onTap: () => showChatAdminModal(context, store, info.peerId),
          ),
        );
      } else if (isGroupOrChannel) {
        if (info.linkedChatId != 0) {
          infoRows.add(
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'chat_bubble',
              iconColor: p.accent,
              title: 'Discuss',
              subtitle: 'Open linked discussion group',
              trailing: SolarIcon(
                'chevron_right',
                size: 17,
                color: p.iconSecondary,
              ),
              onTap: () => store.openChat(info.linkedChatId),
            ),
          );
        }
        if (info.peerKind == 'channel') {
          infoRows.add(
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'settings_premium',
              iconColor: p.accent,
              title: 'Boost Channel',
              subtitle: 'Support channel level & perks',
              trailing: SolarIcon(
                'chevron_right',
                size: 17,
                color: p.iconSecondary,
              ),
              onTap: () => showBoostsModal(context, store, info.peerId),
            ),
          );
        }
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            icon: info.canJoin ? 'add' : 'logout',
            iconColor: info.canJoin ? p.accent : const Color(0xFFEF4444),
            title: info.canJoin
                ? (info.peerKind == 'channel' ? 'Join Channel' : 'Join Group')
                : (info.peerKind == 'channel'
                    ? 'Leave Channel'
                    : 'Leave Group'),
            titleColor: info.canJoin ? p.accent : const Color(0xFFEF4444),
            onTap: () {
              if (info.canJoin) {
                store.joinPeer(info.peerId);
              } else {
                _confirmAndLeaveChat(context, info);
              }
            },
          ),
        );
      }
    }

    final panelOpen = info != null && store.infoPanelOpen;
    final panelDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 240),
    );
    return AnimatedSize(
      duration: panelDuration,
      curve: ExteraSprings.smooth,
      alignment: Alignment.topLeft,
      clipBehavior: Clip.hardEdge,
      child: !panelOpen
          ? const SizedBox(width: 0, height: double.infinity)
          : TweenAnimationBuilder<double>(
              key: const ValueKey<String>('peer_info_open'),
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: panelDuration,
              curve: ExteraSprings.smooth,
              builder: (context, t, child) {
                return Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset((1.0 - t) * 18.0, 0.0),
                    child: child,
                  ),
                );
              },
              child: Container(
              width: 310.0,
              height: double.infinity,
              decoration: BoxDecoration(
                color: p.settingsCanvas,
                border: showLineDivider
                    ? Border(left: BorderSide(color: p.divider))
                    : null,
              ),
              child: Column(
                children: <Widget>[
                  WindowDragArea(
                    bridge: store.bridge,
                    child: Container(
                      height: ExteraTokens.topBarHeight,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        border: showLineDivider
                            ? Border(bottom: BorderSide(color: p.divider))
                            : null,
                      ),
                      child: Row(
                        children: <Widget>[
                          Text(
                            'Info',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const Spacer(),
                          _HeaderIconButton(
                            palette: p,
                            icon: 'external',
                            tooltip: 'Open full profile',
                            onTap: () => showPeerProfileModal(
                              context,
                              store,
                              peerId: info.peerId,
                            ),
                          ),
                          const SizedBox(width: 4),
                          if (isGroupOrChannel && canEditChat) ...<Widget>[
                            ProfileMergedEditMorePill(
                              moreKey: _headerMoreKey,
                              iconColor: p.iconPrimary,
                              hoverColor: p.hoverRow,
                              baseColor: p.settingsCard,
                              height: 32,
                              onTapEdit: () => showChatAdminModal(
                                context,
                                store,
                                info.peerId,
                              ),
                              onTapMore: () => _openMoreMenu(
                                context,
                                info,
                                isMuted,
                                copyableId,
                                anchorKey: _headerMoreKey,
                              ),
                            ),
                            const SizedBox(width: 4),
                          ] else ...<Widget>[
                            _HeaderIconButton(
                              key: _headerMoreKey,
                              palette: p,
                              icon: 'more',
                              tooltip: 'More actions',
                              onTap: () => _openMoreMenu(
                                context,
                                info,
                                isMuted,
                                copyableId,
                                anchorKey: _headerMoreKey,
                              ),
                            ),
                            const SizedBox(width: 2),
                          ],
                          _HeaderIconButton(
                            palette: p,
                            icon: 'close',
                            tooltip: 'Close info',
                            onTap: store.toggleInfoPanel,
                          ),
                          if (config.showWindowButtons &&
                              store.infoPanelOpen) ...<Widget>[
                            const SizedBox(width: 6),
                            WindowCaptionControls(
                              bridge: store.bridge,
                              palette: p,
                              visible: config.showWindowButtons &&
                                  store.infoPanelOpen,
                              isMaximized: store.isWindowMaximized,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.only(bottom: 20),
                      children: <Widget>[
                        if (inTopicMode && activeTopic != null) ...<Widget>[
                          _TopicInfoHeaderCard(
                            store: store,
                            palette: p,
                            fontFamily: fontFamily,
                            cardRadius: cardRadius,
                            forumPeerId: info.peerId,
                            groupTitle: info.title,
                            topic: activeTopic,
                            isMuted: _topicMuteOverrides[activeTopic.rootId] ??
                                activeTopic.isMuted,
                            onToggleMute: () {
                              final currentMuted =
                                  _topicMuteOverrides[activeTopic!.rootId] ??
                                      activeTopic.isMuted;
                              final nextMuted = !currentMuted;
                              setState(() {
                                _topicMuteOverrides[activeTopic!.rootId] =
                                    nextMuted;
                              });
                              store.setForumTopicMuted(
                                info.peerId,
                                activeTopic.rootId,
                                nextMuted,
                              );
                              store.showToast(
                                nextMuted ? 'Topic muted' : 'Topic unmuted',
                              );
                            },
                            onViewGroupInfo: () => setState(() {
                              _groupInfoForTopicId = activeTopic!.rootId;
                            }),
                            onOpenGroupModal: () => showPeerProfileModal(
                              context,
                              store,
                              peerId: info.peerId,
                            ),
                          ),
                        ] else ...<Widget>[
                          if (activeTopic != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: _CompactHeaderPillButton(
                                  palette: p,
                                  icon: 'back',
                                  label: 'Back to Topic: ${activeTopic.title}',
                                  fontFamily: fontFamily,
                                  onTap: () => setState(
                                    () => _groupInfoForTopicId = 0,
                                  ),
                                ),
                              ),
                            ),
                          _ProfileHeroHeader(
                            store: store,
                            info: info,
                            palette: p,
                            avatarCorners: config.avatarCorners,
                            cardRadius: cardRadius,
                            actionsStyle: config.profileActionsStyle,
                            transitionMode: config.transitionMode,
                            fontFamily: fontFamily,
                            actions: _buildActionSpecs(
                              context,
                              info,
                              isMuted,
                              copyableId,
                              canEditChat,
                            ),
                            avatarExpanded: _avatarExpanded,
                            heroStackKey: _heroStackKey,
                            nameBadgesKey: _nameBadgesKey,
                            statusBadgeKey: _statusBadgeKey,
                            onCollapseAvatar: () =>
                                setState(() => _avatarExpanded = false),
                            onTapExpandedHero: () => showPeerAvatarGallery(
                              context,
                              store,
                              peerId: info.peerId,
                              title: info.title,
                              colorIndex: info.colorIndex,
                              initials: info.initials,
                              hasAvatar: info.hasAvatar,
                              isSelf: isSelfPeer,
                              avatarCorners: config.avatarCorners,
                            ),
                            onTapAvatar: () {
                              setState(() => _avatarExpanded = true);
                              store.loadPeerPhotos(info.peerId);
                            },
                            onTapEmojiStatus: isSelfPeer
                                ? () {
                                    final box = (_statusBadgeKey.currentContext ??
                                                _nameBadgesKey.currentContext)
                                            ?.findRenderObject()
                                        as RenderBox?;
                                    final anchor = box != null
                                        ? box.localToGlobal(
                                            Offset(
                                              box.size.width * 0.5,
                                              box.size.height,
                                            ),
                                          )
                                        : const Offset(280, 220);
                                    showEmojiStatusPicker(
                                      context,
                                      store,
                                      anchorGlobal: anchor,
                                      peerId: info.peerId,
                                      currentDocId: info.emojiStatusDocId,
                                      currentCollectibleId:
                                          info.wornCollectibleFromStatus
                                              ? info.wornCollectibleId
                                              : store
                                                  .selfEmojiStatusCollectibleId,
                                      isChannel: info.peerKind == 'channel',
                                    );
                                  }
                                : null,
                            onTapExteraBadge: () => showExteraBadgePerksModal(
                              context,
                              store,
                              peerId: info.peerId,
                              peerTitle: info.title,
                              isChannel: info.peerKind == 'channel',
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (info.savedMusic.isNotEmpty)
                            Builder(
                              builder: (context) {
                                final collectible = resolvePeerCollectiblePattern(
                                  info,
                                  store.starGiftsFor(info.peerId),
                                );
                                return ProfileSavedMusicCard(
                                  store: store,
                                  palette: p,
                                  fontFamily: fontFamily,
                                  peerId: info.peerId,
                                  tracks: info.savedMusic,
                                  hasCollectible: collectible.hasCollectible,
                                  patternDocId: collectible.patternDocId,
                                  patternColor: collectible.patternColor,
                                  compact: true,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  radius: cardRadius,
                                );
                              },
                            ),
                          if (info.personalChannelId != 0)
                            PersonalChannelCard(
                              store: store,
                              palette: p,
                              fontFamily: fontFamily,
                              channelId: info.personalChannelId,
                              title: info.personalChannelTitle.trim().isNotEmpty
                                  ? info.personalChannelTitle.trim()
                                  : 'Personal Channel',
                              subscribersCount: info.personalChannelSubscribers,
                              preview: info.personalChannelPreview,
                              dateUnix: info.personalChannelDate,
                              photoId: info.personalChannelPhotoId,
                              postMsgId: info.personalChannelPostMsgId,
                              colorIndex: info.colorIndex,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              radius: cardRadius,
                              onTap: () => store.openChat(info.personalChannelId),
                            ),
                          ExteraSectionCard(
                            palette: p,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            radius: cardRadius,
                            showDividers: showLineDivider,
                            dividerIndent: 16.0,
                            children: infoRows,
                          ),
                        ],
                        if (!inTopicMode &&
                            admin != null &&
                            (admin.canEditInfo || admin.historyTtl > 0))
                          ProfileAutoDeleteTtlCard(
                            palette: p,
                            fontFamily: fontFamily,
                            cardRadius: cardRadius,
                            historyTtl: admin.historyTtl,
                            canEdit: admin.canEditInfo,
                            onChanged: (ttl) {
                              store.updateChatAdmin(
                                info.peerId,
                                'set_history_ttl',
                                extra: <String, dynamic>{'period': ttl},
                              );
                            },
                          ),
                        if (!inTopicMode &&
                            admin != null &&
                            (isGroupOrChannelAdmin || admin.canGetStatistics))
                          ExteraSectionCard(
                            palette: p,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            radius: cardRadius,
                            showDividers: showLineDivider,
                            dividerIndent: 16.0,
                            children: <Widget>[
                              if (isGroupOrChannelAdmin &&
                                  (admin.canBanUsers ||
                                      admin.canManageAdmins ||
                                      admin.canInvite))
                                ExteraSettingsRow(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  icon: 'profile',
                                  title: 'Join Requests',
                                  subtitle: admin.pendingRequestsCount > 0
                                      ? '${admin.pendingRequestsCount} pending'
                                      : 'Review pending requests',
                                  trailing: admin.pendingRequestsCount > 0
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.accent,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            '${admin.pendingRequestsCount}',
                                            style: TextStyle(
                                              color: p.onAccent,
                                              fontSize: 11.2,
                                              fontWeight: FontWeight.w600,
                                              fontFamily: fontFamily,
                                            ),
                                          ),
                                        )
                                      : SolarIcon(
                                          'chevron_right',
                                          size: 17,
                                          color: p.iconSecondary,
                                        ),
                                  onTap: () => showChatAdminModal(
                                    context,
                                    store,
                                    info.peerId,
                                    initialTab: 6,
                                  ),
                                ),
                              if (isGroupOrChannelAdmin &&
                                  (admin.isChannel || admin.isMegagroup))
                                ExteraSettingsRow(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  icon: 'history',
                                  title: 'Admin Log',
                                  subtitle: 'Recent admin actions',
                                  trailing: SolarIcon(
                                    'chevron_right',
                                    size: 17,
                                    color: p.iconSecondary,
                                  ),
                                  onTap: () => showChatAdminModal(
                                    context,
                                    store,
                                    info.peerId,
                                    initialTab: 7,
                                  ),
                                ),
                              if (admin.canGetStatistics)
                                ExteraSettingsRow(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  icon: 'settings_data',
                                  title: 'Channel Statistics',
                                  subtitle: 'Growth, views & engagement',
                                  trailing: SolarIcon(
                                    'chevron_right',
                                    size: 17,
                                    color: p.iconSecondary,
                                  ),
                                  onTap: () => ChannelStatsModal.show(
                                    context,
                                    store,
                                    info.peerId,
                                  ),
                                ),
                            ],
                          ),
                        if (similarChannels.isNotEmpty)
                          ProfileSimilarChannelsStripCard(
                            store: store,
                            palette: p,
                            fontFamily: fontFamily,
                            cardRadius: cardRadius,
                            avatarCorners: config.avatarCorners,
                            channels: similarChannels,
                            onTapChannel: (ch) => store.openChat(ch.peerId),
                          ),
                        if (info.peerKind == 'user' &&
                            !isSelfPeer &&
                            !info.isContact)
                          ProfileAddToContactsCard(
                            palette: p,
                            fontFamily: fontFamily,
                            cardRadius: cardRadius,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            onTap: () => showPeerContactEditorDialog(
                              context,
                              store,
                              peerTitle: info.title,
                              phone: info.phone,
                              isEdit: false,
                            ),
                          ),
                        if (!inTopicMode &&
                            info.peerKind == 'group' &&
                            participants.isNotEmpty &&
                            participants.length <= 15)
                          ProfileInlineMembersCard(
                            store: store,
                            palette: p,
                            fontFamily: fontFamily,
                            cardRadius: cardRadius,
                            avatarCorners: config.avatarCorners,
                            members: participants,
                            canAddMembers: admin?.canInvite ?? false,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            onAddMembers: () => showChatAdminModal(
                              context,
                              store,
                              info.peerId,
                              initialTab: 1,
                            ),
                            onTapMember: (participant) => showPeerProfileModal(
                              context,
                              store,
                              peerId: participant.peerId,
                            ),
                          ),
                        if (visibleTabOrder.isNotEmpty)
                          ExteraSectionCard(
                            palette: p,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            radius: cardRadius,
                            showDividers: false,
                            children: <Widget>[
                              _SharedMediaSection(
                                store: store,
                                palette: p,
                                dividerStyle: config.dividerStyle,
                                transitionMode: config.transitionMode,
                                fontFamily: fontFamily,
                                avatarCorners: config.avatarCorners,
                                activeTab: _mediaTab,
                                tabSwitchDir: _tabSwitchDir,
                                peerId: info.peerId,
                                isSelf: isSelfPeer,
                                showMembersTab: showMembersTab,
                                showGiftsTab: showGiftsTab,
                                showMediaTab: showMediaTab,
                                showFilesTab: showFilesTab,
                                showLinksTab: showLinksTab,
                                showMusicTab: showMusicTab,
                                showVoiceTab: showVoiceTab,
                                showGifsTab: showGifsTab,
                                disableNumberRounding:
                                    config.disableNumberRounding,
                                newLoadingStyle: config.newLoadingStyle,
                                selectedGiftCollectionId:
                                    _selectedGiftCollectionId,
                                onSelectGiftCollection: (colId) => setState(
                                  () => _selectedGiftCollectionId = colId,
                                ),
                                canAddMembers: admin?.canInvite ?? false,
                                participants: participants,
                                items: mediaItemsFor(_tabKey(_mediaTab)),
                                onSelectTab: (tab, dir) {
                                  setState(() {
                                    _tabSwitchDir = dir;
                                    _mediaTab = tab;
                                  });
                                  if (tab == _SharedMediaTab.members) {
                                    store.loadChatParticipants(
                                      info.peerId,
                                      'recent',
                                    );
                                  } else if (tab == _SharedMediaTab.gifts) {
                                    store.loadStarGifts(peerId: info.peerId);
                                    store.starGiftCollectionsAction(
                                      <String, dynamic>{
                                        'action': 'load',
                                        'peerId': info.peerId.toString(),
                                      },
                                    );
                                  } else {
                                    _requestSharedMediaIfNeeded(
                                      info.peerId,
                                      _tabKey(tab),
                                      forceIfUnrequested: true,
                                    );
                                  }
                                },
                                onAddMembers: () => showChatAdminModal(
                                  context,
                                  store,
                                  info.peerId,
                                  initialTab: 1,
                                ),
                                onTapParticipant: (participant) =>
                                    showPeerProfileModal(
                                  context,
                                  store,
                                  peerId: participant.peerId,
                                ),
                              ),
                            ],
                          ),
                        if (canBlockPeer)
                          ExteraSectionCard(
                            palette: p,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            radius: cardRadius,
                            showDividers: false,
                            children: <Widget>[
                              ExteraDestructiveRow(
                                palette: p,
                                fontFamily: fontFamily,
                                icon: 'block',
                                title: isBlocked ? 'Unblock User' : 'Block User',
                                onTap: () => _togglePeerBlocked(info),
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

class _ProfileHeroHeader extends StatelessWidget {
  const _ProfileHeroHeader({
    required this.store,
    required this.info,
    required this.palette,
    required this.avatarCorners,
    required this.cardRadius,
    required this.actionsStyle,
    required this.transitionMode,
    required this.fontFamily,
    required this.actions,
    required this.onTapAvatar,
    this.avatarExpanded = false,
    this.onTapExpandedHero,
    this.onCollapseAvatar,
    this.heroStackKey,
    this.nameBadgesKey,
    this.statusBadgeKey,
    this.onTapEmojiStatus,
    this.onTapExteraBadge,
  });

  final ChatStore store;
  final PeerInfo info;
  final ExteraPalette palette;
  final double avatarCorners;
  final double cardRadius;
  final ProfileActionsStyle actionsStyle;
  final TransitionMode transitionMode;
  final String fontFamily;
  final List<_ProfileActionSpec> actions;
  final VoidCallback onTapAvatar;
  final bool avatarExpanded;
  final VoidCallback? onTapExpandedHero;
  final VoidCallback? onCollapseAvatar;
  final GlobalKey? heroStackKey;
  final GlobalKey? nameBadgesKey;
  final GlobalKey? statusBadgeKey;
  final VoidCallback? onTapEmojiStatus;
  final VoidCallback? onTapExteraBadge;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final peerTint = resolvePeerBackdropTint(store, info, info.colorIndex, p);
    final gifts = store.starGiftsFor(info.peerId);
    final giftPriority = prioritizeProfileGifts(gifts);
    final wornGift = info.wornCollectibleFromStatus
        ? wornCollectibleGiftFor(info)
        : null;
    final backdropGift = giftPriority.backdropGift;
    final badgeGift = wornGift ?? giftPriority.badgeGift;
    final orbitingGifts = giftPriority.orbitingGifts;
    final isSelf = info.peerId == store.session.selfId || info.isSelf;
    final animateGifts = store.coreSettings
        .isAnimationEnabled(PowerSavingBits.stickersPanel);

    final hasWornBackdrop = info.wornCollectibleId != 0 &&
        (info.wornCollectibleCenterColor != 0 ||
            info.wornCollectibleEdgeColor != 0);
    Color resolveRgb(int raw) =>
        (raw & 0xFF000000) == 0 ? Color(0xFF000000 | raw) : Color(raw);
    final Color? collectibleCenter;
    final Color? collectibleEdge;
    final int heroPatternDocId;
    final int heroPatternColor;
    if (hasWornBackdrop) {
      final rawC = info.wornCollectibleCenterColor != 0
          ? info.wornCollectibleCenterColor
          : info.wornCollectibleEdgeColor;
      final rawE = info.wornCollectibleEdgeColor != 0
          ? info.wornCollectibleEdgeColor
          : info.wornCollectibleCenterColor;
      collectibleCenter = resolveRgb(rawC);
      collectibleEdge = resolveRgb(rawE);
      heroPatternDocId = info.wornCollectiblePatternDocId != 0
          ? info.wornCollectiblePatternDocId
          : (backdropGift?.patternDocId ?? 0);
      heroPatternColor = info.wornCollectiblePatternColor != 0
          ? info.wornCollectiblePatternColor
          : (backdropGift?.backdropPattern ?? 0);
    } else if (backdropGift != null) {
      final rawC = backdropGift.backdropCenterColor != 0
          ? backdropGift.backdropCenterColor
          : backdropGift.backdropCenter;
      final rawE = backdropGift.backdropEdgeColor != 0
          ? backdropGift.backdropEdgeColor
          : backdropGift.backdropEdge;
      collectibleCenter = resolveRgb(rawC != 0 ? rawC : rawE);
      collectibleEdge = resolveRgb(rawE != 0 ? rawE : rawC);
      heroPatternDocId = info.wornCollectiblePatternDocId != 0
          ? info.wornCollectiblePatternDocId
          : backdropGift.patternDocId;
      heroPatternColor = info.wornCollectiblePatternColor != 0
          ? info.wornCollectiblePatternColor
          : backdropGift.backdropPattern;
    } else {
      collectibleCenter = null;
      collectibleEdge = null;
      heroPatternDocId = info.wornCollectiblePatternDocId;
      heroPatternColor = info.wornCollectiblePatternColor;
    }

    final hasCollectible = collectibleCenter != null && collectibleEdge != null;

    if (avatarExpanded) {
      return AnimatedSize(
        duration: ExteraMotion.duration(
          context,
          const Duration(milliseconds: 220),
        ),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: 250,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onTapExpandedHero ?? onTapAvatar,
                      child: ListenableBuilder(
                        listenable: Listenable.merge(<Listenable>[
                          store.peerPhotosTick,
                          store.avatarNotifier(info.peerId),
                        ]),
                        builder: (context, _) {
                          final photos = store.peerPhotosFor(info.peerId);
                          Uint8List? bytes;
                          if (photos.isNotEmpty) {
                            bytes = store.peerPhotoBytesFor(
                              info.peerId,
                              photos.first.photoId,
                            );
                          }
                          bytes ??= store.avatarFor(
                            info.peerId,
                            hasAvatar: info.hasAvatar,
                          );
                          if (bytes != null) {
                            return Image.memory(
                              bytes,
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.high,
                              gaplessPlayback: true,
                            );
                          }
                          return DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: const Alignment(0, -0.3),
                                radius: 1.1,
                                colors: <Color>[
                                  collectibleCenter ?? peerTint,
                                  collectibleEdge ??
                                      Color.lerp(
                                        peerTint,
                                        Colors.black,
                                        0.42,
                                      )!,
                                ],
                              ),
                            ),
                            child: Center(
                              child: Text(
                                info.initials,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.90),
                                  fontSize: 56.0,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const <double>[0.0, 0.45, 1.0],
                          colors: <Color>[
                            Colors.black.withValues(alpha: 0.16),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.78),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (onCollapseAvatar != null)
                    Positioned(
                      top: 10,
                      right: 10,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onCollapseAvatar,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.42),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                                width: 0.75,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: const SolarIcon(
                              'back',
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        KeyedSubtree(
                          key: nameBadgesKey,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Flexible(
                                child: Text.rich(
                                  TextSpan(
                                    children: buildAppleEmojiSpans(
                                      info.title,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 18.0,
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
                              const SizedBox(width: 5),
                              PeerBadgesRow(
                                store: store,
                                peerId: info.peerId,
                                peerTitle: info.title,
                                size: 16.0,
                                isVerified: info.isVerified,
                                isPremium: info.isPremium,
                                isScam: info.isScam,
                                isFake: info.isFake,
                                isChannel: info.peerKind == 'channel',
                                emojiStatusDocId: info.emojiStatusDocId,
                                color: Colors.white,
                                onTapEmojiStatus: onTapEmojiStatus,
                                onTapExteraBadge: onTapExteraBadge,
                              ),
                            ],
                          ),
                        ),
                        ValueListenableBuilder<
                            ({bool isOnline, String onlineText})>(
                          valueListenable: store.onlineNotifier(info.peerId),
                          builder: (context, _, __) {
                            final isOnline = store.isPeerOnline(
                              info.peerId,
                              fallback: info.isOnline,
                            );
                            final subtitle = store.onlineTextFor(
                              info.peerId,
                              fallback: info.subtitle,
                            );
                            if (subtitle.isEmpty &&
                                info.starsRatingLevel == 0) {
                              return const SizedBox.shrink();
                            }
                            final onlineVisual =
                                isOnline || subtitle == 'online';
                            return Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (info.starsRatingLevel != 0) ...<Widget>[
                                    TelegramStarLevelBadge(
                                      level: info.starsRatingLevel,
                                      accentColor: p.accent,
                                      fontFamily: fontFamily,
                                      overColoredCover: true,
                                      coverTintColor: collectibleEdge,
                                      onTap: () => showStarRatingModal(
                                        context,
                                        palette: p,
                                        peerInfo: info,
                                        fontFamily: fontFamily,
                                        config: store.config,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                  ],
                                  if (subtitle.isNotEmpty)
                                    Flexible(
                                      child: Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: onlineVisual
                                              ? Colors.white
                                              : Colors.white
                                                  .withValues(alpha: 0.80),
                                          fontSize: 12.2,
                                          fontWeight: onlineVisual
                                              ? FontWeight.w500
                                              : FontWeight.w400,
                                          fontFamily: fontFamily,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
              child: Column(
                children: <Widget>[
                  _ProfileActionsSection(
                    palette: p,
                    style: actionsStyle,
                    cardRadius: cardRadius,
                    transitionMode: transitionMode,
                    fontFamily: fontFamily,
                    actions: actions,
                    overHero: false,
                  ),
                  if (isSelf) ...<Widget>[
                    const SizedBox(height: 10),
                    ProfileBalancePill(
                      tonNano: store.walletState.balanceNano,
                      fontFamily: fontFamily,
                      onTap: () => showWalletModal(context, store),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    return ClipRect(
      child: Stack(
        key: heroStackKey,
        children: <Widget>[
          Positioned.fill(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (hasCollectible)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.35),
                        radius: 1.05,
                        colors: <Color>[
                          collectibleCenter.withValues(alpha: 1.0),
                          collectibleEdge.withValues(alpha: 1.0),
                        ],
                      ),
                    ),
                  )
                else ...<Widget>[
                  ValueListenableBuilder<int>(
                    valueListenable: store.avatarNotifier(info.peerId),
                    builder: (context, _, __) {
                      final avatarBytes = store.avatarFor(
                        info.peerId,
                        hasAvatar: info.hasAvatar,
                      );
                      if (avatarBytes == null) {
                        return const SizedBox.shrink();
                      }
                      return Opacity(
                        opacity: p.isDark ? 0.24 : 0.16,
                        child: ImageFiltered(
                          imageFilter: ui.ImageFilter.blur(
                            sigmaX: 34,
                            sigmaY: 34,
                            tileMode: TileMode.clamp,
                          ),
                          child: Transform.scale(
                            scale: 1.24,
                            child: Image.memory(
                              avatarBytes,
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.low,
                              gaplessPlayback: true,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const <double>[0.0, 0.74, 1.0],
                        colors: <Color>[
                          peerTint.withValues(alpha: p.isDark ? 0.26 : 0.16),
                          p.settingsCanvas.withValues(alpha: 0.72),
                          p.settingsCanvas,
                        ],
                      ),
                    ),
                  ),
                ],
                if (heroPatternDocId != 0)
                  TelegramProfileAvatarPatternOverlay(
                    store: store,
                    patternDocId: heroPatternDocId,
                    patternColor: heroPatternColor != 0
                        ? resolveRgb(heroPatternColor)
                        : (p.isDark ? Colors.white : peerTint),
                    avatarSize: 88,
                    avatarTop: 26,
                    scrollProgress: 0.0,
                  )
                else if (info.profileBackgroundEmojiId != 0)
                  ProfileBackgroundEmojiLayer(
                    store: store,
                    emojiId: info.profileBackgroundEmojiId,
                    heroCenter: collectibleCenter ?? peerTint,
                    heroEdge: p.settingsCanvas,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 26, 12, 10),
            child: Column(
              children: <Widget>[
                SizedBox(
                  width: 88,
                  height: 88,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: <Widget>[
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: onTapAvatar,
                          child: Tooltip(
                            message: 'Expand profile photo',
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: <Widget>[
                                Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      avatarCorners >= 28.0
                                          ? 45.0
                                          : (avatarCorners.clamp(0.0, 28.0) *
                                              88.0 /
                                              56.0),
                                    ),
                                    boxShadow: <BoxShadow>[
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: p.isDark ? 0.28 : 0.14,
                                        ),
                                        blurRadius: 18,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: PeerAvatar(
                                    size: 88,
                                    colorIndex: info.colorIndex,
                                    initials: info.initials,
                                    avatarCorners: avatarCorners,
                                    store: store,
                                    peerId: info.peerId,
                                    hasAvatar: info.hasAvatar,
                                  ),
                                ),
                                ValueListenableBuilder<
                                    ({bool isOnline, String onlineText})>(
                                  valueListenable:
                                      store.onlineNotifier(info.peerId),
                                  builder: (context, _, __) {
                                    final isOnline = store.isPeerOnline(
                                      info.peerId,
                                      fallback: info.isOnline,
                                    );
                                    if (!isOnline) {
                                      return const SizedBox.shrink();
                                    }
                                    return Positioned(
                                      right: 3,
                                      bottom: 3,
                                      child: Container(
                                        width: 18,
                                        height: 18,
                                        decoration: BoxDecoration(
                                          color: p.onlineDot,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: p.settingsCanvas,
                                            width: 3.0,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: badgeGift != null ? 34 : 10),
                KeyedSubtree(
                  key: nameBadgesKey,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                info.title,
                                style: TextStyle(
                                  color: hasCollectible
                                      ? Colors.white
                                      : p.textPrimary,
                                  fontSize: 17.0,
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
                        const SizedBox(width: 5),
                        PeerBadgesRow(
                          store: store,
                          peerId: info.peerId,
                          peerTitle: info.title,
                          size: 16.0,
                          emojiStatusKey: statusBadgeKey,
                          isVerified: info.isVerified,
                          isPremium: info.isPremium,
                          isScam: info.isScam,
                          isFake: info.isFake,
                          isChannel: info.peerKind == 'channel',
                          emojiStatusDocId: info.emojiStatusDocId,
                          color: hasCollectible ? Colors.white : p.accent,
                          onTapEmojiStatus: onTapEmojiStatus,
                          onTapExteraBadge: onTapExteraBadge,
                        ),
                      ],
                    ),
                  ),
                ),
                ValueListenableBuilder<({bool isOnline, String onlineText})>(
                  valueListenable: store.onlineNotifier(info.peerId),
                  builder: (context, _, __) {
                    final isGroupOrChannel =
                        info.peerKind == 'group' || info.peerKind == 'channel';
                    final isOnline = store.isPeerOnline(
                      info.peerId,
                      fallback: info.isOnline,
                    );
                    final subtitle = (isGroupOrChannel && info.membersCount > 0)
                        ? '${formatGroupedInt(info.membersCount)} ${info.peerKind == 'channel' ? (info.membersCount == 1 ? 'subscriber' : 'subscribers') : (info.membersCount == 1 ? 'member' : 'members')}'
                        : store.onlineTextFor(
                            info.peerId,
                            fallback: info.subtitle,
                          );
                    if (subtitle.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          if (info.starsRatingLevel != 0) ...<Widget>[
                            TelegramStarLevelBadge(
                              level: info.starsRatingLevel,
                              accentColor: p.accent,
                              fontFamily: fontFamily,
                              overColoredCover: hasCollectible,
                              coverTintColor: collectibleEdge,
                              onTap: () => showStarRatingModal(
                                context,
                                palette: p,
                                peerInfo: info,
                                fontFamily: fontFamily,
                                config: store.config,
                              ),
                            ),
                            const SizedBox(width: 5),
                          ],
                          Flexible(
                            child: Text(
                              subtitle,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: hasCollectible
                                    ? ((isOnline || subtitle == 'online')
                                        ? Colors.white
                                        : Colors.white.withValues(alpha: 0.80))
                                    : ((isOnline || subtitle == 'online')
                                        ? p.onlineDot
                                        : p.textSecondary),
                                fontSize: 12.5,
                                fontWeight: (isOnline || subtitle == 'online')
                                    ? FontWeight.w500
                                    : FontWeight.w400,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                _ProfileActionsSection(
                  palette: p,
                  style: actionsStyle,
                  cardRadius: cardRadius,
                  transitionMode: transitionMode,
                  fontFamily: fontFamily,
                  actions: actions,
                  overHero: hasCollectible,
                ),
                if (isSelf) ...<Widget>[
                  const SizedBox(height: 10),
                  ProfileBalancePill(
                    tonNano: store.walletState.balanceNano,
                    fontFamily: fontFamily,
                    onTap: () => showWalletModal(context, store),
                  ),
                ],
              ],
            ),
          ),
          if (orbitingGifts.isNotEmpty)
            Positioned.fill(
              child: TelegramOrbitingGiftsLayer(
                gifts: orbitingGifts,
                store: store,
                avatarSize: 88,
                avatarTop: 26,
                centerColor: collectibleCenter ?? peerTint,
                edgeColor: collectibleEdge ?? p.settingsCanvas,
                scrollProgress: 0.0,
                animate: animateGifts,
                surfaceKey: 'panel_orbit:${info.peerId}',
                onTapGift: (g) => StarGiftDetailModal.show(
                  context,
                  store,
                  g,
                  peerId: info.peerId,
                  isOwner: isSelf,
                ),
              ),
            ),
          if (badgeGift != null &&
              heroStackKey != null &&
              statusBadgeKey != null &&
              nameBadgesKey != null)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final badgeMaxW = math.min(
                    172.0,
                    math.max(92.0, w - 20.0),
                  );
                  return AnchoredProfileGiftBadge(
                    heroKey: heroStackKey!,
                    statusIconKey: statusBadgeKey!,
                    fallbackRowKey: nameBadgesKey!,
                    gift: badgeGift,
                    fontFamily: fontFamily,
                    maxWidth: badgeMaxW,
                    minTop: 12.0,
                    gap: 5.0,
                    syncToken:
                        '${info.peerId}_${info.title}_${info.emojiStatusDocId}_${badgeGift.id}_${w.round()}',
                    onTap: () => StarGiftDetailModal.show(
                      context,
                      store,
                      badgeGift,
                      peerId: info.peerId,
                      isOwner: isSelf,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ProfileActionSpec {
  const _ProfileActionSpec({
    this.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final GlobalKey? key;
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
}

class _ProfileActionsSection extends StatelessWidget {
  const _ProfileActionsSection({
    required this.palette,
    required this.style,
    required this.cardRadius,
    required this.transitionMode,
    required this.fontFamily,
    required this.actions,
    this.overHero = false,
  });

  final ExteraPalette palette;
  final ProfileActionsStyle style;
  final double cardRadius;
  final TransitionMode transitionMode;
  final String fontFamily;
  final List<_ProfileActionSpec> actions;
  final bool overHero;

  @override
  Widget build(BuildContext context) {
    if (style == ProfileActionsStyle.classicTiles) {
      return Container(
        decoration: BoxDecoration(
          color: overHero
              ? Colors.black.withValues(alpha: 0.22)
              : palette.settingsCard.withValues(
                  alpha: palette.isDark ? 0.72 : 0.84,
                ),
          borderRadius: BorderRadius.circular(cardRadius),
        ),
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        child: Row(
          children: <Widget>[
            for (var i = 0; i < actions.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 3),
              Expanded(
                child: _ClassicActionTile(
                  key: actions[i].key,
                  palette: palette,
                  spec: actions[i],
                  fontFamily: fontFamily,
                  overHero: overHero,
                ),
              ),
            ],
          ],
        ),
      );
    }

    final gap = actions.length >= 5 ? 4.0 : 8.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (var i = 0; i < actions.length; i++) ...<Widget>[
          if (i > 0) SizedBox(width: gap),
          Expanded(
            child: _ExpressiveActionPill(
              key: actions[i].key,
              palette: palette,
              spec: actions[i],
              transitionMode: transitionMode,
              fontFamily: fontFamily,
              overHero: overHero,
            ),
          ),
        ],
      ],
    );
  }
}

class _ExpressiveActionPill extends StatefulWidget {
  const _ExpressiveActionPill({
    super.key,
    required this.palette,
    required this.spec,
    required this.transitionMode,
    required this.fontFamily,
    this.overHero = false,
  });

  final ExteraPalette palette;
  final _ProfileActionSpec spec;
  final TransitionMode transitionMode;
  final String fontFamily;
  final bool overHero;

  @override
  State<_ExpressiveActionPill> createState() => _ExpressiveActionPillState();
}

class _ExpressiveActionPillState extends State<_ExpressiveActionPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _radiusCtrl;
  bool _hovered = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _radiusCtrl = AnimationController(
      vsync: this,
      value: 20.0,
      lowerBound: 10.0,
      upperBound: 22.0,
    );
  }

  @override
  void dispose() {
    _radiusCtrl.dispose();
    super.dispose();
  }

  void _animateRadius() {
    final target = _pressed ? 12.0 : (_hovered ? 17.0 : 20.0);
    if (widget.transitionMode == TransitionMode.spring) {
      final sim = SpringSimulation(
        Material3Tokens.fastSpatial.toDescription(),
        _radiusCtrl.value,
        target,
        0.0,
      );
      _radiusCtrl.animateWith(sim);
    } else {
      _radiusCtrl.animateTo(
        target,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final active = widget.spec.active;
    final Color bgColor;
    final Color fgColor;
    final Color labelColor;
    if (widget.overHero) {
      bgColor = active
          ? Colors.white.withValues(alpha: 0.28)
          : (_hovered
              ? Colors.white.withValues(alpha: 0.22)
              : Colors.black.withValues(alpha: 0.22));
      fgColor = Colors.white;
      labelColor = Colors.white;
    } else {
      bgColor = active
          ? p.accentSoft
          : (_hovered
              ? Color.lerp(p.settingsCard, p.accent, 0.10)!
              : p.settingsCard.withValues(alpha: p.isDark ? 0.72 : 0.84));
      fgColor = active ? p.accent : (_hovered ? p.accent : p.textPrimary);
      labelColor =
          active ? p.accent : (_hovered ? p.textPrimary : p.textSecondary);
    }
    final bevelColor = Colors.white.withValues(
      alpha: widget.overHero ? 0.22 : (p.isDark ? 0.09 : 0.45),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        _hovered = true;
        _animateRadius();
        setState(() {});
      },
      onExit: (_) {
        _hovered = false;
        _pressed = false;
        _animateRadius();
        setState(() {});
      },
      child: ExteraSpringTap(
        pressScale: 0.94,
        onTap: widget.spec.onTap,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) {
            _pressed = true;
            _animateRadius();
            setState(() {});
          },
          onPointerUp: (_) {
            _pressed = false;
            _animateRadius();
            setState(() {});
          },
          onPointerCancel: (_) {
            _pressed = false;
            _animateRadius();
            setState(() {});
          },
          child: AnimatedBuilder(
            animation: _radiusCtrl,
            builder: (context, child) {
              final r = _radiusCtrl.value.clamp(10.0, 22.0);
              return ClipRRect(
                borderRadius: BorderRadius.circular(r),
                child: Container(
                  height: 58.0,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(r),
                    border: Border.all(
                      color: bevelColor,
                      width: 0.75,
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      Positioned(
                        top: 0,
                        left: r * 0.45,
                        right: r * 0.45,
                        height: 0.85,
                        child: IgnorePointer(
                          child: ColoredBox(
                            color: Colors.white.withValues(
                              alpha: widget.overHero
                                  ? 0.26
                                  : (p.isDark ? 0.12 : 0.55),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.0),
                        child: child,
                      ),
                    ],
                  ),
                ),
              );
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                SolarIcon(
                  widget.spec.icon,
                  size: 18,
                  color: fgColor,
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.spec.label,
                    maxLines: 1,
                    softWrap: false,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: labelColor,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      height: 1.1,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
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
}

class _TopicInfoHeaderCard extends StatefulWidget {
  const _TopicInfoHeaderCard({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.forumPeerId,
    required this.groupTitle,
    required this.topic,
    required this.isMuted,
    required this.onToggleMute,
    required this.onViewGroupInfo,
    required this.onOpenGroupModal,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final int forumPeerId;
  final String groupTitle;
  final ForumTopicItem topic;
  final bool isMuted;
  final VoidCallback onToggleMute;
  final VoidCallback onViewGroupInfo;
  final VoidCallback onOpenGroupModal;

  @override
  State<_TopicInfoHeaderCard> createState() => _TopicInfoHeaderCardState();
}

class _TopicInfoHeaderCardState extends State<_TopicInfoHeaderCard> {
  static const List<Color> _topicPalette = <Color>[
    Color(0xFF6FB9F0),
    Color(0xFFFFD67E),
    Color(0xFFCB86DB),
    Color(0xFF8EEE98),
    Color(0xFFFF93B2),
    Color(0xFFFB6F5F),
  ];

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final t = widget.topic;
    final topicColor = t.isGeneral
        ? p.accent
        : _topicPalette[t.colorId.abs() % _topicPalette.length];
    final letter = t.title.trim().isNotEmpty
        ? t.title.trim().characters.first.toUpperCase()
        : '#';

    Widget iconWidget;
    if (t.isGeneral) {
      iconWidget = Text(
        '#',
        style: TextStyle(
          color: topicColor,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          height: 1.0,
          fontFamily: widget.fontFamily,
        ),
      );
    } else if (t.iconId != 0) {
      iconWidget = AnimatedCustomEmoji(
        store: widget.store,
        docId: t.iconId,
        fallbackEmoji: letter,
        size: 26,
        animate: widget.store.coreSettings
            .isAnimationEnabled(PowerSavingBits.emojiChat),
        color: topicColor,
      );
    } else {
      iconWidget = Text(
        letter,
        style: TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          height: 1.0,
          fontFamily: widget.fontFamily,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.settingsCard,
          borderRadius: BorderRadius.circular(widget.cardRadius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: (t.isGeneral || t.iconId != 0)
                        ? topicColor.withValues(alpha: 0.16)
                        : topicColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: iconWidget,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                children: buildAppleEmojiSpans(
                                  t.title.isNotEmpty ? t.title : 'Topic',
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: widget.fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (t.closed) ...<Widget>[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: p.danger.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Closed',
                                style: TextStyle(
                                  color: p.danger,
                                  fontSize: 10.2,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: widget.fontFamily,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.groupTitle.isNotEmpty
                            ? 'Topic in ${widget.groupTitle}'
                            : 'Forum Topic',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.2,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    height: 36,
                    radius: 12,
                    icon: widget.isMuted ? 'unmute' : 'mute',
                    label: widget.isMuted ? 'Unmute' : 'Mute',
                    onTap: widget.onToggleMute,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    height: 36,
                    radius: 12,
                    icon: 'group',
                    label: 'Group',
                    onTap: widget.onViewGroupInfo,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onOpenGroupModal,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      SolarIcon('external', size: 13, color: p.accent),
                      const SizedBox(width: 5),
                      Text(
                        'Open Group Profile',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 12.0,
                          fontWeight: FontWeight.w600,
                          fontFamily: widget.fontFamily,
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
    );
  }
}

class _ClassicActionTile extends StatefulWidget {
  const _ClassicActionTile({
    super.key,
    required this.palette,
    required this.spec,
    required this.fontFamily,
    this.overHero = false,
  });

  final ExteraPalette palette;
  final _ProfileActionSpec spec;
  final String fontFamily;
  final bool overHero;

  @override
  State<_ClassicActionTile> createState() => _ClassicActionTileState();
}

class _ClassicActionTileState extends State<_ClassicActionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final active = widget.spec.active;
    final bgColor = widget.overHero
        ? (active
            ? Colors.white.withValues(alpha: 0.24)
            : (_hovered
                ? Colors.white.withValues(alpha: 0.16)
                : Colors.transparent))
        : (active ? p.accentSoft : (_hovered ? p.hoverRow : Colors.transparent));
    final fgColor = widget.overHero
        ? Colors.white
        : (active ? p.accent : p.textPrimary);
    final iconColor = widget.overHero
        ? Colors.white
        : (active ? p.accent : p.textSecondary);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.96,
        onTap: widget.spec.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          height: 56.0,
          padding: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(13.0),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SolarIcon(
                widget.spec.icon,
                size: 19,
                color: iconColor,
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.spec.label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: fgColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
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

class _InlineActionIconButton extends StatefulWidget {
  const _InlineActionIconButton({
    super.key,
    required this.tooltip,
    required this.palette,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_InlineActionIconButton> createState() =>
      _InlineActionIconButtonState();
}

class _InlineActionIconButtonState extends State<_InlineActionIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Tooltip(
          message: widget.tooltip,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered ? widget.palette.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _SelectableBioRow extends StatefulWidget {
  const _SelectableBioRow({
    required this.palette,
    required this.label,
    required this.value,
    required this.fontFamily,
    required this.copied,
    required this.onCopy,
    this.onTap,
  });

  final ExteraPalette palette;
  final String label;
  final String value;
  final String fontFamily;
  final bool copied;
  final VoidCallback onCopy;
  final VoidCallback? onTap;

  @override
  State<_SelectableBioRow> createState() => _SelectableBioRowState();
}

class _SelectableBioRowState extends State<_SelectableBioRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          widget.value,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.0,
                            fontWeight: FontWeight.w400,
                            height: 1.34,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        height: 1.2,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (widget.copied)
                Container(
                  key: const ValueKey<String>('bio_copied'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon('check', size: 13, color: p.accent),
                      const SizedBox(width: 4),
                      Text(
                        'Copied',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.0,
                          fontWeight: FontWeight.w600,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                )
              else
                AnimatedOpacity(
                  opacity: _hovered ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 120),
                  child: _InlineActionIconButton(
                    key: const ValueKey<String>('bio_copy_btn'),
                    tooltip: 'Copy ${widget.label.toLowerCase()}',
                    palette: p,
                    onTap: widget.onCopy,
                    child: SolarIcon(
                      'copy',
                      size: 15,
                      color: p.iconSecondary,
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

class _HeaderIconButton extends StatefulWidget {
  const _HeaderIconButton({
    super.key,
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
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
        child: Tooltip(
          message: widget.tooltip,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 18,
              color: _hovered ? p.iconPrimary : p.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _SharedMediaSection extends StatelessWidget {
  const _SharedMediaSection({
    required this.store,
    required this.palette,
    required this.dividerStyle,
    required this.transitionMode,
    required this.fontFamily,
    required this.avatarCorners,
    required this.activeTab,
    required this.tabSwitchDir,
    required this.peerId,
    required this.isSelf,
    required this.showMembersTab,
    required this.showGiftsTab,
    this.showMediaTab = true,
    this.showFilesTab = true,
    this.showLinksTab = true,
    this.showMusicTab = true,
    this.showVoiceTab = true,
    this.showGifsTab = true,
    required this.disableNumberRounding,
    required this.newLoadingStyle,
    required this.selectedGiftCollectionId,
    required this.onSelectGiftCollection,
    required this.canAddMembers,
    required this.participants,
    required this.items,
    required this.onSelectTab,
    required this.onAddMembers,
    required this.onTapParticipant,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final DividerStyle dividerStyle;
  final TransitionMode transitionMode;
  final String fontFamily;
  final double avatarCorners;
  final _SharedMediaTab activeTab;
  final int tabSwitchDir;
  final int peerId;
  final bool isSelf;
  final bool showMembersTab;
  final bool showGiftsTab;
  final bool showMediaTab;
  final bool showFilesTab;
  final bool showLinksTab;
  final bool showMusicTab;
  final bool showVoiceTab;
  final bool showGifsTab;
  final bool disableNumberRounding;
  final bool newLoadingStyle;
  final int selectedGiftCollectionId;
  final ValueChanged<int> onSelectGiftCollection;
  final bool canAddMembers;
  final List<ChatParticipantItem> participants;
  final List<ChatMessage> items;
  final void Function(_SharedMediaTab tab, int dir) onSelectTab;
  final VoidCallback onAddMembers;
  final ValueChanged<ChatParticipantItem> onTapParticipant;

  static const List<({
    _SharedMediaTab tab,
    String label,
    String icon,
    String emptyTitle,
  })> _tabs = <({
    _SharedMediaTab tab,
    String label,
    String icon,
    String emptyTitle,
  })>[
    (
      tab: _SharedMediaTab.members,
      label: 'Members',
      icon: 'group',
      emptyTitle: 'No members loaded',
    ),
    (
      tab: _SharedMediaTab.media,
      label: 'Media',
      icon: 'photo',
      emptyTitle: 'No shared media',
    ),
    (
      tab: _SharedMediaTab.files,
      label: 'Files',
      icon: 'file',
      emptyTitle: 'No shared files',
    ),
    (
      tab: _SharedMediaTab.links,
      label: 'Links',
      icon: 'link',
      emptyTitle: 'No shared links',
    ),
    (
      tab: _SharedMediaTab.music,
      label: 'Music',
      icon: 'settings_sounds',
      emptyTitle: 'No music files',
    ),
    (
      tab: _SharedMediaTab.voice,
      label: 'Voice',
      icon: 'voice',
      emptyTitle: 'No voice messages',
    ),
    (
      tab: _SharedMediaTab.gifs,
      label: 'GIFs',
      icon: 'gif',
      emptyTitle: 'No GIFs',
    ),
    (
      tab: _SharedMediaTab.gifts,
      label: 'Gifts',
      icon: 'gift',
      emptyTitle: 'No Star Gifts',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final visibleTabs = _tabs.where((e) {
      return switch (e.tab) {
        _SharedMediaTab.members => showMembersTab,
        _SharedMediaTab.media => showMediaTab,
        _SharedMediaTab.files => showFilesTab,
        _SharedMediaTab.links => showLinksTab,
        _SharedMediaTab.music => showMusicTab,
        _SharedMediaTab.voice => showVoiceTab,
        _SharedMediaTab.gifs => showGifsTab,
        _SharedMediaTab.gifts => showGiftsTab,
      };
    }).toList(growable: false);
    if (visibleTabs.isEmpty) {
      return const SizedBox.shrink();
    }
    final activeSpec = visibleTabs.firstWhere(
      (e) => e.tab == activeTab,
      orElse: () => visibleTabs.first,
    );
    final isMembersTab = activeTab == _SharedMediaTab.members;
    final isGiftsTab = activeTab == _SharedMediaTab.gifts;
    final peerGiftsAll = store.starGiftsFor(peerId);
    final giftThumbDocIds = peerGiftsAll
        .where((g) => g.docId != 0)
        .take(1)
        .map((g) => g.docId)
        .toList(growable: false);
    final allGifts = isGiftsTab ? peerGiftsAll : const <StarGiftItem>[];
    final visibleGifts = isGiftsTab
        ? (isSelf
            ? allGifts.where((g) => !g.refunded).toList(growable: false)
            : allGifts.where((g) => !g.hidden && !g.refunded).toList(growable: false))
        : const <StarGiftItem>[];
    final giftBaseList = visibleGifts.isNotEmpty || isSelf ? visibleGifts : allGifts;
    final giftCollections = isGiftsTab
        ? store.starGiftCollectionsFor(peerId)
        : const <StarGiftCollectionItem>[];
    final filteredGifts = selectedGiftCollectionId == 0
        ? giftBaseList
        : giftBaseList
            .where((g) => g.collectionIds.contains(selectedGiftCollectionId))
            .toList(growable: false);
    final isEmpty = isMembersTab
        ? participants.isEmpty
        : (isGiftsTab
            ? (filteredGifts.isEmpty && giftCollections.isEmpty && !isSelf)
            : items.isEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SlidingMediaTabBar(
          palette: p,
          tabs: visibleTabs,
          activeTab: activeTab,
          transitionMode: transitionMode,
          fontFamily: fontFamily,
          store: store,
          giftThumbDocIds: giftThumbDocIds,
          onSelectTab: (tab) {
            final oldIdx = visibleTabs.indexWhere((e) => e.tab == activeTab);
            final newIdx = visibleTabs.indexWhere((e) => e.tab == tab);
            final dir = (oldIdx >= 0 && newIdx >= 0 && newIdx != oldIdx)
                ? (newIdx > oldIdx ? 1 : -1)
                : tabSwitchDir;
            onSelectTab(tab, dir);
          },
        ),
        if (isMembersTab && canAddMembers)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Row(
              children: <Widget>[
                Text(
                  participants.isEmpty
                      ? 'Members'
                      : '${formatGroupedInt(participants.length)} ${participants.length == 1 ? 'member' : 'members'}',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const Spacer(),
                _CompactHeaderPillButton(
                  palette: p,
                  icon: 'add',
                  label: 'Add Members',
                  fontFamily: fontFamily,
                  onTap: onAddMembers,
                ),
              ],
            ),
          ),
        ClipRect(
          child: AnimatedSwitcher(
            duration: ExteraMotion.duration(
              context,
              const Duration(milliseconds: 200),
            ),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) {
              final targetKey = isEmpty
                  ? '${activeTab.name}:empty'
                  : '${activeTab.name}:items';
              final isIncoming = child.key == ValueKey<String>(targetKey);
              final beginOffset = Offset(
                isIncoming ? tabSwitchDir * 0.06 : -tabSwitchDir * 0.06,
                0.0,
              );
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: beginOffset,
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: isEmpty
                ? Padding(
                    key: ValueKey<String>('${activeTab.name}:empty'),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          alignment: Alignment.center,
                          child: SolarIcon(
                            activeSpec.icon,
                            size: 22,
                            color: p.accent,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          activeSpec.emptyTitle,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isMembersTab
                              ? 'Group members will appear here once loaded'
                              : (isGiftsTab
                                  ? 'Gifts displayed on this profile will appear here'
                                  : 'Shared items in this chat will appear here'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 11.5,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  )
                : KeyedSubtree(
                    key: ValueKey<String>('${activeTab.name}:items'),
                    child: _buildTabContent(
                      context,
                      giftBaseList: giftBaseList,
                      giftCollections: giftCollections,
                      filteredGifts: filteredGifts,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabContent(
    BuildContext context, {
    required List<StarGiftItem> giftBaseList,
    required List<StarGiftCollectionItem> giftCollections,
    required List<StarGiftItem> filteredGifts,
  }) {
    switch (activeTab) {
      case _SharedMediaTab.members:
        return _buildRowList(
          children: <Widget>[
            for (final member in participants)
              _PanelMemberRow(
                store: store,
                palette: palette,
                member: member,
                avatarCorners: avatarCorners,
                fontFamily: fontFamily,
                onTap: () => onTapParticipant(member),
              ),
          ],
        );
      case _SharedMediaTab.media:
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
            childAspectRatio: 1.0,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final msg = items[index];
            return _MediaGridTile(
              store: store,
              palette: palette,
              message: msg,
              isVideo: msg.mediaType == 'video' || msg.mediaType == 'round',
              fontFamily: fontFamily,
              onTap: () => showMediaViewerDialog(
                context,
                store,
                initialMessage: msg,
                galleryMessages: items,
              ),
            );
          },
        );
      case _SharedMediaTab.gifs:
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
            childAspectRatio: 1.0,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final msg = items[index];
            return _MediaGridTile(
              store: store,
              palette: palette,
              message: msg,
              isVideo: false,
              isGif: true,
              fontFamily: fontFamily,
              onTap: () => showMediaViewerDialog(
                context,
                store,
                initialMessage: msg,
                galleryMessages: items,
              ),
            );
          },
        );
      case _SharedMediaTab.files:
        return _buildRowList(
          children: <Widget>[
            for (final msg in items)
              _SharedFileRow(
                palette: palette,
                message: msg,
                newLoadingStyle: store.config.newLoadingStyle,
                fontFamily: fontFamily,
                onTap: () {
                  if (msg.localFilePath.isNotEmpty) {
                    store.saveMediaToDownloads(msg);
                  } else if (!msg.isDownloading) {
                    store.downloadMedia(msg);
                  }
                },
              ),
          ],
        );
      case _SharedMediaTab.links:
        return _buildRowList(
          children: <Widget>[
            for (final msg in items)
              _SharedLinkRow(
                palette: palette,
                message: msg,
                fontFamily: fontFamily,
                onOpenUrl: (url) {
                  if (url.isNotEmpty) {
                    unawaited(
                      openExternalUrl(url).then((ok) {
                        if (!ok) {
                          Clipboard.setData(ClipboardData(text: url));
                          store.showToast('Link copied');
                        }
                      }),
                    );
                  }
                },
              ),
          ],
        );
      case _SharedMediaTab.music:
        return ValueListenableBuilder<VoicePlaybackState?>(
          valueListenable: store.voicePlaybackNotifier,
          builder: (context, vp, _) => _buildRowList(
            children: <Widget>[
              for (final msg in items)
                _PanelMusicRow(
                  palette: palette,
                  message: msg,
                  voicePlayback: vp,
                  fontFamily: fontFamily,
                  onTap: () => store.playAudioFromPlaylist(msg),
                ),
            ],
          ),
        );
      case _SharedMediaTab.voice:
        return ValueListenableBuilder<VoicePlaybackState?>(
          valueListenable: store.voicePlaybackNotifier,
          builder: (context, vp, _) => _buildRowList(
            children: <Widget>[
              for (final msg in items)
                _SharedVoiceRow(
                  palette: palette,
                  message: msg,
                  voicePlayback: vp,
                  fontFamily: fontFamily,
                  onTap: () => store.toggleVoicePlayPause(msg),
                ),
            ],
          ),
        );
      case _SharedMediaTab.gifts:
        final animateGifts = store.coreSettings
            .isAnimationEnabled(PowerSavingBits.stickersPanel);
        final showCollectionStrip = giftCollections.isNotEmpty || isSelf;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showCollectionStrip)
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                  children: <Widget>[
                    ProfileGiftCollectionChip(
                      store: store,
                      label: 'All Gifts',
                      selected: selectedGiftCollectionId == 0,
                      palette: palette,
                      fontFamily: fontFamily,
                      animate: animateGifts,
                      onTap: () => onSelectGiftCollection(0),
                    ),
                    for (final col in giftCollections)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: ProfileGiftCollectionChip(
                          store: store,
                          label: col.title,
                          iconDocId: col.iconDocId,
                          selected:
                              selectedGiftCollectionId == col.collectionId,
                          palette: palette,
                          fontFamily: fontFamily,
                          animate: animateGifts,
                          onTap: () =>
                              onSelectGiftCollection(col.collectionId),
                        ),
                      ),
                    if (isSelf)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ProfileAddCollectionButton(
                          palette: palette,
                          fontFamily: fontFamily,
                          onTap: () => showStarGiftCollectionsDialog(
                            context,
                            store,
                            peerId: peerId,
                            fontFamily: fontFamily,
                            selectedCollectionId: selectedGiftCollectionId,
                            onCollectionDeleted: () =>
                                onSelectGiftCollection(0),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (filteredGifts.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                child: Text(
                  'No gifts in this collection.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.textMuted,
                    fontSize: 12.2,
                    fontFamily: fontFamily,
                  ),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                  childAspectRatio: 0.90,
                ),
                itemCount: filteredGifts.length,
                itemBuilder: (context, index) {
                  final gift = filteredGifts[index];
                  return ProfileGiftGridTile(
                    store: store,
                    palette: palette,
                    gift: gift,
                    animate: animateGifts,
                    autoAnimate: index < 9,
                    fontFamily: fontFamily,
                    disableNumberRounding: disableNumberRounding,
                    streamKey:
                        'panel_grid:$peerId:${gift.savedId.isNotEmpty ? gift.savedId : '${gift.docId}:$index'}',
                    onTap: () => StarGiftDetailModal.show(
                      context,
                      store,
                      gift,
                      peerId: peerId,
                      isOwner: isSelf,
                    ),
                  );
                },
              ),
            if (store.hasMoreStarGiftsFor(peerId))
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                child: store.starGiftsLoadingMoreFor(peerId)
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: ExteraM3Loader(
                            color: palette.accent,
                            size: 22,
                            enabled: newLoadingStyle,
                          ),
                        ),
                      )
                    : ExteraTonalButton(
                        palette: palette,
                        fontFamily: fontFamily,
                        label: 'Load More Gifts',
                        height: 36,
                        onTap: () => store.loadMoreStarGifts(
                          peerId,
                          collectionId: 0,
                        ),
                      ),
              ),
            if (isSelf)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                child: Center(
                  child: ProfileSendGiftsCtaPill(
                    palette: palette,
                    fontFamily: fontFamily,
                    onTap: () => showSendStarGiftModal(
                      context,
                      store,
                      peerId: 0,
                    ),
                  ),
                ),
              ),
          ],
        );
    }
  }

  Widget _buildRowList({required List<Widget> children}) {
    final rows = <Widget>[];
    final dividerColor = palette.divider.withValues(
      alpha: palette.isDark ? 0.36 : 0.72,
    );
    for (var i = 0; i < children.length; i++) {
      if (i > 0 && dividerStyle == DividerStyle.line) {
        rows.add(
          Container(
            height: 0.75,
            margin: const EdgeInsets.only(left: 58),
            color: dividerColor,
          ),
        );
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    );
  }
}

class _MediaGridTile extends StatefulWidget {
  const _MediaGridTile({
    required this.store,
    required this.palette,
    required this.message,
    required this.isVideo,
    required this.fontFamily,
    required this.onTap,
    this.isGif = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ChatMessage message;
  final bool isVideo;
  final String fontFamily;
  final VoidCallback onTap;
  final bool isGif;

  @override
  State<_MediaGridTile> createState() => _MediaGridTileState();
}

class _MediaGridTileState extends State<_MediaGridTile> {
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
                          cacheWidth: 192,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.medium,
                          gaplessPlayback: true,
                        );
                      }
                      return ColoredBox(
                        color: p.hoverRow,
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
                        fontFamilyFallback: ExteraTypography.fallbackChain,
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
                        const SolarIcon(
                          'play',
                          size: 13,
                          color: Colors.white,
                        ),
                        if (m.durationMs > 0) ...<Widget>[
                          const SizedBox(width: 3),
                          Text(
                            _formatMediaDuration(m.durationMs),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (_hovered)
                ColoredBox(
                  color: Colors.black.withValues(alpha: 0.14),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SharedFileRow extends StatefulWidget {
  const _SharedFileRow({
    required this.palette,
    required this.message,
    required this.newLoadingStyle,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final bool newLoadingStyle;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_SharedFileRow> createState() => _SharedFileRowState();
}

class _SharedFileRowState extends State<_SharedFileRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;
    final name = m.fileName.isNotEmpty
        ? m.fileName
        : (m.mediaLabel.isNotEmpty ? m.mediaLabel : 'File');
    final sizeText = _formatMediaFileSize(m.fileSize);
    final subtitle = m.isDownloading
        ? (sizeText.isNotEmpty
            ? '$sizeText · ${(m.downloadProgress * 100).round()}%'
            : '${(m.downloadProgress * 100).round()}%')
        : (sizeText.isNotEmpty
            ? sizeText
            : (m.mimeType.isNotEmpty ? m.mimeType : 'Document'));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: SolarIcon('file', size: 18, color: p.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11.5,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (m.isDownloading)
                ExteraM3Loader(
                  color: p.accent,
                  size: 18,
                  enabled: widget.newLoadingStyle,
                )
              else
                SolarIcon(
                  m.localFilePath.isNotEmpty ? 'save' : 'download',
                  size: 16,
                  color: _hovered ? p.accent : p.iconSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SharedLinkRow extends StatefulWidget {
  const _SharedLinkRow({
    required this.palette,
    required this.message,
    required this.fontFamily,
    required this.onOpenUrl,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final String fontFamily;
  final ValueChanged<String> onOpenUrl;

  @override
  State<_SharedLinkRow> createState() => _SharedLinkRowState();
}

class _SharedLinkRowState extends State<_SharedLinkRow> {
  bool _hovered = false;

  ({String title, String subtitle, String url}) _extractLinkInfo(
    ChatMessage m,
  ) {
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
    final textTrimmed = m.text.trim();
    if (url.isEmpty) {
      url = textTrimmed;
    }

    final title = m.webpageTitle.trim().isNotEmpty
        ? m.webpageTitle.trim()
        : (m.webpageSite.trim().isNotEmpty
            ? m.webpageSite.trim()
            : (url.isNotEmpty ? url : 'Link'));

    final subtitle = (url.isNotEmpty && url != title)
        ? url
        : (textTrimmed.isNotEmpty && textTrimmed != title ? textTrimmed : '');

    return (
      title: title,
      subtitle: subtitle,
      url: url.isNotEmpty ? url : title,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final info = _extractLinkInfo(widget.message);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onOpenUrl(info.url),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: SolarIcon('link', size: 18, color: p.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      info.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (info.subtitle.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        info.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.5,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SolarIcon(
                'external',
                size: 14,
                color: _hovered ? p.accent : p.iconSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SharedVoiceRow extends StatefulWidget {
  const _SharedVoiceRow({
    required this.palette,
    required this.message,
    required this.voicePlayback,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final VoicePlaybackState? voicePlayback;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_SharedVoiceRow> createState() => _SharedVoiceRowState();
}

class _SharedVoiceRowState extends State<_SharedVoiceRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;
    final vp = widget.voicePlayback;
    final isCurrent = vp != null &&
        !vp.stopped &&
        vp.peerId == m.peerId &&
        vp.msgId == m.msgId;
    final isPlaying = isCurrent && vp.playing && !vp.paused;

    final sender = m.fromName.isNotEmpty
        ? m.fromName
        : (m.isOut ? 'You' : 'Voice message');
    final totalMs =
        (isCurrent && vp.durationMs > 0) ? vp.durationMs : m.durationMs;
    final durationLabel = isCurrent
        ? '${_formatMediaDuration(vp.positionMs)} / ${_formatMediaDuration(totalMs)}'
        : _formatMediaDuration(totalMs);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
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
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      sender,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      durationLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isCurrent ? p.accent : p.textMuted,
                        fontSize: 11.5,
                        fontWeight:
                            isCurrent ? FontWeight.w600 : FontWeight.w400,
                        fontFamily: widget.fontFamily,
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

String _formatMediaDuration(int durationMs) {
  final totalSeconds = (durationMs / 1000).round().clamp(0, 86400);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = hours > 0 ? minutes.toString().padLeft(2, '0') : '$minutes';
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}

String _formatMediaFileSize(int bytes) {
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

class _PanelMusicRow extends StatefulWidget {
  const _PanelMusicRow({
    required this.palette,
    required this.message,
    required this.voicePlayback,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final VoicePlaybackState? voicePlayback;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_PanelMusicRow> createState() => _PanelMusicRowState();
}

class _PanelMusicRowState extends State<_PanelMusicRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.message;
    final vp = widget.voicePlayback;
    final isCurrent = vp != null &&
        !vp.stopped &&
        vp.peerId == m.peerId &&
        vp.msgId == m.msgId;
    final isPlaying = isCurrent && vp.playing && !vp.paused;

    final title = m.audioTitle.trim().isNotEmpty
        ? m.audioTitle.trim()
        : (m.fileName.trim().isNotEmpty ? m.fileName.trim() : 'Audio Track');
    final performer = m.audioPerformer.trim().isNotEmpty
        ? m.audioPerformer.trim()
        : (m.fromName.trim().isNotEmpty ? m.fromName.trim() : 'Unknown Artist');
    final totalMs =
        (isCurrent && vp.durationMs > 0) ? vp.durationMs : m.durationMs;
    final durLabel = totalMs > 0 ? _formatMediaDuration(totalMs) : '';
    final subtitle = durLabel.isNotEmpty ? '$performer · $durLabel' : performer;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isPlaying ? p.accent : p.accentSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  isPlaying ? 'pause' : 'play',
                  size: 15,
                  color: isPlaying ? Colors.white : p.accent,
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
                        color: p.textPrimary,
                        fontSize: 13.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isCurrent ? p.accent : p.textMuted,
                        fontSize: 11.5,
                        fontWeight:
                            isCurrent ? FontWeight.w600 : FontWeight.w400,
                        fontFamily: widget.fontFamily,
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

class _SlidingMediaTabBar extends StatefulWidget {
  const _SlidingMediaTabBar({
    required this.palette,
    required this.tabs,
    required this.activeTab,
    required this.transitionMode,
    required this.fontFamily,
    required this.onSelectTab,
    this.store,
    this.giftThumbDocIds = const <int>[],
  });

  final ExteraPalette palette;
  final List<({ _SharedMediaTab tab, String label, String icon, String emptyTitle })> tabs;
  final _SharedMediaTab activeTab;
  final TransitionMode transitionMode;
  final String fontFamily;
  final ValueChanged<_SharedMediaTab> onSelectTab;
  final ChatStore? store;
  final List<int> giftThumbDocIds;

  @override
  State<_SlidingMediaTabBar> createState() => _SlidingMediaTabBarState();
}

class _SlidingMediaTabBarState extends State<_SlidingMediaTabBar> {
  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _rowKey = GlobalKey();
  final Map<_SharedMediaTab, GlobalKey> _tabKeys =
      <_SharedMediaTab, GlobalKey>{};
  double _pillLeft = 0.0;
  double _pillWidth = 0.0;
  bool _fadeLeft = false;
  bool _fadeRight = false;

  GlobalKey _keyFor(_SharedMediaTab tab) =>
      _tabKeys.putIfAbsent(tab, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_syncFade);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncPill();
      _syncFade();
    });
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_syncFade);
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _SlidingMediaTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTab != widget.activeTab ||
        oldWidget.tabs.length != widget.tabs.length ||
        oldWidget.fontFamily != widget.fontFamily ||
        oldWidget.giftThumbDocIds.length != widget.giftThumbDocIds.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncPill();
        _ensureSelectedVisible();
        _syncFade();
      });
    }
  }

  void _syncFade() {
    if (!mounted || !_scrollCtrl.hasClients) {
      return;
    }
    final pos = _scrollCtrl.position;
    final nextLeft = pos.pixels > 4.0;
    final nextRight = pos.pixels < (pos.maxScrollExtent - 4.0);
    if (nextLeft != _fadeLeft || nextRight != _fadeRight) {
      setState(() {
        _fadeLeft = nextLeft;
        _fadeRight = nextRight;
      });
    }
  }

  void _ensureSelectedVisible() {
    if (!_scrollCtrl.hasClients) {
      return;
    }
    final rowCtx = _rowKey.currentContext;
    final tabCtx = _keyFor(widget.activeTab).currentContext;
    if (rowCtx == null || tabCtx == null) {
      return;
    }
    final rowBox = rowCtx.findRenderObject() as RenderBox?;
    final tabBox = tabCtx.findRenderObject() as RenderBox?;
    if (rowBox == null || tabBox == null || !rowBox.hasSize || !tabBox.hasSize) {
      return;
    }
    final pos = _scrollCtrl.position;
    final dx = tabBox.localToGlobal(Offset.zero, ancestor: rowBox).dx;
    final target = (dx + tabBox.size.width * 0.5 - pos.viewportDimension * 0.5)
        .clamp(0.0, pos.maxScrollExtent);
    if ((target - pos.pixels).abs() < 0.5) {
      return;
    }
    final dur = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 220),
    );
    if (dur == Duration.zero) {
      _scrollCtrl.jumpTo(target);
    } else {
      _scrollCtrl.animateTo(
        target,
        duration: dur,
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _syncPill() {
    if (!mounted) {
      return;
    }
    final rowCtx = _rowKey.currentContext;
    final tabCtx = _keyFor(widget.activeTab).currentContext;
    if (rowCtx == null || tabCtx == null) {
      return;
    }
    final rowBox = rowCtx.findRenderObject() as RenderBox?;
    final tabBox = tabCtx.findRenderObject() as RenderBox?;
    if (rowBox == null || tabBox == null || !rowBox.hasSize || !tabBox.hasSize) {
      return;
    }
    final dx = tabBox.localToGlobal(Offset.zero, ancestor: rowBox).dx;
    final w = tabBox.size.width;
    if ((dx - _pillLeft).abs() > 0.25 || (w - _pillWidth).abs() > 0.25) {
      setState(() {
        _pillLeft = dx;
        _pillWidth = w;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final scrollChild = SingleChildScrollView(
      controller: _scrollCtrl,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Stack(
        children: <Widget>[
          if (_pillWidth > 0.0)
            AnimatedPositioned(
              duration: ExteraMotion.duration(
                context,
                const Duration(milliseconds: 240),
              ),
              curve: ExteraSprings.snappy,
              left: _pillLeft,
              top: 0,
              bottom: 0,
              width: _pillWidth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          Row(
            key: _rowKey,
            children: <Widget>[
              for (var i = 0; i < widget.tabs.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 2),
                _MediaTabPill(
                  key: _keyFor(widget.tabs[i].tab),
                  palette: p,
                  label: widget.tabs[i].label,
                  selected: widget.tabs[i].tab == widget.activeTab,
                  hasSlidingPill: _pillWidth > 0.0,
                  transitionMode: widget.transitionMode,
                  fontFamily: widget.fontFamily,
                  store: widget.tabs[i].tab == _SharedMediaTab.gifts
                      ? widget.store
                      : null,
                  giftThumbDocIds: widget.tabs[i].tab == _SharedMediaTab.gifts
                      ? widget.giftThumbDocIds
                      : const <int>[],
                  onTap: () => widget.onSelectTab(widget.tabs[i].tab),
                ),
              ],
            ],
          ),
        ],
      ),
    );
    if (!_fadeLeft && !_fadeRight) {
      return scrollChild;
    }
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: <Color>[
          _fadeLeft ? Colors.transparent : Colors.white,
          Colors.white,
          Colors.white,
          _fadeRight ? Colors.transparent : Colors.white,
        ],
        stops: const <double>[0.0, 0.08, 0.92, 1.0],
      ).createShader(bounds),
      child: scrollChild,
    );
  }
}

class _MediaTabPill extends StatefulWidget {
  const _MediaTabPill({
    super.key,
    required this.palette,
    required this.label,
    required this.selected,
    this.hasSlidingPill = false,
    required this.transitionMode,
    required this.fontFamily,
    required this.onTap,
    this.store,
    this.giftThumbDocIds = const <int>[],
  });

  final ExteraPalette palette;
  final String label;
  final bool selected;
  final bool hasSlidingPill;
  final TransitionMode transitionMode;
  final String fontFamily;
  final VoidCallback onTap;
  final ChatStore? store;
  final List<int> giftThumbDocIds;

  @override
  State<_MediaTabPill> createState() => _MediaTabPillState();
}

class _MediaTabPillState extends State<_MediaTabPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final selected = widget.selected;
    final bgColor = selected
        ? (widget.hasSlidingPill ? Colors.transparent : p.accentSoft)
        : (_hovered ? p.hoverRow : Colors.transparent);
    final showGiftThumbs =
        widget.store != null && widget.giftThumbDocIds.isNotEmpty;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ExteraSpringTap(
        pressScale: 0.96,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 180),
          ),
          curve: ExteraSprings.snappy,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                widget.label,
                style: TextStyle(
                  color: selected
                      ? p.accent
                      : (_hovered ? p.textPrimary : p.textSecondary),
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (showGiftThumbs) ...<Widget>[
                const SizedBox(width: 4),
                SizedBox(
                  width: 14.0 + (widget.giftThumbDocIds.length - 1) * 9.0,
                  height: 14.0,
                  child: Stack(
                    children: <Widget>[
                      for (var i = 0; i < widget.giftThumbDocIds.length; i++)
                        Positioned(
                          left: i * 9.0,
                          top: 0,
                          child: TelegramGiftStickerThumb(
                            store: widget.store!,
                            docId: widget.giftThumbDocIds[i],
                            size: 14,
                            animate: false,
                            streamKey:
                                'panel_tab_gift:${widget.giftThumbDocIds[i]}:$i',
                            fallbackColor: p.accent,
                          ),
                        ),
                    ],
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

class _CompactHeaderPillButton extends StatefulWidget {
  const _CompactHeaderPillButton({
    required this.palette,
    required this.icon,
    required this.label,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String label;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_CompactHeaderPillButton> createState() =>
      _CompactHeaderPillButtonState();
}

class _CompactHeaderPillButtonState extends State<_CompactHeaderPillButton> {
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _hovered
                ? p.accent.withValues(alpha: 0.2)
                : p.accent.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 13, color: p.accent),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: TextStyle(
                  color: p.accent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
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

class _PanelMemberRow extends StatefulWidget {
  const _PanelMemberRow({
    required this.store,
    required this.palette,
    required this.member,
    required this.avatarCorners,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ChatParticipantItem member;
  final double avatarCorners;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_PanelMemberRow> createState() => _PanelMemberRowState();
}

class _PanelMemberRowState extends State<_PanelMemberRow> {
  bool _hovered = false;

  String? _badgeLabel(ChatParticipantItem m) {
    if (m.role == 'creator') {
      return m.rank.isNotEmpty ? m.rank : 'Owner';
    }
    if (m.role == 'admin') {
      return m.rank.isNotEmpty ? m.rank : 'Admin';
    }
    if (m.rank.isNotEmpty) {
      return m.rank;
    }
    return null;
  }

  Color _badgeColor(ChatParticipantItem m, ExteraPalette p) {
    if (m.role == 'creator') {
      return const Color(0xFF8E6CEF);
    }
    if (m.role == 'admin') {
      return const Color(0xFF2A82F0);
    }
    return p.accent;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.member;
    final displayName = m.name.trim().isNotEmpty ? m.name.trim() : 'User';
    final badge = _badgeLabel(m);
    final fallbackSub = m.username.isNotEmpty
        ? '@${m.username}'
        : (m.role == 'creator'
            ? 'Owner'
            : (m.role == 'admin' ? 'Admin' : 'Member'));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 38,
                colorIndex: m.colorIndex,
                initials: m.initials,
                store: widget.store,
                peerId: m.peerId,
                hasAvatar: m.hasAvatar,
                avatarCorners: widget.avatarCorners,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          displayName,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.4,
                            fontWeight: FontWeight.w500,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    ValueListenableBuilder<({bool isOnline, String onlineText})>(
                      valueListenable: widget.store.onlineNotifier(m.peerId),
                      builder: (context, _, __) {
                        final isOnline = widget.store.isPeerOnline(m.peerId);
                        final onlineText = widget.store.onlineTextFor(m.peerId);
                        final subtitle = onlineText.isNotEmpty
                            ? onlineText
                            : (isOnline ? 'online' : fallbackSub);
                        final onlineVisual =
                            isOnline || subtitle == 'online';
                        return Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color:
                                onlineVisual ? p.onlineDot : p.textSecondary,
                            fontSize: 11.6,
                            fontWeight: onlineVisual
                                ? FontWeight.w500
                                : FontWeight.w400,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              if (badge != null) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _badgeColor(m, p).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _badgeColor(m, p),
                      fontSize: 10.6,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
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
