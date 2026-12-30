part of '../chat_store.dart';

extension ChatStoreMedia on ChatStore {
  void pickFileAndSend({bool mediaOnly = false}) {
    if (_activePeerId == 0) {
      return;
    }
    bridge.pickFile(_nextPickReqId++, mediaOnly: mediaOnly);
  }

  void pasteClipboardImage() {
    if (_activePeerId == 0) {
      return;
    }
    bridge.pasteClipboardImage(_nextPickReqId++);
  }

  void loadStickers() {
    bridge.loadStickers();
  }

  static const Duration _docThumbRetryCooldown = Duration(milliseconds: 2500);

  void _requestDocThumbIfNeeded(int docId) {
    final now = DateTime.now();
    final last = _requestedDocIdAt[docId];
    if (last != null && now.difference(last) < _docThumbRetryCooldown) {
      return;
    }
    _requestedDocIds.add(docId);
    _requestedDocIdAt[docId] = now;
    bridge.requestDocThumb(docId);
  }

  Uint8List? docThumbById(int docId) {
    if (docId == 0) {
      return null;
    }
    final cached = _docIdThumbs[docId];
    if (cached != null) {
      return cached;
    }
    _requestDocThumbIfNeeded(docId);
    return null;
  }

  void ensureDocThumbById(int docId) {
    if (docId == 0 || _docIdThumbs.containsKey(docId)) {
      return;
    }
    _requestDocThumbIfNeeded(docId);
  }

  ui.Image? customEmojiFrameFor(int docId, {int sizePx = 64}) {
    if (docId == 0) {
      return null;
    }
    final cached = _customEmojiFrames.remove(docId);
    if (cached != null) {
      _customEmojiFrames[docId] = cached;
      return cached;
    }
    if (!_decodingCustomEmojiFrames.contains(docId)) {
      final lastRequested = _requestedCustomEmojiAt[docId];
      final now = DateTime.now();
      if (lastRequested == null ||
          now.difference(lastRequested) >= const Duration(seconds: 3)) {
        _requestedCustomEmojiAt[docId] = now;
        bridge.requestCustomEmoji(docId, sizePx: sizePx);
      }
      final attempts = _customEmojiRetryCounts[docId] ?? 0;
      if (attempts < 3 && !_customEmojiRetryTimers.containsKey(docId)) {
        _customEmojiRetryCounts[docId] = attempts + 1;
        _customEmojiRetryTimers[docId] = Timer(const Duration(seconds: 3), () {
          _customEmojiRetryTimers.remove(docId);
          if (_disposed || _customEmojiFrames.containsKey(docId)) {
            return;
          }
          _requestedCustomEmojiAt.remove(docId);
          _customEmojiImageNotifiers[docId]?.value++;
        });
      }
    }
    return null;
  }

  void sendSticker(int docId) {
    if (_activePeerId == 0 || docId == 0) {
      return;
    }
    final replyId = _replyingTo?.msgId ?? 0;
    bridge.sendSticker(_activePeerId, docId, replyToMsgId: replyId);
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    }
  }

  void sendGif(int docId) {
    if (_activePeerId == 0 || docId == 0) {
      return;
    }
    final replyId = _replyingTo?.msgId ?? 0;
    bridge.sendGif(_activePeerId, docId, replyToMsgId: replyId);
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    }
  }

  void searchGifs(String query, {String offset = ''}) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _gifSearchQuery = '';
      _gifSearchQueryId = '';
      _gifSearchNextOffset = '';
      _gifSearchLoading = false;
      _gifSearchAppending = false;
      _gifSearchResults = const <InlineGifResultItem>[];
      _notifyComposer();
      return;
    }
    _gifSearchAppending = offset.isNotEmpty;
    if (offset.isEmpty) {
      _gifSearchQuery = trimmed;
      _gifSearchQueryId = '';
      _gifSearchNextOffset = '';
      _gifSearchResults = const <InlineGifResultItem>[];
    }
    _gifSearchLoading = true;
    _notifyComposer();
    bridge.searchGifs(trimmed, offset: offset, peerId: _activePeerId);
  }

  void sendInlineGif(String queryId, String resultId) {
    if (_activePeerId == 0 || queryId.isEmpty || resultId.isEmpty) {
      return;
    }
    final replyId = _replyingTo?.msgId ?? 0;
    bridge.sendInlineGif(
      _activePeerId,
      queryId,
      resultId,
      replyToMsgId: replyId,
    );
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    }
  }

  void sendDice(String emoji) {
    if (_activePeerId == 0 || emoji.isEmpty) {
      return;
    }
    final replyId = _replyingTo?.msgId ?? 0;
    bridge.sendDice(_activePeerId, emoji, replyToMsgId: replyId);
    if (_replyingTo != null) {
      _replyingTo = null;
      _notify();
    }
  }

  ui.Image? streamFrameFor(String streamKey) => _streamFrames[streamKey];

  void acquireMediaStream(
    String streamKey, {
    int peerId = 0,
    int msgId = 0,
    int docId = 0,
    int targetSize = 240,
    bool loop = true,
  }) {
    if (streamKey.isEmpty) {
      return;
    }
    final prev = _streamRefCounts[streamKey] ?? 0;
    _streamRefCounts[streamKey] = prev + 1;
    if (prev == 0) {
      bridge.startMediaStream(
        streamKey,
        peerId: peerId,
        msgId: msgId,
        docId: docId,
        targetSize: targetSize,
        loop: loop,
      );
    }
  }

  void releaseMediaStream(String streamKey) {
    if (streamKey.isEmpty) {
      return;
    }
    final curr = _streamRefCounts[streamKey] ?? 0;
    if (curr <= 1) {
      _streamRefCounts.remove(streamKey);
      _clearStreamFrame(streamKey);
      bridge.stopMediaStream(streamKey);
    } else {
      _streamRefCounts[streamKey] = curr - 1;
    }
  }

  void startVoiceRecord() {
    if (_activePeerId == 0) {
      return;
    }
    _voiceRecord = const VoiceRecordState(
      recording: true,
      level: 0.0,
      durationMs: 0,
    );
    voiceRecordNotifier.value = _voiceRecord;
    bridge.voiceRecordStart(_activePeerId);
    _notifyComposer();
  }

  void stopVoiceRecord({bool sendNow = true}) {
    final replyId = _replyingTo?.msgId ?? 0;
    bridge.voiceRecordStop(
      _activePeerId,
      replyToMsgId: replyId,
      sendNow: sendNow,
    );
    _voiceRecord = const VoiceRecordState.idle();
    voiceRecordNotifier.value = _voiceRecord;
    if (sendNow && _replyingTo != null) {
      _replyingTo = null;
      _notify();
    } else {
      notifyListeners();
    }
  }

  void downloadMedia(ChatMessage msg) {
    bridge.downloadMedia(msg.peerId, msg.msgId);
  }

  void saveMediaToDownloads(ChatMessage msg) {
    bridge.saveMediaToDownloads(msg.peerId, msg.msgId);
  }

  void toggleVoicePlayPause(ChatMessage msg) {
    bridge.voicePlayPause(msg.peerId, msg.msgId);
  }

  void seekVoice(ChatMessage msg, double progress01) {
    bridge.voiceSeek(msg.peerId, msg.msgId, progress01);
  }

  void loadSharedMedia(int peerId, String kind, {int offsetId = 0}) {
    if (peerId == 0) {
      return;
    }
    bridge.loadSharedMedia(peerId, kind, offsetId: offsetId);
  }

  Uint8List? docThumbFor(int peerId, int msgId) {
    final key = '$peerId:$msgId';
    final existing = _docThumbBytes[key];
    if (existing != null) {
      return existing;
    }
    if (peerId != 0 && msgId > 0 && _requestedDocThumbs.add(key)) {
      bridge.requestSticker(peerId, msgId);
    }
    return null;
  }

  static const Duration _avatarRetryCooldown = Duration(seconds: 5);

  Uint8List? avatarFor(int peerId, {bool hasAvatar = true}) {
    final existing = _avatarBytes[peerId];
    if (existing != null) {
      return existing;
    }
    if (hasAvatar && peerId != 0) {
      final now = DateTime.now();
      final lastAt = _requestedAvatarAt[peerId];
      if (lastAt == null || now.difference(lastAt) >= _avatarRetryCooldown) {
        _requestedAvatarAt[peerId] = now;
        bridge.requestAvatar(peerId, sizePx: 88);
      }
    }
    return null;
  }

  Uint8List? photoFor(int peerId, int msgId, {bool fullSize = false}) {
    final key = '$peerId:$msgId';
    final existing = _photoBytes[key];
    final fullKeys = _fullResPhotoKeys;
    if (existing == null) {
      fullKeys.remove(key);
    }
    if (fullSize) {
      if (_requestedFullPhotos.add(key)) {
        bridge.requestPhoto(peerId, msgId, fullSize: true);
      }
      return (existing != null && fullKeys.contains(key)) ? existing : null;
    } else if (existing == null && _requestedThumbPhotos.add(key)) {
      bridge.requestPhoto(peerId, msgId, fullSize: false);
    }
    return existing;
  }

  void videoViewerOpen(int peerId, int msgId, [int docId = 0]) {
    if (peerId == 0 && docId == 0) {
      return;
    }
    bridge.videoViewerOpen(peerId, msgId, docId);
  }

  void videoViewerControl(String action, [double value = 0.0]) {
    if (action.isEmpty) {
      return;
    }
    bridge.videoViewerControl(action, value);
    if (action == 'close') {
      _decodingStreamFrames.remove('vview');
      final stale = _streamFrames.remove('vview');
      if (stale != null) {
        _deferImageDispose(stale);
        _streamImageNotifiers['vview']?.value++;
      }
      if (_videoViewerState.active) {
        _videoViewerState = const VideoViewerState.inactive();
        videoViewerStateNotifier.value = _videoViewerState;
        notifyListeners();
      }
    }
  }

  void playerSetSpeed(double speed) {
    if (speed <= 0) {
      return;
    }
    bridge.playerSetSpeed(speed);
  }

  void playerNextPrev(int delta) {
    if (delta == 0) {
      return;
    }
    bridge.playerNextPrev(delta);
  }

  void transcribeVoice(int peerId, int msgId) {
    if (peerId == 0 || msgId == 0) {
      return;
    }
    var changed = false;
    _messages = _messages.map((m) {
      if (m.peerId == peerId && m.msgId == msgId && !m.transcribePending) {
        changed = true;
        return m.copyWith(transcribePending: true);
      }
      return m;
    }).toList(growable: false);
    if (changed) {
      _notifyMessages();
    }
    bridge.transcribeVoice(peerId, msgId);
  }

  void loadStickerSetPreview({
    int setId = 0,
    int accessHash = 0,
    String shortName = '',
  }) {
    final cleanShort = shortName.trim();
    if (setId == 0 && cleanShort.isEmpty) {
      return;
    }
    _stickerSetPreview = null;
    _stickerSetPreviewLoading = true;
    _notifyComposer();
    bridge.loadStickerSetPreview(
      setId: setId,
      accessHash: accessHash,
      shortName: cleanShort,
    );
  }

  void clearStickerSetPreview() {
    if (_stickerSetPreview == null && !_stickerSetPreviewLoading) {
      return;
    }
    _stickerSetPreview = null;
    _stickerSetPreviewLoading = false;
    _notifyComposer();
  }

  void toggleStickerSetInstalled(int setId, int accessHash, bool install) {
    if (setId == 0) {
      return;
    }
    bridge.toggleStickerSetInstalled(setId, accessHash, install);
  }

  void searchStickerSets(String query) {
    final trimmed = query.trim();
    _stickerSearchQuery = trimmed;
    if (trimmed.isEmpty) {
      _stickerSearchLoading = false;
      _stickerSearchResults = const <StickerSetSearchResultItem>[];
      _notifyComposer();
      return;
    }
    _stickerSearchLoading = true;
    _notifyComposer();
    bridge.searchStickerSets(trimmed);
  }

  void toggleFavedSticker(int docId, bool fave) {
    if (docId == 0) {
      return;
    }
    if (!fave && _favedStickers.isNotEmpty) {
      _favedStickers = _favedStickers
          .where((s) => s.docId != docId)
          .toList(growable: false);
      _notifyComposer();
    }
    bridge.toggleFavedSticker(docId, fave);
  }

  void saveMediaBatch(int peerId, List<int> msgIds, String destDir) {
    if (peerId == 0 || msgIds.isEmpty || destDir.trim().isEmpty) {
      return;
    }
    bridge.saveMediaBatch(peerId, msgIds, destDir);
  }

  void playAudioFromPlaylist(ChatMessage msg) {
    if (msg.peerId == 0 || msg.msgId == 0) {
      return;
    }
    bridge.voicePlayPause(msg.peerId, msg.msgId);
  }

  void saveGif(int docId, bool saved) {
    if (docId == 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'save_gif',
      'docId': formatUint64Id(docId),
      'saved': saved,
    });
  }
}
