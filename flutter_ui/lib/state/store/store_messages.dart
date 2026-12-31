part of '../chat_store.dart';

class _OptimisticMessageEntry {
  _OptimisticMessageEntry({
    required this.message,
    required this.createdAtMs,
    required this.trimmedText,
    required this.topicRootId,
    required this.excludedMsgIds,
  });

  final ChatMessage message;
  final int createdAtMs;
  final String trimmedText;
  final int topicRootId;
  final Set<int> excludedMsgIds;
}

class _OptimisticMessageState {
  int nextLocalId = -1;
  final List<_OptimisticMessageEntry> pending = <_OptimisticMessageEntry>[];
  final Map<String, List<({String trimmedText, int expiresAtMs})>>
      recentlyReplacedOutTexts =
      <String, List<({String trimmedText, int expiresAtMs})>>{};
  final Map<int, int> matchedRealMsgIds = <int, int>{};

  void clear() {
    pending.clear();
    recentlyReplacedOutTexts.clear();
    matchedRealMsgIds.clear();
  }
}

final Expando<_OptimisticMessageState> _optimisticStates =
    Expando<_OptimisticMessageState>('optimisticMessages');

_OptimisticMessageState _optimisticStateFor(ChatStore store) =>
    _optimisticStates[store] ??= _OptimisticMessageState();

final Expando<Set<String>> _trackedClipTempPaths =
    Expando<Set<String>>('clipTempPaths');
final RegExp _kClipTempNameRe =
    RegExp(r'^exteragram_clip_\d+(?:_\d+){0,2}\.png$');

Set<String> _clipTempSetFor(ChatStore store) =>
    _trackedClipTempPaths[store] ??= <String>{};

String _clipNormalizeDirPath(String path) {
  final sep = Platform.pathSeparator;
  var normalized = path.replaceAll(Platform.isWindows ? '/' : '\\', sep);
  while (normalized.length > 1 && normalized.endsWith(sep)) {
    if (Platform.isWindows && normalized.length == 3 && normalized[1] == ':') {
      break;
    }
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return Platform.isWindows ? normalized.toLowerCase() : normalized;
}

Set<String> _allowedClipTempDirs() {
  final dirs = <String>{
    _clipNormalizeDirPath(Directory.systemTemp.absolute.path),
  };
  final env = Platform.environment;
  if (Platform.isWindows) {
    for (final key in const <String>['LOCALAPPDATA', 'TEMP', 'TMP']) {
      final v = env[key];
      if (v != null && v.isNotEmpty) {
        dirs.add(_clipNormalizeDirPath(Directory(v).absolute.path));
      }
    }
  } else if (Platform.isMacOS) {
    final home = env['HOME'];
    if (home != null && home.isNotEmpty) {
      dirs.add(_clipNormalizeDirPath('$home/Library/Caches'));
    }
    dirs.add('/tmp');
  } else {
    final xdgCache = env['XDG_CACHE_HOME'];
    if (xdgCache != null && xdgCache.isNotEmpty) {
      dirs.add(_clipNormalizeDirPath(Directory(xdgCache).absolute.path));
    } else {
      final home = env['HOME'];
      if (home != null && home.isNotEmpty) {
        dirs.add(_clipNormalizeDirPath('$home/.cache'));
      }
    }
    dirs.add('/tmp');
  }
  return dirs;
}

bool _isSafeAppClipTempPath(String path) {
  if (path.isEmpty) {
    return false;
  }
  final sep = Platform.pathSeparator;
  final file = File(path).absolute;
  final fullPath = file.path.replaceAll(Platform.isWindows ? '/' : '\\', sep);
  final lastSep = fullPath.lastIndexOf(sep);
  if (lastSep < 0 || lastSep + 1 >= fullPath.length) {
    return false;
  }
  final name = fullPath.substring(lastSep + 1);
  if (!_kClipTempNameRe.hasMatch(name)) {
    return false;
  }
  final parentNorm = _clipNormalizeDirPath(file.parent.path);
  return _allowedClipTempDirs().contains(parentNorm);
}

// Set by UI hosts that have a BuildContext; composer_bar.dart invokes handleReplyKeyboardButton without one.
typedef BotKeyboardRequestPresenter = void Function(
  ChatStore store,
  ReplyKeyboardButtonModel button,
);

BotKeyboardRequestPresenter? botKeyboardRequestPresenter;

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

  bool consumeReplacedOutgoingText(
    int peerId,
    int topicRootId,
    String text,
  ) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final state = _optimisticStateFor(this);
    final key = '$peerId:$topicRootId';
    final list = state.recentlyReplacedOutTexts[key];
    if (list == null || list.isEmpty) {
      return false;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    list.removeWhere((e) => e.expiresAtMs <= nowMs);
    final idx = list.indexWhere((e) => e.trimmedText == trimmed);
    if (idx < 0) {
      if (list.isEmpty) {
        state.recentlyReplacedOutTexts.remove(key);
      }
      return false;
    }
    list.removeAt(idx);
    if (list.isEmpty) {
      state.recentlyReplacedOutTexts.remove(key);
    }
    return true;
  }

  void _appendOptimisticOutgoingMessage({
    required int peerId,
    required int topicRootId,
    required String text,
    int replyToMsgId = 0,
    ChatMessage? replyTarget,
    String quoteText = '',
    int effectId = 0,
    List<Map<String, dynamic>> rawEntities = const <Map<String, dynamic>>[],
  }) {
    final trimmed = text.trim();
    if (peerId == 0 || trimmed.isEmpty || _hasMoreNewer) {
      return;
    }
    final state = _optimisticStateFor(this);
    final localId = state.nextLocalId--;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final excluded = <int>{};
    for (final m in _messages) {
      if (m.isOut && m.msgId > 0 && m.text.trim() == trimmed) {
        excluded.add(m.msgId);
      }
    }
    final parsedEntities = rawEntities.isEmpty
        ? const <MessageEntity>[]
        : rawEntities.map(MessageEntity.fromJson).toList(growable: false);
    final fromName = (_selfProfile != null && _selfProfile!.title.isNotEmpty)
        ? _selfProfile!.title
        : _session.selfName;
    final msg = ChatMessage(
      msgId: localId,
      peerId: peerId,
      fromId: _session.selfId,
      fromName: fromName,
      fromColorIndex: _selfProfile?.colorIndex ?? _session.selfColorIndex,
      fromHasAvatar: _selfProfile?.hasAvatar ?? false,
      date: nowMs ~/ 1000,
      editDate: 0,
      isOut: true,
      isRead: false,
      isService: false,
      text: text,
      entities: parsedEntities,
      replyToMsgId: replyToMsgId,
      replyToAuthor: replyTarget?.fromName ?? '',
      replyToPreview: replyTarget?.text ?? '',
      replyHasPhoto: replyTarget?.mediaType == 'photo',
      reactions: const <MessageReaction>[],
      mediaType: 'none',
      mediaWidth: 0,
      mediaHeight: 0,
      mediaLabel: '',
      topicRootId: topicRootId,
      replyQuote: quoteText,
      effectId: effectId,
    );
    state.pending.add(
      _OptimisticMessageEntry(
        message: msg,
        createdAtMs: nowMs,
        trimmedText: trimmed,
        topicRootId: topicRootId,
        excludedMsgIds: excluded,
      ),
    );
    _messages = List<ChatMessage>.unmodifiable(<ChatMessage>[..._messages, msg]);
  }

  void sendText(String text) {
    if (_activePeerId == 0 || text.trim().isEmpty) {
      return;
    }
    if (_editingMessage != null) {
      final editing = _editingMessage!;
      if (editing.msgId <= 0) {
        return;
      }
      _editingMessage = null;
      bridge.editMessage(editing.peerId, editing.msgId, text);
      _notify();
      return;
    }
    final replyMsg = _replyingTo;
    final replyId = replyMsg?.msgId ?? 0;
    bridge.sendText(_activePeerId, text, replyToMsgId: replyId);
    _appendOptimisticOutgoingMessage(
      peerId: _activePeerId,
      topicRootId: _activeTopicRootId,
      text: text,
      replyToMsgId: replyId,
      replyTarget: replyMsg,
    );
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    } else {
      _notifyMessages();
    }
  }

  void sendTextWithEntities(String text, List<Map<String, dynamic>> entities) {
    if (_activePeerId == 0 || text.trim().isEmpty) {
      return;
    }
    if (_editingMessage != null) {
      final editing = _editingMessage!;
      if (editing.msgId <= 0) {
        return;
      }
      _editingMessage = null;
      editMessageWithEntities(editing.peerId, editing.msgId, text, entities);
      _notify();
      return;
    }
    if (entities.isEmpty) {
      sendText(text);
      return;
    }
    final replyMsg = _replyingTo;
    final replyId = replyMsg?.msgId ?? 0;
    bridge.sendTextWithEntities(
      _activePeerId,
      text,
      jsonEncode(entities),
      replyToMsgId: replyId,
    );
    _appendOptimisticOutgoingMessage(
      peerId: _activePeerId,
      topicRootId: _activeTopicRootId,
      text: text,
      replyToMsgId: replyId,
      replyTarget: replyMsg,
      rawEntities: entities,
    );
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    } else {
      _notifyMessages();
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
    final replyMsg = _replyingTo;
    final resolvedReply =
        replyToMsgId != 0 ? replyToMsgId : (replyMsg?.msgId ?? 0);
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
    final shouldAppendOptimistic = scheduleDate <= 0 &&
        peerId == _activePeerId &&
        resolvedTopic == _activeTopicRootId;
    if (shouldAppendOptimistic) {
      _appendOptimisticOutgoingMessage(
        peerId: peerId,
        topicRootId: resolvedTopic,
        text: text,
        replyToMsgId: resolvedReply,
        replyTarget: (replyMsg != null && replyMsg.msgId == resolvedReply)
            ? replyMsg
            : null,
        quoteText: quoteText,
        effectId: effectId,
        rawEntities: entities,
      );
    }
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    } else if (shouldAppendOptimistic) {
      _notifyMessages();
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
    final configured = _config.targetLanguage.trim();
    final toLang = (configured.isEmpty || configured == 'follow')
        ? _currentLanguageId
        : configured;
    bridge.translateMessage(msg.peerId, msg.msgId, toLang: toLang);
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
    _deleteClipTempIfOwned(removed);
    _notify();
  }

  void clearPendingAttachments({bool deleteTempFiles = true}) {
    if (_pendingAttachments.isEmpty) {
      return;
    }
    final clipPaths = _clipTempSetFor(this);
    if (deleteTempFiles) {
      for (final removed in _pendingAttachments) {
        _deleteClipTempIfOwned(removed);
      }
    } else {
      for (final kept in _pendingAttachments) {
        clipPaths.remove(kept.trim());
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
    final clipPaths = _clipTempSetFor(this);
    for (final file in files) {
      clipPaths.remove(file.trim());
    }
    _pendingAttachments.clear();
    sendFiles(files, caption: caption, compressImages: compressImages);
    _notify();
  }

  void _trackClipTempPath(String path) {
    final trimmed = path.trim();
    if (_isSafeAppClipTempPath(trimmed)) {
      _clipTempSetFor(this).add(trimmed);
    }
  }

  void _deleteClipTempIfOwned(String path) {
    final trimmed = path.trim();
    final owned = _clipTempSetFor(this).remove(trimmed);
    if (!owned || !_isSafeAppClipTempPath(trimmed)) {
      return;
    }
    unawaited(
      File(trimmed).delete().then<void>((_) {}, onError: (Object _) {}),
    );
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
    int topicRootId = 0,
    required int effectId,
  }) {
    if (peerId == 0 || text.trim().isEmpty) {
      return;
    }
    final resolvedTopic = topicRootId != 0 ? topicRootId : _activeTopicRootId;
    final resolvedReply = replyToMsgId != 0
        ? replyToMsgId
        : (_replyingTo?.msgId ?? resolvedTopic);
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

  void handleReplyKeyboardButton(
    ReplyKeyboardButtonModel btn, {
    int msgId = 0,
  }) {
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
      case 'request_phone':
      case 'request_poll':
      case 'request_peer':
        final presenter = botKeyboardRequestPresenter;
        if (presenter != null) {
          presenter(this, btn);
        } else if (btn.type == 'request_poll') {
          showToast(
            btn.isQuiz
                ? 'Use the attachment menu to create a quiz poll'
                : 'Use the attachment menu to create a poll',
          );
        } else {
          showToast('Confirmation dialog is unavailable for this bot request');
        }
        break;
      case 'switch_inline':
      case 'switch_inline_same':
        break;
      case 'callback':
        if (_activePeerId != 0 && msgId > 0 && btn.callbackData.isNotEmpty) {
          bridge.pressCallbackButton(_activePeerId, msgId, btn.callbackData);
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

  void sendTodoList(
    int peerId, {
    required String title,
    required List<String> items,
    int topicRootId = 0,
    bool othersCanAppend = false,
    bool othersCanComplete = true,
  }) {
    final cleanedTitle = title.trim();
    final cleanedItems = items
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    if (peerId == 0 || cleanedTitle.isEmpty || cleanedItems.isEmpty) {
      return;
    }
    final resolvedTopic = topicRootId != 0 ? topicRootId : _activeTopicRootId;
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'send_todo',
      'peerId': formatUint64Id(peerId),
      'topicRootId': resolvedTopic,
      'title': cleanedTitle,
      'items': cleanedItems,
      'othersCanAppend': othersCanAppend,
      'othersCanComplete': othersCanComplete,
    });
  }

  void sendLocation(
    int peerId, {
    required double lat,
    required double lon,
    int topicRootId = 0,
  }) {
    if (peerId == 0 || !lat.isFinite || !lon.isFinite) {
      return;
    }
    final resolvedTopic = topicRootId != 0 ? topicRootId : _activeTopicRootId;
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'send_location',
      'peerId': formatUint64Id(peerId),
      'topicRootId': resolvedTopic,
      'lat': lat,
      'lon': lon,
    });
  }

  void sendContact(
    int peerId, {
    required int targetUserId,
    int topicRootId = 0,
  }) {
    if (peerId == 0 || targetUserId == 0) {
      return;
    }
    final resolvedTopic = topicRootId != 0 ? topicRootId : _activeTopicRootId;
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'send_contact',
      'peerId': formatUint64Id(peerId),
      'topicRootId': resolvedTopic,
      'targetUserId': formatUint64Id(targetUserId),
    });
  }

  void sendBotRequestedPeer(
    int peerId, {
    required int buttonId,
    required List<int> selectedPeerIds,
    int msgId = 0,
  }) {
    final ids = selectedPeerIds.where((id) => id != 0).toList(growable: false);
    if (peerId == 0 || ids.isEmpty) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'send_bot_requested_peer',
      'peerId': formatUint64Id(peerId),
      'msgId': msgId,
      'buttonId': buttonId,
      'selectedPeerIds': ids.map(formatUint64Id).toList(growable: false),
    });
  }
}
