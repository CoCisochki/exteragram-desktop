part of '../native_bridge.dart';

mixin _NativeBridgeCore on _NativeBridgeBase {
  void sendPing() {
    if (_connected) {
      _ping?.call(_nextSeq++, _clock.elapsedMicroseconds);
    }
  }

  void startWindowDrag() {
    if (_connected) {
      _windowStartDrag?.call();
    }
  }

  void startWindowResize(int edge) {
    if (_connected) {
      _windowStartResize?.call(edge);
    }
  }

  void minimizeWindow() {
    if (_connected) {
      _windowMinimize?.call();
    }
  }

  void toggleMaximizeWindow() {
    if (_connected) {
      _windowToggleMaximize?.call();
    }
  }

  void closeWindow() {
    if (_connected) {
      _windowClose?.call();
    }
  }

  void requestInitialState() {
    if (_connected) {
      _requestInitialState?.call();
    }
  }

  void selectFolder(int kind, int filterId) {
    if (_connected) {
      _selectFolder?.call(kind, filterId);
    }
  }

  bool get hasMarkFolderRead => _connected && _markFolderRead != null;

  void markFolderRead(int folderKind, int filterId) {
    if (_connected) {
      _markFolderRead?.call(folderKind, filterId);
    }
  }

  void loadMoreDialogs() {
    if (_connected) {
      _loadMoreDialogs?.call();
    }
  }

  void setDialogSearch(String query) {
    final fn = _setDialogSearch;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = query.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void openChat(int peerId) {
    if (_connected) {
      _openChat?.call(peerId);
    }
  }

  void loadOlderMessages(int peerId) {
    if (_connected) {
      _loadOlderMessages?.call(peerId);
    }
  }

  void markChatRead(int peerId) {
    if (_connected) {
      _markChatRead?.call(peerId);
    }
  }

  void setCoreSetting(String key, String value) {
    final fn = _setCoreSetting;
    if (!_connected || fn == null) {
      return;
    }
    final keyPtr = key.toNativeUtf8();
    final valPtr = value.toNativeUtf8();
    try {
      fn(keyPtr, valPtr);
    } finally {
      calloc.free(keyPtr);
      calloc.free(valPtr);
    }
  }

  void setPeerMuted(int peerId, bool muted) {
    if (_connected) {
      _setPeerMuted?.call(peerId, muted ? 1 : 0);
    }
  }

  void globalSearch(String query) {
    final fn = _globalSearch;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = query.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void searchChatMessages(int peerId, String query, {int offsetId = 0}) {
    final fn = _searchChatMessages;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = query.toNativeUtf8();
    try {
      fn(peerId, ptr, offsetId);
    } finally {
      calloc.free(ptr);
    }
  }

  void loadSharedMedia(int peerId, String kind, {int offsetId = 0}) {
    final fn = _loadSharedMedia;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = kind.toNativeUtf8();
    try {
      fn(peerId, ptr, offsetId);
    } finally {
      calloc.free(ptr);
    }
  }

  void markPeerReadExplicit(int peerId) {
    if (_connected) {
      _markPeerReadExplicit?.call(peerId);
    }
  }

  void loadFolders() => _loadFolders?.call();
  void saveFolder(Map<String, dynamic> json) => _callJsonFn(_saveFolder, json);
  void deleteFolder(int filterId) {
    if (_connected && filterId > 0) _deleteFolder?.call(filterId);
  }

  void globalSearchTabbed(
    String tab,
    String query, {
    int offsetRate = 0,
    int offsetPeerId = 0,
    int offsetId = 0,
  }) {
    final fn = _globalSearchTabbed;
    if (!_connected || fn == null) return;
    final tPtr = tab.toNativeUtf8();
    final qPtr = query.toNativeUtf8();
    try {
      fn(tPtr, qPtr, offsetRate, offsetPeerId, offsetId);
    } finally {
      calloc.free(tPtr);
      calloc.free(qPtr);
    }
  }

  void exportChat(int peerId, String format, int limit) {
    final fn = _exportChat;
    if (!_connected || fn == null || peerId == 0) return;
    final fPtr = format.toNativeUtf8();
    try {
      fn(peerId, fPtr, limit);
    } finally {
      calloc.free(fPtr);
    }
  }

  void cancelExportChat() {
    if (_connected) _cancelExportChat?.call();
  }

  void jumpToMessage(int peerId, int msgId) {
    if (_connected && peerId != 0 && msgId > 0) {
      _jumpToMessage?.call(peerId, msgId);
    }
  }

  void loadNewerMessages(int peerId) {
    if (_connected && peerId != 0) {
      _loadNewerMessages?.call(peerId);
    }
  }

  void loadPinnedMessages(int peerId) {
    if (_connected && peerId != 0) {
      _loadPinnedMessages?.call(peerId);
    }
  }

  void pinDialog(int peerId, bool pinned) {
    if (_connected && peerId != 0) {
      _pinDialog?.call(peerId, pinned ? 1 : 0);
    }
  }

  void archiveDialog(int peerId, bool archived) {
    if (_connected && peerId != 0) {
      _archiveDialog?.call(peerId, archived ? 1 : 0);
    }
  }

  void markDialogUnread(int peerId, bool unread) {
    if (_connected && peerId != 0) {
      _markDialogUnread?.call(peerId, unread ? 1 : 0);
    }
  }

  void clearChatHistory(int peerId, {bool revoke = false}) {
    if (_connected && peerId != 0) {
      _clearChatHistory?.call(peerId, revoke ? 1 : 0);
    }
  }

  void deleteOrLeaveChat(int peerId, {bool revoke = false}) {
    if (_connected && peerId != 0) {
      _deleteOrLeaveChat?.call(peerId, revoke ? 1 : 0);
    }
  }

  void joinPeer(int peerId) {
    if (_connected && peerId != 0) {
      _joinPeer?.call(peerId);
    }
  }

  void resolveUsername(String username) {
    final fn = _resolveUsername;
    if (!_connected || fn == null || username.trim().isEmpty) return;
    final ptr = username.trim().toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void openDiscussion(int channelPeerId, int postMsgId) {
    if (_connected && channelPeerId != 0 && postMsgId > 0) {
      _openDiscussion?.call(channelPeerId, postMsgId);
    }
  }

  void loadPeerInfo(int peerId) {
    if (_connected && peerId != 0) {
      _loadPeerInfo?.call(peerId);
    }
  }

  void loadCommonGroups(int peerId) {
    if (_connected && peerId != 0) {
      _loadCommonGroups?.call(peerId);
    }
  }

  void encodeQr(String text) {
    final fn = _encodeQr;
    if (!_connected || fn == null || text.isEmpty) return;
    final ptr = text.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void resolveUsernameInfo(String username) {
    final fn = _resolveUsernameInfo;
    final cleaned = username.trim();
    if (!_connected || fn == null || cleaned.isEmpty) {
      return;
    }
    final ptr = cleaned.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void searchChatMessagesEx(
    int peerId,
    String query, [
    int fromPeerId = 0,
    int minDate = 0,
    int maxDate = 0,
  ]) {
    final fn = _searchChatMessagesEx;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final queryPtr = query.toNativeUtf8();
    try {
      fn(peerId, queryPtr, fromPeerId, minDate, maxDate);
    } finally {
      calloc.free(queryPtr);
    }
  }

  void pinDialogInFolder(int peerId, int filterId, bool pinned) {
    if (_connected && peerId != 0) {
      _pinDialogInFolder?.call(peerId, filterId, pinned);
    }
  }

  void reorderFolders(List<int> ids) {
    final fn = _reorderFolders;
    if (!_connected || fn == null || ids.isEmpty) {
      return;
    }
    final idsPtr = ids.join(',').toNativeUtf8();
    try {
      fn(idsPtr);
    } finally {
      calloc.free(idsPtr);
    }
  }

  void exportFolderLink(int filterId, String title) {
    final fn = _exportFolderLink;
    if (!_connected || fn == null || filterId == 0) {
      return;
    }
    final titlePtr = title.toNativeUtf8();
    try {
      fn(filterId, titlePtr);
    } finally {
      calloc.free(titlePtr);
    }
  }

  void checkFolderLink(String slug) {
    final fn = _checkFolderLink;
    if (!_connected || fn == null || slug.isEmpty) {
      return;
    }
    final slugPtr = slug.toNativeUtf8();
    try {
      fn(slugPtr);
    } finally {
      calloc.free(slugPtr);
    }
  }

  void joinFolderLink(String slug) {
    final fn = _joinFolderLink;
    if (!_connected || fn == null || slug.isEmpty) {
      return;
    }
    final slugPtr = slug.toNativeUtf8();
    try {
      fn(slugPtr);
    } finally {
      calloc.free(slugPtr);
    }
  }

  void loadSavedSublists() {
    if (_connected) {
      _loadSavedSublists?.call();
    }
  }

  void setArchiveAndMute(bool enabled) {
    if (_connected) {
      _setArchiveAndMute?.call(enabled);
    }
  }

  // Wave D API
  void loadInstantView(String url, {int hash = 0}) {
    final fn = _loadInstantView;
    if (!_connected || fn == null || url.isEmpty) {
      return;
    }
    final urlPtr = url.toNativeUtf8();
    try {
      fn(urlPtr, hash);
    } finally {
      calloc.free(urlPtr);
    }
  }

  void exportAction(String jsonPayload) =>
      _callStringFn(_exportAction, jsonPayload);

  void pasteClipboardRich() {
    if (_connected) {
      _pasteClipboardRich?.call();
    }
  }

  void pickSavePath(int requestId, {String suggestedName = ''}) {
    final fn = _pickSavePath;
    if (!_connected || fn == null) {
      return;
    }
    final namePtr = suggestedName.toNativeUtf8();
    try {
      fn(requestId, namePtr);
    } finally {
      calloc.free(namePtr);
    }
  }

  void saveMediaToPath(int peerId, int msgId, String destPath) {
    final fn = _saveMediaToPath;
    if (!_connected ||
        fn == null ||
        peerId == 0 ||
        msgId == 0 ||
        destPath.isEmpty) {
      return;
    }
    final pathPtr = destPath.toNativeUtf8();
    try {
      fn(peerId, msgId, pathPtr);
    } finally {
      calloc.free(pathPtr);
    }
  }

  void readTextFile(int requestId, String path) {
    final fn = _readTextFile;
    if (!_connected || fn == null || path.isEmpty) {
      return;
    }
    final pathPtr = path.toNativeUtf8();
    try {
      fn(requestId, pathPtr);
    } finally {
      calloc.free(pathPtr);
    }
  }

  void writeTextFile(int requestId, String path, String content) {
    final fn = _writeTextFile;
    if (!_connected || fn == null || path.isEmpty) {
      return;
    }
    final pathPtr = path.toNativeUtf8();
    final contentPtr = content.toNativeUtf8();
    try {
      fn(requestId, pathPtr, contentPtr);
    } finally {
      calloc.free(pathPtr);
      calloc.free(contentPtr);
    }
  }

  void saveMediaBatch(int peerId, List<int> msgIds, String destDir) {
    final fn = _saveMediaBatch;
    final cleanDir = destDir.trim();
    if (!_connected ||
        fn == null ||
        peerId == 0 ||
        msgIds.isEmpty ||
        cleanDir.isEmpty) {
      return;
    }
    final csv = msgIds.where((id) => id != 0).join(',');
    if (csv.isEmpty) {
      return;
    }
    final csvPtr = csv.toNativeUtf8();
    final dirPtr = cleanDir.toNativeUtf8();
    try {
      fn(peerId, csvPtr, dirPtr);
    } finally {
      calloc.free(csvPtr);
      calloc.free(dirPtr);
    }
  }
}
