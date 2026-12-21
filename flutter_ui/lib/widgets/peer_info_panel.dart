import 'dart:async';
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
import 'apple_emoji_atlas.dart';
import 'boosts_modal.dart';
import 'channel_stats_modal.dart';
import 'chat_admin_modal.dart';
import 'chat_export_modal.dart';
import 'csd_window_frame.dart';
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
}

enum _MoreMenuAction {
  toggleMute,
  markAsRead,
  manageChat,
  channelStats,
  voiceChat,
  boosts,
  openApp,
  sendGift,
  starGifts,
  exportChat,
  scheduled,
  copyPeerId,
}

enum _SharedMediaTab {
  members,
  photos,
  videos,
  files,
  links,
  voice,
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
  final GlobalKey _moreActionKey = GlobalKey();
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
  int _selectedGiftCollectionId = 0;
  bool _wasPanelOpen = false;
  bool _revealSensitive = false;
  Timer? _copyFeedbackTimer;
  Timer? _muteTickTimer;
  _SharedMediaTab _mediaTab = _SharedMediaTab.photos;

  @override
  void dispose() {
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
      _SharedMediaTab.photos => 'photos',
      _SharedMediaTab.videos => 'videos',
      _SharedMediaTab.files => 'files',
      _SharedMediaTab.links => 'links',
      _SharedMediaTab.voice => 'voice',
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

  Future<void> _openUsernameShareDialog(
    BuildContext context,
    PeerInfo info,
    String formattedUsername,
  ) {
    final bareUsername = formattedUsername.startsWith('@')
        ? formattedUsername.substring(1)
        : formattedUsername;
    final shareUrl = 'https://t.me/$bareUsername';
    final displayTitle =
        info.title.trim().isNotEmpty ? info.title.trim() : formattedUsername;
    return showProfileQrModal(
      context,
      widget.store,
      title: displayTitle,
      url: shareUrl,
      subtitle: formattedUsername,
      peerId: info.peerId,
      colorIndex: info.colorIndex,
    );
  }

  Future<void> _openMoreMenu(
    BuildContext context,
    PeerInfo info,
    bool isMuted,
    String copyableId,
  ) async {
    final store = widget.store;
    final config = store.config;
    final p = store.palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final box =
        _moreActionKey.currentContext?.findRenderObject() as RenderBox?;
    final anchor = box != null
        ? box.localToGlobal(Offset(box.size.width, box.size.height))
        : const Offset(280, 220);

    final action = await showExteraGlassMenu<_MoreMenuAction>(
      context: context,
      anchorGlobal: anchor,
      palette: p,
      surfaceStyle: config.glassSurfaceStyle,
      outlineStyle: config.glassOutlineStyle,
      menuStyle: config.messageMenuStyle,
      fontFamily: fontFamily,
      width: 204.0,
      options: <({
        _MoreMenuAction value,
        String label,
        bool selected,
        String? icon,
      })>[
        if (info.peerKind == 'group' || info.peerKind == 'channel')
          (
            value: _MoreMenuAction.manageChat,
            label: info.peerKind == 'channel'
                ? 'Manage Channel'
                : 'Manage Group',
            selected: false,
            icon: 'settings',
          ),
        if ((info.peerKind == 'group' || info.peerKind == 'channel') &&
            store.chatAdmin != null &&
            store.chatAdmin!.peerId == info.peerId &&
            store.chatAdmin!.canGetStatistics)
          const (
            value: _MoreMenuAction.channelStats,
            label: 'Statistics',
            selected: false,
            icon: 'settings_data',
          ),
        if (info.peerKind == 'group' || info.peerKind == 'channel')
          const (
            value: _MoreMenuAction.voiceChat,
            label: 'Voice Chat',
            selected: false,
            icon: 'calls',
          ),
        if (info.peerKind == 'group' || info.peerKind == 'channel')
          const (
            value: _MoreMenuAction.boosts,
            label: 'Boosts',
            selected: false,
            icon: 'settings_premium',
          ),
        if (info.peerKind == 'bot' &&
            (info.hasMainApp || info.botMenuButtonUrl.isNotEmpty))
          const (
            value: _MoreMenuAction.openApp,
            label: 'Open App',
            selected: false,
            icon: 'external',
          ),
        if (info.peerKind == 'user' || info.peerKind == 'channel')
          const (
            value: _MoreMenuAction.sendGift,
            label: 'Send Gift',
            selected: false,
            icon: 'gift',
          ),
        const (
          value: _MoreMenuAction.starGifts,
          label: 'Star Gifts',
          selected: false,
          icon: 'settings_gift',
        ),
        const (
          value: _MoreMenuAction.exportChat,
          label: 'Export Chat',
          selected: false,
          icon: 'download',
        ),
        const (
          value: _MoreMenuAction.scheduled,
          label: 'Scheduled Messages',
          selected: false,
          icon: 'history',
        ),
        (
          value: _MoreMenuAction.toggleMute,
          label: isMuted ? 'Unmute' : 'Mute',
          selected: isMuted,
          icon: isMuted ? 'unmute' : 'mute',
        ),
        (
          value: _MoreMenuAction.markAsRead,
          label: 'Mark as Read',
          selected: false,
          icon: 'check_double',
        ),
        (
          value: _MoreMenuAction.copyPeerId,
          label: 'Copy Peer ID',
          selected: false,
          icon: 'copy',
        ),
      ],
    );

    if (!mounted || action == null) {
      return;
    }
    switch (action) {
      case _MoreMenuAction.manageChat:
        showChatAdminModal(context, store, info.peerId);
        break;
      case _MoreMenuAction.channelStats:
        ChannelStatsModal.show(context, store, info.peerId);
        break;
      case _MoreMenuAction.voiceChat:
        store.joinGroupCall(info.peerId);
        break;
      case _MoreMenuAction.boosts:
        showBoostsModal(context, store, info.peerId);
        break;
      case _MoreMenuAction.openApp:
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
        break;
      case _MoreMenuAction.sendGift:
        showSendStarGiftModal(
          context,
          store,
          peerId: info.peerId,
          peerTitle: info.title,
        );
        break;
      case _MoreMenuAction.starGifts:
        showPeerStarGiftsModal(context, store, info.peerId, info.title);
        break;
      case _MoreMenuAction.exportChat:
        showChatExportModal(context, store, info.peerId, info.title);
        break;
      case _MoreMenuAction.scheduled:
        showScheduledMessagesModal(context, store, info.peerId);
        break;
      case _MoreMenuAction.toggleMute:
        await showPeerMuteDurationDialog(
          context,
          store,
          peerId: info.peerId,
          peerTitle: info.title,
          isMuted: isMuted,
          muteUntil: info.muteUntil,
          silentPosts: info.silentPosts,
          soundId: info.soundId,
        );
        break;
      case _MoreMenuAction.markAsRead:
        store.markPeerReadExplicit(info.peerId);
        break;
      case _MoreMenuAction.copyPeerId:
        await _copyText(
          copyableId,
          peerId: info.peerId,
          target: _CopyTarget.peerId,
        );
        store.showToast('Peer ID copied');
        break;
    }
  }

  List<_ProfileActionSpec> _buildActionSpecs(
    BuildContext context,
    PeerInfo info,
    bool isMuted,
    String copyableId,
  ) {
    final store = widget.store;
    final isPrivateUser =
        info.peerKind == 'user' && info.peerId != store.session.selfId;

    return <_ProfileActionSpec>[
      if (isPrivateUser)
        _ProfileActionSpec(
          icon: 'calls',
          label: 'Call',
          onTap: () => store.startCall(info.peerId),
        ),
      if (isPrivateUser)
        _ProfileActionSpec(
          icon: 'video',
          label: 'Video',
          onTap: () => store.startCall(info.peerId, video: true),
        ),
      _ProfileActionSpec(
        icon: isMuted ? 'unmute' : 'mute',
        label: formatPeerMutePillLabel(
          isMuted: isMuted,
          muteUntil: info.muteUntil,
        ),
        active: isMuted,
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
      ),
      if (info.peerKind == 'user' || info.peerKind == 'channel')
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
      _requestedMediaKeys.clear();
      _requestedAdminPeerId = 0;
      _requestedParticipantsPeerId = 0;
      _requestedSimilarPeerId = 0;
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
            : _SharedMediaTab.photos;
        _revealSensitive = false;
        _requestedMediaKeys.clear();
        _requestedAdminPeerId = 0;
        _requestedParticipantsPeerId = 0;
        _requestedSimilarPeerId = 0;
        _requestedCommonGroupsPeerId = 0;
        _selectedGiftCollectionId = 0;
      } else if (panelJustOpened &&
          info.peerKind == 'group' &&
          _mediaTab == _SharedMediaTab.photos) {
        _mediaTab = _SharedMediaTab.members;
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
    final isGroupOrChannelAdmin = admin != null &&
        (admin.canEditInfo ||
            admin.canManageAdmins ||
            admin.canBanUsers ||
            admin.canInvite);
    final showMembersTab = info != null &&
        (info.peerKind == 'group' ||
            (info.peerKind == 'channel' &&
                (isGroupOrChannelAdmin || (admin?.isMegagroup ?? false))));
    if (info != null &&
        store.infoPanelOpen &&
        showMembersTab &&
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
    final peerGifts = info != null
        ? store.starGiftsFor(info.peerId)
        : const <StarGiftItem>[];
    final showGiftsTab = info != null &&
        (info.peerKind == 'user' ||
            info.peerKind == 'channel' ||
            peerGifts.isNotEmpty ||
            info.giftsCount > 0);
    if (!showGiftsTab && _mediaTab == _SharedMediaTab.gifts) {
      _mediaTab = showMembersTab ? _SharedMediaTab.members : _SharedMediaTab.photos;
    }
    if (!showMembersTab && _mediaTab == _SharedMediaTab.members) {
      _mediaTab = _SharedMediaTab.photos;
    }
    final participants = (info != null && showMembersTab)
        ? store.chatParticipantsFor(info.peerId, 'recent')
        : const <ChatParticipantItem>[];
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
      if (info.username.isNotEmpty) {
        final formattedUsername = info.username.startsWith('@')
            ? info.username
            : '@${info.username}';
        final secondary = secondaryUsernamesFor(info, info.username);
        final isCopied = _copiedTarget == _CopyTarget.username &&
            _copiedPeerId == info.peerId;
        infoRows.add(
          ProfileUsernameRow(
            palette: p,
            fontFamily: fontFamily,
            primaryUsername: formattedUsername,
            secondaryUsernames: secondary,
            onTap: () => _copyText(
              formattedUsername,
              peerId: info.peerId,
              target: _CopyTarget.username,
            ),
            trailing: AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              child: isCopied
                  ? _buildCopiedBadge(p, fontFamily)
                  : _InlineActionIconButton(
                      key: const ValueKey<String>('qr_btn'),
                      tooltip: 'Share link & QR',
                      palette: p,
                      onTap: () => _openUsernameShareDialog(
                        context,
                        info,
                        formattedUsername,
                      ),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CustomPaint(
                          painter: _QrIconPainter(color: p.accent),
                        ),
                      ),
                    ),
            ),
          ),
        );
      }

      if (info.about.isNotEmpty) {
        infoRows.add(
          _SelectableBioRow(
            palette: p,
            label: info.peerKind == 'user' ? 'Bio' : 'About',
            value: info.about,
            fontFamily: fontFamily,
            copied: _copiedTarget == _CopyTarget.bio &&
                _copiedPeerId == info.peerId,
            onCopy: () => _copyText(
              info.about,
              peerId: info.peerId,
              target: _CopyTarget.bio,
            ),
          ),
        );
      }

      if (isSelfPeer && store.session.selfPhone.isNotEmpty) {
        final rawPhone = store.session.selfPhone.startsWith('+')
            ? store.session.selfPhone
            : '+${store.session.selfPhone}';
        final isCopied = _copiedTarget == _CopyTarget.phone &&
            _copiedPeerId == info.peerId;
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            title: maskSensitive ? '••••••••••' : rawPhone,
            subtitle: maskSensitive ? 'Phone · Tap to reveal' : 'Mobile',
            onTap: () {
              if (maskSensitive) {
                setState(() => _revealSensitive = true);
              } else {
                _copyText(
                  rawPhone,
                  peerId: info.peerId,
                  target: _CopyTarget.phone,
                );
              }
            },
            trailing: AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              child: isCopied
                  ? _buildCopiedBadge(p, fontFamily)
                  : (config.hidePhoneNumber || config.ayuStreamerMode)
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
                      : SolarIcon('copy', size: 15, color: p.iconSecondary),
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
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            title: maskId ? '••••••••' : rawDisplayId,
            subtitle:
                maskId ? '$baseIdSub · Tap to reveal' : baseIdSub,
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
            trailing: AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              child: isIdCopied
                  ? _buildCopiedBadge(p, fontFamily)
                  : config.ayuStreamerMode
                      ? _InlineActionIconButton(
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
                        )
                      : SolarIcon('copy', size: 15, color: p.iconSecondary),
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
            icon: 'gift',
            title: birthdayLabel,
            subtitle: 'Birthday',
          ),
        );
      }

      final commonGroupsList = store.commonGroupsFor(info.peerId);
      final commonCount = info.commonChatsCount > commonGroupsList.length
          ? info.commonChatsCount
          : commonGroupsList.length;
      if (!isSelfPeer && info.peerKind == 'user' && commonCount > 0) {
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'group',
            title: commonCount == 1
                ? '1 Group in Common'
                : '$commonCount Groups in Common',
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

      if (info.businessWorkHoursSummary.trim().isNotEmpty ||
          info.businessIsOpen != null) {
        infoRows.add(
          ProfileBusinessHoursRow(
            palette: p,
            fontFamily: fontFamily,
            summary: info.businessWorkHoursSummary.trim(),
            isOpen: info.businessIsOpen,
          ),
        );
      }

      if (info.businessLocationAddress.trim().isNotEmpty) {
        final addr = info.businessLocationAddress.trim();
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            title: addr,
            subtitle: 'Business Location',
            leading: LocationPinIcon(size: 18, color: p.iconSecondary),
            trailing: SolarIcon('copy', size: 15, color: p.iconSecondary),
            onTap: () => _copyText(
              addr,
              peerId: info.peerId,
              target: _CopyTarget.bio,
            ),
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
      if (isGroupOrChannel) {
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
                          const SizedBox(width: 2),
                          if (isGroupOrChannel) ...<Widget>[
                            _HeaderIconButton(
                              palette: p,
                              icon: 'edit',
                              tooltip: info.peerKind == 'channel'
                                  ? 'Edit Channel'
                                  : 'Manage Group',
                              onTap: () => showChatAdminModal(
                                context,
                                store,
                                info.peerId,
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
                      padding: const EdgeInsets.only(bottom: 20),
                      children: <Widget>[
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
                          ),
                          onTapAvatar: () => showPeerProfileModal(
                            context,
                            store,
                            peerId: info.peerId,
                          ),
                        ),
                        const SizedBox(height: 6),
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
                        if (admin != null &&
                            (admin.canEditInfo || admin.historyTtl > 0))
                          _AutoDeleteTtlCard(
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
                        if (admin != null &&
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
                          _SimilarChannelsStripCard(
                            store: store,
                            palette: p,
                            fontFamily: fontFamily,
                            cardRadius: cardRadius,
                            avatarCorners: config.avatarCorners,
                            channels: similarChannels,
                            onTapChannel: (ch) => store.openChat(ch.peerId),
                          ),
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
                              peerId: info.peerId,
                              isSelf: isSelfPeer,
                              showMembersTab: showMembersTab,
                              showGiftsTab: showGiftsTab,
                              disableNumberRounding:
                                  config.disableNumberRounding,
                              newLoadingStyle: config.newLoadingStyle,
                              selectedGiftCollectionId:
                                  _selectedGiftCollectionId,
                              onSelectGiftCollection: (colId) => setState(
                                () => _selectedGiftCollectionId = colId,
                              ),
                              canAddMembers: info.peerKind == 'group' ||
                                  (admin?.canInvite ?? false),
                              participants: participants,
                              items: store.sharedMediaFor(
                                info.peerId,
                                _tabKey(_mediaTab),
                              ),
                              onSelectTab: (tab) {
                                setState(() => _mediaTab = tab);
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
                                initialTab: 5,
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

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final peerTint = resolvePeerBackdropTint(store, info, info.colorIndex, p);
    final gifts = store.starGiftsFor(info.peerId);
    final giftPriority = prioritizeProfileGifts(gifts);
    final wornGift = wornCollectibleGiftFor(info);
    final backdropGift = giftPriority.backdropGift;
    final badgeGift = giftPriority.badgeGift ?? wornGift;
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

    return ClipRect(
      child: Stack(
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
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        height: 24,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: <Color>[
                              p.settingsCanvas.withValues(alpha: 0.0),
                              p.settingsCanvas,
                            ],
                          ),
                        ),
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
                            message: 'Open profile',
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
                if (badgeGift != null) ...<Widget>[
                  const SizedBox(height: 8),
                  ProfilePinnedGiftBadge(
                    gift: badgeGift,
                    fontFamily: fontFamily,
                    onTap: () => StarGiftDetailModal.show(
                      context,
                      store,
                      badgeGift,
                      peerId: info.peerId,
                      isOwner: isSelf,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Padding(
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
                        size: 16.0,
                        isVerified: info.isVerified,
                        isPremium: info.isPremium,
                        isScam: info.isScam,
                        isFake: info.isFake,
                        isChannel: info.peerKind == 'channel',
                        emojiStatusDocId: info.emojiStatusDocId,
                        color: hasCollectible ? Colors.white : p.accent,
                      ),
                    ],
                  ),
                ),
                ValueListenableBuilder<({bool isOnline, String onlineText})>(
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
      value: 18.0,
      lowerBound: 9.0,
      upperBound: 24.0,
    );
  }

  @override
  void dispose() {
    _radiusCtrl.dispose();
    super.dispose();
  }

  void _animateRadius() {
    final target = _pressed ? 11.0 : (_hovered ? 15.0 : 18.0);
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

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        _hovered = true;
        _animateRadius();
        setState(() {});
      },
      onExit: (_) {
        _hovered = false;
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
              final r = _radiusCtrl.value.clamp(9.0, 24.0);
              return Container(
                height: 54.0,
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(r),
                ),
                alignment: Alignment.center,
                child: child,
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
  });

  final ExteraPalette palette;
  final String label;
  final String value;
  final String fontFamily;
  final bool copied;
  final VoidCallback onCopy;

  @override
  State<_SelectableBioRow> createState() => _SelectableBioRowState();
}

class _SelectableBioRowState extends State<_SelectableBioRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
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
                  SelectableText.rich(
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
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              child: widget.copied
                  ? Container(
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
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    )
                  : _InlineActionIconButton(
                      key: const ValueKey<String>('bio_copy_btn'),
                      tooltip: 'Copy ${widget.label.toLowerCase()}',
                      palette: p,
                      onTap: widget.onCopy,
                      child: SolarIcon(
                        'copy',
                        size: 15,
                        color: _hovered ? p.iconPrimary : p.iconSecondary,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QrIconPainter extends CustomPainter {
  const _QrIconPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final s = size.width;
    final box = s * 0.34;
    final r = Radius.circular(s * 0.08);
    // Top-left, top-right, bottom-left finder squares
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(1, 1, box, box), r),
      stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(s - box - 1, 1, box, box), r),
      stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(1, s - box - 1, box, box), r),
      stroke,
    );
    // Bottom-right data dots
    final dot = s * 0.13;
    final br = s - box - 0.5;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(br, br, dot, dot), const Radius.circular(1)),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s - dot - 1, br, dot, dot),
        const Radius.circular(1),
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(br, s - dot - 1, dot, dot),
        const Radius.circular(1),
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s - dot - 1, s - dot - 1, dot, dot),
        const Radius.circular(1),
      ),
      fill,
    );
  }

  @override
  bool shouldRepaint(covariant _QrIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _HeaderIconButton extends StatefulWidget {
  const _HeaderIconButton({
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
    required this.peerId,
    required this.isSelf,
    required this.showMembersTab,
    required this.showGiftsTab,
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
  final int peerId;
  final bool isSelf;
  final bool showMembersTab;
  final bool showGiftsTab;
  final bool disableNumberRounding;
  final bool newLoadingStyle;
  final int selectedGiftCollectionId;
  final ValueChanged<int> onSelectGiftCollection;
  final bool canAddMembers;
  final List<ChatParticipantItem> participants;
  final List<ChatMessage> items;
  final ValueChanged<_SharedMediaTab> onSelectTab;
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
      tab: _SharedMediaTab.photos,
      label: 'Photos',
      icon: 'photo',
      emptyTitle: 'No shared photos',
    ),
    (
      tab: _SharedMediaTab.videos,
      label: 'Videos',
      icon: 'video',
      emptyTitle: 'No shared videos',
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
      tab: _SharedMediaTab.voice,
      label: 'Voice',
      icon: 'voice',
      emptyTitle: 'No voice messages',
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
    final visibleTabs = _tabs
        .where((e) =>
            (e.tab != _SharedMediaTab.members || showMembersTab) &&
            (e.tab != _SharedMediaTab.gifts || showGiftsTab))
        .toList(growable: false);
    final activeSpec = visibleTabs.firstWhere(
      (e) => e.tab == activeTab,
      orElse: () => visibleTabs.first,
    );
    final isMembersTab = activeTab == _SharedMediaTab.members;
    final isGiftsTab = activeTab == _SharedMediaTab.gifts;
    final allGifts = isGiftsTab ? store.starGiftsFor(peerId) : const <StarGiftItem>[];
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
            ? (filteredGifts.isEmpty && giftCollections.isEmpty)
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
          onSelectTab: onSelectTab,
        ),
        if (isMembersTab && canAddMembers)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Row(
              children: <Widget>[
                Text(
                  participants.isEmpty
                      ? 'Members'
                      : '${participants.length} ${participants.length == 1 ? 'member' : 'members'}',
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
        AnimatedSwitcher(
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 180),
          ),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, animation) => AnimatedBuilder(
            animation: animation,
            builder: (_, inner) => Opacity(
              opacity: animation.value.clamp(0.0, 1.0),
              child: inner,
            ),
            child: child,
          ),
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
      case _SharedMediaTab.photos:
      case _SharedMediaTab.videos:
        final isVideoTab = activeTab == _SharedMediaTab.videos;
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
              isVideo: isVideoTab ||
                  msg.mediaType == 'video' ||
                  msg.mediaType == 'round',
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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (giftCollections.isNotEmpty)
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                  children: <Widget>[
                    _PanelGiftFilterPill(
                      label: 'All (${giftBaseList.length})',
                      selected: selectedGiftCollectionId == 0,
                      palette: palette,
                      fontFamily: fontFamily,
                      onTap: () => onSelectGiftCollection(0),
                    ),
                    for (final col in giftCollections)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: _PanelGiftFilterPill(
                          label: '${col.title} (${col.giftsCount})',
                          selected:
                              selectedGiftCollectionId == col.collectionId,
                          palette: palette,
                          fontFamily: fontFamily,
                          onTap: () =>
                              onSelectGiftCollection(col.collectionId),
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

class _PanelGiftFilterPill extends StatelessWidget {
  const _PanelGiftFilterPill({
    required this.label,
    required this.selected,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? palette.accent : palette.accentSoft,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? palette.onAccent : palette.accent,
              fontSize: 11.2,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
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
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ChatMessage message;
  final bool isVideo;
  final String fontFamily;
  final VoidCallback onTap;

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
                            widget.isVideo ? 'video' : 'photo',
                            size: 22,
                            color: p.iconSecondary,
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              if (widget.isVideo)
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

class _SlidingMediaTabBar extends StatefulWidget {
  const _SlidingMediaTabBar({
    required this.palette,
    required this.tabs,
    required this.activeTab,
    required this.transitionMode,
    required this.fontFamily,
    required this.onSelectTab,
  });

  final ExteraPalette palette;
  final List<({ _SharedMediaTab tab, String label, String icon, String emptyTitle })> tabs;
  final _SharedMediaTab activeTab;
  final TransitionMode transitionMode;
  final String fontFamily;
  final ValueChanged<_SharedMediaTab> onSelectTab;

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
        oldWidget.fontFamily != widget.fontFamily) {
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
  });

  final ExteraPalette palette;
  final String label;
  final bool selected;
  final bool hasSlidingPill;
  final TransitionMode transitionMode;
  final String fontFamily;
  final VoidCallback onTap;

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
          child: Text(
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
        ),
      ),
    );
  }
}

class _AutoDeleteTtlCard extends StatelessWidget {
  const _AutoDeleteTtlCard({
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.historyTtl,
    required this.canEdit,
    required this.onChanged,
  });

  static const List<({int value, String label})> _ttlOptions =
      <({int value, String label})>[
    (value: 0, label: 'Off'),
    (value: 86400, label: '1d'),
    (value: 604800, label: '1w'),
    (value: 2592000, label: '1m'),
  ];

  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final int historyTtl;
  final bool canEdit;
  final ValueChanged<int> onChanged;

  String _formatTtl(int sec) {
    if (sec <= 0) return 'Off';
    if (sec < 3600) return '${(sec / 60).round()}m';
    if (sec < 86400) return '${(sec / 3600).round()}h';
    final days = (sec / 86400).round();
    if (days == 7) return '1 week';
    if (days == 30 || days == 31) return '1 month';
    return '$days ${days == 1 ? 'day' : 'days'}';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final activeVal = _ttlOptions.any((o) => o.value == historyTtl)
        ? historyTtl
        : 0;
    return ExteraSectionCard(
      palette: p,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      radius: cardRadius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      children: <Widget>[
        Row(
          children: <Widget>[
            SolarIcon('autodelete', size: 17, color: p.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Auto-Delete Messages',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.4,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: historyTtl > 0 ? p.accentSoft : p.hoverRow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _formatTtl(historyTtl),
                style: TextStyle(
                  color: historyTtl > 0 ? p.accent : p.textSecondary,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ],
        ),
        if (canEdit) ...<Widget>[
          const SizedBox(height: 10),
          ExteraPillSelector<int>(
            palette: p,
            fontFamily: fontFamily,
            options: _ttlOptions,
            value: activeVal,
            onChanged: onChanged,
          ),
        ],
      ],
    );
  }
}

class _SimilarChannelsStripCard extends StatelessWidget {
  const _SimilarChannelsStripCard({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.cardRadius,
    required this.avatarCorners,
    required this.channels,
    required this.onTapChannel,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final double cardRadius;
  final double avatarCorners;
  final List<SimilarChannelItem> channels;
  final ValueChanged<SimilarChannelItem> onTapChannel;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return ExteraSectionCard(
      palette: p,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      radius: cardRadius,
      showDividers: false,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 9),
          child: Row(
            children: <Widget>[
              SolarIcon('channel', size: 15.5, color: p.accent),
              const SizedBox(width: 7),
              Text(
                'Similar Channels',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.4,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: channels.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, idx) {
              final ch = channels[idx];
              return _SimilarChannelTile(
                store: store,
                palette: p,
                fontFamily: fontFamily,
                avatarCorners: avatarCorners,
                channel: ch,
                onTap: () => onTapChannel(ch),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SimilarChannelTile extends StatefulWidget {
  const _SimilarChannelTile({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.avatarCorners,
    required this.channel,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final double avatarCorners;
  final SimilarChannelItem channel;
  final VoidCallback onTap;

  @override
  State<_SimilarChannelTile> createState() => _SimilarChannelTileState();
}

class _SimilarChannelTileState extends State<_SimilarChannelTile> {
  bool _hovered = false;

  String _formatSubs(int count) {
    if (count <= 0) return '';
    if (count >= 1000000) {
      final m = (count / 1000000.0).toStringAsFixed(1);
      return '${m.endsWith('.0') ? m.substring(0, m.length - 2) : m}M subs';
    }
    if (count >= 1000) {
      final k = (count / 1000.0).toStringAsFixed(1);
      return '${k.endsWith('.0') ? k.substring(0, k.length - 2) : k}K subs';
    }
    return '$count subs';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ch = widget.channel;
    final subsText = _formatSubs(ch.subscribersCount);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 102,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            color: _hovered
                ? p.hoverRow
                : (p.isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.035)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              PeerAvatar(
                size: 40,
                colorIndex: ch.colorIndex,
                initials: ch.initials,
                avatarCorners: widget.avatarCorners,
                store: widget.store,
                peerId: ch.peerId,
                hasAvatar: ch.hasAvatar,
              ),
              const SizedBox(height: 7),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      ch.title.isNotEmpty ? ch.title : 'Channel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 11.8,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  if (ch.isVerified) ...<Widget>[
                    const SizedBox(width: 3),
                    SolarIcon('verified', size: 12, color: p.accent),
                  ],
                ],
              ),
              if (subsText.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  subsText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 10.4,
                    fontFamily: widget.fontFamily,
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
      return m.rank.isNotEmpty ? m.rank : 'owner';
    }
    if (m.role == 'admin') {
      return m.rank.isNotEmpty ? m.rank : 'admin';
    }
    if (m.rank.isNotEmpty) {
      return m.rank;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final m = widget.member;
    final displayName = m.name.trim().isNotEmpty ? m.name.trim() : 'User';
    final badge = _badgeLabel(m);
    final subtitle = m.username.isNotEmpty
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
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.6,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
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
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.accent,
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
