part of '../native_bridge.dart';

mixin _NativeBridgeMedia on _NativeBridgeBase {
  void requestAvatar(int peerId, {int sizePx = 88}) {
    if (_connected) {
      _requestAvatar?.call(peerId, sizePx);
    }
  }

  void requestPhoto(int peerId, int msgId, {bool fullSize = false}) {
    if (_connected) {
      _requestPhoto?.call(peerId, msgId, fullSize ? 1 : 0);
    }
  }

  void pickFile(int requestId, {bool mediaOnly = false}) {
    if (_connected) {
      _pickFile?.call(requestId, mediaOnly ? 1 : 0);
    }
  }

  void pasteClipboardImage(int requestId) {
    if (_connected) {
      _pasteClipboardImage?.call(requestId);
    }
  }

  void sendFile(
    int peerId,
    String path, {
    String caption = '',
    bool asPhoto = false,
    int replyToMsgId = 0,
  }) {
    final fn = _sendFile;
    if (!_connected || fn == null) {
      return;
    }
    final pathPtr = path.toNativeUtf8();
    final capPtr = caption.toNativeUtf8();
    try {
      fn(peerId, pathPtr, capPtr, asPhoto ? 1 : 0, replyToMsgId);
    } finally {
      calloc.free(pathPtr);
      calloc.free(capPtr);
    }
  }

  void requestSticker(int peerId, int msgId) {
    if (_connected) {
      _requestSticker?.call(peerId, msgId);
    }
  }

  void downloadMedia(int peerId, int msgId) {
    if (_connected) {
      _downloadMedia?.call(peerId, msgId);
    }
  }

  void saveMediaToDownloads(int peerId, int msgId) {
    if (_connected) {
      _saveMediaToDownloads?.call(peerId, msgId);
    }
  }

  void voicePlayPause(int peerId, int msgId) {
    if (_connected) {
      _voicePlayPause?.call(peerId, msgId);
    }
  }

  void voiceSeek(int peerId, int msgId, double progress01) {
    if (_connected) {
      _voiceSeek?.call(peerId, msgId, progress01);
    }
  }

  void loadStickers() {
    if (_connected) {
      _loadStickers?.call();
    }
  }

  void requestDocThumb(int docId) {
    if (_connected && docId != 0) {
      _requestDocThumb?.call(docId);
    }
  }

  void sendSticker(int peerId, int docId, {int replyToMsgId = 0}) {
    if (_connected && peerId != 0 && docId != 0) {
      _sendSticker?.call(peerId, docId, replyToMsgId);
    }
  }

  void sendGif(int peerId, int docId, {int replyToMsgId = 0}) {
    if (_connected && peerId != 0 && docId != 0) {
      _sendGif?.call(peerId, docId, replyToMsgId);
    }
  }

  void startMediaStream(
    String streamKey, {
    int peerId = 0,
    int msgId = 0,
    int docId = 0,
    int targetSize = 240,
    bool loop = true,
  }) {
    final fn = _startMediaStream;
    if (!_connected || fn == null || streamKey.isEmpty) {
      return;
    }
    final ptr = streamKey.toNativeUtf8();
    try {
      fn(ptr, peerId, msgId, docId, targetSize, loop ? 1 : 0);
    } finally {
      calloc.free(ptr);
    }
  }

  void stopMediaStream(String streamKey) {
    final fn = _stopMediaStream;
    if (!_connected || fn == null || streamKey.isEmpty) {
      return;
    }
    final ptr = streamKey.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void requestCustomEmoji(int docId, {int sizePx = 28}) {
    if (_connected && docId != 0) {
      _requestCustomEmoji?.call(docId, sizePx);
    }
  }

  void voiceRecordStart(int peerId) {
    if (_connected && peerId != 0) {
      _voiceRecordStart?.call(peerId);
    }
  }

  void voiceRecordStop(
    int peerId, {
    int replyToMsgId = 0,
    bool sendNow = true,
  }) {
    if (_connected) {
      _voiceRecordStop?.call(peerId, replyToMsgId, sendNow ? 1 : 0);
    }
  }

  void loadStickerManager() => _loadStickerManager?.call();
  void stickerSetAction(Map<String, dynamic> json) =>
      _callJsonFn(_stickerSetAction, json);

  void loadMediaDevices() => _loadMediaDevices?.call();

  void setMediaDevice(String kind, String deviceId) {
    final fn = _setMediaDevice;
    if (!_connected || fn == null) return;
    final kPtr = kind.toNativeUtf8();
    final dPtr = deviceId.toNativeUtf8();
    try {
      fn(kPtr, dPtr);
    } finally {
      calloc.free(kPtr);
      calloc.free(dPtr);
    }
  }

  void searchGifs(String query, {String offset = '', int peerId = 0}) {
    final fn = _searchGifs;
    if (!_connected || fn == null) return;
    final qPtr = query.toNativeUtf8();
    final oPtr = offset.toNativeUtf8();
    try {
      fn(qPtr, oPtr, peerId);
    } finally {
      calloc.free(qPtr);
      calloc.free(oPtr);
    }
  }

  void sendInlineGif(
    int peerId,
    String queryId,
    String resultId, {
    int replyToMsgId = 0,
  }) {
    final fn = _sendInlineGif;
    if (!_connected || fn == null || peerId == 0) return;
    final qPtr = queryId.toNativeUtf8();
    final rPtr = resultId.toNativeUtf8();
    try {
      fn(peerId, qPtr, rPtr, replyToMsgId);
    } finally {
      calloc.free(qPtr);
      calloc.free(rPtr);
    }
  }

  void videoViewerOpen(int peerId, int msgId, int docId) {
    if (_connected && (peerId != 0 || docId != 0)) {
      _videoViewerOpen?.call(peerId, msgId, docId);
    }
  }

  void videoViewerControl(String action, [double value = 0.0]) {
    final fn = _videoViewerControl;
    if (!_connected || fn == null || action.isEmpty) {
      return;
    }
    final actionPtr = action.toNativeUtf8();
    try {
      fn(actionPtr, value);
    } finally {
      calloc.free(actionPtr);
    }
  }

  void playerSetSpeed(double speed) {
    if (_connected && speed > 0) {
      _playerSetSpeed?.call(speed);
    }
  }

  void playerNextPrev(int delta) {
    if (_connected && delta != 0) {
      _playerNextPrev?.call(delta);
    }
  }

  void transcribeVoice(int peerId, int msgId) {
    if (_connected && peerId != 0 && msgId != 0) {
      _transcribeVoice?.call(peerId, msgId);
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
    final fn = _sendMediaAdvanced;
    if (!_connected || fn == null || peerId == 0 || pathsCsv.isEmpty) {
      return;
    }
    Pointer<Utf8>? pathsPtr;
    Pointer<Utf8>? capPtr;
    try {
      pathsPtr = pathsCsv.toNativeUtf8();
      capPtr = caption.toNativeUtf8();
      fn(
        peerId,
        pathsPtr,
        capPtr,
        asDocument,
        spoiler,
        ttlSeconds,
        hdPhoto,
        silent,
        scheduleDate,
        replyToMsgId,
        topicRootId,
      );
    } finally {
      if (pathsPtr != null) {
        calloc.free(pathsPtr);
      }
      if (capPtr != null) {
        calloc.free(capPtr);
      }
    }
  }

  void setDownloadBoost(int level) {
    if (_connected) {
      _setDownloadBoost?.call(level.clamp(0, 2));
    }
  }

  void loadStickerSetPreview({
    int setId = 0,
    int accessHash = 0,
    String shortName = '',
  }) {
    final fn = _loadStickerSetPreview;
    final cleanShort = shortName.trim();
    if (!_connected || fn == null || (setId == 0 && cleanShort.isEmpty)) {
      return;
    }
    final shortPtr = cleanShort.toNativeUtf8();
    try {
      fn(setId, accessHash, shortPtr);
    } finally {
      calloc.free(shortPtr);
    }
  }

  void toggleStickerSetInstalled(int setId, int accessHash, bool install) {
    final fn = _toggleStickerSetInstalled;
    if (!_connected || fn == null || setId == 0) {
      return;
    }
    fn(setId, accessHash, install ? 1 : 0);
  }

  void searchStickerSets(String query) {
    final fn = _searchStickerSets;
    if (!_connected || fn == null) {
      return;
    }
    final qPtr = query.trim().toNativeUtf8();
    try {
      fn(qPtr);
    } finally {
      calloc.free(qPtr);
    }
  }

  void toggleFavedSticker(int docId, bool fave) {
    if (_connected && docId != 0) {
      _toggleFavedSticker?.call(docId, fave ? 1 : 0);
    }
  }
}
