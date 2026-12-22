part of '../chat_store.dart';

extension ChatStoreMessages on ChatStore {
  void toggleShowFilteredMessages() {
    _showFilteredMessages = !_showFilteredMessages;
    _notify();
  }

  void loadAyuRegexFilters({int peerId = 0}) {
    bridge.ayuDbAction(jsonEncode(<String, dynamic>{
      'action': 'load_regex_filters',
      if (peerId != 0) 'peerId': formatUint64Id(peerId),
    }));
  }

  void addAyuRegexFilter(
    String pattern, {
    int peerId = 0,
    bool caseInsensitive = true,
    bool isShadowBanUser = false,
    int targetUserId = 0,
  }) {
    final cleaned = pattern.trim();
    if (!isShadowBanUser && cleaned.isEmpty) {
      return;
    }
    if (isShadowBanUser && targetUserId == 0) {
      return;
    }
    bridge.ayuDbAction(jsonEncode(<String, dynamic>{
      'action': 'add_regex_filter',
      'pattern': cleaned,
      'peerId': peerId != 0 ? formatUint64Id(peerId) : '0',
      'caseInsensitive': caseInsensitive,
      'isShadowBanUser': isShadowBanUser,
      'targetUserId':
          targetUserId != 0 ? formatUint64Id(targetUserId) : '0',
    }));
  }

  void deleteAyuRegexFilter(int id) {
    if (id == 0) {
      return;
    }
    bridge.ayuDbAction(jsonEncode(<String, dynamic>{
      'action': 'delete_regex_filter',
      'id': id,
    }));
  }

  void toggleAyuRegexFilter(int id, bool enabled) {
    if (id == 0) {
      return;
    }
    bridge.ayuDbAction(jsonEncode(<String, dynamic>{
      'action': 'toggle_regex_filter',
      'id': id,
      'enabled': enabled,
    }));
  }

  void requestEditHistory(int peerId, int msgId) {
    bridge.getEditHistory(peerId, msgId);
  }

  void markPeerReadExplicit(int peerId) {
    bridge.markPeerReadExplicit(peerId);
    showToast('Marked chat as read');
  }

  String redactForStreamer(String value, {String fallback = 'Hidden'}) {
    if (!_config.ayuStreamerMode || value.isEmpty) {
      return value;
    }
    return fallback;
  }

  void toggleInChatSearch() {
    _inChatSearchOpen = !_inChatSearchOpen;
    if (!_inChatSearchOpen) {
      _inChatSearchQuery = '';
      _chatSearchResults = const <ChatMessage>[];
    }
    _notify();
  }

  void openInChatSearch() {
    if (!_inChatSearchOpen) {
      _inChatSearchOpen = true;
      _notify();
    }
  }

  void closeInChatSearch() {
    if (_inChatSearchOpen) {
      _inChatSearchOpen = false;
      _inChatSearchQuery = '';
      _chatSearchResults = const <ChatMessage>[];
      _notify();
    }
  }

  bool editLastOutgoingMessage() {
    for (var i = _messages.length - 1; i >= 0; i--) {
      final m = _messages[i];
      if (!m.isService &&
          m.isOut &&
          !m.isDeletedLocally &&
          m.msgId > 0 &&
          m.msgId < 0x40000000 &&
          m.text.isNotEmpty) {
        setEditingMessage(m);
        return true;
      }
    }
    return false;
  }

  void setInChatSearchQuery(String query) {
    if (_inChatSearchQuery != query) {
      _inChatSearchQuery = query;
      if (query.trim().length >= 2) {
        searchChatMessagesServer(query);
      } else {
        _chatSearchResults = const <ChatMessage>[];
      }
      _notify();
    }
  }

  void searchChatMessagesServer(String query) {
    if (_activePeerId == 0) {
      return;
    }
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _chatSearchResults = const <ChatMessage>[];
      _notify();
      return;
    }
    bridge.searchChatMessages(_activePeerId, trimmed);
  }

  void sendTypingSignal() {
    if (_activePeerId == 0) {
      return;
    }
    if (_config.ayuGhostEnabled && _config.ayuDontSendTyping) {
      return;
    }
    final now = DateTime.now();
    if (_lastTypingSent != null &&
        now.difference(_lastTypingSent!) < const Duration(seconds: 4)) {
      return;
    }
    _lastTypingSent = now;
    bridge.sendTyping(_activePeerId);
  }

  void loadOlderMessages() {
    if (_activePeerId != 0 && _hasMoreOlder) {
      bridge.loadOlderMessages(_activePeerId);
    }
  }

  void loadNewerMessages() {
    if (_activePeerId != 0) {
      bridge.loadNewerMessages(_activePeerId);
    }
  }

  void jumpToLatest() {
    if (_activePeerId == 0) {
      return;
    }
    _hasMoreNewer = false;
    if (_activeTopicRootId > 0) {
      bridge.openForumTopic(_activePeerId, _activeTopicRootId);
    } else {
      bridge.openChat(_activePeerId);
    }
    _notifyMessages();
  }

  void jumpToMessage(int peerId, int msgId) {
    if (peerId != 0 && msgId > 0) {
      bridge.jumpToMessage(peerId, msgId);
    }
  }

  void loadPinnedMessages(int peerId) {
    if (peerId != 0) {
      bridge.loadPinnedMessages(peerId);
    }
  }

  void pressCallbackButton(ChatMessage msg, String dataB64) {
    if (msg.peerId != 0 && msg.msgId > 0) {
      bridge.pressCallbackButton(msg.peerId, msg.msgId, dataB64);
    }
  }

  void openDiscussion(ChatMessage msg) {
    if (msg.peerId != 0 && msg.msgId > 0) {
      bridge.openDiscussion(msg.peerId, msg.msgId);
    }
  }

  void setReplyingTo(ChatMessage? message) {
    _replyingTo = message;
    if (message != null) {
      _editingMessage = null;
    }
    _notify();
  }

  void setEditingMessage(ChatMessage? message) {
    _editingMessage = message;
    if (message != null) {
      _replyingTo = null;
    }
    _notify();
  }

  void sendText(String text) {
    if (_activePeerId == 0 || text.trim().isEmpty) {
      return;
    }
    if (_editingMessage != null) {
      final editing = _editingMessage!;
      _editingMessage = null;
      bridge.editMessage(editing.peerId, editing.msgId, text);
      _notify();
      return;
    }
    final replyId = _replyingTo?.msgId ?? 0;
    bridge.sendText(_activePeerId, text, replyToMsgId: replyId);
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    }
  }

  void sendTextWithEntities(String text, List<Map<String, dynamic>> entities) {
    if (_activePeerId == 0 || text.trim().isEmpty) {
      return;
    }
    if (_editingMessage != null) {
      final editing = _editingMessage!;
      _editingMessage = null;
      editMessageWithEntities(editing.peerId, editing.msgId, text, entities);
      _notify();
      return;
    }
    if (entities.isEmpty) {
      sendText(text);
      return;
    }
    final replyId = _replyingTo?.msgId ?? 0;
    bridge.sendTextWithEntities(
      _activePeerId,
      text,
      jsonEncode(entities),
      replyToMsgId: replyId,
    );
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    }
  }

  void editMessage(int peerId, int msgId, String text) {
    bridge.editMessage(peerId, msgId, text);
  }

  void editMessageWithEntities(
    int peerId,
    int msgId,
    String text,
    List<Map<String, dynamic>> entities,
  ) {
    if (peerId == 0 || msgId <= 0) {
      return;
    }
    if (_editingMessage?.msgId == msgId && _editingMessage?.peerId == peerId) {
      _editingMessage = null;
      _notify();
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'edit_message_entities',
      'peerId': ChatStore._u64(peerId),
      'msgId': msgId,
      'text': text,
      'entitiesJson': jsonEncode(entities),
    });
  }

  void sendTextExWithEntities(
    int peerId,
    String text,
    List<Map<String, dynamic>> entities, {
    int replyToMsgId = 0,
    int topicRootId = 0,
    String quoteText = '',
    int quoteOffset = 0,
    bool? silent,
    int scheduleDate = 0,
    bool disableWebPagePreview = false,
    bool invertMedia = false,
    int effectId = 0,
  }) {
    if (peerId == 0 || text.trim().isEmpty) {
      return;
    }
    final resolvedReply =
        replyToMsgId != 0 ? replyToMsgId : (_replyingTo?.msgId ?? 0);
    final resolvedTopic =
        topicRootId != 0 ? topicRootId : _activeTopicRootId;
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'send_text_ex_entities',
      'peerId': ChatStore._u64(peerId),
      'text': text,
      'entitiesJson': jsonEncode(entities),
      'replyToMsgId': resolvedReply,
      'topicRootId': resolvedTopic,
      'quoteText': quoteText,
      'quoteOffset': quoteOffset,
      if (silent != null) 'silent': silent,
      'scheduleDate': scheduleDate,
      'disableWebPreview': disableWebPagePreview,
      'invertMedia': invertMedia,
      if (effectId != 0) 'effectId': ChatStore._u64(effectId),
    });
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    }
  }

  void forwardMessage(ChatMessage msg, int toPeerId) {
    bridge.forwardMessage(msg.peerId, msg.msgId, toPeerId);
    showToast('Forwarded message');
  }

  void pinMessage(
    ChatMessage msg, {
    bool unpin = false,
    bool silent = false,
  }) {
    bridge.pinMessage(msg.peerId, msg.msgId, unpin: unpin, silent: silent);
    showToast(unpin ? 'Message unpinned' : 'Message pinned');
  }

  void toggleReaction(ChatMessage msg, String emoji) {
    bridge.toggleReaction(msg.peerId, msg.msgId, emoji);
  }

  void deleteMessage(ChatMessage msg, {bool revoke = false}) {
    bridge.deleteMessage(msg.peerId, msg.msgId, revoke: revoke);
  }

  void translateMessage(ChatMessage msg) {
    bridge.translateMessage(msg.peerId, msg.msgId, toLang: _currentLanguageId);
  }

  void clearTranslation(int peerId, int msgId) {
    final key = '$peerId:$msgId';
    final removedSingle = _translatedMessages.remove(key) != null;
    final removedChat = _chatTranslatedMessages.remove(key) != null;
    if (removedSingle || removedChat) {
      _notify();
    }
  }

  static bool _looksLikeImagePath(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp');
  }

  void addPendingAttachments(List<String> paths) {
    var added = false;
    for (final raw in paths) {
      final path = raw.trim();
      if (path.isEmpty) {
        continue;
      }
      if (!_pendingAttachments.contains(path)) {
        _pendingAttachments.add(path);
        added = true;
      }
    }
    if (added) {
      if (_editingMessage != null) {
        _editingMessage = null;
      }
      _notify();
    }
  }

  void removePendingAttachment(int index) {
    if (index < 0 || index >= _pendingAttachments.length) {
      return;
    }
    final removed = _pendingAttachments.removeAt(index);
    if (removed.contains('exteragram_clip_') && removed.endsWith('.png')) {
      try {
        final f = File(removed);
        if (f.existsSync()) {
          f.deleteSync();
        }
      } on Object {
        // Best-effort temp clipboard cleanup.
      }
    }
    _notify();
  }

  void clearPendingAttachments() {
    if (_pendingAttachments.isEmpty) {
      return;
    }
    for (final removed in _pendingAttachments) {
      if (removed.contains('exteragram_clip_') && removed.endsWith('.png')) {
        try {
          final f = File(removed);
          if (f.existsSync()) {
            f.deleteSync();
          }
        } on Object {
          // Best-effort temp clipboard cleanup.
        }
      }
    }
    _pendingAttachments.clear();
    _notify();
  }

  void sendPendingAttachments({
    String caption = '',
    bool compressImages = true,
  }) {
    if (_activePeerId == 0 || _pendingAttachments.isEmpty) {
      return;
    }
    final files = List<String>.from(_pendingAttachments);
    _pendingAttachments.clear();
    sendFiles(files, caption: caption, compressImages: compressImages);
    _notify();
  }

  void sendFiles(
    List<String> paths, {
    String caption = '',
    bool compressImages = true,
  }) {
    if (_activePeerId == 0 || paths.isEmpty) {
      return;
    }
    final replyId = _replyingTo?.msgId ?? 0;
    final cleanPaths = paths
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    if (cleanPaths.length >= 2 &&
        compressImages &&
        cleanPaths.every(_looksLikeImagePath)) {
      for (var start = 0; start < cleanPaths.length; start += 10) {
        final end =
            (start + 10) < cleanPaths.length ? (start + 10) : cleanPaths.length;
        final chunk = cleanPaths.sublist(start, end);
        bridge.sendAlbum(
          _activePeerId,
          chunk,
          caption: start == 0 ? caption : '',
          asPhoto: true,
          replyToMsgId: replyId,
        );
      }
    } else {
      for (var i = 0; i < cleanPaths.length; i++) {
        final path = cleanPaths[i];
        bridge.sendFile(
          _activePeerId,
          path,
          caption: i == 0 ? caption : '',
          asPhoto: compressImages && _looksLikeImagePath(path),
          replyToMsgId: replyId,
        );
      }
    }
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    }
  }

  void sendMediaAdvanced(
    int peerId,
    String pathsCsv, {
    String caption = '',
    bool asDocument = false,
    bool spoiler = false,
    int ttlSeconds = 0,
    bool hdPhoto = false,
    bool silent = false,
    int scheduleDate = 0,
    int replyToMsgId = 0,
    int topicRootId = 0,
  }) {
    final trimmed = pathsCsv.trim();
    if (peerId == 0 || trimmed.isEmpty) {
      return;
    }
    final resolvedReply =
        replyToMsgId != 0 ? replyToMsgId : (_replyingTo?.msgId ?? 0);
    final resolvedTopic =
        topicRootId != 0 ? topicRootId : _activeTopicRootId;
    bridge.sendMediaAdvanced(
      peerId,
      trimmed,
      caption: caption,
      asDocument: asDocument,
      spoiler: spoiler,
      ttlSeconds: ttlSeconds,
      hdPhoto: hdPhoto,
      silent: silent,
      scheduleDate: scheduleDate,
      replyToMsgId: resolvedReply,
      topicRootId: resolvedTopic,
    );
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    }
  }

  void sendMessageEx(
    int peerId,
    String text, {
    int replyToMsgId = 0,
    int topicRootId = 0,
    String quoteText = '',
    int quoteOffset = 0,
    bool silent = false,
    int scheduleDate = 0,
    bool disableWebPagePreview = false,
    bool invertMedia = false,
  }) {
    if (peerId == 0) {
      return;
    }
    final resolvedReply =
        replyToMsgId != 0 ? replyToMsgId : (_replyingTo?.msgId ?? 0);
    final resolvedTopic =
        topicRootId != 0 ? topicRootId : _activeTopicRootId;
    bridge.sendMessageEx(
      peerId,
      text,
      replyToMsgId: resolvedReply,
      topicRootId: resolvedTopic,
      quoteText: quoteText,
      quoteOffset: quoteOffset,
      silent: silent,
      scheduleDate: scheduleDate,
      disableWebPagePreview: disableWebPagePreview,
      invertMedia: invertMedia,
    );
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    }
  }

  void toggleTodoItem(int peerId, int msgId, int todoId, bool completed) {
    if (peerId == 0 || msgId == 0) {
      return;
    }
    var updated = false;
    _messages = _messages.map((m) {
      if (m.peerId == peerId && m.msgId == msgId && m.todoList != null) {
        updated = true;
        return m.copyWith(
          todoList: m.todoList!.withItemCompleted(todoId, completed),
        );
      }
      return m;
    }).toList(growable: false);
    if (updated) {
      _notifyMessages();
    }
    bridge.toggleTodoItem(peerId, msgId, todoId, completed);
  }

  void loadPollVoters(int peerId, int msgId, String optionHex) {
    if (peerId == 0 || msgId == 0) {
      return;
    }
    bridge.loadPollVoters(peerId, msgId, optionHex);
  }

  void unlockPaidMedia(int peerId, int msgId) {
    if (peerId == 0 || msgId == 0) {
      return;
    }
    bridge.unlockPaidMedia(peerId, msgId);
  }

  void queryInlineBot(
    int peerId,
    String botUsername,
    String query, {
    String offset = '',
  }) {
    final bot = botUsername.trim();
    if (peerId == 0 || bot.isEmpty) {
      return;
    }
    _inlineBotAppending = offset.isNotEmpty;
    _inlineBotResults = InlineBotResultsState(
      peerId: peerId,
      botId: _inlineBotResults.botId,
      queryId: _inlineBotResults.queryId,
      botUsername: bot,
      query: query,
      nextOffset: offset,
      results: offset.isEmpty ? const <InlineBotResultItem>[] : _inlineBotResults.results,
      loading: true,
    );
    _notifyComposer();
    bridge.queryInlineBot(peerId, bot, query, offset);
  }

  void clearInlineBotResults() {
    if (_inlineBotResults.results.isEmpty &&
        !_inlineBotResults.loading &&
        _inlineBotResults.botUsername.isEmpty) {
      return;
    }
    _inlineBotAppending = false;
    _inlineBotResults = const InlineBotResultsState.empty();
    _notifyComposer();
  }

  void sendInlineResult(
    int peerId,
    int botId,
    int queryId,
    String resultId, {
    int? replyToMsgId,
    int? topicRootId,
  }) {
    if (peerId == 0 || botId == 0 || queryId == 0 || resultId.isEmpty) {
      return;
    }
    final resolvedReply = replyToMsgId ?? (_replyingTo?.msgId ?? 0);
    final resolvedTopic = topicRootId ?? _activeTopicRootId;
    bridge.sendInlineResult(
      peerId,
      botId,
      queryId,
      resultId,
      resolvedReply,
      resolvedTopic,
    );
    _inlineBotAppending = false;
    _inlineBotResults = const InlineBotResultsState.empty();
    if (_replyingTo != null) {
      _replyingTo = null;
    }
    _notify();
  }

  void searchChatMessagesEx(
    int peerId,
    String query, {
    int fromPeerId = 0,
    int minDate = 0,
    int maxDate = 0,
  }) {
    if (peerId == 0) {
      return;
    }
    _inChatSearchQuery = query;
    bridge.searchChatMessagesEx(
      peerId,
      query.trim(),
      fromPeerId,
      minDate,
      maxDate,
    );
    _notify();
  }

  void translateChat(int peerId, String toLang, bool enabled) {
    if (peerId == 0) {
      return;
    }
    _chatTranslationEnabled[peerId] = enabled;
    bridge.translateChat(peerId, toLang, enabled);
    _notifyMessages();
  }

  void loadMessageReactionsList(
    int peerId,
    int msgId, {
    String reactionEmoji = '',
    int reactionDocId = 0,
    String offset = '',
  }) {
    if (peerId == 0 || msgId == 0) {
      return;
    }
    _reactionsListAppend = offset.isNotEmpty;
    if (!_reactionsListAppend) {
      _reactionsList = MessageReactionsListState(
        peerId: peerId,
        msgId: msgId,
        reactionEmoji: reactionEmoji,
        reactionDocId: reactionDocId,
      );
    }
    _reactionsListLoading = true;
    _notifyMessages();
    bridge.loadMessageReactionsList(
      peerId,
      msgId,
      reactionEmoji: reactionEmoji,
      reactionDocId: reactionDocId,
      offset: offset,
    );
  }

  void clearMessageReactionsList() {
    if (_reactionsList.items.isEmpty &&
        !_reactionsListLoading &&
        _reactionsList.msgId == 0) {
      return;
    }
    _reactionsListLoading = false;
    _reactionsListAppend = false;
    _reactionsList = const MessageReactionsListState.empty();
    _notifyMessages();
  }

  void loadAvailableEffects() {
    bridge.loadAvailableEffects();
  }

  void sendMessageWithEffect(
    int peerId,
    String text, {
    int replyToMsgId = 0,
    required int effectId,
  }) {
    if (peerId == 0 || text.trim().isEmpty) {
      return;
    }
    final resolvedReply =
        replyToMsgId != 0 ? replyToMsgId : (_replyingTo?.msgId ?? 0);
    bridge.sendMessageWithEffect(
      peerId,
      text,
      replyToMsgId: resolvedReply,
      effectId: effectId,
    );
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    }
  }

  void loadSavedReactionTags({int sublistPeerId = 0}) {
    bridge.loadSavedReactionTags(sublistPeerId: sublistPeerId);
  }

  void searchSavedByTag({
    int sublistPeerId = 0,
    String reactionEmoji = '',
    int reactionDocId = 0,
    int offsetId = 0,
    int limit = 40,
  }) {
    _savedTagSearchAppend = offsetId != 0;
    _savedTagQuerySublistPeerId = sublistPeerId;
    _savedTagQueryEmoji = reactionEmoji;
    _savedTagQueryDocId = reactionDocId;
    if (!_savedTagSearchAppend) {
      _savedTagSearchMessages = const <ChatMessage>[];
      _savedTagHasMore = false;
      _savedTagNextOffsetId = 0;
    }
    _savedTagSearchLoading = true;
    _notifyMessages();
    bridge.searchSavedByTag(
      sublistPeerId: sublistPeerId,
      reactionEmoji: reactionEmoji,
      reactionDocId: reactionDocId,
      offsetId: offsetId,
      limit: limit,
    );
  }

  void clearSavedTagSearch() {
    if (_savedTagSearchMessages.isEmpty &&
        !_savedTagSearchLoading &&
        !_savedTagHasMore) {
      return;
    }
    _savedTagSearchLoading = false;
    _savedTagSearchAppend = false;
    _savedTagHasMore = false;
    _savedTagNextOffsetId = 0;
    _savedTagSearchMessages = const <ChatMessage>[];
    _notifyMessages();
  }

  void handleReplyKeyboardButton(ReplyKeyboardButtonModel btn) {
    switch (btn.type) {
      case 'url':
        if (btn.url.isNotEmpty) {
          openExternalUrl(btn.url);
        }
        break;
      case 'webview':
      case 'simple_webview':
      case 'web_app':
        final targetUrl = btn.webAppUrl.isNotEmpty ? btn.webAppUrl : btn.url;
        if (targetUrl.isNotEmpty && _activePeerId != 0) {
          bridge.openWebApp(_activePeerId, _activePeerId, targetUrl, '', '{}');
        } else if (targetUrl.isNotEmpty) {
          openExternalUrl(targetUrl);
        }
        break;
      case 'copy':
      case 'copy_text':
        if (btn.copyText.isNotEmpty) {
          Clipboard.setData(ClipboardData(text: btn.copyText));
          showToast('Copied to clipboard');
        }
        break;
      case 'request_location':
        showToast('Location sharing is not available on desktop');
        break;
      case 'request_phone':
        showToast('Contact phone sharing from bot keyboard is not supported');
        break;
      case 'request_poll':
        showToast('Use the attachment menu to create a poll');
        break;
      case 'request_peer':
        showToast('Peer selection from bot keyboard is not yet supported');
        break;
      case 'switch_inline':
      case 'switch_inline_same':
        if (btn.switchInline.isNotEmpty) {
          sendText(btn.switchInline);
        }
        break;
      case 'callback':
        if (btn.text.isNotEmpty) {
          sendText(btn.text);
        }
        break;
      default:
        if (btn.text.isNotEmpty) {
          sendText(btn.text);
        }
        break;
    }
  }

  void loadSendAsPeers(int peerId) {
    if (peerId == 0) {
      return;
    }
    bridge.sendAsAction(<String, dynamic>{
      'action': 'load',
      'peerId': formatUint64Id(peerId),
    });
  }

  void setSendAsPeer(int peerId, int sendAsPeerId) {
    if (peerId == 0 || sendAsPeerId == 0) {
      return;
    }
    _sendAsChosenByPeer[peerId] = sendAsPeerId;
    _notifyComposer();
    bridge.sendAsAction(<String, dynamic>{
      'action': 'set',
      'peerId': formatUint64Id(peerId),
      'sendAsPeerId': formatUint64Id(sendAsPeerId),
    });
  }

  void loadReadParticipants(int peerId, int msgId) {
    if (peerId == 0 || msgId == 0) {
      return;
    }
    _readParticipants = const <MessageReadParticipantItem>[];
    _readParticipantsLoading = true;
    _notifyMessages();
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'load_read_participants',
      'peerId': formatUint64Id(peerId),
      'msgId': formatUint64Id(msgId),
    });
  }

  void clearReadParticipants() {
    if (_readParticipants.isEmpty && !_readParticipantsLoading) {
      return;
    }
    _readParticipants = const <MessageReadParticipantItem>[];
    _readParticipantsLoading = false;
    _notifyMessages();
  }
}
