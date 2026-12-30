part of '../native_bridge.dart';

mixin _NativeBridgeMessaging on _NativeBridgeBase {
  void sendText(int peerId, String text, {int replyToMsgId = 0}) {
    final fn = _sendText;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = text.toNativeUtf8();
    try {
      fn(peerId, ptr, replyToMsgId);
    } finally {
      calloc.free(ptr);
    }
  }

  void deleteMessage(int peerId, int msgId, {bool revoke = false}) {
    if (_connected) {
      _deleteMessage?.call(peerId, msgId, revoke ? 1 : 0);
    }
  }

  void editMessage(int peerId, int msgId, String text) {
    final fn = _editMessage;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = text.toNativeUtf8();
    try {
      fn(peerId, msgId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void forwardMessage(int fromPeerId, int msgId, int toPeerId) {
    if (_connected) {
      _forwardMessage?.call(fromPeerId, msgId, toPeerId);
    }
  }

  void pinMessage(int peerId, int msgId, {bool unpin = false, bool silent = false}) {
    if (_connected) {
      _pinMessage?.call(peerId, msgId, unpin ? 1 : 0, silent ? 1 : 0);
    }
  }

  void toggleReaction(int peerId, int msgId, String emoji) {
    final fn = _toggleReaction;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = emoji.toNativeUtf8();
    try {
      fn(peerId, msgId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void sendTyping(int peerId) {
    if (_connected && peerId != 0) {
      _sendTyping?.call(peerId);
    }
  }

  void sendDice(int peerId, String emoji, {int replyToMsgId = 0}) {
    final fn = _sendDice;
    if (!_connected || fn == null || peerId == 0 || emoji.isEmpty) {
      return;
    }
    final ptr = emoji.toNativeUtf8();
    try {
      fn(peerId, ptr, replyToMsgId);
    } finally {
      calloc.free(ptr);
    }
  }

  void translateMessage(int peerId, int msgId, {String toLang = ''}) {
    final fn = _translateMessage;
    if (!_connected || fn == null || peerId == 0 || msgId <= 0) {
      return;
    }
    final ptr = toLang.toNativeUtf8();
    try {
      fn(peerId, msgId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void createPoll(Map<String, dynamic> json) => _callJsonFn(_createPoll, json);

  void votePoll(int peerId, int msgId, List<String> optionsHex) {
    final fn = _votePoll;
    if (!_connected || fn == null || peerId == 0 || msgId <= 0) return;
    final ptr = jsonEncode(optionsHex).toNativeUtf8();
    try {
      fn(peerId, msgId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void closePoll(int peerId, int msgId) {
    if (_connected && peerId != 0 && msgId > 0) {
      _closePoll?.call(peerId, msgId);
    }
  }

  void reloadPoll(int peerId, int msgId) {
    if (_connected && peerId != 0 && msgId > 0) {
      _reloadPoll?.call(peerId, msgId);
    }
  }

  void loadScheduled(int peerId) {
    if (_connected && peerId != 0) _loadScheduled?.call(peerId);
  }

  void sendScheduledNow(int peerId, int remoteMsgId) {
    if (_connected && peerId != 0 && remoteMsgId > 0) {
      _sendScheduledNow?.call(peerId, remoteMsgId);
    }
  }

  void deleteScheduled(int peerId, int remoteMsgId) {
    if (_connected && peerId != 0 && remoteMsgId > 0) {
      _deleteScheduled?.call(peerId, remoteMsgId);
    }
  }

  void sendScheduledText(int peerId, String text, int scheduleDate,
      {int replyToMsgId = 0}) {
    final fn = _sendScheduledText;
    if (!_connected || fn == null || peerId == 0) return;
    final ptr = text.toNativeUtf8();
    try {
      fn(peerId, ptr, scheduleDate, replyToMsgId);
    } finally {
      calloc.free(ptr);
    }
  }

  void saveDraft(int peerId, String text,
      {int replyToMsgId = 0, int topicRootId = 0}) {
    final fn = _saveDraft;
    if (!_connected || fn == null || peerId == 0) return;
    final ptr = text.toNativeUtf8();
    try {
      fn(peerId, ptr, replyToMsgId, topicRootId);
    } finally {
      calloc.free(ptr);
    }
  }

  void sendTextWithEntities(
    int peerId,
    String text,
    String entitiesJson, {
    int replyToMsgId = 0,
  }) {
    final fn = _sendTextEntities;
    if (!_connected || fn == null || peerId == 0) return;
    final tPtr = text.toNativeUtf8();
    final ePtr = entitiesJson.toNativeUtf8();
    try {
      fn(peerId, tPtr, ePtr, replyToMsgId);
    } finally {
      calloc.free(tPtr);
      calloc.free(ePtr);
    }
  }

  void pressCallbackButton(int peerId, int msgId, String dataB64) {
    final fn = _pressCallbackButton;
    if (!_connected || fn == null || peerId == 0 || msgId <= 0) return;
    final ptr = dataB64.toNativeUtf8();
    try {
      fn(peerId, msgId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void sendAlbum(
    int peerId,
    List<String> paths, {
    String caption = '',
    bool asPhoto = true,
    int replyToMsgId = 0,
  }) {
    final fn = _sendAlbum;
    if (!_connected || fn == null || peerId == 0 || paths.isEmpty) return;
    final pathsPtr = jsonEncode(paths).toNativeUtf8();
    final capPtr = caption.toNativeUtf8();
    try {
      fn(peerId, pathsPtr, capPtr, asPhoto ? 1 : 0, replyToMsgId);
    } finally {
      calloc.free(pathsPtr);
      calloc.free(capPtr);
    }
  }

  void loadAvailableReactions(int peerId) {
    if (_connected && peerId != 0) {
      _loadAvailableReactions?.call(peerId);
    }
  }

  void forwardMessagesBatch(
    int fromPeerId,
    List<int> msgIds,
    int toPeerId, {
    bool hideSender = false,
    String comment = '',
    int topicRootId = 0,
  }) {
    final fn = _forwardMessagesBatch;
    if (!_connected ||
        fn == null ||
        fromPeerId == 0 ||
        toPeerId == 0 ||
        msgIds.isEmpty) {
      return;
    }
    final csv = msgIds.where((id) => id != 0).join(',');
    if (csv.isEmpty) {
      return;
    }
    final csvPtr = csv.toNativeUtf8();
    final commentPtr = comment.toNativeUtf8();
    try {
      fn(fromPeerId, csvPtr, toPeerId, hideSender, commentPtr, topicRootId);
    } finally {
      calloc.free(csvPtr);
      calloc.free(commentPtr);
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
    final fn = _sendMessageEx;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    Pointer<Utf8>? textPtr;
    Pointer<Utf8>? quotePtr;
    try {
      textPtr = text.toNativeUtf8();
      quotePtr = quoteText.toNativeUtf8();
      fn(
        peerId,
        textPtr,
        replyToMsgId,
        topicRootId,
        quotePtr,
        quoteOffset,
        silent,
        scheduleDate,
        disableWebPagePreview,
        invertMedia,
      );
    } finally {
      if (textPtr != null) {
        calloc.free(textPtr);
      }
      if (quotePtr != null) {
        calloc.free(quotePtr);
      }
    }
  }

  void toggleTodoItem(int peerId, int msgId, int todoId, bool completed) {
    if (_connected && peerId != 0 && msgId != 0) {
      _toggleTodoItem?.call(peerId, msgId, todoId, completed);
    }
  }

  void loadPollVoters(int peerId, int msgId, String optionHex) {
    final fn = _loadPollVoters;
    if (!_connected || fn == null || peerId == 0 || msgId == 0) {
      return;
    }
    final optPtr = optionHex.toNativeUtf8();
    try {
      fn(peerId, msgId, optPtr);
    } finally {
      calloc.free(optPtr);
    }
  }

  void unlockPaidMedia(int peerId, int msgId) {
    if (_connected && peerId != 0 && msgId != 0) {
      _unlockPaidMedia?.call(peerId, msgId);
    }
  }

  void queryInlineBot(
    int peerId,
    String botUsername,
    String query, [
    String offset = '',
  ]) {
    final fn = _queryInlineBot;
    if (!_connected || fn == null || peerId == 0 || botUsername.isEmpty) {
      return;
    }
    final botPtr = botUsername.toNativeUtf8();
    final queryPtr = query.toNativeUtf8();
    final offsetPtr = offset.toNativeUtf8();
    try {
      fn(peerId, botPtr, queryPtr, offsetPtr);
    } finally {
      calloc.free(botPtr);
      calloc.free(queryPtr);
      calloc.free(offsetPtr);
    }
  }

  void sendInlineResult(
    int peerId,
    int botId,
    int queryId,
    String resultId, [
    int replyToMsgId = 0,
    int topicRootId = 0,
  ]) {
    final fn = _sendInlineResult;
    if (!_connected ||
        fn == null ||
        peerId == 0 ||
        botId == 0 ||
        queryId == 0 ||
        resultId.isEmpty) {
      return;
    }
    final resPtr = resultId.toNativeUtf8();
    try {
      fn(peerId, botId, queryId, resPtr, replyToMsgId, topicRootId);
    } finally {
      calloc.free(resPtr);
    }
  }

  void translateChat(int peerId, String toLang, bool enabled) {
    final fn = _translateChat;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final langPtr = toLang.toNativeUtf8();
    try {
      fn(peerId, langPtr, enabled);
    } finally {
      calloc.free(langPtr);
    }
  }

  void loadMessageReactionsList(
    int peerId,
    int msgId, {
    String reactionEmoji = '',
    int reactionDocId = 0,
    String offset = '',
  }) {
    final fn = _loadMessageReactionsList;
    if (!_connected || fn == null || peerId == 0 || msgId == 0) {
      return;
    }
    final emojiPtr = reactionEmoji.toNativeUtf8();
    final offsetPtr = offset.toNativeUtf8();
    try {
      fn(peerId, msgId, emojiPtr, reactionDocId, offsetPtr);
    } finally {
      calloc.free(emojiPtr);
      calloc.free(offsetPtr);
    }
  }

  void loadAvailableEffects() {
    if (_connected) {
      _loadAvailableEffects?.call();
    }
  }

  void sendMessageWithEffect(
    int peerId,
    String text, {
    int replyToMsgId = 0,
    required int effectId,
  }) {
    final fn = _sendMessageWithEffect;
    if (!_connected || fn == null || peerId == 0 || text.trim().isEmpty) {
      return;
    }
    final textPtr = text.toNativeUtf8();
    try {
      fn(peerId, textPtr, replyToMsgId, effectId);
    } finally {
      calloc.free(textPtr);
    }
  }

  void loadSavedReactionTags({int sublistPeerId = 0}) {
    if (_connected) {
      _loadSavedReactionTags?.call(sublistPeerId);
    }
  }

  void searchSavedByTag({
    int sublistPeerId = 0,
    String reactionEmoji = '',
    int reactionDocId = 0,
    int offsetId = 0,
    int limit = 40,
  }) {
    final fn = _searchSavedByTag;
    if (!_connected || fn == null) {
      return;
    }
    final emojiPtr = reactionEmoji.toNativeUtf8();
    try {
      fn(sublistPeerId, emojiPtr, reactionDocId, offsetId, limit);
    } finally {
      calloc.free(emojiPtr);
    }
  }

  void sendAsAction(Map<String, dynamic> payload) =>
      _callJsonFn(_sendAsAction, payload);

  void messageExtraAction(Map<String, dynamic> payload) =>
      _callJsonFn(_messageExtraAction, payload);
}
