part of '../chat_admin_modal.dart';

extension _ChatAdminDialogActions on _ChatAdminDialogState {
  String _normalizeUsername(String raw) {
    final trimmed = raw.trim();
    return trimmed.startsWith('@') ? trimmed.substring(1).trim() : trimmed;
  }

  void _saveInfo(ChatAdminState admin) {
    if (!admin.canEditInfo || _pendingInfoSaveCount > 0) {
      return;
    }
    final nextTitle = _titleCtrl.text.trim();
    final nextAbout = _aboutCtrl.text;
    final nextUsername = _normalizeUsername(_usernameCtrl.text);
    if (nextTitle.isEmpty) {
      widget.store.showToast('Title cannot be empty');
      return;
    }
    var count = 0;
    if (nextTitle != admin.title) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'edit_title',
        extra: <String, dynamic>{'title': nextTitle},
      );
      count++;
    }
    if (nextAbout != admin.about) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'edit_about',
        extra: <String, dynamic>{'about': nextAbout},
      );
      count++;
    }
    if (!admin.isBasicGroup && nextUsername != admin.username) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'update_username',
        extra: <String, dynamic>{'username': nextUsername},
      );
      count++;
    }
    if (count > 0) {
      _infoSaveTimer?.cancel();
      _setState(() => _pendingInfoSaveCount = count);
      _infoSaveTimer = Timer(const Duration(seconds: 8), () {
        if (mounted && _pendingInfoSaveCount > 0) {
          _setState(() => _pendingInfoSaveCount = 0);
        }
      });
    }
  }

  void _pickChatPhoto() {
    _photoPickSub?.cancel();
    final reqId = ++_ChatAdminDialogState._photoPickSeq;
    _photoPickSub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'file_picked') {
        return;
      }
      final payloadReqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
      if (payloadReqId != reqId) {
        return;
      }
      _photoPickSub?.cancel();
      _photoPickSub = null;
      final rawPaths = event.payload['paths'] as List<dynamic>? ?? const [];
      final paths = rawPaths.whereType<String>().toList(growable: false);
      if (paths.isNotEmpty) {
        widget.store.updateChatAdmin(
          widget.peerId,
          'upload_photo',
          extra: <String, dynamic>{'path': paths.first},
        );
        widget.store.showToast('Updating chat photo…');
      }
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: true);
  }

  Future<void> _clearChatPhoto() async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Remove Photo',
      message: 'Remove the current group or channel photo?',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(widget.peerId, 'clear_photo');
  }

  void _setSlowMode(int seconds) {
    if (_slowMode == seconds) {
      return;
    }
    _setState(() => _slowMode = seconds);
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_slow_mode',
      extra: <String, dynamic>{'seconds': seconds},
    );
  }

  void _setHistoryTtl(int ttlSeconds) {
    if (_historyTtl == ttlSeconds) {
      return;
    }
    _setState(() => _historyTtl = ttlSeconds);
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_history_ttl',
      extra: <String, dynamic>{'period': ttlSeconds},
    );
  }

  void _saveReactions({
    String? modeOverride,
    bool? paidOverride,
  }) {
    final mode = modeOverride ?? _reactionsMode;
    final paid = paidOverride ?? _paidReactionsEnabled;
    final parsedLimit = int.tryParse(_reactionLimitCtrl.text.trim());
    final limit = (parsedLimit != null && parsedLimit > 0)
        ? parsedLimit.clamp(1, 11)
        : _reactionsLimit;
    _setState(() {
      _reactionsMode = mode;
      if (mode == 'all') {
        _allowCustomReactions = true;
      } else if (mode == 'default') {
        _allowCustomReactions = false;
      }
      _paidReactionsEnabled = paid;
      _reactionsLimit = limit;
    });
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_available_reactions',
      extra: <String, dynamic>{
        'mode': mode,
        'emojis': _selectedReactionEmojis,
        'limit': limit,
        'paidEnabled': paid,
      },
    );
  }

  Future<void> _pickDiscussionGroup(ChatAdminState admin) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    final selected = await showExteraDialog<int>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _DiscussionGroupPickerDialog(
        store: widget.store,
        palette: p,
        config: config,
        fontFamily: fontFamily,
        channelPeerId: widget.peerId,
        currentDiscussionPeerId: admin.discussionPeerId,
      ),
    );
    if (selected == null || !mounted) {
      return;
    }
    _pendingDiscussionPeerId = selected;
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_discussion_group',
      extra: <String, dynamic>{'groupPeerId': '$selected'},
    );
  }

  void _toggleRightBit(int bit, bool allowed) {
    _setState(() {
      // Bit set in C++ mask means restricted; switch ON means allowed (bit 0).
      if (allowed) {
        _rightsMask &= ~(1 << bit);
      } else {
        _rightsMask |= (1 << bit);
      }
    });
  }

  void _saveDefaultRights() {
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_default_rights',
      extra: <String, dynamic>{'defaultRightsMask': _rightsMask},
    );
  }

  Future<void> _promoteOrEditAdmin(
    ChatParticipantItem item,
    ChatAdminState admin, {
    required bool isAlreadyAdmin,
  }) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final initialMask = isAlreadyAdmin
        ? item.adminRightsMask
        : (admin.isChannel
            ? _kDefaultChannelAdminRightsMask
            : _kDefaultGroupAdminRightsMask);

    final res = await showExteraDialog<({int rightsMask, String rank, bool demote})>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _AdminRightsDialog(
        palette: p,
        config: config,
        fontFamily: fontFamily,
        item: item,
        admin: admin,
        isAlreadyAdmin: isAlreadyAdmin,
        initialRightsMask: initialMask,
      ),
    );
    if (res == null || !mounted) {
      return;
    }
    if (res.demote) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'set_admin',
        extra: <String, dynamic>{
          'userPeerId': '${item.peerId}',
          'isAdmin': false,
        },
      );
    } else {
      widget.store.updateChatAdmin(
        widget.peerId,
        'set_admin',
        extra: <String, dynamic>{
          'userPeerId': '${item.peerId}',
          'isAdmin': true,
          'rightsMask': res.rightsMask,
          'rank': res.rank.trim(),
        },
      );
    }
    _scheduleParticipantsReload();
  }

  Future<void> _restrictMember(
    ChatParticipantItem item,
    ChatAdminState admin,
  ) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final res = await showExteraDialog<({int rightsMask, int untilDate})>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _MemberRestrictionsDialog(
        palette: p,
        config: config,
        fontFamily: fontFamily,
        item: item,
        initialRightsMask: item.restrictedRightsMask,
      ),
    );
    if (res == null || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'restrict_member',
      extra: <String, dynamic>{
        'userPeerId': '${item.peerId}',
        'rightsMask': res.rightsMask,
        'untilDate': res.untilDate,
      },
    );
    _scheduleParticipantsReload();
  }

  Future<void> _demoteAdmin(ChatParticipantItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Dismiss Admin',
      message: 'Remove administrator rights from ${item.name}?',
      confirmLabel: 'Demote',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_admin',
      extra: <String, dynamic>{
        'userPeerId': '${item.peerId}',
        'isAdmin': false,
      },
    );
    _scheduleParticipantsReload();
  }

  Future<void> _kickMember(ChatParticipantItem item, ChatAdminState admin) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: admin.isChannel ? 'Remove Subscriber' : 'Remove from Group',
      message: admin.isChannel
          ? 'Remove ${item.name} from this channel? They can rejoin via an invite link.'
          : 'Remove ${item.name} from this group? They can rejoin via an invite link or be re-added.',
      confirmLabel: admin.isChannel ? 'Remove' : 'Remove from Group',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'kick_member',
      extra: <String, dynamic>{
        'userPeerId': '${item.peerId}',
        'userId': '${item.peerId}',
      },
    );
    _scheduleParticipantsReload();
  }

  Future<void> _banMember(ChatParticipantItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Ban User',
      message:
          'Permanently ban ${item.name} from this chat? They will be added to the banned list and cannot rejoin unless unbanned.',
      confirmLabel: 'Ban User',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'ban_member',
      extra: <String, dynamic>{
        'userPeerId': '${item.peerId}',
        'userId': '${item.peerId}',
      },
    );
    _scheduleParticipantsReload();
  }

  Future<void> _unbanMember(ChatParticipantItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Unban Member',
      message: 'Remove ${item.name} from the banned list?',
      confirmLabel: 'Unban',
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'unban_member',
      extra: <String, dynamic>{'userPeerId': '${item.peerId}'},
    );
    _scheduleParticipantsReload();
  }

  Future<void> _createOrEditInviteLink({InviteLinkItem? existing}) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final res = await showExteraDialog<
        ({
          String label,
          int expireDate,
          int usageLimit,
          bool requestApproval,
        })>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _InviteLinkEditorDialog(
        palette: p,
        config: config,
        fontFamily: fontFamily,
        existing: existing,
      ),
    );
    if (res == null || !mounted) {
      return;
    }
    if (existing == null) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'create_invite',
        extra: <String, dynamic>{
          'label': res.label,
          'expireDate': res.expireDate,
          'usageLimit': res.usageLimit,
          'requestApproval': res.requestApproval,
        },
      );
    } else {
      widget.store.updateChatAdmin(
        widget.peerId,
        'edit_invite',
        extra: <String, dynamic>{
          'link': existing.link,
          'label': res.label,
          'expireDate': res.expireDate,
          'usageLimit': res.usageLimit,
          'requestApproval': res.requestApproval,
        },
      );
    }
  }

  Future<void> _revokeInviteLink(InviteLinkItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Revoke Invite Link',
      message:
          'Revoke "${item.label.isNotEmpty ? item.label : item.link}"? Nobody will be able to join using it.',
      confirmLabel: 'Revoke',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'revoke_invite',
      extra: <String, dynamic>{'link': item.link},
    );
  }

  Future<void> _deleteInviteLink(InviteLinkItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Delete Invite Link',
      message:
          'Permanently delete "${item.label.isNotEmpty ? item.label : item.link}"?',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'delete_invite',
      extra: <String, dynamic>{'link': item.link},
    );
  }

  Future<void> _destroyRevokedInvites() async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Delete All Revoked',
      message: 'Permanently delete all revoked invite links?',
      confirmLabel: 'Delete All',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(widget.peerId, 'destroy_revoked_invites');
  }

  void _copyInviteLink(String link) {
    Clipboard.setData(ClipboardData(text: link));
    widget.store.showToast('Invite link copied');
  }

  Future<void> _processAllJoinRequests({required bool approve}) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: approve ? 'Approve All Requests' : 'Decline All Requests',
      message: approve
          ? 'Approve all pending join requests?'
          : 'Decline all pending join requests?',
      confirmLabel: approve ? 'Approve All' : 'Decline All',
      destructive: !approve,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.processJoinRequest(
      widget.peerId,
      0,
      approve: approve,
      all: true,
    );
    widget.store.showToast(
      approve ? 'Approved all requests' : 'Declined all requests',
    );
  }

  String _chatTypeLabel(ChatAdminState admin) {
    if (admin.isChannel) {
      return 'Channel';
    }
    if (admin.isMegagroup) {
      return 'Supergroup';
    }
    if (admin.isBasicGroup) {
      return 'Basic Group';
    }
    return 'Group';
  }

  String _initialsFromTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first.toUpperCase();
  }

  bool _resolvedHasAvatar() {
    final info = widget.store.peerInfo;
    if (info != null && info.peerId == widget.peerId) {
      return info.hasAvatar;
    }
    for (final d in widget.store.dialogs) {
      if (d.peerId == widget.peerId) {
        return d.hasAvatar;
      }
    }
    return false;
  }

  Future<void> _confirmDeleteChat(ChatAdminState admin) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final name = admin.title.isNotEmpty ? admin.title : 'this chat';
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Delete Chat',
      message: 'Delete or leave "$name"? This action cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (ok && mounted) {
      Navigator.of(context).pop();
      widget.store.deleteOrLeaveChat(widget.peerId, revoke: true);
    }
  }

  Future<void> _openParticipantActionPicker(
    ChatAdminState admin,
    String filter,
  ) async {
    widget.store.loadContacts();
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    if (filter == 'recent' || filter == 'restricted' || filter == 'bots') {
      final existingIds = widget.store
          .chatParticipantsFor(widget.peerId, 'recent')
          .map((m) => m.peerId)
          .toSet();
      final selectedIds = await showExteraDialog<List<int>>(
        context: context,
        barrierColor: Colors.black54,
        builder: (_) => _AddMembersDialog(
          store: widget.store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
          existingMemberIds: existingIds,
          isChannel: admin.isChannel,
        ),
      );
      if (selectedIds == null || selectedIds.isEmpty || !mounted) {
        return;
      }
      widget.store.addChatMembersByIds(widget.peerId, selectedIds);
      _scheduleParticipantsReload();
      return;
    }

    final picked = await showExteraDialog<ContactPeerItem>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogCtx) => _ContactPickDialog(
        store: widget.store,
        palette: p,
        config: config,
        fontFamily: fontFamily,
        title: filter == 'admins' ? 'Select Admin' : 'Select User to Ban',
      ),
    );
    if (picked == null || !mounted) {
      return;
    }
    final participant = ChatParticipantItem(
      peerId: picked.peerId,
      name: picked.name,
      username: picked.username,
      initials: picked.initials,
      colorIndex: picked.colorIndex,
      hasAvatar: picked.hasAvatar,
    );
    if (filter == 'admins') {
      await _promoteOrEditAdmin(participant, admin, isAlreadyAdmin: false);
    } else if (filter == 'banned') {
      await _banMember(participant);
    }
  }
}
