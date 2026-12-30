part of '../profile_modal.dart';

extension _PeerProfileModalStateActions on _PeerProfileModalState {
  void _loadInitialData() {
    final pid = _targetPeerId;
    if (pid == 0) {
      return;
    }
    widget.store.loadProfileInfo(pid);
    widget.store.loadStarGifts(peerId: pid);
    widget.store.starGiftCollectionsAction(<String, dynamic>{
      'action': 'load',
      'peerId': pid.toString(),
    });
    _requestedMedia.add('media');
    widget.store.loadSharedMedia(pid, 'media');

    final resolved = _resolveProfileData();
    final info = resolved.info;
    final kind = resolved.peerKind;
    final isSelf = pid == widget.store.session.selfId || (info?.isSelf ?? false);
    final bareId = ExteraBadgesService.peerIdToBareId(pid);
    if (bareId > 0) {
      final existingBadge = widget.store.exteraBadges.badgeForPeer(
        pid,
        isChannel: kind == 'channel',
      );
      if (isSelf || (existingBadge != null && existingBadge.number == null)) {
        unawaited(
          widget.store.exteraBadges.fetchProfileDetail(
            bareId,
            isChannel: kind == 'channel',
          ),
        );
      }
    }
    if (isSelf) {
      widget.store.loadWalletState();
      _storiesLoaded = true;
      _archiveLoaded = true;
      widget.store.openPeerStories(pid);
      widget.store.loadStoryArchive(pid);
      if (!_userPickedTab) {
        _activeTab = _ProfileTab.posts;
      }
    }
    if (kind == 'group' || kind == 'channel') {
      _adminLoaded = true;
      widget.store.loadChatAdmin(pid);
      if (kind == 'channel') {
        _similarLoaded = true;
        widget.store.loadSimilarChannels(pid);
      }
      if (kind == 'group') {
        if (!_userPickedTab) {
          _activeTab = _ProfileTab.members;
        }
        _participantsLoaded = true;
        widget.store.loadChatParticipants(pid, 'recent');
      }
    }
    if (!isSelf && kind != 'channel' && kind != 'group') {
      _commonGroupsLoaded = true;
      widget.store.loadCommonGroups(pid);
      _storiesLoaded = true;
      widget.store.openPeerStories(pid);
    }
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) {
      return;
    }
    if (_avatarExpanded && _scrollCtrl.offset > 28.0) {
      _setState(() => _avatarExpanded = false);
    }
    final span = math.max(1.0, _lastHeroHeight - 58.0);
    final next = (_scrollCtrl.offset / span).clamp(0.0, 1.0);
    if ((next - _collapseProgressNotifier.value).abs() >= 0.002) {
      _collapseProgressNotifier.value = next;
    }
  }

  String _collapsedTabSubtitle(
    ChatStore store,
    int pid, {
    required bool isSelf,
    required int membersCount,
    required int giftsCount,
    required int commonGroupsCount,
  }) {
    switch (_activeTab) {
      case _ProfileTab.posts:
        final n = store.peerStoriesFor(pid).isNotEmpty
            ? store.peerStoriesFor(pid).length
            : (isSelf ? store.storySavedProfile.length : 0);
        return '$n ${n == 1 ? 'post' : 'posts'}';
      case _ProfileTab.archivedPosts:
        final n = store.storyArchive.length;
        return '$n ${n == 1 ? 'archived post' : 'archived posts'}';
      case _ProfileTab.members:
        final pCount = store.chatParticipantsFor(pid, 'recent').length;
        final n = math.max(0, pCount > 0 ? pCount : membersCount);
        return '${formatGroupedInt(n)} ${n == 1 ? 'member' : 'members'}';
      case _ProfileTab.media:
        final n = store.sharedMediaFor(pid, 'media').length;
        return '${formatGroupedInt(n)} media';
      case _ProfileTab.files:
        final n = store.sharedMediaFor(pid, 'files').length;
        return '${formatGroupedInt(n)} ${n == 1 ? 'file' : 'files'}';
      case _ProfileTab.links:
        final n = store.sharedMediaFor(pid, 'links').length;
        return '${formatGroupedInt(n)} ${n == 1 ? 'link' : 'links'}';
      case _ProfileTab.music:
        final n = store.sharedMediaFor(pid, 'music').length;
        return '${formatGroupedInt(n)} music';
      case _ProfileTab.voice:
        final n = store.sharedMediaFor(pid, 'voice').length;
        return '${formatGroupedInt(n)} voice';
      case _ProfileTab.gifs:
        final n = store.sharedMediaFor(pid, 'gifs').length;
        return '${formatGroupedInt(n)} ${n == 1 ? 'GIF' : 'GIFs'}';
      case _ProfileTab.gifts:
        final safeGifts = math.max(0, giftsCount);
        return '${formatGroupedInt(safeGifts)} ${safeGifts == 1 ? 'gift' : 'gifts'}';
      case _ProfileTab.groups:
        final safeGroups = math.max(0, commonGroupsCount);
        return '${formatGroupedInt(safeGroups)} ${safeGroups == 1 ? 'group' : 'groups'}';
    }
  }

  void _handleBack() {
    if (!mounted) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) {
      return;
    }
    Navigator.of(context).pop();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) {
      return false;
    }
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return false;
    }
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) {
      return false;
    }
    Navigator.of(context).pop();
    return true;
  }

  ({
    PeerInfo? info,
    DialogItem? dialog,
    String title,
    String username,
    String phone,
    String about,
    String subtitle,
    String peerKind,
    int colorIndex,
    String initials,
    bool hasAvatar,
    bool isVerified,
    bool isPremium,
    bool isScam,
    bool isFake,
    int emojiStatusDocId,
    int wornCollectibleId,
    String wornCollectibleSlug,
    String wornCollectibleTitle,
    int wornCollectibleDocId,
    int wornCollectiblePatternDocId,
    int wornCollectibleCenterColor,
    int wornCollectibleEdgeColor,
    int wornCollectiblePatternColor,
    int wornCollectibleTextColor,
    bool isMuted,
    bool isSelf,
    int membersCount,
    String birthday,
    int muteUntil,
    bool silentPosts,
    int soundId,
    int personalChannelId,
    String personalChannelTitle,
    int accentColorIndex,
    int profileColorIndex,
    String displayId,
  }) _resolveProfileData() {
    final store = widget.store;
    final pid = _targetPeerId;
    final self = store.session;
    final info = store.profileFor(pid) ??
        (store.peerInfo?.peerId == pid ? store.peerInfo : null);
    DialogItem? dialog;
    for (final d in store.dialogs) {
      if (d.peerId == pid) {
        dialog = d;
        break;
      }
    }
    final isSelf = (info?.isSelf ?? false) || (pid != 0 && pid == self.selfId);
    final title = (info != null && info.title.trim().isNotEmpty)
        ? info.title.trim()
        : (dialog != null && dialog.title.trim().isNotEmpty)
            ? dialog.title.trim()
            : (isSelf && self.selfName.trim().isNotEmpty)
                ? self.selfName.trim()
                : 'Profile';
    final rawUsername = (info != null && info.username.trim().isNotEmpty)
        ? info.username.trim()
        : (isSelf ? self.selfUsername.trim() : '');
    final username = rawUsername.replaceFirst(RegExp(r'^@+'), '');
    final rawPhone = (info != null && info.phone.trim().isNotEmpty)
        ? info.phone.trim()
        : (isSelf ? self.selfPhone.trim() : '');
    final phone = rawPhone.isEmpty
        ? ''
        : (rawPhone.startsWith('+') ? rawPhone : '+$rawPhone');
    final about = info?.about.trim() ?? '';
    final peerKind = info?.peerKind ?? dialog?.peerKind ?? 'user';
    final colorIndex = info?.colorIndex ??
        dialog?.colorIndex ??
        (isSelf ? self.selfColorIndex : 0);
    final initials = (info != null && info.initials.isNotEmpty)
        ? info.initials
        : (dialog != null && dialog.initials.isNotEmpty)
            ? dialog.initials
            : _PeerProfileModalState._initials(title);
    final hasAvatar = info?.hasAvatar ?? dialog?.hasAvatar ?? (pid != 0);
    final isVerified = info?.isVerified ?? dialog?.isVerified ?? false;
    final isPremium =
        info?.isPremium ?? (isSelf ? store.premiumStars.isPremium : false);
    final isScam = info?.isScam ?? dialog?.isScam ?? false;
    final isFake = info?.isFake ?? dialog?.isFake ?? false;
    final emojiStatusDocId = info?.emojiStatusDocId ??
        dialog?.emojiStatusDocId ??
        0;
    final wornCollectibleId = info?.wornCollectibleId ?? 0;
    final wornCollectibleSlug = info?.wornCollectibleSlug ?? '';
    final wornCollectibleTitle = info?.wornCollectibleTitle ?? '';
    final wornCollectibleDocId = info?.wornCollectibleDocId ?? 0;
    final wornCollectiblePatternDocId = info?.wornCollectiblePatternDocId ?? 0;
    final wornCollectibleCenterColor = info?.wornCollectibleCenterColor ?? 0;
    final wornCollectibleEdgeColor = info?.wornCollectibleEdgeColor ?? 0;
    final wornCollectiblePatternColor = info?.wornCollectiblePatternColor ?? 0;
    final wornCollectibleTextColor = info?.wornCollectibleTextColor ?? 0;
    final isMuted = info?.isMuted ?? dialog?.isMuted ?? false;
    final membersCount = math.max(0, info?.membersCount ?? 0);
    final birthday = formatPeerBirthday(info);
    final muteUntil = info?.muteUntil ?? 0;
    final silentPosts = info?.silentPosts ?? false;
    final soundId = info?.soundId ?? 0;
    final personalChannelId = info?.personalChannelId ?? 0;
    final personalChannelTitle = info?.personalChannelTitle.trim() ?? '';
    final accentColorIndex = info?.accentColorIndex ?? -1;
    final profileColorIndex = info?.profileColorIndex ?? -1;
    final displayId = (info != null && info.botApiId.isNotEmpty)
        ? info.botApiId
        : (info != null && info.bareId.isNotEmpty)
            ? info.bareId
            : (pid != 0 ? '$pid' : '');

    return (
      info: info,
      dialog: dialog,
      title: title,
      username: username,
      phone: phone,
      about: about,
      subtitle: info?.subtitle ?? '',
      peerKind: peerKind,
      colorIndex: colorIndex,
      initials: initials,
      hasAvatar: hasAvatar,
      isVerified: isVerified,
      isPremium: isPremium,
      isScam: isScam,
      isFake: isFake,
      emojiStatusDocId: emojiStatusDocId,
      wornCollectibleId: wornCollectibleId,
      wornCollectibleSlug: wornCollectibleSlug,
      wornCollectibleTitle: wornCollectibleTitle,
      wornCollectibleDocId: wornCollectibleDocId,
      wornCollectiblePatternDocId: wornCollectiblePatternDocId,
      wornCollectibleCenterColor: wornCollectibleCenterColor,
      wornCollectibleEdgeColor: wornCollectibleEdgeColor,
      wornCollectiblePatternColor: wornCollectiblePatternColor,
      wornCollectibleTextColor: wornCollectibleTextColor,
      isMuted: isMuted,
      isSelf: isSelf,
      membersCount: membersCount,
      birthday: birthday,
      muteUntil: muteUntil,
      silentPosts: silentPosts,
      soundId: soundId,
      personalChannelId: personalChannelId,
      personalChannelTitle: personalChannelTitle,
      accentColorIndex: accentColorIndex,
      profileColorIndex: profileColorIndex,
      displayId: displayId,
    );
  }

  void _syncMuteTicker(int muteUntil) {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final remaining = muteUntil - nowSec;
    final needsTicker = remaining > 0 && remaining <= 365 * 86400;
    if (needsTicker) {
      _muteTickTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) {
          _setState(() {});
        }
      });
    } else {
      _muteTickTimer?.cancel();
      _muteTickTimer = null;
    }
  }

  void _selectTab(
    _ProfileTab tab, {
    List<({_ProfileTab tab, String label})>? tabs,
  }) {
    var dir = _tabSwitchDir;
    if (tabs != null && tabs.isNotEmpty) {
      final oldIdx = tabs.indexWhere((t) => t.tab == _activeTab);
      final newIdx = tabs.indexWhere((t) => t.tab == tab);
      if (oldIdx >= 0 && newIdx >= 0 && oldIdx != newIdx) {
        dir = newIdx > oldIdx ? 1 : -1;
      }
    }
    _setState(() {
      _tabSwitchDir = dir;
      _activeTab = tab;
      _userPickedTab = true;
    });
    final pid = _targetPeerId;
    if (pid == 0) {
      return;
    }
    if (tab == _ProfileTab.posts) {
      widget.store.openPeerStories(pid);
      return;
    }
    if (tab == _ProfileTab.archivedPosts) {
      widget.store.loadStoryArchive(pid);
      return;
    }
    if (tab == _ProfileTab.members) {
      widget.store.loadChatParticipants(pid, 'recent');
      return;
    }
    if (tab == _ProfileTab.gifts) {
      widget.store.loadStarGifts(peerId: pid);
      widget.store.starGiftCollectionsAction(<String, dynamic>{
        'action': 'load',
        'peerId': pid.toString(),
      });
      return;
    }
    if (tab == _ProfileTab.groups) {
      widget.store.loadCommonGroups(pid);
      return;
    }
    final key = _PeerProfileModalState._tabKey(tab);
    if (_requestedMedia.add(key) ||
        widget.store.sharedMediaFor(pid, key).isEmpty) {
      widget.store.loadSharedMedia(pid, key);
    }
  }

  Future<void> _copyValue(
    String value,
    _CopyField field,
    String toast,
  ) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) {
      return;
    }
    widget.store.showToast(toast);
    _copyTimer?.cancel();
    _setState(() => _copiedField = field);
    _copyTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        _setState(() => _copiedField = null);
      }
    });
  }

  String? _shareUrlFor({
    required int peerId,
    required String username,
    required String peerKind,
    required String bareId,
  }) {
    if (username.isNotEmpty) {
      return 'https://t.me/$username';
    }
    final resolvedBare = bareId.isNotEmpty ? bareId : '$peerId';
    if (peerKind == 'user') {
      return 'tg://user?id=$resolvedBare';
    }
    if (peerKind == 'channel' && bareId.isNotEmpty) {
      return 'https://t.me/c/$bareId';
    }
    return null;
  }

  void _openQr(
    String title,
    String username,
    int colorIndex, {
    required String peerKind,
    required String bareId,
  }) {
    final pid = _targetPeerId;
    final url = _shareUrlFor(
      peerId: pid,
      username: username,
      peerKind: peerKind,
      bareId: bareId,
    );
    if (url == null) {
      final fallbackId = bareId.isNotEmpty ? bareId : '$pid';
      _copyValue(fallbackId, _CopyField.peerId, 'Chat ID copied');
      return;
    }
    showProfileQrModal(
      context,
      widget.store,
      title: title,
      url: url,
      subtitle: username.isNotEmpty ? '@$username' : null,
      peerId: pid,
      colorIndex: colorIndex,
    );
  }

  bool _isPeerBlocked(int peerId) {
    final override = _blockedOverrides[peerId];
    if (override != null) {
      return override;
    }
    return widget.store.blockedPeers.any((b) => b.peerId == peerId);
  }

  void _togglePeerBlocked(int peerId) {
    final nextBlocked = !_isPeerBlocked(peerId);
    _setState(() => _blockedOverrides[peerId] = nextBlocked);
    widget.store.setPeerBlocked(peerId, nextBlocked);
    widget.store.showToast(nextBlocked ? 'User blocked' : 'User unblocked');
  }

  void _openEditSelf() {
    final navContext = Navigator.of(context).context;
    Navigator.of(context).pop();
    showExteraSettingsModal(
      navContext,
      widget.store,
      initialPage: 'account',
    );
  }

  void _openSettingsSelf() {
    final navContext = Navigator.of(context).context;
    Navigator.of(context).pop();
    showExteraSettingsModal(navContext, widget.store);
  }

  void _pickProfilePhoto() {
    _avatarPickSub?.cancel();
    final reqId = ++_avatarPickSeq;
    _avatarPickSub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'file_picked') {
        return;
      }
      final payloadReqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
      if (payloadReqId != reqId) {
        return;
      }
      _avatarPickSub?.cancel();
      _avatarPickSub = null;
      final rawPaths = event.payload['paths'] as List<dynamic>? ?? const [];
      final paths = rawPaths.whereType<String>().toList(growable: false);
      if (paths.isNotEmpty) {
        widget.store.uploadProfilePhoto(paths.first);
      }
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: true);
  }

  Future<void> _openAvatarGallery(
    String title,
    int colorIndex,
    String initials,
    bool hasAvatar,
    bool isSelf,
    double avatarCorners,
  ) {
    return showPeerAvatarGallery(
      context,
      widget.store,
      peerId: _targetPeerId,
      title: title,
      colorIndex: colorIndex,
      initials: initials,
      hasAvatar: hasAvatar,
      isSelf: isSelf,
      avatarCorners: avatarCorners,
    );
  }

  Future<void> _confirmAndLeaveChat(
    int pid,
    String title,
    String peerKind,
  ) async {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final isChannel = peerKind == 'channel';
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: cfg,
      title: isChannel ? 'Leave Channel' : 'Leave Group',
      message: isChannel
          ? 'Leave "$title"?'
          : 'Leave "$title"?',
      confirmLabel: 'Leave',
      destructive: true,
      fontFamily: ff,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.deleteOrLeaveChat(pid);
    Navigator.of(context).pop();
  }

  Future<void> _openManageCollectionsModal(
    int pid,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    return showStarGiftCollectionsDialog(
      context,
      widget.store,
      peerId: pid,
      fontFamily: fontFamily,
      selectedCollectionId: _selectedCollectionId,
      onCollectionDeleted: () => _setState(() => _selectedCollectionId = 0),
    );
  }
}
