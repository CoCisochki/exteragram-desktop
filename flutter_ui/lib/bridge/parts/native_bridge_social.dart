part of '../native_bridge.dart';

mixin _NativeBridgeSocial on _NativeBridgeBase {
  void loadContacts() => _loadContacts?.call();
  void createGroup(Map<String, dynamic> json) =>
      _callJsonFn(_createGroup, json);
  void createChannel(Map<String, dynamic> json) =>
      _callJsonFn(_createChannel, json);

  void startCall(int peerId, {bool video = false}) {
    if (_connected && peerId != 0) _startCall?.call(peerId, video ? 1 : 0);
  }

  void callAction(String action) => _callStringFn(_callAction, action);

  void loadForumTopics(int peerId) {
    if (_connected) {
      _loadForumTopics?.call(peerId);
    }
  }

  void openForumTopic(int peerId, int topicRootId) {
    if (_connected) {
      _openForumTopic?.call(peerId, topicRootId);
    }
  }

  void addContact(Map<String, dynamic> json) => _callJsonFn(_addContact, json);

  void createForumTopic(int peerId, String title, int colorId,
      {int iconEmojiId = 0}) {
    final fn = _createForumTopic;
    if (!_connected || fn == null || peerId == 0) return;
    final ptr = title.toNativeUtf8();
    try {
      fn(peerId, ptr, colorId, iconEmojiId);
    } finally {
      calloc.free(ptr);
    }
  }

  void editForumTopic(int peerId, int rootId, Map<String, dynamic> json) {
    final fn = _editForumTopic;
    if (!_connected || fn == null || peerId == 0 || rootId <= 0) return;
    final ptr = jsonEncode(json).toNativeUtf8();
    try {
      fn(peerId, rootId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void pinForumTopic(int peerId, int rootId, bool pinned) {
    if (_connected && peerId != 0 && rootId > 0) {
      _pinForumTopic?.call(peerId, rootId, pinned ? 1 : 0);
    }
  }

  void deleteForumTopic(int peerId, int rootId) {
    if (_connected && peerId != 0 && rootId > 0) {
      _deleteForumTopic?.call(peerId, rootId);
    }
  }

  void loadChatAdmin(int peerId) {
    if (_connected && peerId != 0) _loadChatAdmin?.call(peerId);
  }

  void updateChatAdmin(Map<String, dynamic> json) =>
      _callJsonFn(_updateChatAdmin, json);

  void loadChatParticipants(int peerId, String filter, {String query = ''}) {
    final fn = _loadChatParticipants;
    if (!_connected || fn == null || peerId == 0) return;
    final fPtr = filter.toNativeUtf8();
    final qPtr = query.toNativeUtf8();
    try {
      fn(peerId, fPtr, qPtr);
    } finally {
      calloc.free(fPtr);
      calloc.free(qPtr);
    }
  }

  void loadStories({bool hidden = false}) {
    if (_connected) _loadStories?.call(hidden ? 1 : 0);
  }

  void openPeerStories(int peerId) {
    if (_connected && peerId != 0) _openPeerStories?.call(peerId);
  }

  void markStoryRead(int peerId, int storyId) {
    if (_connected && peerId != 0 && storyId > 0) {
      _markStoryRead?.call(peerId, storyId);
    }
  }

  void reactStory(int peerId, int storyId, String emoji) {
    final fn = _reactStory;
    if (!_connected || fn == null || peerId == 0 || storyId <= 0) return;
    final ptr = emoji.toNativeUtf8();
    try {
      fn(peerId, storyId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void requestStoryMedia(int peerId, int storyId) {
    if (_connected && peerId != 0 && storyId > 0) {
      _requestStoryMedia?.call(peerId, storyId);
    }
  }

  void callToggleCamera(bool enabled) {
    if (_connected) _callToggleCamera?.call(enabled ? 1 : 0);
  }

  void callSetVolume(int percent) {
    if (_connected) _callSetVolume?.call(percent);
  }

  void joinGroupCall(int peerId) {
    if (_connected && peerId != 0) _joinGroupCall?.call(peerId);
  }

  void groupCallAction(Map<String, dynamic> json) =>
      _callJsonFn(_groupCallAction, json);

  void openWebApp(
    int botPeerId,
    int chatPeerId,
    String url,
    String startParam,
    String themeParamsJson,
  ) {
    final fn = _openWebApp;
    if (!_connected || fn == null || botPeerId == 0) return;
    final uPtr = url.toNativeUtf8();
    final sPtr = startParam.toNativeUtf8();
    final tPtr = themeParamsJson.toNativeUtf8();
    try {
      fn(botPeerId, chatPeerId, uPtr, sPtr, tPtr);
    } finally {
      calloc.free(uPtr);
      calloc.free(sPtr);
      calloc.free(tPtr);
    }
  }

  void openMainWebApp(
    int botPeerId,
    int chatPeerId,
    String startParam,
    String themeParamsJson,
  ) {
    final fn = _openMainWebApp;
    if (!_connected || fn == null || botPeerId == 0) return;
    final sPtr = startParam.toNativeUtf8();
    final tPtr = themeParamsJson.toNativeUtf8();
    try {
      fn(botPeerId, chatPeerId, sPtr, tPtr);
    } finally {
      calloc.free(sPtr);
      calloc.free(tPtr);
    }
  }

  void loadScreenSources() {
    if (_connected) {
      _loadScreenSources?.call();
    }
  }

  void callToggleScreenShare(bool enabled, String sourceId) {
    final fn = _callToggleScreenShare;
    if (!_connected || fn == null) {
      return;
    }
    final srcPtr = sourceId.toNativeUtf8();
    try {
      fn(enabled ? 1 : 0, srcPtr);
    } finally {
      calloc.free(srcPtr);
    }
  }

  void loadCallHistory({int offsetId = 0, int limit = 40}) {
    if (_connected) {
      _loadCallHistory?.call(offsetId, limit);
    }
  }

  void setCallAudioPrefs(bool noiseSuppression, bool audioDucking) {
    if (_connected) {
      _setCallAudioPrefs?.call(
        noiseSuppression ? 1 : 0,
        audioDucking ? 1 : 0,
      );
    }
  }

  void storyVideoControl(
    int peerId,
    int storyId,
    String action, {
    int argMs = 0,
  }) {
    final fn = _storyVideoControl;
    if (!_connected || fn == null || action.isEmpty) {
      return;
    }
    final actionPtr = action.toNativeUtf8();
    try {
      fn(peerId, storyId, actionPtr, argMs);
    } finally {
      calloc.free(actionPtr);
    }
  }

  void loadStoryArchive(int peerId, int albumId) {
    if (_connected && peerId != 0) {
      _loadStoryArchive?.call(peerId, albumId);
    }
  }

  void activateStoryStealth() {
    if (_connected) {
      _activateStoryStealth?.call();
    }
  }

  void loadStoryViews(int peerId, int storyId, {String offset = ''}) {
    final fn = _loadStoryViews;
    if (!_connected || fn == null || peerId == 0 || storyId == 0) {
      return;
    }
    final offsetPtr = offset.toNativeUtf8();
    try {
      fn(peerId, storyId, offsetPtr);
    } finally {
      calloc.free(offsetPtr);
    }
  }

  void replyStory(int peerId, int storyId, String text) {
    final fn = _replyStory;
    if (!_connected ||
        fn == null ||
        peerId == 0 ||
        storyId == 0 ||
        text.isEmpty) {
      return;
    }
    final textPtr = text.toNativeUtf8();
    try {
      fn(peerId, storyId, textPtr);
    } finally {
      calloc.free(textPtr);
    }
  }

  void sendStory(String jsonPayload) => _callStringFn(_sendStory, jsonPayload);

  void storyAction(int peerId, int storyId, String action) {
    final fn = _storyAction;
    if (!_connected ||
        fn == null ||
        peerId == 0 ||
        storyId == 0 ||
        action.isEmpty) {
      return;
    }
    final actionPtr = action.toNativeUtf8();
    try {
      fn(peerId, storyId, actionPtr);
    } finally {
      calloc.free(actionPtr);
    }
  }

  void loadAdminLog(
    int peerId, {
    String query = '',
    int filterMask = 0,
    int maxId = 0,
  }) {
    final fn = _loadAdminLog;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final queryPtr = query.toNativeUtf8();
    try {
      fn(peerId, queryPtr, filterMask, maxId);
    } finally {
      calloc.free(queryPtr);
    }
  }

  void loadJoinRequests(
    int peerId, {
    String link = '',
    String query = '',
  }) {
    final fn = _loadJoinRequests;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final linkPtr = link.toNativeUtf8();
    final queryPtr = query.toNativeUtf8();
    try {
      fn(peerId, linkPtr, queryPtr);
    } finally {
      calloc.free(linkPtr);
      calloc.free(queryPtr);
    }
  }

  void processJoinRequest(
    int peerId,
    int userId, {
    String link = '',
    required bool approve,
    bool all = false,
  }) {
    final fn = _processJoinRequest;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final linkPtr = link.toNativeUtf8();
    try {
      fn(peerId, userId, linkPtr, approve ? 1 : 0, all ? 1 : 0);
    } finally {
      calloc.free(linkPtr);
    }
  }

  void loadForumDefaultIcons() {
    if (_connected) {
      _loadForumDefaultIcons?.call();
    }
  }

  void loadSimilarChannels(int peerId) {
    if (_connected && peerId != 0) {
      _loadSimilarChannels?.call(peerId);
    }
  }

  void loadChannelStats(int peerId) {
    if (_connected && peerId != 0) {
      _loadChannelStats?.call(peerId);
    }
  }

  void sendWebAppData(int botPeerId, String buttonText, String data) {
    final fn = _sendWebAppData;
    if (!_connected || fn == null || botPeerId == 0) {
      return;
    }
    final btnPtr = buttonText.toNativeUtf8();
    final dataPtr = data.toNativeUtf8();
    try {
      fn(botPeerId, btnPtr, dataPtr);
    } finally {
      calloc.free(btnPtr);
      calloc.free(dataPtr);
    }
  }

  void openWebAppInvoice(String slug) {
    final fn = _openWebAppInvoice;
    if (!_connected || fn == null || slug.isEmpty) {
      return;
    }
    _callStringFn(fn, slug);
  }

  void repostStory(
    int fromPeerId,
    int storyId, {
    String caption = '',
    String privacyJson = '{}',
    int periodSec = 86400,
    bool pinned = false,
  }) {
    final fn = _repostStory;
    if (!_connected || fn == null || fromPeerId == 0 || storyId == 0) {
      return;
    }
    final captionPtr = caption.toNativeUtf8();
    final privacyPtr = privacyJson.toNativeUtf8();
    try {
      fn(
        fromPeerId,
        storyId,
        captionPtr,
        privacyPtr,
        periodSec,
        pinned ? 1 : 0,
      );
    } finally {
      calloc.free(captionPtr);
      calloc.free(privacyPtr);
    }
  }
}
