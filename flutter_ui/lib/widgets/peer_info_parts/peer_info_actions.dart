part of '../peer_info_panel.dart';

extension _PeerInfoPanelActions on _PeerInfoPanelState {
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
                _setState(() => _selectedGiftCollectionId = 0),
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
        if (canEditChat)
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
}
