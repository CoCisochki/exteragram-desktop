import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../services/extera_badges_service.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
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

part 'peer_info_parts/peer_info_actions.dart';
part 'peer_info_parts/peer_info_rows.dart';
part 'peer_info_parts/peer_info_shell.dart';
part 'peer_info_parts/peer_info_hero_header.dart';
part 'peer_info_parts/peer_info_action_widgets.dart';
part 'peer_info_parts/peer_info_cards.dart';
part 'peer_info_parts/peer_info_shared_media.dart';
part 'peer_info_parts/peer_info_shared_rows.dart';
part 'peer_info_parts/peer_info_media_rows.dart';
part 'peer_info_parts/peer_info_media_tabs.dart';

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
  polls,
  gifts,
  groups,
  similar,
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
      _SharedMediaTab.polls => 'polls',
      _SharedMediaTab.gifts => 'gifts',
      _SharedMediaTab.groups => 'groups',
      _SharedMediaTab.similar => 'similar',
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
    if (tabKey == 'groups') {
      widget.store.loadCommonGroups(peerId);
      return;
    }
    if (tabKey == 'similar') {
      widget.store.loadSimilarChannels(peerId);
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

  void _setState(VoidCallback fn) => setState(fn);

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
    final isSelfPeerEarly = info != null &&
        (info.isSelf || info.peerId == store.session.selfId);
    final commonGroups = (info != null &&
            info.peerKind == 'user' &&
            !isSelfPeerEarly)
        ? store.commonGroupsFor(info.peerId)
        : const <CommonGroupItem>[];
    final similarChannels = info != null && info.peerKind == 'channel'
        ? store.similarChannelsFor(info.peerId)
        : const <SimilarChannelItem>[];
    final showPollsTab = info != null &&
        (info.peerKind == 'group' ||
            info.peerKind == 'channel' ||
            mediaItemsFor('polls').isNotEmpty);
    final showGroupsTab = info != null &&
        info.peerKind == 'user' &&
        !isSelfPeerEarly &&
        (commonGroups.isNotEmpty ||
            info.commonGroupsCount > 0 ||
            info.commonChatsCount > 0);
    final showSimilarTab = info != null &&
        info.peerKind == 'channel' &&
        similarChannels.isNotEmpty;

    final visibleTabOrder = <_SharedMediaTab>[
      if (showMembersTab) _SharedMediaTab.members,
      if (showMediaTab) _SharedMediaTab.media,
      if (showFilesTab) _SharedMediaTab.files,
      if (showLinksTab) _SharedMediaTab.links,
      if (showMusicTab) _SharedMediaTab.music,
      if (showVoiceTab) _SharedMediaTab.voice,
      if (showGifsTab) _SharedMediaTab.gifs,
      if (showPollsTab) _SharedMediaTab.polls,
      if (showGiftsTab) _SharedMediaTab.gifts,
      if (showGroupsTab) _SharedMediaTab.groups,
      if (showSimilarTab) _SharedMediaTab.similar,
    ];
    if (visibleTabOrder.isNotEmpty && !visibleTabOrder.contains(_mediaTab)) {
      _mediaTab = visibleTabOrder.first;
      if (info != null &&
          _mediaTab != _SharedMediaTab.members &&
          _mediaTab != _SharedMediaTab.gifts &&
          _mediaTab != _SharedMediaTab.groups &&
          _mediaTab != _SharedMediaTab.similar) {
        _requestSharedMediaIfNeeded(
          info.peerId,
          _tabKey(_mediaTab),
          deferToPostFrame: true,
        );
      }
    }
    final canEditChat = (info?.canEditInfo ?? false) || (admin?.canEditInfo ?? false);

    final showLineDivider = config.dividerStyle == DividerStyle.line;
    final cardRadius = config.sectionRadius.clamp(12.0, 28.0);
    final pid = info?.peerId ?? 0;
    final shift = pid > 0 ? ((pid >> 48) & 0xFF) : -1;
    final bareFromPid = ExteraBadgesService.peerIdToBareId(pid);
    final numericBare = (info != null && info.bareId.isNotEmpty)
        ? info.bareId
        : (bareFromPid > 0 ? '$bareFromPid' : '');
    final botFormattedId = (info != null &&
            (info.botApiId.startsWith('-') ||
                (info.peerKind == 'user' &&
                    shift != 1 &&
                    shift != 2 &&
                    info.botApiId.isNotEmpty)))
        ? info.botApiId
        : (numericBare.isEmpty
            ? ''
            : (info != null &&
                    (info.peerKind == 'channel' ||
                        shift == 2 ||
                        pid < -1000000000000))
                ? '-100$numericBare'
                : (info != null &&
                        (info.peerKind == 'group' || shift == 1 || pid < 0))
                    ? '-$numericBare'
                    : numericBare);
    final rawDisplayId = (info == null ||
            !config.showIdAndDc ||
            config.showIdMode == ShowIdMode.hidden)
        ? null
        : (config.idFormatApi == 'bot' ||
                config.showIdMode == ShowIdMode.botApi)
            ? botFormattedId
            : numericBare;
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

    final infoRows = _buildInfoRows(
      context,
      store: store,
      p: p,
      info: info,
      admin: admin,
      fontFamily: fontFamily,
      isGroupOrChannel: isGroupOrChannel,
      canEditChat: canEditChat,
      isMuted: isMuted,
      isSelfPeer: isSelfPeer,
      maskSensitive: maskSensitive,
      maskId: maskId,
      rawDisplayId: rawDisplayId,
    );

    final panelOpen = info != null && store.infoPanelOpen;
    final panelDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 240),
    );
    return ClipRect(
      child: AnimatedSize(
        duration: panelDuration,
        curve: ExteraSprings.smooth,
        alignment: Alignment.topLeft,
        clipBehavior: Clip.hardEdge,
        child: AnimatedSwitcher(
          duration: panelDuration,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeOutCubic,
          layoutBuilder: (currentChild, previousChildren) => Stack(
            alignment: Alignment.topLeft,
            children: <Widget>[
              for (final prev in previousChildren) IgnorePointer(child: prev),
              if (currentChild != null) currentChild,
            ],
          ),
          child: !panelOpen
              ? const SizedBox(
                  key: ValueKey<String>('peer_info_closed'),
                  width: 0,
                  height: double.infinity,
                )
              : KeyedSubtree(
                  key: ValueKey<String>('peer_info_open_${info.peerId}'),
                  child: _buildOpenPanel(
              context,
              store: store,
              p: p,
              info: info,
              admin: admin,
              activeTopic: activeTopic,
              fontFamily: fontFamily,
              panelDuration: panelDuration,
              showLineDivider: showLineDivider,
              cardRadius: cardRadius,
              isGroupOrChannel: isGroupOrChannel,
              isGroupOrChannelAdmin: isGroupOrChannelAdmin,
              canEditChat: canEditChat,
              isMuted: isMuted,
              copyableId: copyableId,
              isSelfPeer: isSelfPeer,
              inTopicMode: inTopicMode,
              showMembersTab: showMembersTab,
              showMediaTab: showMediaTab,
              showFilesTab: showFilesTab,
              showLinksTab: showLinksTab,
              showMusicTab: showMusicTab,
              showVoiceTab: showVoiceTab,
              showGifsTab: showGifsTab,
              showGiftsTab: showGiftsTab,
              canBlockPeer: canBlockPeer,
              isBlocked: isBlocked,
              participants: participants,
              similarChannels: similarChannels,
              visibleTabOrder: visibleTabOrder,
              mediaItemsFor: mediaItemsFor,
              infoRows: infoRows,
            ),
          ),
        ),
      ),
    );
  }
}
