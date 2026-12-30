part of '../chat_store.dart';

class _PendingRgbaDecode {
  const _PendingRgbaDecode({
    required this.isCustomEmoji,
    required this.docId,
    required this.streamKey,
    required this.isPushStream,
    required this.rgba,
    required this.width,
    required this.height,
  });

  final bool isCustomEmoji;
  final int docId;
  final String streamKey;
  final bool isPushStream;
  final Uint8List rgba;
  final int width;
  final int height;
}

final Expando<Set<String>> _fullResPhotoKeysByStore =
    Expando<Set<String>>('fullResPhotoKeys');

extension ChatStoreMediaDecode on ChatStore {
  Set<String> get _fullResPhotoKeys =>
      _fullResPhotoKeysByStore[this] ??= <String>{};

  ValueListenable<int> avatarNotifier(int peerId) =>
      _avatarNotifiers.putIfAbsent(peerId, () => ValueNotifier<int>(0));

  ValueListenable<int> photoNotifier(int peerId, int msgId) =>
      _photoNotifiers.putIfAbsent('$peerId:$msgId', () => ValueNotifier<int>(0));

  ValueListenable<int> docThumbNotifier(int peerId, int msgId) =>
      _docThumbNotifiers.putIfAbsent(
          '$peerId:$msgId', () => ValueNotifier<int>(0));

  ValueListenable<int> docThumbByIdNotifier(int docId) =>
      _docThumbByIdNotifiers.putIfAbsent(docId, () => ValueNotifier<int>(0));

  ValueListenable<int> customEmojiNotifier(int docId) =>
      _customEmojiImageNotifiers.putIfAbsent(docId, () => ValueNotifier<int>(0));

  ValueListenable<int> streamFrameNotifier(String streamKey) =>
      _streamImageNotifiers.putIfAbsent(streamKey, () => ValueNotifier<int>(0));

  ValueListenable<int> storyMediaNotifier(int peerId, int storyId) =>
      _storyMediaNotifiers.putIfAbsent(
          '$peerId:$storyId', () => ValueNotifier<int>(0));

  ValueListenable<String> typingNotifier(int peerId) =>
      _typingNotifiers.putIfAbsent(
          peerId, () => ValueNotifier<String>(_peerTyping[peerId] ?? ''));

  ValueListenable<({bool isOnline, String onlineText})> onlineNotifier(
          int peerId) =>
      _onlineNotifiers.putIfAbsent(
        peerId,
        () => ValueNotifier<({bool isOnline, String onlineText})>((
          isOnline: _peerOnline[peerId] ?? false,
          onlineText: _peerOnlineText[peerId] ?? '',
        )),
      );

  bool customEmojiIsColored(int docId) => _customEmojiColored[docId] ?? false;

  void acquireCustomEmoji(int docId, {int sizePx = 64}) {
    if (docId == 0 || _disposed) {
      return;
    }
    _customEmojiReleaseTimers.remove(docId)?.cancel();
    final prev = _customEmojiRefCounts[docId] ?? 0;
    _customEmojiRefCounts[docId] = prev + 1;
    if (prev == 0 && !_customEmojiFrames.containsKey(docId)) {
      final now = DateTime.now();
      final lastRequested = _requestedCustomEmojiAt[docId];
      if (lastRequested == null ||
          now.difference(lastRequested) >= const Duration(seconds: 3)) {
        _requestedCustomEmojiAt[docId] = now;
        bridge.requestCustomEmoji(docId, sizePx: sizePx);
      }
    }
  }

  void releaseCustomEmoji(int docId) {
    if (docId == 0) {
      return;
    }
    final curr = _customEmojiRefCounts[docId] ?? 0;
    if (curr <= 1) {
      _customEmojiRefCounts.remove(docId);
      _customEmojiReleaseTimers.remove(docId)?.cancel();
      _customEmojiReleaseTimers[docId] = Timer(
        const Duration(milliseconds: 400),
        () {
          _customEmojiReleaseTimers.remove(docId);
          if (_disposed || (_customEmojiRefCounts[docId] ?? 0) > 0) {
            return;
          }
          _pendingRgbaDecodes.remove('ce:$docId');
          _decodingCustomEmojiFrames.remove(docId);
          _requestedCustomEmojiAt.remove(docId);
          _customEmojiRetryTimers.remove(docId)?.cancel();
          _customEmojiRetryCounts.remove(docId);
          _customEmojiColored.remove(docId);
          final stale = _customEmojiFrames.remove(docId);
          _deferImageDispose(stale);
          _pruneNotifierIfUnused(_customEmojiImageNotifiers, docId);
          bridge.messageExtraAction(<String, dynamic>{
            'action': 'release_custom_emoji',
            'docId': formatUint64Id(docId),
          });
        },
      );
    } else {
      _customEmojiRefCounts[docId] = curr - 1;
    }
  }

  Uint8List? storyMediaFor(int peerId, int storyId) {
    final key = '$peerId:$storyId';
    final hit = _storyMediaBytes.remove(key);
    if (hit != null) {
      _storyMediaBytes[key] = hit;
      return hit;
    }
    if (_requestedStoryMedia.add(key)) {
      bridge.requestStoryMedia(peerId, storyId);
    }
    return null;
  }

  void _pruneNotifierIfUnused<K, V>(Map<K, ValueNotifier<V>> map, K key) {
    final notifier = map[key];
    if (notifier != null && !notifier.hasListeners) {
      map.remove(key);
      notifier.dispose();
    }
  }

  void _pruneUnusedNotifiers<K, V>(Map<K, ValueNotifier<V>> map) {
    final staleKeys = <K>[];
    map.forEach((key, notifier) {
      if (!notifier.hasListeners) {
        staleKeys.add(key);
      }
    });
    for (final key in staleKeys) {
      map.remove(key)?.dispose();
    }
  }

  void _flushDeferredImageDisposals() {
    _imageDisposeScheduled = false;
    _imageDisposeFallbackTimer?.cancel();
    _imageDisposeFallbackTimer = null;
    if (_pendingImageDisposals.isEmpty) {
      return;
    }
    final batch = List<ui.Image>.from(_pendingImageDisposals);
    _pendingImageDisposals.clear();
    for (final img in batch) {
      img.dispose();
    }
  }

  void _deferImageDispose(ui.Image? image) {
    if (image == null) {
      return;
    }
    _pendingImageDisposals.add(image);
    if (_imageDisposeScheduled) {
      return;
    }
    _imageDisposeScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _flushDeferredImageDisposals();
    });
    // Fallback ensures replaced frames release even when occluded with no vsync.
    _imageDisposeFallbackTimer?.cancel();
    _imageDisposeFallbackTimer = Timer(
      const Duration(milliseconds: 250),
      _flushDeferredImageDisposals,
    );
  }

  void trimMemoryCaches() {
    if (_disposed) {
      return;
    }
    while (_photoBytes.length > 8) {
      final evicted = _photoBytes.keys.first;
      _photoBytes.remove(evicted);
      _requestedThumbPhotos.remove(evicted);
      _requestedFullPhotos.remove(evicted);
      _fullResPhotoKeys.remove(evicted);
      _pruneNotifierIfUnused(_photoNotifiers, evicted);
    }
    while (_docThumbBytes.length > 8) {
      final evicted = _docThumbBytes.keys.first;
      _docThumbBytes.remove(evicted);
      _requestedDocThumbs.remove(evicted);
      _pruneNotifierIfUnused(_docThumbNotifiers, evicted);
    }
    while (_peerPhotoBytes.length > 6) {
      final evicted = _peerPhotoBytes.keys.first;
      _peerPhotoBytes.remove(evicted);
      _pruneNotifierIfUnused(_peerPhotoNotifiers, evicted);
    }
    while (_storyMediaBytes.length > 2) {
      final evicted = _storyMediaBytes.keys.first;
      _storyMediaBytes.remove(evicted);
      _requestedStoryMedia.remove(evicted);
      _pruneNotifierIfUnused(_storyMediaNotifiers, evicted);
    }
    while (_avatarBytes.length > 48) {
      final evicted = _avatarBytes.keys.first;
      _avatarBytes.remove(evicted);
      _pruneNotifierIfUnused(_avatarNotifiers, evicted);
    }
    while (_docIdThumbs.length > 64) {
      final evicted = _docIdThumbs.keys.first;
      _docIdThumbs.remove(evicted);
      _pruneNotifierIfUnused(_docThumbByIdNotifiers, evicted);
    }
    void capIntMap<V>(Map<int, V> map, int max) {
      final active = _activePeerId;
      for (final k in map.keys.toList(growable: false)) {
        if (map.length <= max) {
          break;
        }
        if (k == active) {
          continue;
        }
        map.remove(k);
      }
    }
    void capStrMap<V>(Map<String, V> map, int max) {
      final activePrefix = '${_activePeerId}:';
      for (final k in map.keys.toList(growable: false)) {
        if (map.length <= max) {
          break;
        }
        if (_activePeerId != 0 && k.startsWith(activePrefix)) {
          continue;
        }
        map.remove(k);
      }
    }
    capIntMap(_profileCache, 48);
    capIntMap(_forumTopics, 32);
    capIntMap(_peerPhotos, 32);
    capIntMap(_starGifts, 24);
    capIntMap(_availableReactionsByPeer, 48);
    capIntMap(_peerStories, 32);
    capStrMap(_sharedMedia, 32);
    capStrMap(_topicSharedMedia, 32);
    capStrMap(_editHistory, 32);
    capStrMap(_chatParticipants, 24);
    final activeCeCap = PerformanceController.instance.policy.maxCustomEmojiCache ~/ 2;
    _trimCustomEmojiCache(activeCeCap);
    _pruneUnusedNotifiers(_avatarNotifiers);
    _pruneUnusedNotifiers(_typingNotifiers);
    _pruneUnusedNotifiers(_onlineNotifiers);
    _pruneUnusedNotifiers(_streamImageNotifiers);
    _flushDeferredImageDisposals();
    try {
      PaintingBinding.instance.imageCache.clear();
    } catch (_) {}
  }

  void _clearStreamFrame(String key) {
    _pendingRgbaDecodes.remove('st:$key');
    _decodingStreamFrames.remove(key);
    final stale = _streamFrames.remove(key);
    if (stale != null) {
      _deferImageDispose(stale);
      _streamImageNotifiers[key]?.value++;
    }
  }

  void _clearStreamFramesByPrefix(String prefix) {
    final keys = _streamFrames.keys
        .where((k) => k.startsWith(prefix))
        .toList(growable: false);
    for (final k in keys) {
      _clearStreamFrame(k);
    }
    _decodingStreamFrames.removeWhere((k) => k.startsWith(prefix));
    _pendingRgbaDecodes.removeWhere((k, _) => k.startsWith('st:$prefix'));
  }

  void _pumpPendingRgbaDecodes() {
    if (_disposed) {
      _pendingRgbaDecodes.clear();
      return;
    }
    while (_inFlightDecodes < ChatStore._maxInFlightDecodes &&
        _pendingRgbaDecodes.isNotEmpty) {
      String? nextMapKey;
      _PendingRgbaDecode? nextItem;
      for (final entry in _pendingRgbaDecodes.entries) {
        final item = entry.value;
        final busy = item.isCustomEmoji
            ? _decodingCustomEmojiFrames.contains(item.docId)
            : _decodingStreamFrames.contains(item.streamKey);
        if (!busy) {
          nextMapKey = entry.key;
          nextItem = item;
          break;
        }
      }
      if (nextMapKey == null || nextItem == null) {
        break;
      }
      _pendingRgbaDecodes.remove(nextMapKey);
      if (nextItem.isCustomEmoji) {
        final notifier = _customEmojiImageNotifiers[nextItem.docId];
        if (notifier == null || !notifier.hasListeners) {
          continue;
        }
        _decodeCustomEmojiRgba(
          nextItem.docId,
          nextItem.rgba,
          nextItem.width,
          nextItem.height,
        );
      } else {
        final notifier = _streamImageNotifiers[nextItem.streamKey];
        if ((!nextItem.isPushStream &&
                (_streamRefCounts[nextItem.streamKey] ?? 0) <= 0) ||
            notifier == null ||
            !notifier.hasListeners) {
          continue;
        }
        _decodeStreamRgba(
          nextItem.streamKey,
          nextItem.isPushStream,
          nextItem.rgba,
          nextItem.width,
          nextItem.height,
        );
      }
    }
  }

  void _decodeCustomEmojiRgba(
    int docId,
    Uint8List rgba,
    int w,
    int h,
  ) {
    _inFlightDecodes++;
    _decodingCustomEmojiFrames.add(docId);
    ui.decodeImageFromPixels(
      rgba,
      w,
      h,
      ui.PixelFormat.rgba8888,
      (ui.Image img) {
        _inFlightDecodes--;
        _decodingCustomEmojiFrames.remove(docId);
        final notifier = _customEmojiImageNotifiers[docId];
        if (_disposed || notifier == null || !notifier.hasListeners) {
          img.dispose();
          _pumpPendingRgbaDecodes();
          return;
        }
        _requestedCustomEmojiAt.remove(docId);
        _customEmojiRetryTimers.remove(docId)?.cancel();
        _customEmojiRetryCounts.remove(docId);
        final maxCache =
            PerformanceController.instance.policy.maxCustomEmojiCache;
        final prev = _customEmojiFrames.remove(docId);
        _trimCustomEmojiCache(maxCache > 0 ? maxCache - 1 : 0);
        _customEmojiFrames[docId] = img;
        _deferImageDispose(prev);
        notifier.value++;
        _pumpPendingRgbaDecodes();
      },
      rowBytes: w * 4,
    );
  }

  void _decodeStreamRgba(
    String key,
    bool isPushStream,
    Uint8List rgba,
    int w,
    int h,
  ) {
    _inFlightDecodes++;
    _decodingStreamFrames.add(key);
    ui.decodeImageFromPixels(
      rgba,
      w,
      h,
      ui.PixelFormat.rgba8888,
      (ui.Image img) {
        _inFlightDecodes--;
        _decodingStreamFrames.remove(key);
        final notifier = _streamImageNotifiers[key];
        if (_disposed ||
            (!isPushStream && (_streamRefCounts[key] ?? 0) <= 0) ||
            notifier == null ||
            !notifier.hasListeners) {
          img.dispose();
          _pumpPendingRgbaDecodes();
          return;
        }
        final prev = _streamFrames[key];
        _streamFrames[key] = img;
        _deferImageDispose(prev);
        notifier.value++;
        _pumpPendingRgbaDecodes();
      },
      rowBytes: w * 4,
    );
  }

  void _onMediaEvent(BridgeMediaEvent event) {
    if (event.key.startsWith('avatar:')) {
      final peerId = parseUint64Id(event.key.substring(7));
      if (peerId == 0) {
        return;
      }
      _requestedAvatarAt.remove(peerId);
      _avatarBytes.remove(peerId);
      while (_avatarBytes.length >= ChatStore._maxAvatarCache) {
        final evicted = _avatarBytes.keys.first;
        _avatarBytes.remove(evicted);
        _requestedAvatarAt.remove(evicted);
        _pruneNotifierIfUnused(_avatarNotifiers, evicted);
      }
      _avatarBytes[peerId] = event.bytes;
      _avatarNotifiers[peerId]?.value++;
    } else if (event.key.startsWith('photo:') ||
        event.key.startsWith('photo_full:')) {
      final isFullPayload = event.key.startsWith('photo_full:');
      final key = event.key.substring(isFullPayload ? 11 : 6);
      final prev = _photoBytes.remove(key);
      final fullKeys = _fullResPhotoKeys;
      if (!isFullPayload && prev != null && fullKeys.contains(key)) {
        _photoBytes[key] = prev;
        return;
      }
      // Keep sharper cached bytes for non-full fallbacks; photo_full always wins.
      final nextBytes = (!isFullPayload &&
              prev != null &&
              event.bytes.length < prev.length)
          ? prev
          : event.bytes;
      while (_photoBytes.length >= ChatStore._maxPhotoCache) {
        final evicted = _photoBytes.keys.first;
        _photoBytes.remove(evicted);
        _requestedThumbPhotos.remove(evicted);
        _requestedFullPhotos.remove(evicted);
        fullKeys.remove(evicted);
        _pruneNotifierIfUnused(_photoNotifiers, evicted);
      }
      _photoBytes[key] = nextBytes;
      if (isFullPayload) {
        fullKeys.add(key);
      } else {
        fullKeys.remove(key);
      }
      _photoNotifiers[key]?.value++;
    } else if (event.key.startsWith('doc:')) {
      final key = event.key.substring(4);
      _docThumbBytes.remove(key);
      while (_docThumbBytes.length >= ChatStore._maxPhotoCache) {
        final evicted = _docThumbBytes.keys.first;
        _docThumbBytes.remove(evicted);
        _requestedDocThumbs.remove(evicted);
        _pruneNotifierIfUnused(_docThumbNotifiers, evicted);
      }
      _docThumbBytes[key] = event.bytes;
      _docThumbNotifiers[key]?.value++;
    } else if (event.key.startsWith('docid:')) {
      final docId = parseUint64Id(event.key.substring(6));
      if (docId == 0) {
        return;
      }
      _docIdThumbs.remove(docId);
      while (_docIdThumbs.length >= ChatStore._maxDocIdThumbCache) {
        final evicted = _docIdThumbs.keys.first;
        _docIdThumbs.remove(evicted);
        _requestedDocIds.remove(evicted);
        _requestedDocIdAt.remove(evicted);
        _pruneNotifierIfUnused(_docThumbByIdNotifiers, evicted);
      }
      _requestedDocIds.remove(docId);
      _requestedDocIdAt.remove(docId);
      _docIdThumbs[docId] = event.bytes;
      _docThumbByIdNotifiers[docId]?.value++;
    } else if (event.key.startsWith('peer_photo:')) {
      final rawKey = event.key.substring(11);
      final sep = rawKey.indexOf(':');
      final key = sep > 0
          ? '${parseUint64Id(rawKey.substring(0, sep))}:${parseUint64Id(rawKey.substring(sep + 1))}'
          : rawKey;
      _peerPhotoBytes.remove(key);
      while (_peerPhotoBytes.length >= 20) {
        final evicted = _peerPhotoBytes.keys.first;
        _peerPhotoBytes.remove(evicted);
        _pruneNotifierIfUnused(_peerPhotoNotifiers, evicted);
      }
      _peerPhotoBytes[key] = event.bytes;
      _peerPhotoNotifiers[key]?.value++;
    } else if (event.key.startsWith('cemoji_frame:')) {
      final rest = event.key.substring(13);
      final colonIdx = rest.indexOf(':');
      final docIdStr = colonIdx >= 0 ? rest.substring(0, colonIdx) : rest;
      final coloredFlag = colonIdx >= 0 ? rest.substring(colonIdx + 1) : '';
      final docId = parseUint64Id(docIdStr);
      if (docId == 0 || event.bytes.lengthInBytes <= 8) {
        return;
      }
      final notifier = _customEmojiImageNotifiers[docId];
      if (notifier == null || !notifier.hasListeners) {
        return;
      }
      if (colonIdx >= 0) {
        _customEmojiColored[docId] =
            coloredFlag == '1' || coloredFlag == 'true' || coloredFlag == 'colored';
      }
      final bd = ByteData.sublistView(event.bytes, 0, 8);
      final w = bd.getUint32(0, Endian.host);
      final h = bd.getUint32(4, Endian.host);
      if (w == 0 ||
          h == 0 ||
          w > 512 ||
          h > 512 ||
          event.bytes.lengthInBytes < 8 + (w * h * 4)) {
        return;
      }
      final rgba = Uint8List.sublistView(event.bytes, 8, 8 + (w * h * 4));
      if (_decodingCustomEmojiFrames.contains(docId) ||
          _inFlightDecodes >= ChatStore._maxInFlightDecodes) {
        _pendingRgbaDecodes['ce:$docId'] = _PendingRgbaDecode(
          isCustomEmoji: true,
          docId: docId,
          streamKey: '',
          isPushStream: false,
          rgba: rgba,
          width: w,
          height: h,
        );
        return;
      }
      _decodeCustomEmojiRgba(docId, rgba, w, h);
    } else if (event.key.startsWith('story:')) {
      final key = event.key.substring(6);
      _storyMediaBytes.remove(key);
      while (_storyMediaBytes.length >= 8) {
        final evicted = _storyMediaBytes.keys.first;
        _storyMediaBytes.remove(evicted);
        _requestedStoryMedia.remove(evicted);
        _pruneNotifierIfUnused(_storyMediaNotifiers, evicted);
      }
      _storyMediaBytes[key] = event.bytes;
      _storyMediaNotifiers[key]?.value++;
    } else if (event.key.startsWith('frame:')) {
      final key = event.key.substring(6);
      final isPushStream = key == 'vview' ||
          key.startsWith('vnote:') ||
          key == 'call:in' ||
          key == 'call:out' ||
          key.startsWith('gcall:') ||
          key == 'story' ||
          key.startsWith('story:');
      if ((!isPushStream && (_streamRefCounts[key] ?? 0) <= 0) ||
          event.bytes.lengthInBytes <= 8) {
        return;
      }
      final notifier = _streamImageNotifiers[key];
      if (notifier == null || !notifier.hasListeners) {
        return;
      }
      final bd = ByteData.sublistView(event.bytes, 0, 8);
      final w = bd.getUint32(0, Endian.host);
      final h = bd.getUint32(4, Endian.host);
      if (w == 0 ||
          h == 0 ||
          w > 2048 ||
          h > 2048 ||
          event.bytes.lengthInBytes < 8 + (w * h * 4)) {
        return;
      }
      final rgba = Uint8List.sublistView(event.bytes, 8, 8 + (w * h * 4));
      if (_decodingStreamFrames.contains(key) ||
          _inFlightDecodes >= ChatStore._maxInFlightDecodes) {
        _pendingRgbaDecodes['st:$key'] = _PendingRgbaDecode(
          isCustomEmoji: false,
          docId: 0,
          streamKey: key,
          isPushStream: isPushStream,
          rgba: rgba,
          width: w,
          height: h,
        );
        return;
      }
      _decodeStreamRgba(key, isPushStream, rgba, w, h);
    }
  }

  void _trimCustomEmojiCache(int maxEntries) {
    final cap = maxEntries < 0 ? 0 : maxEntries;
    while (_customEmojiFrames.length > cap) {
      int? evictCandidate;
      for (final k in _customEmojiFrames.keys) {
        if ((_customEmojiRefCounts[k] ?? 0) <= 0) {
          evictCandidate = k;
          break;
        }
      }
      if (evictCandidate == null) {
        break;
      }
      final evictedId = evictCandidate;
      final evictedImg = _customEmojiFrames.remove(evictedId);
      _requestedCustomEmojiAt.remove(evictedId);
      _customEmojiColored.remove(evictedId);
      _customEmojiRetryTimers.remove(evictedId)?.cancel();
      _customEmojiRetryCounts.remove(evictedId);
      _customEmojiImageNotifiers[evictedId]?.value++;
      _pruneNotifierIfUnused(_customEmojiImageNotifiers, evictedId);
      _deferImageDispose(evictedImg);
    }
  }
}
