part of '../profile_modal.dart';

extension _PeerProfileModalActionsBuilder on _PeerProfileModalState {
  List<_ProfileActionItem> _buildProfileActions(
    BuildContext context, {
    required ChatStore store,
    required _ResolvedProfileData data,
    required int pid,
    required bool showCallButtons,
    required bool canEditChat,
    required bool isGroupOrChannel,
    required bool effectivelyMuted,
    required VoidCallback handleMutePillTap,
  }) {
    final actions = <({
      GlobalKey? key,
      String icon,
      String label,
      bool active,
      VoidCallback onTap,
    })>[
      if (data.isSelf) ...<({
        GlobalKey? key,
        String icon,
        String label,
        bool active,
        VoidCallback onTap,
      })>[
        (
          key: null,
          icon: 'camera',
          label: 'Set Photo',
          active: false,
          onTap: _pickProfilePhoto,
        ),
        (
          key: null,
          icon: 'edit',
          label: 'Edit Info',
          active: false,
          onTap: _openEditSelf,
        ),
        (
          key: null,
          icon: 'settings',
          label: 'Settings',
          active: false,
          onTap: _openSettingsSelf,
        ),
      ] else if (isGroupOrChannel) ...<({
        GlobalKey? key,
        String icon,
        String label,
        bool active,
        VoidCallback onTap,
      })>[
        (
          key: null,
          icon: 'chat_bubble',
          label: 'Message',
          active: false,
          onTap: () {
            Navigator.of(context).pop();
            store.openChat(pid);
          },
        ),
        (
          key: _mutePillKey,
          icon: effectivelyMuted ? 'unmute' : 'mute',
          label: formatPeerMutePillLabel(
            isMuted: data.isMuted,
            muteUntil: data.muteUntil,
          ),
          active: effectivelyMuted,
          onTap: handleMutePillTap,
        ),
        if (canEditChat)
          (
            key: null,
            icon: 'edit',
            label: 'Edit',
            active: false,
            onTap: () => showChatAdminModal(context, store, pid),
          )
        else if (data.info?.canJoin ?? false)
          (
            key: null,
            icon: 'add',
            label: 'Join',
            active: false,
            onTap: () => store.joinPeer(pid),
          )
        else if ((data.info?.linkedChatId ?? 0) != 0)
          (
            key: null,
            icon: 'chat_bubble',
            label: 'Discuss',
            active: false,
            onTap: () {
              Navigator.of(context).pop();
              store.openChat(data.info!.linkedChatId);
            },
          )
        else if (data.peerKind == 'channel')
          (
            key: null,
            icon: 'settings_premium',
            label: 'Boost',
            active: false,
            onTap: () => showBoostsModal(context, store, pid),
          )
        else
          (
            key: null,
            icon: 'logout',
            label: 'Leave',
            active: false,
            onTap: () => _confirmAndLeaveChat(
              pid,
              data.title,
              data.peerKind,
            ),
          ),
      ] else ...<({
        GlobalKey? key,
        String icon,
        String label,
        bool active,
        VoidCallback onTap,
      })>[
        (
          key: null,
          icon: 'chat_bubble',
          label: 'Message',
          active: false,
          onTap: () {
            Navigator.of(context).pop();
            store.openChat(pid);
          },
        ),
        (
          key: _mutePillKey,
          icon: effectivelyMuted ? 'unmute' : 'mute',
          label: formatPeerMutePillLabel(
            isMuted: data.isMuted,
            muteUntil: data.muteUntil,
          ),
          active: effectivelyMuted,
          onTap: handleMutePillTap,
        ),
        if (showCallButtons)
          (
            key: null,
            icon: 'calls',
            label: 'Call',
            active: false,
            onTap: () {
              Navigator.of(context).pop();
              store.startCall(pid, video: false);
            },
          ),
        (
          key: null,
          icon: 'gift',
          label: 'Gift',
          active: false,
          onTap: () => showSendStarGiftModal(
            context,
            store,
            peerId: pid,
            peerTitle: data.title,
          ),
        ),
      ],
    ];
    return actions;
  }

  List<_ProfileOverflowItem> _buildProfileOverflowItems(
    BuildContext context, {
    required ChatStore store,
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required _ResolvedProfileData data,
    required int pid,
    required String bareId,
    required ChatAdminState? admin,
    required bool canEditChat,
    required bool canBlockPeer,
    required bool isBlocked,
  }) {
    final overflowItems = <({
      String icon,
      String label,
      bool destructive,
      bool trailingChevron,
      VoidCallback onTap,
    })>[
      if (data.isSelf) ...<({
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
            final url = _shareUrlFor(
                  peerId: pid,
                  username: data.username,
                  peerKind: data.peerKind,
                  bareId: bareId,
                ) ??
                'tg://user?id=$pid';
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
            peerId: pid,
            peerTitle: data.title,
          ),
        ),
        (
          icon: 'folder',
          label: 'Manage Collections',
          destructive: false,
          trailingChevron: false,
          onTap: () =>
              _openManageCollectionsModal(pid, p, config, fontFamily),
        ),
      ],
      if (!data.isSelf && data.peerKind == 'user') ...<({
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
            peerId: pid,
            currentTtl: admin?.historyTtl ?? 0,
          ),
        ),
        (
          icon: 'download',
          label: 'Export Chat History',
          destructive: false,
          trailingChevron: false,
          onTap: () => showChatExportModal(
            context,
            store,
            pid,
            data.title,
          ),
        ),
        if (!(data.info?.isContact ?? false))
          (
            icon: 'contacts',
            label: 'Add to contacts',
            destructive: false,
            trailingChevron: false,
            onTap: () => showPeerContactEditorDialog(
              context,
              store,
              peerTitle: data.title,
              phone: data.phone,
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
            peerId: pid,
            title: data.title,
            phone: data.phone,
            username: data.username,
            colorIndex: data.colorIndex,
            initials: data.initials,
            hasAvatar: data.hasAvatar,
          ),
        ),
        if (canBlockPeer)
          (
            icon: 'block',
            label: isBlocked ? 'Unblock user' : 'Block user',
            destructive: false,
            trailingChevron: false,
            onTap: () => _togglePeerBlocked(pid),
          ),
        (
          icon: 'gift',
          label: 'Send a Gift',
          destructive: false,
          trailingChevron: false,
          onTap: () => showSendStarGiftModal(
            context,
            store,
            peerId: pid,
            peerTitle: data.title,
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
            peerId: pid,
            title: data.title,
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
            peerId: pid,
            title: data.title,
          ),
        ),
      ],
      if (!data.isSelf && data.peerKind == 'group') ...<({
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
            peerId: pid,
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
            peerId: pid,
            title: data.title,
          ),
        ),
        (
          icon: 'download',
          label: 'Export Chat History',
          destructive: false,
          trailingChevron: false,
          onTap: () => showChatExportModal(
            context,
            store,
            pid,
            data.title,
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
            peerId: pid,
            title: data.title,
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
            peerId: pid,
            title: data.title,
          ),
        ),
        (
          icon: 'logout',
          label: 'Delete and Leave Group',
          destructive: true,
          trailingChevron: false,
          onTap: () => _confirmAndLeaveChat(
            pid,
            data.title,
            data.peerKind,
          ),
        ),
      ],
      if (!data.isSelf && data.peerKind == 'channel') ...<({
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
            onTap: () => showChatAdminModal(context, store, pid),
          ),
          (
            icon: 'autodelete',
            label: 'Auto-Delete',
            destructive: false,
            trailingChevron: true,
            onTap: () => showAutoDeleteTtlDialog(
              context,
              store,
              peerId: pid,
              currentTtl: admin?.historyTtl ?? 0,
            ),
          ),
        ],
        (
          icon: 'settings_premium',
          label: 'Boosts',
          destructive: false,
          trailingChevron: false,
          onTap: () => showBoostsModal(context, store, pid),
        ),
        if (admin != null && admin.canGetStatistics)
          (
            icon: 'settings_data',
            label: 'Statistics',
            destructive: false,
            trailingChevron: false,
            onTap: () => ChannelStatsModal.show(context, store, pid),
          ),
        if ((data.info?.linkedChatId ?? 0) != 0)
          (
            icon: 'chat_bubble',
            label: 'Open Discussion',
            destructive: false,
            trailingChevron: false,
            onTap: () {
              Navigator.of(context).pop();
              store.openChat(data.info!.linkedChatId);
            },
          ),
        if (!data.isSelf && data.peerKind == 'user')
          (
            icon: 'privacy',
            label: 'Start Secret Chat',
            destructive: false,
            trailingChevron: false,
            onTap: () => showSecretChatsModal(
              context,
              store,
              initialStartUserId: pid,
            ),
          ),
        (
          icon: 'gift',
          label: 'Send Gift',
          destructive: false,
          trailingChevron: false,
          onTap: () => showSendStarGiftModal(
            context,
            store,
            peerId: pid,
            peerTitle: data.title,
          ),
        ),
        (
          icon: 'download',
          label: 'Export Chat History',
          destructive: false,
          trailingChevron: false,
          onTap: () => showChatExportModal(
            context,
            store,
            pid,
            data.title,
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
            peerId: pid,
            title: data.title,
          ),
        ),
        (
          icon: 'share',
          label: 'Share Profile',
          destructive: false,
          trailingChevron: false,
          onTap: () => _openQr(
            data.title,
            data.username,
            data.colorIndex,
            peerKind: data.peerKind,
            bareId: bareId,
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
            peerId: pid,
            title: data.title,
          ),
        ),
        if (data.info?.canJoin ?? false)
          (
            icon: 'add',
            label: 'Join Channel',
            destructive: false,
            trailingChevron: false,
            onTap: () => store.joinPeer(pid),
          )
        else
          (
            icon: 'logout',
            label: 'Leave Channel',
            destructive: true,
            trailingChevron: false,
            onTap: () => _confirmAndLeaveChat(
              pid,
              data.title,
              data.peerKind,
            ),
          ),
      ],
    ];
    return overflowItems;
  }

  Widget _buildProfileActionRow({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required List<_ProfileActionItem> actions,
  }) {
    if (config.profileActionsStyle == ProfileActionsStyle.classicTiles) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.24),
          borderRadius: BorderRadius.circular(18),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        child: Row(
          children: <Widget>[
            for (var i = 0; i < actions.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: _ProfileClassicTile(
                  key: actions[i].key,
                  icon: actions[i].icon,
                  label: actions[i].label,
                  active: actions[i].active,
                  fontFamily: fontFamily,
                  onTap: actions[i].onTap,
                ),
              ),
            ],
          ],
        ),
      );
    }
    return Row(
      children: <Widget>[
        for (var i = 0; i < actions.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _ProfileActionPill(
              key: actions[i].key,
              palette: p,
              transitionMode: config.transitionMode,
              icon: actions[i].icon,
              label: actions[i].label,
              active: actions[i].active,
              overHero: true,
              fontFamily: fontFamily,
              onTap: actions[i].onTap,
            ),
          ),
        ],
      ],
    );
  }
}
