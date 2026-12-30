part of '../chat_store.dart';

final Expando<double> _latestSongVolumeByStore =
    Expando<double>('latestSongVolume');

extension ChatStoreEventsMedia on ChatStore {
  double? get latestSongVolume => _latestSongVolumeByStore[this];

  bool _handleMediaEvent(BridgeJsonEvent event) {
    switch (event.kind) {
      case 'voice_playback':
        _voicePlayback = VoicePlaybackState.fromJson(event.payload);
        voicePlaybackNotifier.value = _voicePlayback;
        break;
      case 'file_picked':
      case 'files_dropped':
        // Non-composer modal pickers (e.g. profile photo) reserve requestId >= 900000.
        if (event.kind == 'file_picked') {
          final reqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
          if (reqId >= 900000) {
            break;
          }
        }
        final rawPaths = event.payload['paths'] as List<dynamic>? ?? const [];
        final paths = rawPaths.whereType<String>().toList(growable: false);
        if (paths.isNotEmpty) {
          addPendingAttachments(paths);
        }
        break;
      case 'drag_hover':
        final active = event.payload['active'] as bool? ?? false;
        if (_dragHoverActive != active) {
          _dragHoverActive = active;
          _notifyShell();
        }
        break;
      case 'clipboard_image':
        final rawPath = event.payload['path'];
        final path = rawPath is String ? rawPath : '';
        if (path.isNotEmpty) {
          _trackClipTempPath(path);
          addPendingAttachments(<String>[path]);
        } else {
          showToast('No image found in clipboard');
        }
        break;
      case 'media_saved':
        final savedPath = event.payload['path'] as String? ?? '';
        if (savedPath.isNotEmpty) {
          showToast('Saved to Downloads');
        }
        break;
      case 'sticker_sets':
        final parsedSets = StickerSetsState.fromJson(event.payload);
        _stickerSets = parsedSets.sets;
        if (event.payload.containsKey('favedStickers')) {
          _favedStickers = parsedSets.favedStickers;
        }
        if (event.payload.containsKey('recentStickers')) {
          _recentStickers = parsedSets.recentStickers;
        }
        _notifyComposer();
        break;
      case 'saved_gifs':
        final rawGifs = event.payload['gifs'] as List<dynamic>? ?? const [];
        _savedGifs = rawGifs
            .whereType<Map<String, dynamic>>()
            .map(SavedGifItem.fromJson)
            .toList(growable: false);
        _notifyComposer();
        break;
      case 'custom_emoji_sets':
        final rawSets = event.payload['sets'] as List<dynamic>? ?? const [];
        _customEmojiSets = rawSets
            .whereType<Map<String, dynamic>>()
            .map(CustomEmojiSetItem.fromJson)
            .toList(growable: false);
        _notifyComposer();
        break;
      case 'emoji_statuses':
        _emojiStatuses = EmojiStatusesData.fromJson(event.payload);
        _emojiStatusesLoading = false;
        _selfEmojiStatusUntil = _emojiStatuses.selfStatusUntil;
        _confirmedSelfEmojiStatusUntil = _emojiStatuses.selfStatusUntil;
        _notifyPeerInfo();
        break;
      case 'emoji_status_search_results':
        final q = (event.payload['query'] as String? ?? '').trim();
        final emo = (event.payload['emoticon'] as String? ?? '').trim();
        final rawEmos = event.payload['emoticons'];
        final emos = rawEmos is List
            ? rawEmos
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList(growable: false)
            : const <String>[];
        final hasActiveFilter = _emojiStatusSearchQuery.isNotEmpty ||
            _emojiStatusSearchEmoticon.isNotEmpty ||
            _emojiStatusSearchEmoticons.isNotEmpty;
        final emoMatches = emo == _emojiStatusSearchEmoticon ||
            (_emojiStatusSearchEmoticon.isEmpty &&
                _emojiStatusSearchEmoticons.isNotEmpty &&
                (emo == _emojiStatusSearchEmoticons.join(',') ||
                    emo == _emojiStatusSearchEmoticons.first));
        final matchesActive = q == _emojiStatusSearchQuery &&
            emoMatches &&
            (emos.isEmpty
                ? (_emojiStatusSearchEmoticons.isEmpty ||
                    !event.payload.containsKey('emoticons'))
                : listEquals(emos, _emojiStatusSearchEmoticons));
        if (!hasActiveFilter) {
          _emojiStatusSearchLoading = false;
          _emojiStatusSearchResults = const <EmojiStatusEntryItem>[];
          _emitListeners();
        } else if (matchesActive) {
          _emojiStatusSearchLoading = false;
          final rawCandidate = event.payload['results'] ??
              event.payload['items'] ??
              event.payload['statuses'];
          final raw = rawCandidate is List ? rawCandidate : const <dynamic>[];
          _emojiStatusSearchResults = raw
              .whereType<Map<String, dynamic>>()
              .map(EmojiStatusEntryItem.fromJson)
              .toList(growable: false);
          _emitListeners();
        }
        break;
      case 'emoji_status_result':
        final err = (event.payload['error']?.toString() ?? '').trim();
        final ok = event.payload['ok'] is bool
            ? event.payload['ok'] as bool
            : err.isEmpty;
        if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        final resultPeerId = parseUint64Id(event.payload['peerId']);
        final isSelf = resultPeerId == 0 ||
            (_session.selfId != 0 && resultPeerId == _session.selfId);
        if (isSelf) {
          if (ok) {
            if (event.payload.containsKey('until')) {
              _selfEmojiStatusUntil = ChatStore._parseInt(event.payload['until']);
            }
            _confirmedSelfEmojiStatusUntil = _selfEmojiStatusUntil;
            if (event.payload.containsKey('collectibleId')) {
              _selfEmojiStatusCollectibleId =
                  parseUint64Id(event.payload['collectibleId']);
            }
          } else {
            _selfEmojiStatusUntil = _confirmedSelfEmojiStatusUntil;
          }
        }
        emojiStatusActionNotifier.value = Map<String, dynamic>.unmodifiable(
          <String, dynamic>{
            ...event.payload,
            'ok': ok,
            'seq': ++_emojiStatusActionSeq,
          },
        );
        _emitListeners();
        break;
      case 'gif_trending_emojis':
        final raw = event.payload['emojis'];
        final parsed = raw is List
            ? raw
                .map((e) => e.toString())
                .where((e) => e.isNotEmpty)
                .toList(growable: false)
            : const <String>[];
        if (parsed.isNotEmpty) {
          _gifTrendingEmojis = parsed;
          _notifyComposer();
        }
        break;
      case 'gif_search_results':
        final rawQ = event.payload['query'];
        final q = rawQ is String ? rawQ : '';
        if (q == _gifSearchQuery || q.isEmpty) {
          _gifSearchLoading = false;
          final wasAppending = _gifSearchAppending;
          _gifSearchAppending = false;
          final qid = event.payload['queryId']?.toString() ?? '';
          final nextOff = event.payload['nextOffset']?.toString() ?? '';
          final raw = event.payload['results'];
          final parsed = raw is List
              ? raw
                  .whereType<Map<String, dynamic>>()
                  .map(InlineGifResultItem.fromJson)
                  .where((g) => g.docId != 0)
                  .toList(growable: false)
              : const <InlineGifResultItem>[];
          if (wasAppending &&
              parsed.isNotEmpty &&
              _gifSearchResults.isNotEmpty) {
            final seen = _gifSearchResults.map((e) => e.id).toSet();
            _gifSearchResults = <InlineGifResultItem>[
              ..._gifSearchResults,
              ...parsed.where((e) => !seen.contains(e.id)),
            ];
          } else {
            _gifSearchResults = parsed;
          }
          _gifSearchQueryId = qid;
          _gifSearchNextOffset = nextOff;
          _notifyComposer();
        }
        break;
      case 'voice_record_level':
        final st = VoiceRecordState.fromJson(event.payload);
        _voiceRecord = st;
        voiceRecordNotifier.value = st;
        if (st.error.isNotEmpty) {
          showToast(st.error);
        }
        break;
      case 'sticker_manager':
        _stickerManager = StickerManagerState.fromJson(event.payload);
        _emitListeners();
        break;
      case 'sticker_set_result':
        if (!(event.payload['ok'] as bool? ?? false)) {
          final err =
              event.payload['error'] as String? ?? 'Sticker pack action failed';
          showToast(err);
        }
        break;
      case 'downloads_state':
        final raw = event.payload['items'] as List<dynamic>? ?? const [];
        _downloads = raw
            .whereType<Map<String, dynamic>>()
            .map(DownloadEntryItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'mic_test_level':
        micTestLevel.value =
            ((event.payload['level'] as num?)?.toDouble() ?? 0.0)
                .clamp(0.0, 1.0);
        break;
      case 'save_gif_result':
        final ok = event.payload['ok'] as bool? ?? true;
        final docId = parseUint64Id(event.payload['docId']);
        final saved = event.payload['saved'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        if (!ok) {
          if (err.isNotEmpty) {
            showToast(err);
          }
        } else {
          if (!saved && docId != 0) {
            _savedGifs = _savedGifs
                .where((g) => g.docId != docId)
                .toList(growable: false);
          } else if (saved) {
            bridge.loadStickers();
          }
          showToast(saved ? 'GIF saved' : 'GIF removed');
          _notifyComposer();
        }
        break;
      case 'media_stream_error':
        final streamKey = event.payload['streamKey'] as String? ?? '';
        if (streamKey.isNotEmpty) {
          _pendingRgbaDecodes.remove('st:$streamKey');
          _decodingStreamFrames.remove(streamKey);
          final stale = _streamFrames.remove(streamKey);
          if (stale != null) {
            _deferImageDispose(stale);
          }
          // Reset ref count so a subsequent acquireMediaStream() retries cleanly.
          _streamRefCounts.remove(streamKey);
          _streamImageNotifiers[streamKey]?.value++;
        }
        break;
      case 'video_viewer_state':
        _videoViewerState = VideoViewerState.fromJson(event.payload);
        if (!_videoViewerState.active || _videoViewerState.stopped) {
          _clearStreamFrame('vview');
        }
        videoViewerStateNotifier.value = _videoViewerState;
        _emitListeners();
        break;
      case 'player_state':
      case 'voice_state':
        if (event.kind == 'player_state') {
          final rawSongVol = event.payload['songVolume'];
          if (rawSongVol is num && rawSongVol.isFinite) {
            _latestSongVolumeByStore[this] = rawSongVol.toDouble().clamp(0.0, 1.0);
          }
        }
        final payload = event.kind == 'voice_state' &&
                !event.payload.containsKey('isVoice')
            ? <String, dynamic>{...event.payload, 'isVoice': true}
            : event.payload;
        _audioPlayerState = AudioPlayerState.fromJson(payload);
        final activeVnoteKey = (_audioPlayerState.active &&
                !_audioPlayerState.stopped &&
                _audioPlayerState.type == 'video_note')
            ? 'vnote:${_audioPlayerState.peerId}:${_audioPlayerState.msgId}'
            : null;
        final staleVnoteKeys = <String>{
          ..._streamFrames.keys.where(
            (k) => k.startsWith('vnote:') && k != activeVnoteKey,
          ),
          ..._decodingStreamFrames.where(
            (k) => k.startsWith('vnote:') && k != activeVnoteKey,
          ),
          ..._pendingRgbaDecodes.keys
              .where((k) => k.startsWith('st:vnote:'))
              .map((k) => k.substring(3))
              .where((k) => k != activeVnoteKey),
        };
        for (final k in staleVnoteKeys) {
          _clearStreamFrame(k);
        }
        audioPlayerStateNotifier.value = _audioPlayerState;
        _emitListeners();
        break;
      case 'transcribe_update':
        final peerId = parseUint64Id(event.payload['peerId']);
        final msgId = parseUint64Id(event.payload['msgId']);
        final text = event.payload['text'] as String? ?? '';
        final pending = event.payload['pending'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        if (err.isNotEmpty) {
          showToast(err);
        }
        if (peerId != 0 && msgId != 0) {
          var updated = false;
          _messages = _messages.map((m) {
            if (m.peerId == peerId && m.msgId == msgId) {
              updated = true;
              return m.copyWith(
                transcribedText:
                    text.isNotEmpty || !pending ? text : m.transcribedText,
                transcribePending: err.isNotEmpty ? false : pending,
              );
            }
            return m;
          }).toList(growable: false);
          if (updated) {
            _notifyMessages();
          }
        }
        break;
      case 'save_path_picked':
        savePathPickedNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        _emitListeners();
        break;
      case 'text_file_loaded':
        textFileLoadedNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        _emitListeners();
        break;
      case 'text_file_saved':
        textFileSavedNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        _emitListeners();
        break;
      case 'media_saved_result':
        mediaSavedNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        if (event.payload['ok'] as bool? ?? false) {
          showToast('Saved to disk');
        } else {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        _emitListeners();
        break;
      case 'message_reactions_list':
        final rawParsed = MessageReactionsListState.fromJson(event.payload);
        final preserveFilter = rawParsed.reactionEmoji.isEmpty &&
            rawParsed.reactionDocId == 0 &&
            _reactionsList.peerId == rawParsed.peerId &&
            _reactionsList.msgId == rawParsed.msgId &&
            (_reactionsList.reactionEmoji.isNotEmpty ||
                _reactionsList.reactionDocId != 0);
        final parsed = preserveFilter
            ? rawParsed.copyWith(
                reactionEmoji: _reactionsList.reactionEmoji,
                reactionDocId: _reactionsList.reactionDocId,
              )
            : rawParsed;
        final shouldAppend = (_reactionsListAppend ||
                (event.payload['append'] as bool? ?? false)) &&
            _reactionsList.peerId == parsed.peerId &&
            _reactionsList.msgId == parsed.msgId &&
            _reactionsList.reactionEmoji == parsed.reactionEmoji &&
            _reactionsList.reactionDocId == parsed.reactionDocId;
        _reactionsListLoading = false;
        _reactionsListAppend = false;
        if (shouldAppend && _reactionsList.items.isNotEmpty) {
          final seen = _reactionsList.items
              .map((i) => (i.peerId, i.reactionEmoji, i.reactionDocId))
              .toSet();
          _reactionsList = parsed.copyWith(
            items: <MessagePeerReactionItem>[
              ..._reactionsList.items,
              ...parsed.items.where(
                (i) => !seen.contains(
                  (i.peerId, i.reactionEmoji, i.reactionDocId),
                ),
              ),
            ],
          );
        } else {
          _reactionsList = parsed;
        }
        if (parsed.error.isNotEmpty) {
          showToast(parsed.error);
        }
        _notifyMessages();
        break;
      case 'sticker_set_preview':
        final parsed = StickerSetPreviewState.fromJson(event.payload);
        _stickerSetPreviewLoading = false;
        _stickerSetPreview = parsed;
        if (parsed.error.isNotEmpty) {
          showToast(parsed.error);
        }
        _notifyComposer();
        break;
      case 'sticker_set_install_result':
        final setId =
            parseUint64Id(event.payload['setId'] ?? event.payload['id']);
        final installed = (event.payload['installed'] as bool?) ??
            (event.payload['isInstalled'] as bool?) ??
            (event.payload['ok'] as bool? ?? false);
        final ok = event.payload['ok'] as bool? ?? true;
        final err = event.payload['error'] as String? ?? '';
        if (!ok || err.isNotEmpty) {
          if (err.isNotEmpty) {
            showToast(err);
          }
        } else if (setId != 0) {
          if (_stickerSetPreview != null &&
              _stickerSetPreview!.setId == setId) {
            _stickerSetPreview =
                _stickerSetPreview!.copyWith(isInstalled: installed);
          }
          if (_stickerSearchResults.isNotEmpty) {
            _stickerSearchResults = _stickerSearchResults
                .map((s) =>
                    s.setId == setId ? s.copyWith(isInstalled: installed) : s)
                .toList(growable: false);
          }
          showToast(installed ? 'Sticker pack added' : 'Sticker pack removed');
          _notifyComposer();
        }
        break;
      case 'sticker_sets_search_result':
        final q = event.payload['query'] as String? ?? '';
        if (q == _stickerSearchQuery || q.isEmpty) {
          _stickerSearchLoading = false;
          final raw = event.payload['sets'] as List<dynamic>? ??
              event.payload['results'] as List<dynamic>? ??
              const [];
          _stickerSearchResults = raw
              .whereType<Map<String, dynamic>>()
              .map(StickerSetSearchResultItem.fromJson)
              .where((s) => s.setId != 0)
              .toList(growable: false);
          _notifyComposer();
        }
        break;
      case 'available_effects':
        final raw = event.payload['effects'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _availableEffects = raw
            .whereType<Map<String, dynamic>>()
            .map(MessageEffectItem.fromJson)
            .where((e) => e.effectId != 0)
            .toList(growable: false);
        _notifyComposer();
        break;
      case 'saved_reaction_tags':
        final sublistPeerId = parseUint64Id(event.payload['sublistPeerId']);
        final raw = event.payload['tags'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final parsed = raw
            .whereType<Map<String, dynamic>>()
            .map(SavedReactionTagItem.fromJson)
            .toList(growable: false);
        _savedReactionTags = parsed;
        _savedReactionTagsBySublist[sublistPeerId] = parsed;
        _notifyMessages();
        break;
      case 'saved_tag_search_result':
        final parsed = SavedTagSearchResult.fromJson(event.payload);
        final shouldAppend = (_savedTagSearchAppend ||
                (event.payload['append'] as bool? ?? false)) &&
            _savedTagQuerySublistPeerId == parsed.sublistPeerId &&
            _savedTagQueryEmoji == parsed.reactionEmoji &&
            _savedTagQueryDocId == parsed.reactionDocId;
        _savedTagSearchLoading = false;
        _savedTagSearchAppend = false;
        _savedTagHasMore = parsed.hasMore;
        _savedTagNextOffsetId = parsed.nextOffsetId;
        if (shouldAppend && _savedTagSearchMessages.isNotEmpty) {
          final seen = _savedTagSearchMessages.map((m) => m.msgId).toSet();
          _savedTagSearchMessages = <ChatMessage>[
            ..._savedTagSearchMessages,
            ...parsed.messages.where((m) => !seen.contains(m.msgId)),
          ];
        } else {
          _savedTagSearchMessages = parsed.messages;
        }
        if (parsed.error.isNotEmpty) {
          showToast(parsed.error);
        }
        _notifyMessages();
        break;
      case 'save_media_batch_result':
        final res = SaveMediaBatchResult.fromJson(event.payload);
        _lastBatchSaveResult = res;
        if (res.error.isNotEmpty) {
          showToast(res.error);
        } else if (res.ok) {
          showToast(
            'Saved ${res.savedCount} ${res.savedCount == 1 ? 'item' : 'items'}',
          );
        } else {
          showToast(
            'Saved ${res.savedCount} of ${res.totalCount} '
            '${res.totalCount == 1 ? 'item' : 'items'}',
          );
        }
        _emitListeners();
        break;
      case 'download_progress':
        _handleDownloadProgress(event.payload);
        break;
      default:
        return false;
    }
    return true;
  }

  void _scheduleStartupSnapshotSave() {
    if (!_session.authorized || !_hasLiveDialogs ||
        _activeFolderKind != 0 || _activeFilterId != 0) {
      return;
    }
    StartupSnapshot.scheduleSave(
      session: _session,
      folders: _folders,
      dialogs: _dialogs,
    );
  }

  VoicePlaybackState? get voicePlayback => _voicePlayback;

  List<ChatMessage> sharedMediaFor(int peerId, String kind) =>
      _sharedMedia['$peerId:$kind'] ?? const <ChatMessage>[];

  List<ChatMessage> topicSharedMediaFor(
    int peerId,
    int topicRootId,
    String kind,
  ) =>
      _topicSharedMedia['$peerId:$topicRootId:$kind'] ?? const <ChatMessage>[];

  int topicSharedMediaCountFor(int peerId, int topicRootId, String kind) =>
      _topicSharedMediaCounts['$peerId:$topicRootId:$kind'] ?? -1;

  List<String> get pendingAttachments =>
      List<String>.unmodifiable(_pendingAttachments);

  bool get dragHoverActive => _dragHoverActive;

  void updateEmojiStatus({
    required String documentId,
    int until = 0,
    String? collectibleId,
    int? peerId,
  }) {
    final trimmedCol = collectibleId?.trim() ?? '';
    final arg1 = (trimmedCol.isNotEmpty && trimmedCol != '0')
        ? 'collectible:$trimmedCol'
        : (documentId.trim().isEmpty ? '0' : documentId.trim());
    final isSelf = peerId == null ||
        peerId == 0 ||
        (_session.selfId != 0 && peerId == _session.selfId);
    if (isSelf) {
      _selfEmojiStatusUntil = until;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'update_emoji_status',
      'arg1': arg1,
      'arg2': '$until',
      if (peerId != null && peerId != 0) 'peerId': formatUint64Id(peerId),
    });
  }

  void loadEmojiStatuses({bool force = false}) {
    if (!force && _emojiStatusesLoading) {
      return;
    }
    _emojiStatusesLoading = true;
    _notifyListenersSafe();
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'load_emoji_statuses',
      if (force) 'force': true,
    });
    if (customEmojiSets.isEmpty) {
      loadStickers();
    }
  }

  void searchEmojiStatuses({
    String query = '',
    String emoticon = '',
    List<String> emoticons = const <String>[],
  }) {
    final q = query.trim();
    final emo = emoticon.trim();
    final emos = emoticons
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    _emojiStatusSearchQuery = q;
    _emojiStatusSearchEmoticon = emo;
    _emojiStatusSearchEmoticons = emos;
    if (q.isEmpty && emo.isEmpty && emos.isEmpty) {
      _emojiStatusSearchLoading = false;
      _emojiStatusSearchResults = const <EmojiStatusEntryItem>[];
      _notifyListenersSafe();
      return;
    }
    _emojiStatusSearchLoading = true;
    _notifyListenersSafe();
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'search_emoji_statuses',
      'query': q,
      'emoticon': emo,
      if (emos.isNotEmpty) 'emoticons': emos,
    });
  }

  void toggleCustomEmojiSet(
    int setId, {
    required bool install,
    int accessHash = 0,
  }) {
    if (setId == 0) {
      return;
    }
    var resolvedHash = accessHash;
    if (resolvedHash == 0) {
      for (final s in _customEmojiSets) {
        if (s.id == setId && s.accessHash != 0) {
          resolvedHash = s.accessHash;
          break;
        }
      }
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'toggle_custom_emoji_set',
      'setId': formatUint64Id(setId),
      'install': install,
      if (resolvedHash != 0) 'accessHash': formatUint64Id(resolvedHash),
    });
  }

  List<StickerSetItem> get stickerSets => _stickerSets;

  List<StickerEntry> get favedStickers => _favedStickers;

  List<StickerEntry> get recentStickers => _recentStickers;

  List<SavedGifItem> get savedGifs => _savedGifs;

  List<CustomEmojiSetItem> get customEmojiSets => _customEmojiSets;

  EmojiStatusesData get emojiStatuses => _emojiStatuses;

  bool get emojiStatusesLoading => _emojiStatusesLoading;

  String get emojiStatusSearchQuery => _emojiStatusSearchQuery;

  String get emojiStatusSearchEmoticon => _emojiStatusSearchEmoticon;

  List<String> get emojiStatusSearchEmoticons => _emojiStatusSearchEmoticons;

  List<EmojiStatusEntryItem> get emojiStatusSearchResults =>
      _emojiStatusSearchResults;

  bool get emojiStatusSearchLoading => _emojiStatusSearchLoading;

  int get selfEmojiStatusCollectibleId => _selfEmojiStatusCollectibleId;

  int get selfEmojiStatusUntil => _selfEmojiStatusUntil;

  String get gifSearchQuery => _gifSearchQuery;

  String get gifSearchQueryId => _gifSearchQueryId;

  String get gifSearchNextOffset => _gifSearchNextOffset;

  bool get gifSearchLoading => _gifSearchLoading;

  List<InlineGifResultItem> get gifSearchResults => _gifSearchResults;

  VoiceRecordState get voiceRecord => _voiceRecord;

  StickerManagerState get stickerManager => _stickerManager;

  MediaDevicesState get mediaDevices => _mediaDevices;

  AvailableReactionsState availableReactionsFor(int peerId) =>
      _availableReactionsByPeer[peerId] ??
      const AvailableReactionsState.empty();

  AvailableReactionsState get activeAvailableReactions =>
      availableReactionsFor(_activePeerId);

  VideoViewerState get videoViewerState => _videoViewerState;

  AudioPlayerState get audioPlayerState => _audioPlayerState;

  int effectiveInboxReadTillId(int peerId) {
    if (_activeTopicRootId != 0 && peerId == _activePeerId) {
      final topics = _forumTopics[peerId];
      if (topics != null) {
        for (final t in topics) {
          if (t.rootId == _activeTopicRootId && t.inboxReadTillId > 0) {
            return t.inboxReadTillId;
          }
        }
      }
    }
    if (peerId == _activePeerId) {
      if (_inboxReadTillId > 0) {
        return _inboxReadTillId;
      }
      if (_readInboxMaxId > 0) {
        return _readInboxMaxId;
      }
    }
    return 0;
  }

  StoryVideoState get storyVideoState => _storyVideoState;

  List<StoryItem> get storySavedProfile => _storySavedProfile;

  MessageReactionsListState get reactionsList => _reactionsList;

  bool get reactionsListLoading => _reactionsListLoading;

  StickerSetPreviewState? get stickerSetPreview => _stickerSetPreview;

  bool get stickerSetPreviewLoading => _stickerSetPreviewLoading;

  List<StickerSetSearchResultItem> get stickerSearchResults =>
      _stickerSearchResults;

  String get stickerSearchQuery => _stickerSearchQuery;

  bool get stickerSearchLoading => _stickerSearchLoading;

  List<MessageEffectItem> get availableEffects => _availableEffects;

  List<SavedReactionTagItem> get savedReactionTags => _savedReactionTags;

  List<SavedReactionTagItem> savedReactionTagsFor(int sublistPeerId) =>
      _savedReactionTagsBySublist[sublistPeerId] ??
      const <SavedReactionTagItem>[];

  List<ChatMessage> get savedTagSearchMessages => _savedTagSearchMessages;

  bool get savedTagHasMore => _savedTagHasMore;

  bool get savedTagSearchLoading => _savedTagSearchLoading;

  int get savedTagNextOffsetId => _savedTagNextOffsetId;

  SaveMediaBatchResult? get lastBatchSaveResult => _lastBatchSaveResult;

  List<DownloadEntryItem> get downloads => _downloads;

  List<ChatMessage> get audioPlaylistMessages => _messages
      .where(
        (m) =>
            !m.isService &&
            !m.isDeletedLocally &&
            (m.mediaType == 'audio' || m.mediaType == 'voice'),
      )
      .toList(growable: false);

  int get activeAudioPlaylistIndex {
    final st = _audioPlayerState;
    if (!st.active || st.stopped || st.msgId == 0) {
      return -1;
    }
    return audioPlaylistMessages.indexWhere(
      (m) => m.peerId == st.peerId && m.msgId == st.msgId,
    );
  }

  void _syncSelfEmojiStatusFromPeer(
    PeerInfo info,
    Map<String, dynamic> payload,
  ) {
    if (payload.containsKey('emojiStatusUntil')) {
      _selfEmojiStatusUntil = info.emojiStatusUntil;
      _confirmedSelfEmojiStatusUntil = info.emojiStatusUntil;
    } else if (payload.containsKey('emojiStatusDocId') &&
        info.emojiStatusDocId == 0) {
      _selfEmojiStatusUntil = 0;
      _confirmedSelfEmojiStatusUntil = 0;
    }
    if (payload.containsKey('wornCollectibleFromStatus') ||
        payload.containsKey('wornCollectibleId')) {
      _selfEmojiStatusCollectibleId =
          info.wornCollectibleFromStatus ? info.wornCollectibleId : 0;
    }
  }

  void _scheduleConfigSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), () {
      _config.saveSync();
    });
  }

  void loadDownloads({bool clearFinished = false}) {
    bridge.messageExtraAction(<String, dynamic>{
      'action': clearFinished ? 'downloads_clear' : 'load_downloads',
    });
  }

  void setMicTestEnabled(bool enabled) {
    if (!enabled) {
      micTestLevel.value = 0.0;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'mic_test_toggle',
      'enabled': enabled,
    });
  }

  void loadTopicSharedMedia(
    int peerId,
    int topicRootId,
    String kind, {
    int offsetId = 0,
  }) {
    if (peerId == 0 || topicRootId <= 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'load_shared_media_topic',
      'peerId': ChatStore._u64(peerId),
      'topicRootId': '$topicRootId',
      'kind': kind,
      'offsetId': offsetId,
    });
  }

  void _handleDownloadProgress(Map<String, dynamic> payload) {
    final rawDocId = payload['docId'];
    final rawStr = rawDocId is String
        ? rawDocId.trim()
        : (rawDocId is num ? '${rawDocId.toInt()}' : '');
    final parsed = BigInt.tryParse(rawStr);
    if (parsed == null || parsed == BigInt.zero) {
      return;
    }
    final targetDocId = parsed.toUnsigned(64).toString();
    final rawProgress = (payload['progress'] as num?)?.toDouble() ?? 0.0;
    final progress =
        rawProgress.isFinite ? rawProgress.clamp(0.0, 1.0) : 0.0;
    final loading = payload['loading'] as bool? ?? false;

    List<ChatMessage>? updated;
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      if (m.docId == 0 || formatUint64Id(m.docId) != targetDocId) {
        continue;
      }
      final unchanged = m.isDownloading == loading &&
          (m.downloadProgress == progress ||
              (progress > 0.0 &&
                  progress < 1.0 &&
                  (m.downloadProgress - progress).abs() < 0.005));
      if (unchanged) {
        continue;
      }
      updated ??= List<ChatMessage>.from(_messages);
      updated[i] = _withDownloadState(m, progress, loading);
    }
    if (updated != null) {
      _messages = updated;
      _notifyMessages();
    }
  }

  static ChatMessage _withDownloadState(
    ChatMessage m,
    double downloadProgress,
    bool isDownloading,
  ) {
    return ChatMessage(
      msgId: m.msgId,
      peerId: m.peerId,
      groupedId: m.groupedId,
      fromId: m.fromId,
      viaBotId: m.viaBotId,
      fromName: m.fromName,
      fromColorIndex: m.fromColorIndex,
      fromHasAvatar: m.fromHasAvatar,
      date: m.date,
      editDate: m.editDate,
      isOut: m.isOut,
      isRead: m.isRead,
      isService: m.isService,
      text: m.text,
      entities: m.entities,
      replyToMsgId: m.replyToMsgId,
      replyToAuthor: m.replyToAuthor,
      replyToPreview: m.replyToPreview,
      replyHasPhoto: m.replyHasPhoto,
      reactions: m.reactions,
      mediaType: m.mediaType,
      mediaWidth: m.mediaWidth,
      mediaHeight: m.mediaHeight,
      mediaLabel: m.mediaLabel,
      fileName: m.fileName,
      fileSize: m.fileSize,
      mimeType: m.mimeType,
      durationMs: m.durationMs,
      waveform: m.waveform,
      downloadProgress: downloadProgress,
      isDownloading: isDownloading,
      localFilePath: m.localFilePath,
      webpageUrl: m.webpageUrl,
      webpageTitle: m.webpageTitle,
      webpageSite: m.webpageSite,
      webpageDescription: m.webpageDescription,
      isDeletedLocally: m.isDeletedLocally,
      deletedAt: m.deletedAt,
      editHistoryCount: m.editHistoryCount,
      topicRootId: m.topicRootId,
      topicTitle: m.topicTitle,
      topicColorId: m.topicColorId,
      poll: m.poll,
      inlineButtons: m.inlineButtons,
      fwdFromName: m.fwdFromName,
      fwdFromPeerId: m.fwdFromPeerId,
      fwdFromDate: m.fwdFromDate,
      viewsCount: m.viewsCount,
      forwardsCount: m.forwardsCount,
      postAuthor: m.postAuthor,
      repliesCount: m.repliesCount,
      hasComments: m.hasComments,
      contactName: m.contactName,
      contactPhone: m.contactPhone,
      venueTitle: m.venueTitle,
      venueAddress: m.venueAddress,
      callDuration: m.callDuration,
      callIsVideo: m.callIsVideo,
      callReason: m.callReason,
      diceEmoji: m.diceEmoji,
      diceValue: m.diceValue,
      diceDocId: m.diceDocId,
      diceDocIds: m.diceDocIds,
      gift: m.gift,
      audioTitle: m.audioTitle,
      audioPerformer: m.audioPerformer,
      mediaSpoiler: m.mediaSpoiler,
      replyQuote: m.replyQuote,
      webPageThumbDocId: m.webPageThumbDocId,
      todoList: m.todoList,
      factcheckText: m.factcheckText,
      factcheckCountry: m.factcheckCountry,
      paidMedia: m.paidMedia,
      transcribedText: m.transcribedText,
      transcribePending: m.transcribePending,
      invoiceTitle: m.invoiceTitle,
      invoiceDescription: m.invoiceDescription,
      invoiceCurrency: m.invoiceCurrency,
      invoiceTotalAmount: m.invoiceTotalAmount,
      invoiceIsTest: m.invoiceIsTest,
      invoiceReceiptMsgId: m.invoiceReceiptMsgId,
      invoiceStartParam: m.invoiceStartParam,
      invoiceIsStars: m.invoiceIsStars,
      isGiveaway: m.isGiveaway,
      giveawayQuantity: m.giveawayQuantity,
      giveawayMonths: m.giveawayMonths,
      giveawayStars: m.giveawayStars,
      giveawayUntilDate: m.giveawayUntilDate,
      giveawayWinnersCount: m.giveawayWinnersCount,
      giveawayUnclaimedCount: m.giveawayUnclaimedCount,
      giveawayIsResults: m.giveawayIsResults,
      giveawayPrizeDescription: m.giveawayPrizeDescription,
      giveawayChannelIds: m.giveawayChannelIds,
      giveawayCountries: m.giveawayCountries,
      isGiftOffer: m.isGiftOffer,
      giftOfferStars: m.giftOfferStars,
      giftOfferNanoTon: m.giftOfferNanoTon,
      giftOfferDuration: m.giftOfferDuration,
      giftOfferExpiresAt: m.giftOfferExpiresAt,
      giftOfferAccepted: m.giftOfferAccepted,
      giftOfferDeclined: m.giftOfferDeclined,
      giftOfferCanceled: m.giftOfferCanceled,
      giftOfferSlug: m.giftOfferSlug,
      giftOfferTitle: m.giftOfferTitle,
      giftOfferPrice: m.giftOfferPrice,
      giftOfferIsTon: m.giftOfferIsTon,
      paidReactionsCount: m.paidReactionsCount,
      myPaidReactions: m.myPaidReactions,
      paidReactionsAnonymous: m.paidReactionsAnonymous,
      topPaidReactors: m.topPaidReactors,
      webPageHasIv: m.webPageHasIv,
      effectId: m.effectId,
      dcId: m.dcId,
      contactUserId: m.contactUserId,
      locationLat: m.locationLat,
      locationLon: m.locationLon,
      stickerSetId: m.stickerSetId,
      stickerSetAccessHash: m.stickerSetAccessHash,
      stickerSetShortName: m.stickerSetShortName,
      docId: m.docId,
      ayuFiltered: m.ayuFiltered,
      senderAccentColorIndex: m.senderAccentColorIndex,
      senderBackgroundEmojiId: m.senderBackgroundEmojiId,
      senderAdminTitle: m.senderAdminTitle,
      senderEmojiStatusDocId: m.senderEmojiStatusDocId,
      replyToAccentColorIndex: m.replyToAccentColorIndex,
      replyToBackgroundEmojiId: m.replyToBackgroundEmojiId,
      starsPaid: m.starsPaid,
      replyToEntities: m.replyToEntities,
      giftPatternDocId: m.giftPatternDocId,
      giftUniqueId: m.giftUniqueId,
      giftModelRarityLabel: m.giftModelRarityLabel,
      giftPatternRarityLabel: m.giftPatternRarityLabel,
      giftBackdropRarityLabel: m.giftBackdropRarityLabel,
      giftOwnerPeerId: m.giftOwnerPeerId,
      giftOwnerAddress: m.giftOwnerAddress,
      giftSavedId: m.giftSavedId,
      giftCanSave: m.giftCanSave,
      giftCanConvert: m.giftCanConvert,
      giftCanUpgrade: m.giftCanUpgrade,
      canViewReactions: m.canViewReactions,
      canEdit: m.canEdit,
    );
  }
}
