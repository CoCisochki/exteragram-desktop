part of '../chat_store.dart';

extension ChatStoreDialogs on ChatStore {
  void selectFolder(int kind, int filterId) {
    _activeFolderKind = kind;
    _activeFilterId = filterId;
    _activeForumPeerId = 0;
    bridge.selectFolder(kind, filterId);
    _notify();
  }

  void setDialogSearch(String query) {
    _dialogSearch = query;
    bridge.setDialogSearch(query);
    searchGlobalDebounced(query);
    _notify();
  }

  void loadMoreDialogs() {
    bridge.loadMoreDialogs();
  }

  _NavEntry _currentNavEntry() => (
        peerId: _activePeerId,
        topicRootId: _activeTopicRootId,
        topicTitle: _activeTopicTitle,
        topicColorId: _activeTopicColorId,
      );

  void _pushNavEntry(List<_NavEntry> stack, _NavEntry entry) {
    if (entry.peerId == 0) {
      return;
    }
    if (stack.isEmpty ||
        stack.last.peerId != entry.peerId ||
        stack.last.topicRootId != entry.topicRootId) {
      stack.add(entry);
      if (stack.length > 64) {
        stack.removeAt(0);
      }
    }
  }

  void _recordNavTransition(int targetPeerId, int targetTopicRootId) {
    if (_navigatingHistory) {
      return;
    }
    if (_activePeerId != 0 &&
        (_activePeerId != targetPeerId ||
            _activeTopicRootId != targetTopicRootId)) {
      _pushNavEntry(_navBackStack, _currentNavEntry());
    }
    _navForwardStack.clear();
  }

  void _restoreNavEntry(_NavEntry entry) {
    _navigatingHistory = true;
    try {
      if (entry.topicRootId != 0) {
        final match = forumTopicsFor(entry.peerId)
            .where((t) => t.rootId == entry.topicRootId);
        final topic = match.isNotEmpty
            ? match.first
            : ForumTopicItem(
                rootId: entry.topicRootId,
                title: entry.topicTitle,
                colorId: entry.topicColorId,
                iconId: 0,
                isGeneral: entry.topicRootId == 1,
                closed: false,
                isPinned: false,
                unreadCount: 0,
                isMuted: false,
                lastPreview: '',
                lastDate: 0,
                lastFromName: '',
              );
        openForumTopic(entry.peerId, topic);
      } else {
        openChat(entry.peerId);
      }
    } finally {
      _navigatingHistory = false;
    }
  }

  void openChat(int peerId) {
    if (peerId == 0) {
      return;
    }
    _mruPeers.remove(peerId);
    _mruPeers.insert(0, peerId);
    if (_mruPeers.length > 32) {
      _mruPeers.removeLast();
    }
    final suppressRead =
        _config.ayuGhostEnabled && _config.ayuDontReadMessages;
    var hasUnread = false;
    for (final d in _dialogs) {
      if (d.peerId == peerId) {
        hasUnread = d.unreadCount > 0;
        break;
      }
    }
    if (_activePeerId == peerId &&
        _activeTopicRootId == 0 &&
        _activeSavedSublistPeerId == 0) {
      if (!suppressRead && !hasUnread) {
        bridge.markChatRead(peerId);
      }
      chatJumpTick.value++;
      return;
    }
    _recordNavTransition(peerId, 0);
    _activePeerId = peerId;
    _activeTopicRootId = 0;
    _activeTopicTitle = '';
    _activeTopicColorId = 0;
    _activeSavedSublistPeerId = 0;
    _messages = const <ChatMessage>[];
    _readInboxMaxId = 0;
    _inboxReadTillId = 0;
    _firstUnreadMsgId = 0;
    _hasMoreOlder = false;
    _replyingTo = null;
    _editingMessage = null;
    _activeDraftText = '';
    _activeDraftReplyId = 0;
    _draftPendingForActiveThread = true;
    _hasMoreNewer = false;
    _replyKeyboard = const <List<String>>[];
    _replyKeyboardRich = const ReplyKeyboardRich.empty();
    clearPendingAttachments();
    _lastTypingSent = null;
    _peerInfo = null;
    _inChatSearchOpen = false;
    _inChatSearchQuery = '';
    _chatSearchResults = const <ChatMessage>[];
    bridge.openChat(peerId);
    loadPinnedMessages(peerId);
    bridge.loadAvailableReactions(peerId);
    if (!suppressRead && !hasUnread) {
      bridge.markChatRead(peerId);
    }
    if (_infoPanelOpen) {
      loadSharedMedia(peerId, 'photos');
    }
    _notify();
  }

  void markActiveChatRead() {
    if (_activePeerId == 0) {
      return;
    }
    final suppressRead =
        _config.ayuGhostEnabled && _config.ayuDontReadMessages;
    if (suppressRead) {
      return;
    }
    bridge.markChatRead(_activePeerId);
  }

  void openForumPane(int peerId) {
    if (peerId == 0) {
      return;
    }
    if (_activeForumPeerId != peerId) {
      _activeForumMembersCount = 0;
    }
    _activeForumPeerId = peerId;
    bridge.loadForumTopics(peerId);
    _notify();
  }

  void closeForumPane() {
    if (_activeForumPeerId != 0) {
      _activeForumPeerId = 0;
      _activeForumMembersCount = 0;
      _notify();
    }
  }

  void openForumTopic(int peerId, Object topicOrRootId) {
    if (peerId == 0) {
      return;
    }
    final ForumTopicItem topic;
    if (topicOrRootId is ForumTopicItem) {
      topic = topicOrRootId;
    } else if (topicOrRootId is int) {
      final match =
          forumTopicsFor(peerId).where((t) => t.rootId == topicOrRootId);
      topic = match.isNotEmpty
          ? match.first
          : ForumTopicItem(
              rootId: topicOrRootId,
              title: '',
              colorId: 0,
              iconId: 0,
              isGeneral: topicOrRootId == 1,
              closed: false,
              isPinned: false,
              unreadCount: 0,
              isMuted: false,
              lastPreview: '',
              lastDate: 0,
              lastFromName: '',
            );
    } else {
      return;
    }
    _mruPeers.remove(peerId);
    _mruPeers.insert(0, peerId);
    if (_mruPeers.length > 32) {
      _mruPeers.removeLast();
    }
    if (peerId == _activePeerId &&
        topic.rootId == _activeTopicRootId &&
        _activeSavedSublistPeerId == 0) {
      chatJumpTick.value++;
      return;
    }
    _recordNavTransition(peerId, topic.rootId);
    _activePeerId = peerId;
    _activeTopicRootId = topic.rootId;
    _activeTopicTitle = topic.title;
    _activeTopicColorId = topic.colorId;
    _activeSavedSublistPeerId = 0;
    _messages = const <ChatMessage>[];
    _readInboxMaxId = 0;
    _inboxReadTillId = 0;
    _firstUnreadMsgId = 0;
    _hasMoreOlder = false;
    _replyingTo = null;
    _editingMessage = null;
    _activeDraftText = '';
    _activeDraftReplyId = 0;
    _draftPendingForActiveThread = true;
    _hasMoreNewer = false;
    _replyKeyboard = const <List<String>>[];
    _replyKeyboardRich = const ReplyKeyboardRich.empty();
    clearPendingAttachments();
    _lastTypingSent = null;
    _inChatSearchOpen = false;
    _inChatSearchQuery = '';
    _chatSearchResults = const <ChatMessage>[];
    bridge.openForumTopic(peerId, topic.rootId);
    loadPinnedMessages(peerId, topicRootId: topic.rootId);
    bridge.loadAvailableReactions(peerId);
    if (_infoPanelOpen) {
      loadSharedMedia(peerId, 'photos');
    }
    _notify();
  }

  void openForumAllMessages(int peerId) {
    if (peerId == 0) {
      return;
    }
    if (peerId == _activePeerId &&
        _activeTopicRootId == 0 &&
        _activeSavedSublistPeerId == 0) {
      chatJumpTick.value++;
      return;
    }
    _recordNavTransition(peerId, 0);
    _activePeerId = peerId;
    _activeTopicRootId = 0;
    _activeTopicTitle = '';
    _activeTopicColorId = 0;
    _activeSavedSublistPeerId = 0;
    _messages = const <ChatMessage>[];
    _readInboxMaxId = 0;
    _inboxReadTillId = 0;
    _firstUnreadMsgId = 0;
    _hasMoreOlder = false;
    _hasMoreNewer = false;
    _replyKeyboard = const <List<String>>[];
    _replyKeyboardRich = const ReplyKeyboardRich.empty();
    _activeDraftText = '';
    _activeDraftReplyId = 0;
    _draftPendingForActiveThread = true;
    bridge.openForumTopic(peerId, 0);
    loadPinnedMessages(peerId);
    _notify();
  }

  void markTopicRead(int peerId, int topicRootId, {bool force = false}) {
    if (peerId == 0 || topicRootId <= 0) {
      return;
    }
    if (!force && _config.ayuGhostEnabled && _config.ayuDontReadMessages) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'mark_topic_read',
      'peerId': ChatStore._u64(peerId),
      'arg1': '$topicRootId',
      'force': force,
    });
    _clearLocalTopicUnread(peerId, topicRootId);
  }

  void addChatMembersByIds(int peerId, List<int> userIds) {
    final ids =
        userIds.where((id) => id != 0).toSet().toList(growable: false);
    if (peerId == 0 || ids.isEmpty) {
      return;
    }
    bridge.updateChatAdmin(<String, dynamic>{
      'peerId': ChatStore._u64(peerId),
      'action': 'add_members_by_ids',
      'userIds': ids.map(ChatStore._u64).toList(growable: false),
      'userPeerIds': ids.map(ChatStore._u64).toList(growable: false),
    });
  }

  void openSavedMessages() {
    if (_session.selfId != 0) {
      openChat(_session.selfId);
    }
  }

  void closeActiveChat() {
    if (_activePeerId == 0) {
      return;
    }
    _activePeerId = 0;
    _activeTopicRootId = 0;
    _activeTopicTitle = '';
    _activeTopicColorId = 0;
    _activeSavedSublistPeerId = 0;
    _messages = const <ChatMessage>[];
    _readInboxMaxId = 0;
    _inboxReadTillId = 0;
    _firstUnreadMsgId = 0;
    _hasMoreOlder = false;
    _hasMoreNewer = false;
    _replyKeyboard = const <List<String>>[];
    _replyKeyboardRich = const ReplyKeyboardRich.empty();
    _replyingTo = null;
    _editingMessage = null;
    _activeDraftText = '';
    _activeDraftReplyId = 0;
    _draftPendingForActiveThread = false;
    clearPendingAttachments();
    _peerInfo = null;
    _inChatSearchOpen = false;
    _inChatSearchQuery = '';
    _chatSearchResults = const <ChatMessage>[];
    bridge.openChat(0);
    _notify();
  }

  bool navigateBack() {
    if (_navBackStack.isNotEmpty) {
      final prev = _navBackStack.removeLast();
      final curr = _currentNavEntry();
      if (curr.peerId != 0 &&
          (curr.peerId != prev.peerId ||
              curr.topicRootId != prev.topicRootId)) {
        _pushNavEntry(_navForwardStack, curr);
      }
      _restoreNavEntry(prev);
      return true;
    }
    if (_activePeerId != 0) {
      _pushNavEntry(_navForwardStack, _currentNavEntry());
      closeActiveChat();
      return true;
    }
    return false;
  }

  bool navigateForward() {
    if (_navForwardStack.isEmpty) {
      return false;
    }
    final next = _navForwardStack.removeLast();
    final curr = _currentNavEntry();
    if (curr.peerId != 0 &&
        (curr.peerId != next.peerId ||
            curr.topicRootId != next.topicRootId)) {
      _pushNavEntry(_navBackStack, curr);
    }
    _restoreNavEntry(next);
    return true;
  }

  void switchRelativeDialog(int delta) {
    if (_dialogs.isEmpty || delta == 0) {
      return;
    }
    final idx = _dialogs.indexWhere((d) => d.peerId == _activePeerId);
    final int nextIdx;
    if (idx < 0) {
      nextIdx = delta > 0 ? 0 : _dialogs.length - 1;
    } else {
      nextIdx = (idx + delta).clamp(0, _dialogs.length - 1);
    }
    if (nextIdx == idx) {
      return;
    }
    final target = _dialogs[nextIdx];
    if (target.isForum) {
      openForumPane(target.peerId);
    } else {
      openChat(target.peerId);
    }
  }

  void switchFolderBySlot(int slotIndex) {
    if (slotIndex < 0) {
      return;
    }
    final visible = <FolderItem>[];
    for (final f in _folders) {
      if (f.kind == 1) {
        continue;
      }
      if (f.kind == 0 && _config.hideAllChats) {
        continue;
      }
      visible.add(f);
    }
    if (_hasArchive && (!_config.hideArchiveFolder || _activeFolderKind == 1)) {
      visible.add(
        const FolderItem(
          kind: 1,
          filterId: 0,
          title: 'Archive',
          icon: 'archive',
          unreadCount: 0,
          unmutedUnreadCount: 0,
          mutedUnreadCount: 0,
        ),
      );
    }
    if (slotIndex < visible.length) {
      final f = visible[slotIndex];
      selectFolder(f.kind, f.filterId);
    }
  }

  void requestFocusDialogsSearch() {
    focusDialogsSearchTick.value++;
  }

  void requestClearDialogSearch() {
    clearDialogSearchTick.value++;
  }

  void requestCloseEmojiPicker() {
    closeEmojiPickerTick.value++;
  }

  void setEmojiPickerOpen(bool open) {
    if (emojiPickerOpenNotifier.value != open) {
      emojiPickerOpenNotifier.value = open;
    }
  }

  void searchGlobalDebounced(String query) {
    _globalSearchTimer?.cancel();
    if (query.trim().length < 2) {
      _globalSearchResults = const <GlobalSearchPeer>[];
      _notify();
      return;
    }
    _globalSearchTimer = Timer(const Duration(milliseconds: 280), () {
      bridge.globalSearch(query.trim());
    });
  }

  void loadFoldersDetail() => bridge.loadFolders();

  void saveFolder({
    int id = 0,
    required String title,
    String icon = '',
    bool contacts = false,
    bool nonContacts = false,
    bool groups = false,
    bool channels = false,
    bool bots = false,
    bool excludeMuted = false,
    bool excludeRead = false,
    bool excludeArchived = false,
  }) {
    bridge.saveFolder(<String, dynamic>{
      'id': id,
      'title': title,
      'icon': icon,
      'contacts': contacts,
      'nonContacts': nonContacts,
      'groups': groups,
      'channels': channels,
      'bots': bots,
      'excludeMuted': excludeMuted,
      'excludeRead': excludeRead,
      'excludeArchived': excludeArchived,
    });
  }

  void deleteFolder(int filterId) => bridge.deleteFolder(filterId);

  void pinDialog(int peerId, bool pinned) {
    if (peerId == 0) return;
    bridge.pinDialog(peerId, pinned);
    showToast(pinned ? 'Chat pinned' : 'Chat unpinned');
  }

  void pinSavedSublist(int peerId, bool pinned) {
    if (peerId == 0) return;
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'pin_saved_sublist',
      'peerId': ChatStore._u64(peerId),
      'pinned': pinned,
    });
    showToast(pinned ? 'Chat pinned' : 'Chat unpinned');
  }

  void archiveDialog(int peerId, bool archived) {
    if (peerId == 0) return;
    bridge.archiveDialog(peerId, archived);
    showToast(archived ? 'Chat archived' : 'Chat unarchived');
  }

  void markDialogUnread(int peerId, bool unread) {
    if (peerId == 0) return;
    bridge.markDialogUnread(peerId, unread);
  }

  void clearChatHistory(int peerId, {bool revoke = false}) {
    if (peerId == 0) return;
    bridge.clearChatHistory(peerId, revoke: revoke);
    showToast('History cleared');
  }

  void deleteOrLeaveChat(int peerId, {bool revoke = false}) {
    if (peerId == 0) return;
    if (_activePeerId == peerId) {
      closeActiveChat();
    }
    bridge.deleteOrLeaveChat(peerId, revoke: revoke);
    showToast('Chat removed');
  }

  void joinPeer(int peerId) {
    if (peerId == 0) return;
    bridge.joinPeer(peerId);
    showToast('Joining chat...');
  }

  void resolveUsername(String username) {
    final cleaned = username.trim();
    if (cleaned.isEmpty) return;
    bridge.resolveUsername(cleaned);
  }

  void resolveUsernameInfo(String username) {
    final cleaned = username.trim();
    if (cleaned.isEmpty) return;
    bridge.resolveUsernameInfo(cleaned);
  }

  void loadAvailableReactions(int peerId) {
    if (peerId != 0) {
      bridge.loadAvailableReactions(peerId);
    }
  }

  void openSearchWithQuery(String query) {
    final q = query.trim();
    setDialogSearch(q);
    final prev = openSearchQueryNotifier.value;
    openSearchQueryNotifier.value = (query: q, seq: prev.seq + 1);
    requestFocusDialogsSearch();
  }

  void pinDialogInFolder(int peerId, int filterId, bool pinned) {
    if (peerId == 0) {
      return;
    }
    bridge.pinDialogInFolder(peerId, filterId, pinned);
    showToast(pinned ? 'Chat pinned in folder' : 'Chat unpinned from folder');
  }

  void reorderFolders(List<int> ids) {
    if (ids.isEmpty) {
      return;
    }
    bridge.reorderFolders(ids);
  }

  void exportFolderLink(int filterId, String title) {
    if (filterId == 0) {
      return;
    }
    bridge.exportFolderLink(filterId, title);
  }

  void checkFolderLink(String slug) {
    final clean = slug.trim();
    if (clean.isEmpty) {
      return;
    }
    _folderInviteInfo = null;
    bridge.checkFolderLink(clean);
    notifyListeners();
  }

  void joinFolderLink(String slug) {
    final clean = slug.trim();
    if (clean.isEmpty) {
      return;
    }
    bridge.joinFolderLink(clean);
  }

  void loadSavedSublists() {
    bridge.loadSavedSublists();
  }

  void setPeerMuteDuration(
    int peerId, {
    String mode = 'unmute',
    int seconds = 0,
    bool? silent,
  }) {
    if (peerId == 0) {
      return;
    }
    bridge.peerNotifyAction(<String, dynamic>{
      'action': 'set_mute',
      'peerId': formatUint64Id(peerId),
      'mode': mode,
      if (seconds > 0) 'seconds': seconds,
      if (silent != null) 'silent': silent,
    });
  }

  void setPeerCustomSound(
    int peerId, {
    String soundType = 'default',
    int ringtoneId = 0,
  }) {
    if (peerId == 0) {
      return;
    }
    bridge.peerNotifyAction(<String, dynamic>{
      'action': 'set_sound',
      'peerId': formatUint64Id(peerId),
      'soundType': soundType,
      if (soundType == 'ringtone' && ringtoneId != 0)
        'ringtoneId': formatUint64Id(ringtoneId),
    });
  }

  void dismissInAppNotification(
    int peerId, {
    int msgId = 0,
    int receivedAtMs = 0,
  }) {
    if (peerId == 0 && msgId == 0) {
      if (_inAppNotifications.isEmpty) {
        return;
      }
      _clearInAppNotifications();
      _notifyShell();
      return;
    }
    var removed = false;
    _inAppNotifications.removeWhere((n) {
      final match = n.peerId == peerId &&
          (msgId == 0 || n.msgId == msgId) &&
          (receivedAtMs == 0 || n.receivedAtMs == receivedAtMs);
      if (match) {
        _inAppNotificationTimers.remove(_inAppNotifKey(n))?.cancel();
        removed = true;
      }
      return match;
    });
    if (removed) {
      _notifyShell();
    }
  }

  void openInAppNotification(InAppNotificationItem item) {
    dismissInAppNotification(
      item.peerId,
      msgId: item.msgId,
      receivedAtMs: item.receivedAtMs,
    );
    if (item.peerId == 0) {
      return;
    }
    if (item.topicRootId > 0) {
      openForumTopic(item.peerId, item.topicRootId);
    } else if (_activePeerId != item.peerId) {
      openChat(item.peerId);
    }
    if (item.msgId != 0) {
      jumpToMessage(item.peerId, item.msgId);
    }
  }

  bool _dialogMatchesFolderFilter(
    DialogItem dialog,
    String kind,
    int filterId, {
    ChatFolderDetail? detail,
    Set<int>? contactIds,
  }) {
    final norm = kind.trim().toLowerCase();
    if (norm == 'archive' || norm == '1') {
      return dialog.isArchived;
    }
    if ((norm == 'all' || norm == '0') && filterId == 0) {
      return !dialog.isArchived;
    }
    if (detail == null) {
      return _activeFolderKind == 2 && _activeFilterId == filterId;
    }
    if (detail.excludePeerIds.contains(dialog.peerId)) {
      return false;
    }
    if (detail.includePeerIds.contains(dialog.peerId)) {
      return true;
    }
    if (detail.excludeArchived && dialog.isArchived) {
      return false;
    }
    if (detail.excludeMuted && dialog.isMuted) {
      return false;
    }
    switch (dialog.peerKind) {
      case 'bot':
        return detail.bots;
      case 'group':
        return detail.groups;
      case 'channel':
        return detail.channels;
      default:
        final isContact = contactIds?.contains(dialog.peerId) ?? false;
        return isContact ? detail.contacts : detail.nonContacts;
    }
  }

  void markFolderRead(String kind, int filterId) {
    final norm = kind.trim().toLowerCase();
    final isArchive = norm == 'archive' || norm == '1';
    final isAll = (norm == 'all' || norm == '0') && filterId == 0;
    final folderKind = isArchive ? 1 : (isAll ? 0 : 2);
    final targetFilterId = isArchive || isAll ? 0 : filterId;
    if (bridge.hasMarkFolderRead) {
      bridge.markFolderRead(folderKind, targetFilterId);
      return;
    }
    final isCustom = !isArchive && !isAll;
    ChatFolderDetail? detail;
    Set<int>? contactIds;
    if (isCustom) {
      for (final f in _foldersDetail) {
        if (f.id == filterId) {
          detail = f;
          break;
        }
      }
      if (detail == null && !(_activeFolderKind == 2 && _activeFilterId == filterId)) {
        showToast('Folder details unavailable');
        return;
      }
      if (detail != null && detail.contacts != detail.nonContacts) {
        contactIds = _contacts.map((c) => c.peerId).toSet();
      }
    }
    final unreadPeerIds = <int>[];
    for (final d in _dialogs) {
      if (d.unreadCount > 0 &&
          _dialogMatchesFolderFilter(
            d,
            kind,
            filterId,
            detail: detail,
            contactIds: contactIds,
          )) {
        unreadPeerIds.add(d.peerId);
      }
    }
    for (final peerId in unreadPeerIds) {
      bridge.markPeerReadExplicit(peerId);
    }
    showToast(
      unreadPeerIds.isEmpty
          ? 'No unread chats'
          : 'Marked ${unreadPeerIds.length} ${unreadPeerIds.length == 1 ? 'chat' : 'chats'} as read',
    );
  }
}
