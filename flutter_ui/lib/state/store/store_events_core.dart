part of '../chat_store.dart';

extension ChatStoreEventsCore on ChatStore {
  void _onJsonEvent(BridgeJsonEvent event) {
    if (_handleCoreEvent(event)) return;
    if (_handlePeerEvent(event)) return;
    if (_handleMediaEvent(event)) return;
    if (_handleEconomyEvent(event)) return;
    if (_handleSocialEvent(event)) return;
    if (_handleSettingsEvent(event)) return;
  }

  bool _handleCoreEvent(BridgeJsonEvent event) {
    switch (event.kind) {
      case 'texture_frame':
        TextureRegistry.instance.onTextureFrame(event.payload);
        return true;
      case 'texture_destroy':
        TextureRegistry.instance.onTextureDestroy(event.payload);
        return true;
      case 'host_info':
        final totalRamMb = event.payload['totalRamMb'] is num
            ? (event.payload['totalRamMb'] as num).toInt()
            : null;
        PerformanceController.instance.configure(
          glRenderer: event.payload['gpuHint'] is String
              ? event.payload['gpuHint'] as String
              : '',
          totalRamMb: totalRamMb,
        );
        return true;
      case 'session_state':
        final next = SessionState.fromJson(event.payload);
        final accountChanged =
            _session.selfId != 0 && next.selfId != 0 && next.selfId != _session.selfId;
        if (!next.authorized || accountChanged) {
          _resetAccountState();
        }
        _session = next;
        if (next.authorized) {
          _scheduleStartupSnapshotSave();
          if (next.selfId != 0) {
            final p = event.payload;
            final existing = _selfProfile ?? _profileCache[next.selfId];
            if (p.containsKey('selfEmojiStatusUntil')) {
              _selfEmojiStatusUntil = ChatStore._parseInt(p['selfEmojiStatusUntil']);
              _confirmedSelfEmojiStatusUntil = _selfEmojiStatusUntil;
            }
            if (p.containsKey('selfEmojiStatusCollectibleId')) {
              _selfEmojiStatusCollectibleId =
                  parseUint64Id(p['selfEmojiStatusCollectibleId']);
            }
            final nextEmojiStatusDocId = p.containsKey('selfEmojiStatusDocId')
                ? parseUint64Id(p['selfEmojiStatusDocId'])
                : (existing?.emojiStatusDocId ?? 0);
            final nextEmojiStatusUntil = p.containsKey('selfEmojiStatusUntil')
                ? _selfEmojiStatusUntil
                : (existing?.emojiStatusUntil ?? 0);
            final hasColKey = p.containsKey('selfEmojiStatusCollectibleId');
            final preserveWornCollectible = existing != null &&
                existing.wornCollectibleId != 0 &&
                (!hasColKey ||
                    (_selfEmojiStatusCollectibleId == 0 &&
                        !existing.wornCollectibleFromStatus) ||
                    (_selfEmojiStatusCollectibleId != 0 &&
                        existing.wornCollectibleId ==
                            _selfEmojiStatusCollectibleId));
            final PeerInfo? wornSource =
                preserveWornCollectible ? existing : null;
            final title = next.selfName.isNotEmpty
                ? next.selfName
                : (existing?.title ?? '');
            final username = next.selfUsername.isNotEmpty
                ? next.selfUsername
                : (existing?.username ?? '');
            final phone = next.selfPhone.isNotEmpty
                ? next.selfPhone
                : (existing?.phone ?? '');
            final about = next.selfBio.isNotEmpty
                ? next.selfBio
                : (existing?.about ?? '');
            final seeded = PeerInfo(
              peerId: next.selfId,
              bareId: existing?.bareId.isNotEmpty == true
                  ? existing!.bareId
                  : formatUint64Id(next.selfId),
              botApiId: existing?.botApiId.isNotEmpty == true
                  ? existing!.botApiId
                  : formatUint64Id(next.selfId),
              title: title,
              username: username,
              subtitle: existing?.subtitle ?? '',
              about: about,
              peerKind: existing?.peerKind ?? 'user',
              isMuted: existing?.isMuted ?? false,
              isVerified: existing?.isVerified ?? false,
              colorIndex: next.selfColorIndex,
              initials: existing?.initials.isNotEmpty == true
                  ? existing!.initials
                  : (title.runes.isNotEmpty
                      ? String.fromCharCode(title.runes.first).toUpperCase()
                      : '?'),
              hasAvatar: existing?.hasAvatar ?? false,
              isOnline: existing?.isOnline ?? true,
              isForum: existing?.isForum ?? false,
              hasMainApp: existing?.hasMainApp ?? false,
              botMenuButtonText: existing?.botMenuButtonText ?? '',
              botMenuButtonUrl: existing?.botMenuButtonUrl ?? '',
              emojiStatusDocId: nextEmojiStatusDocId,
              emojiStatusUntil: nextEmojiStatusUntil,
              canJoin: existing?.canJoin ?? false,
              isArchived: existing?.isArchived ?? false,
              botCommands: existing?.botCommands ?? const <BotCommandItem>[],
              isSelf: true,
              membersCount: existing?.membersCount ?? -1,
              phone: phone,
              isPremium: next.selfIsPremium,
              commonChatsCount: existing?.commonChatsCount ?? 0,
              commonGroupsCount: existing?.commonGroupsCount ?? -1,
              giftsCount: existing?.giftsCount ?? -1,
              sharedMediaCount: existing?.sharedMediaCount ?? -1,
              sharedFilesCount: existing?.sharedFilesCount ?? -1,
              sharedLinksCount: existing?.sharedLinksCount ?? -1,
              sharedMusicCount: existing?.sharedMusicCount ?? -1,
              sharedVoiceCount: existing?.sharedVoiceCount ?? -1,
              sharedGifsCount: existing?.sharedGifsCount ?? -1,
              chatHistoryHidden: existing?.chatHistoryHidden ?? false,
              noforwards: existing?.noforwards ?? false,
              birthday: existing?.birthday ?? '',
              slowmodeSeconds: existing?.slowmodeSeconds ?? 0,
              slowmodeSecondsLeft: existing?.slowmodeSecondsLeft ?? 0,
              muteUntil: existing?.muteUntil ?? 0,
              silentPosts: existing?.silentPosts ?? false,
              soundId: existing?.soundId ?? 0,
              personalChannelId: p.containsKey('selfPersonalChannelId')
                  ? parseUint64Id(p['selfPersonalChannelId'])
                  : (existing?.personalChannelId ?? 0),
              personalChannelTitle: p.containsKey('selfPersonalChannelTitle')
                  ? (p['selfPersonalChannelTitle'] is String ? p['selfPersonalChannelTitle'] as String : '')
                  : (existing?.personalChannelTitle ?? ''),
              birthdayDay: p.containsKey('selfBirthdayDay')
                  ? (p['selfBirthdayDay'] as num?)?.toInt() ?? 0
                  : (existing?.birthdayDay ?? 0),
              birthdayMonth: p.containsKey('selfBirthdayMonth')
                  ? (p['selfBirthdayMonth'] as num?)?.toInt() ?? 0
                  : (existing?.birthdayMonth ?? 0),
              birthdayYear: p.containsKey('selfBirthdayYear')
                  ? (p['selfBirthdayYear'] as num?)?.toInt() ?? 0
                  : (existing?.birthdayYear ?? 0),
              accentColorIndex: p.containsKey('selfAccentColorIndex')
                  ? (p['selfAccentColorIndex'] as num?)?.toInt() ??
                      next.selfColorIndex
                  : (existing?.accentColorIndex ?? next.selfColorIndex),
              profileColorIndex: p.containsKey('selfProfileColorIndex')
                  ? (p['selfProfileColorIndex'] as num?)?.toInt() ?? -1
                  : (existing?.profileColorIndex ?? -1),
              backgroundEmojiId: p.containsKey('selfBackgroundEmojiId')
                  ? parseUint64Id(p['selfBackgroundEmojiId'])
                  : (existing?.backgroundEmojiId ?? 0),
              profileBackgroundEmojiId:
                  p.containsKey('selfProfileBackgroundEmojiId')
                      ? parseUint64Id(p['selfProfileBackgroundEmojiId'])
                      : (existing?.profileBackgroundEmojiId ?? 0),
              wornCollectibleId:
                  wornSource?.wornCollectibleId ?? _selfEmojiStatusCollectibleId,
              wornCollectibleSlug: wornSource?.wornCollectibleSlug ?? '',
              wornCollectibleTitle: wornSource?.wornCollectibleTitle ?? '',
              wornCollectibleDocId: wornSource?.wornCollectibleDocId ??
                  (_selfEmojiStatusCollectibleId != 0
                      ? nextEmojiStatusDocId
                      : 0),
              wornCollectiblePatternDocId:
                  wornSource?.wornCollectiblePatternDocId ?? 0,
              wornCollectibleCenterColor:
                  wornSource?.wornCollectibleCenterColor ?? 0,
              wornCollectibleEdgeColor:
                  wornSource?.wornCollectibleEdgeColor ?? 0,
              wornCollectiblePatternColor:
                  wornSource?.wornCollectiblePatternColor ?? 0,
              wornCollectibleTextColor:
                  wornSource?.wornCollectibleTextColor ?? 0,
              wornCollectibleFromStatus:
                  wornSource?.wornCollectibleFromStatus ??
                      (_selfEmojiStatusCollectibleId != 0),
              savedMusic:
                  existing?.savedMusic ?? const <SavedMusicTrack>[],
            );
            _selfProfile = seeded;
            _profileCache[next.selfId] = seeded;
            if (_activePeerId == next.selfId) {
              _peerInfo = seeded;
            }
          }
          _addingAccount = false;
          _nativeAuth = const NativeAuthState(step: 'authorized');
          bridge.loadPasscodeState();
          bridge.setDownloadBoost(_config.downloadBoostLevel);
          final selfBare = ExteraBadgesService.peerIdToBareId(next.selfId);
          if (selfBare > 0) {
            unawaited(exteraBadges.fetchProfileDetail(selfBare));
          }
        }
        _notifyShell();
        break;
      case 'core_settings':
        _coreSettings = CoreSettingsState.fromJson(event.payload);
        _notifyShell();
        break;
      case 'folders':
      case 'folders_list':
        _activeFolderKind = ChatStore._parseInt(event.payload['activeKind']);
        _activeFilterId = ChatStore._parseInt(event.payload['activeFilterId']);
        _hasArchive = event.payload['hasArchive'] == true;
        _archiveUnreadCount = ChatStore._parseInt(event.payload['archiveUnreadCount']);
        _archiveUnmutedCount = ChatStore._parseInt(event.payload['archiveUnmutedCount']);
        final raw = event.payload['folders'];
        _folders = raw is List
            ? raw
                .whereType<Map<String, dynamic>>()
                .map(FolderItem.fromJson)
                .toList(growable: false)
            : const <FolderItem>[];
        _scheduleStartupSnapshotSave();
        _notifyDialogs();
        break;
      case 'dialogs_snapshot':
        final raw = event.payload['dialogs'];
        _dialogs = raw is List
            ? raw
                .whereType<Map<String, dynamic>>()
                .map(DialogItem.fromJson)
                .toList(growable: false)
            : const <DialogItem>[];
        _hasLiveDialogs = true;
        _scheduleStartupSnapshotSave();
        _notifyDialogs();
        break;
      case 'chat_activated':
        final nextPeerId =
            parseUint64Id(event.payload['peerId']);
        final nextTopicId =
            parseUint64Id(event.payload['topicRootId']);
        if (nextPeerId != 0) {
          if (nextPeerId == _activePeerId &&
              nextTopicId == _activeTopicRootId &&
              _messages.isNotEmpty) {
            break;
          }
          _mruPeers.remove(nextPeerId);
          _mruPeers.insert(0, nextPeerId);
          if (_mruPeers.length > 32) {
            _mruPeers.removeLast();
          }
          _activePeerId = nextPeerId;
          _activeTopicRootId = nextTopicId;
          _optimisticStateFor(this).clear();
          _activeTopicTitle = '';
          _activeTopicColorId = 0;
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
          _draftPendingForActiveThread = true;
          clearPendingAttachments();
          _lastTypingSent = null;
          _peerInfo = null;
          _inChatSearchOpen = false;
          _inChatSearchQuery = '';
          _chatSearchResults = const <ChatMessage>[];
          _notify();
        }
        break;
      case 'history':
      case 'history_slice':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        final sublistPeerId =
            parseUint64Id(event.payload['savedSublistPeerId']);
        if (peerId != _activePeerId) {
          return true;
        }
        if (sublistPeerId != 0) {
          if (sublistPeerId != _activeSavedSublistPeerId) {
            return true;
          }
        } else if (_activeSavedSublistPeerId != 0) {
          _activeSavedSublistPeerId = 0;
        }
        _activeTopicRootId =
            parseUint64Id(event.payload['topicRootId']);
        _activeTopicTitle = event.payload['topicTitle'] is String
            ? event.payload['topicTitle'] as String
            : '';
        _activeTopicColorId = ChatStore._parseInt(event.payload['topicColorId']);
        _activeDraftText = event.payload['draftText'] is String
            ? event.payload['draftText'] as String
            : '';
        _activeDraftReplyId =
            parseUint64Id(event.payload['draftReplyId']);
        _draftPendingForActiveThread = false;
        _draftSyncSeq++;
        final rawReadInboxMax = parseUint64Id(event.payload['readInboxMaxId']);
        final rawInboxReadTill =
            parseUint64Id(event.payload['inboxReadTillId']);
        _inboxReadTillId =
            rawInboxReadTill > 0 ? rawInboxReadTill : rawReadInboxMax;
        _readInboxMaxId =
            rawReadInboxMax > 0 ? rawReadInboxMax : _inboxReadTillId;
        _firstUnreadMsgId = parseUint64Id(event.payload['firstUnreadMsgId']);
        _hasMoreOlder = event.payload['hasMoreOlder'] == true;
        _hasMoreNewer = event.payload['hasMoreNewer'] == true;
        final rawRk = event.payload['replyKeyboard'];
        _replyKeyboard = rawRk is List
            ? rawRk
                .whereType<List<dynamic>>()
                .map((row) => row
                    .map((c) => c.toString())
                    .where((c) => c.isNotEmpty)
                    .toList(growable: false))
                .where((row) => row.isNotEmpty)
                .toList(growable: false)
            : const <List<String>>[];
        _replyKeyboardRich =
            ReplyKeyboardRich.fromDynamic(event.payload['replyKeyboardRich']);
        final rawHistCmds = event.payload['botCommands'];
        if (rawHistCmds is List) {
          _botCommandsByPeer[peerId] = rawHistCmds
              .whereType<Map<String, dynamic>>()
              .map(BotCommandItem.fromJson)
              .where((c) => c.command.isNotEmpty)
              .toList(growable: false);
        }
        final raw = event.payload['messages'];
        final serverMessages = raw is List
            ? raw
                .whereType<Map<String, dynamic>>()
                .map(ChatMessage.fromJson)
                .toList(growable: false)
            : const <ChatMessage>[];
        final optState = _optimisticStateFor(this);
        if (optState.pending.isNotEmpty) {
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          final usedRealIds = <int>{};
          final survivors = <_OptimisticMessageEntry>[];
          final activeTopic = _activeTopicRootId;
          for (final opt in optState.pending) {
            if (opt.message.peerId != peerId ||
                opt.topicRootId != activeTopic ||
                nowMs - opt.createdAtMs >= 10000) {
              continue;
            }
            ChatMessage? matched;
            for (var i = serverMessages.length - 1; i >= 0; i--) {
              final sm = serverMessages[i];
              if (!sm.isOut || sm.msgId <= 0) {
                continue;
              }
              if (usedRealIds.contains(sm.msgId) ||
                  opt.excludedMsgIds.contains(sm.msgId)) {
                continue;
              }
              if (sm.date >= opt.message.date - 5 &&
                  sm.text.trim() == opt.trimmedText) {
                matched = sm;
                break;
              }
            }
            if (matched != null) {
              usedRealIds.add(matched.msgId);
              if (optState.matchedRealMsgIds.length >= 64) {
                optState.matchedRealMsgIds
                    .remove(optState.matchedRealMsgIds.keys.first);
              }
              optState.matchedRealMsgIds[opt.message.msgId] = matched.msgId;
              final key = '$peerId:$activeTopic';
              final replaced = optState.recentlyReplacedOutTexts.putIfAbsent(
                key,
                () => <({String trimmedText, int expiresAtMs})>[],
              );
              replaced.removeWhere((e) => e.expiresAtMs <= nowMs);
              replaced.add((
                trimmedText: opt.trimmedText,
                expiresAtMs: nowMs + 10000,
              ));
            } else {
              survivors.add(opt);
            }
          }
          optState.pending
            ..clear()
            ..addAll(survivors);
        }
        _messages = (optState.pending.isEmpty || _hasMoreNewer)
            ? serverMessages
            : List<ChatMessage>.unmodifiable(<ChatMessage>[
                ...serverMessages,
                ...optState.pending.map((opt) => opt.message),
              ]);
        messagesTick.value++;
        composerTick.value++;
        _emitListeners();
        break;
      case 'pinned_messages':
        final peerId = parseUint64Id(event.payload['peerId']);
        final topicRootId = parseUint64Id(event.payload['topicRootId']);
        if (peerId != 0) {
          final raw = event.payload['messages'];
          final parsedPins = raw is List
              ? raw
                  .whereType<Map<String, dynamic>>()
                  .map(ChatMessage.fromJson)
                  .toList(growable: false)
              : const <ChatMessage>[];
          final totalCount =
              (event.payload['totalCount'] as num?)?.toInt() ??
                  parsedPins.length;
          _pinnedMessagesByKey['$peerId:$topicRootId'] = parsedPins;
          _pinnedTotalCountByKey['$peerId:$topicRootId'] = totalCount;
          if (topicRootId == 0) {
            _pinnedMessagesByKey['$peerId'] = parsedPins;
            _pinnedTotalCountByKey['$peerId'] = totalCount;
          }
          _notifyMessages();
        }
        break;
      case 'jump_ready':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        final msgId =
            parseUint64Id(event.payload['msgId']);
        if (peerId != 0 && msgId > 0) {
          final prev = jumpReadyNotifier.value;
          jumpReadyNotifier.value =
              (peerId: peerId, msgId: msgId, seq: prev.seq + 1);
        }
        break;
      case 'bot_callback_answer':
        final peerId = parseUint64Id(event.payload['peerId']);
        final msgId = parseUint64Id(event.payload['msgId']);
        final msg = event.payload['message'] as String? ?? '';
        final url = event.payload['url'] as String? ?? '';
        final alert = event.payload['alert'] as bool? ?? false;
        if (url.isNotEmpty) {
          openExternalUrl(url);
        }
        if (alert && msg.isNotEmpty) {
          final prev = botCallbackAlertNotifier.value;
          botCallbackAlertNotifier.value = (
            peerId: peerId,
            msgId: msgId,
            message: msg,
            url: url,
            seq: prev.seq + 1,
          );
        } else if (msg.isNotEmpty) {
          showToast(msg);
        }
        break;
      case 'available_reactions':
        final parsed = AvailableReactionsState.fromJson(event.payload);
        if (parsed.peerId != 0) {
          _availableReactionsByPeer[parsed.peerId] = parsed;
          _notifyMessages();
        }
        break;
      case 'window_active':
        final active = event.payload['active'] as bool? ?? true;
        if (windowActiveNotifier.value != active) {
          windowActiveNotifier.value = active;
        }
        _blurTrimTimer?.cancel();
        if (!active) {
          _blurTrimTimer = Timer(
            const Duration(seconds: 3),
            trimMemoryCaches,
          );
        }
        break;
      case 'forum_topics':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          if (peerId == _activeForumPeerId) {
            _activeForumMembersCount =
                (event.payload['membersCount'] as num?)?.toInt() ?? 0;
          }
          final raw = event.payload['topics'] as List<dynamic>? ?? const [];
          _forumTopics[peerId] = raw
              .whereType<Map<String, dynamic>>()
              .map(ForumTopicItem.fromJson)
              .toList(growable: false);
          _notifyDialogs();
        }
        break;
      case 'send_todo_result':
      case 'send_location_result':
      case 'send_contact_result':
      case 'send_bot_requested_peer_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final err = (event.payload['error'] as String? ?? '').trim();
        if (!ok) {
          showToast(err.isNotEmpty ? err : 'Failed to send');
        }
        break;
      default:
        return false;
    }
    return true;
  }

  void _hydrateStartupSnapshot() {
    if (_dialogs.isNotEmpty || _folders.isNotEmpty || _session.authorized) return;
    final snap = StartupSnapshot.loadSync();
    if (snap == null) return;
    _session = snap.session;
    _folders = snap.folders;
    _dialogs = snap.dialogs;
  }

  List<FolderItem> get folders => _folders;

  bool get hasArchive => _hasArchive;

  int get archiveUnreadCount => _archiveUnreadCount;

  int get archiveUnmutedCount => _archiveUnmutedCount;

  int get activeFolderKind => _activeFolderKind;

  List<DialogItem> get dialogs => _dialogs;

  int get activeTopicRootId => _activeTopicRootId;

  String get activeTopicTitle => _activeTopicTitle;

  int get activeTopicColorId => _activeTopicColorId;

  List<ForumTopicItem> forumTopicsFor(int peerId) =>
      _forumTopics[peerId] ?? const <ForumTopicItem>[];

  int get activeForumMembersCount => _activeForumMembersCount;

  List<ChatMessage> get messages => _messages;

  bool get hasMoreOlder => _hasMoreOlder;

  bool get hasMoreNewer => _hasMoreNewer;

  List<List<String>> get replyKeyboard => _replyKeyboard;

  List<ChatMessage> pinnedMessagesFor(int peerId, {int topicRootId = 0}) =>
      _pinnedMessagesByKey['$peerId:$topicRootId'] ??
      (topicRootId == 0 ? _pinnedMessagesByKey['$peerId'] : null) ??
      const <ChatMessage>[];

  PeerInfo? get topicInfo => _topicInfo;

  ChatMessage? get replyingTo => _replyingTo;

  ChatMessage? get editingMessage => _editingMessage;

  String get activeDraftText => _activeDraftText;

  int get activeDraftReplyId => _activeDraftReplyId;

  int get draftSyncSeq => _draftSyncSeq;

  bool get draftPendingForActiveThread => _draftPendingForActiveThread;

  int get readInboxMaxId => _readInboxMaxId;

  int get inboxReadTillId => _inboxReadTillId;

  int get firstUnreadMsgId => _firstUnreadMsgId;

  ReplyKeyboardRich get replyKeyboardRich => _replyKeyboardRich;

  int pinnedTotalCountFor(int peerId, {int topicRootId = 0}) =>
      _pinnedTotalCountByKey['$peerId:$topicRootId'] ??
      (topicRootId == 0 ? _pinnedTotalCountByKey['$peerId'] : null) ??
      pinnedMessagesFor(peerId, topicRootId: topicRootId).length;

  void unpinAllMessages(int peerId, {int topMsgId = 0}) {
    if (peerId == 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'unpin_all',
      'peerId': formatUint64Id(peerId),
      if (topMsgId > 0) 'topMsgId': '$topMsgId',
    });
    _pinnedMessagesByKey.remove('$peerId:$topMsgId');
    _pinnedTotalCountByKey['$peerId:$topMsgId'] = 0;
    if (topMsgId == 0) {
      _pinnedMessagesByKey.remove('$peerId');
      _pinnedTotalCountByKey['$peerId'] = 0;
    }
    _notifyMessages();
    showToast('All messages unpinned');
  }

  void setForumTopicMuted(int forumPeerId, int rootId, bool muted) {
    if (forumPeerId == 0 || rootId <= 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'topic_mute',
      'peerId': formatUint64Id(forumPeerId),
      'rootId': '$rootId',
      'muted': muted,
    });
  }

  void markForumTopicRead(int forumPeerId, int rootId) {
    if (forumPeerId == 0 || rootId <= 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'topic_read',
      'peerId': formatUint64Id(forumPeerId),
      'rootId': '$rootId',
    });
    _clearLocalTopicUnread(forumPeerId, rootId);
  }

  void _clearLocalTopicUnread(int peerId, int topicRootId) {
    final topics = _forumTopics[peerId];
    if (topics == null) {
      return;
    }
    var changed = false;
    final updated = topics.map((t) {
      if (t.rootId == topicRootId &&
          (t.unreadCount > 0 || t.unreadMentions > 0)) {
        changed = true;
        return t.copyWith(unreadCount: 0, unreadMentions: 0);
      }
      return t;
    }).toList(growable: false);
    if (changed) {
      _forumTopics[peerId] = updated;
      _notifyDialogs();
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
    if (fromPeerId == 0 || toPeerId == 0 || msgIds.isEmpty) {
      return;
    }
    bridge.forwardMessagesBatch(
      fromPeerId,
      msgIds,
      toPeerId,
      hideSender: hideSender,
      comment: comment,
      topicRootId: topicRootId,
    );
    showToast(
      msgIds.length == 1
          ? 'Forwarded message'
          : 'Forwarded ${msgIds.length} messages',
    );
  }

  void markReadUpTo(int peerId, int msgId) {
    if (peerId == 0 || msgId <= 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'mark_read_up_to',
      'peerId': formatUint64Id(peerId),
      'msgId': msgId,
    });
    showToast('Marked as read');
  }

  void markAllReadOnServer() {
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'mark_all_read_server',
    });
  }

  void deleteOwnMessages(int peerId) {
    if (peerId == 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'delete_own_messages',
      'peerId': formatUint64Id(peerId),
    });
  }

  void loadTopicInfo(int peerId, int topicRootId) {
    if (peerId == 0 || topicRootId <= 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'load_topic_info',
      'peerId': ChatStore._u64(peerId),
      'topicRootId': '$topicRootId',
    });
  }

  void _resetAccountState() {
    _hasLiveDialogs = false;
    StartupSnapshot.clear();
    _saveTimer?.cancel();
    _saveTimer = null;
    _toastTimer?.cancel();
    _toastTimer = null;
    _toastMessage = null;
    _globalSearchTimer?.cancel();
    _globalSearchTimer = null;
    _lastTypingSent = null;
    _folders = const <FolderItem>[];
    _activeFolderKind = 0;
    _activeFilterId = 0;
    _dialogSearch = '';
    _hasArchive = false;
    _archiveUnreadCount = 0;
    _archiveUnmutedCount = 0;
    _dialogs = const <DialogItem>[];
    final optState = _optimisticStateFor(this);
    optState.clear();
    optState.nextLocalId = -1;
    _messages = const <ChatMessage>[];
    _readInboxMaxId = 0;
    _inboxReadTillId = 0;
    _firstUnreadMsgId = 0;
    _hasMoreOlder = false;
    _hasMoreNewer = false;
    _replyKeyboard = const <List<String>>[];
    _replyKeyboardRich = const ReplyKeyboardRich.empty();
    _pinnedMessagesByKey.clear();
    _pinnedTotalCountByKey.clear();
    _botCommandsByPeer.clear();
    _editHistory.clear();
    _mruPeers.clear();
    _activePeerId = 0;
    _activeForumPeerId = 0;
    _activeTopicRootId = 0;
    _activeTopicTitle = '';
    _activeTopicColorId = 0;
    _activeForumMembersCount = 0;
    _forumTopics.clear();
    _profileCache.clear();
    _commonGroupsCache.clear();
    _qrCache.clear();
    _peerInfo = null;
    _topicInfo = null;
    _replyingTo = null;
    _editingMessage = null;
    _activeDraftText = '';
    _activeDraftReplyId = 0;
    _draftSyncSeq++;
    _draftPendingForActiveThread = false;
    clearPendingAttachments();
    _dragHoverActive = false;
    _voicePlayback = null;
    voicePlaybackNotifier.value = null;
    _voiceRecord = const VoiceRecordState.idle();
    voiceRecordNotifier.value = _voiceRecord;
    _videoViewerState = const VideoViewerState.inactive();
    videoViewerStateNotifier.value = _videoViewerState;
    _audioPlayerState = const AudioPlayerState.stopped();
    audioPlayerStateNotifier.value = _audioPlayerState;
    _pollVoters.clear();
    _inlineBotAppending = false;
    _inlineBotResults = const InlineBotResultsState.empty();
    _translatedMessages.clear();
    _chatTranslationEnabled.clear();
    _chatTranslatedMessages.clear();
    _folderInviteInfo = null;
    exportedFolderLinkNotifier.value = null;
    folderLinkJoinResultNotifier.value = null;
    _savedSublists = const <SavedSublistItem>[];
    _activeSavedSublistPeerId = 0;
    _archiveAndMute = false;
    _peerOnline.clear();
    _peerOnlineText.clear();
    _peerTyping.clear();
    for (final n in _typingNotifiers.values) {
      n.value = '';
    }
    for (final n in _onlineNotifiers.values) {
      n.value = (isOnline: false, onlineText: '');
    }
    _globalSearchResults = const <GlobalSearchPeer>[];
    _chatSearchResults = const <ChatMessage>[];
    _sharedMedia.clear();
    _topicSharedMedia.clear();
    _topicSharedMediaCounts.clear();
    _drawerOpen = false;
    _infoPanelOpen = false;
    _inChatSearchOpen = false;
    _inChatSearchQuery = '';
    _avatarBytes.clear();
    _requestedAvatarAt.clear();
    _photoBytes.clear();
    _requestedThumbPhotos.clear();
    _requestedFullPhotos.clear();
    _docThumbBytes.clear();
    _requestedDocThumbs.clear();
    _docIdThumbs.clear();
    _requestedDocIds.clear();
    _requestedDocIdAt.clear();
    final staleCustomImgs = _customEmojiFrames.values.toList();
    _customEmojiFrames.clear();
    for (final img in staleCustomImgs) {
      _deferImageDispose(img);
    }
    _requestedCustomEmojiAt.clear();
    _customEmojiColored.clear();
    for (final t in _customEmojiRetryTimers.values) {
      t.cancel();
    }
    _customEmojiRetryTimers.clear();
    _customEmojiRetryCounts.clear();
    for (final t in _customEmojiReleaseTimers.values) {
      t.cancel();
    }
    _customEmojiReleaseTimers.clear();
    _customEmojiRefCounts.clear();
    _pendingRgbaDecodes.clear();
    _decodingCustomEmojiFrames.clear();
    for (final key in _streamRefCounts.keys.toList()) {
      bridge.stopMediaStream(key);
    }
    _streamRefCounts.clear();
    _decodingStreamFrames.clear();
    final staleStreamImgs = _streamFrames.values.toList();
    _streamFrames.clear();
    for (final img in staleStreamImgs) {
      _deferImageDispose(img);
    }
    _peerPhotos.clear();
    _peerPhotoBytes.clear();
    _collectibleInfoCache.clear();
    _uniqueGiftValueCache.clear();
    _storySources = const <StorySourceItem>[];
    _peerStories.clear();
    _storyMediaBytes.clear();
    _requestedStoryMedia.clear();
    _storyVideoState = const StoryVideoState.inactive();
    _storyArchive = const <StoryItem>[];
    _storySavedProfile = const <StoryItem>[];
    _storyStealthState = const StoryStealthState.inactive();
    _storyViews = null;
    storySendResultNotifier.value = null;
    _stickerSets = const <StickerSetItem>[];
    _savedGifs = const <SavedGifItem>[];
    _customEmojiSets = const <CustomEmojiSetItem>[];
    _emojiStatuses = EmojiStatusesData.empty;
    _emojiStatusesLoading = false;
    _emojiStatusSearchQuery = '';
    _emojiStatusSearchEmoticon = '';
    _emojiStatusSearchEmoticons = const <String>[];
    _emojiStatusSearchResults = const <EmojiStatusEntryItem>[];
    _emojiStatusSearchLoading = false;
    _selfEmojiStatusCollectibleId = 0;
    _selfEmojiStatusUntil = 0;
    _confirmedSelfEmojiStatusUntil = 0;
    emojiStatusActionNotifier.value = const <String, dynamic>{};
    _availableReactionsByPeer.clear();
    _gifSearchQuery = '';
    _gifSearchQueryId = '';
    _gifSearchNextOffset = '';
    _gifSearchLoading = false;
    _gifSearchAppending = false;
    _gifSearchResults = const <InlineGifResultItem>[];
    _foldersDetail = const <ChatFolderDetail>[];
    _contacts = const <ContactPeerItem>[];
    _sessions = const <SessionEntryItem>[];
    _blockedPeers = const <BlockedPeerItem>[];
    _blockedTotal = 0;
    _privacyTtl = const PrivacyTtlState.defaults();
    _privacyRules = const <String, PrivacyRuleState>{};
    _notificationsState = const NotificationsState.defaults();
    _cloudPassword = const CloudPasswordInfo.initial();
    _lastCloudPasswordResult = null;
    _passcodeState = const LocalPasscodeState.initial();
    _lastPasscodeResult = null;
    _stickerManager = const StickerManagerState.empty();
    _chatAdmin = null;
    _chatParticipants.clear();
    _scheduledMessages.clear();
    _callState = const CallStateInfo.inactive();
    _groupCallState = const GroupCallStateInfo.inactive();
    _groupCallInviteLink = '';
    groupCallInviteNotifier.value = '';
    _screenSources = const <ScreenSourceItem>[];
    _callHistory = const <CallHistoryItem>[];
    _callHistoryLoading = false;
    _callHistoryHasMore = false;
    _callHistoryNextOffsetId = 0;
    _storageStats = const StorageStatsInfo.zero();
    _detailedStorageStats = const StorageStatsData.empty();
    _adminLogEvents = const <AdminLogEventItem>[];
    _joinRequests = const <JoinRequestItem>[];
    _similarChannels.clear();
    _channelStats = null;
    _lastWebappEvent = null;
    _connectedWebsites = const <ConnectedWebsiteItem>[];
    _sensitiveContentState = const SensitiveContentState.initial();
    _globalPrivacyState = const GlobalPrivacyState.initial();
    _passkeysState = const PasskeysStateData.initial();
    _businessState = const BusinessStateData.initial();
    _premiumStars = const PremiumStarsState.empty();
    _starGifts.clear();
    _starGiftsNextOffset.clear();
    _starGiftsTotalCount.clear();
    _starGiftsLoadingMore.clear();
    _starGiftsAppendPending.clear();
    resolvedUsernameNotifier.value = null;
    _starGiftCatalog = const <StarGiftCatalogItem>[];
    _lastGiftSendResult = null;
    starGiftSendResultNotifier.value = null;
    _walletState = const WalletState.empty();
    _walletFeeEstimate = null;
    _walletSendResult = null;
    _walletWordSuggestions = const <String>[];
    _walletRevealedPhrase = const <String>[];
    _walletStakingInfo = null;
    _walletOnrampUrl = '';
    walletActionResultNotifier.value = null;
    _resaleStarGifts = const <StarGiftItem>[];
    _resaleStarGiftsHasMore = false;
    _resaleStarGiftsNextOffset = '';
    _resaleAppendNext = false;
    _starGiftUpgradePreview = null;
    _activeStarGiftAuctions = const <StarGiftAuctionState>[];
    _starGiftAuctionState = null;
    _craftEligibleGifts = const <StarGiftItem>[];
    _starGiftCollections.clear();
    starGiftActionNotifier.value = null;
    _premiumGiftOptions = const <PremiumGiftOptionItem>[];
    _giftCodeInfo = null;
    _giveawayInfo = null;
    _starsTopupOptions = const <StarsOptionItem>[];
    _starsGiftOptions = const <StarsOptionItem>[];
    _starsRevenueStats = null;
    starsWithdrawalNotifier.value = null;
    _starsSubscriptions = const <StarSubscriptionItem>[];
    _starsTransactionsPage = const <StarsTransactionItem>[];
    _starsTransactionsFilter = '';
    _starsTransactionsNextOffset = '';
    _starsTransactionsAllLoaded = false;
    _starsTransactionsLoading = false;
    _starsTransactionsAppend = false;
    _affiliatePrograms = const <StarsAffiliateProgramItem>[];
    _affiliateMode = '';
    _affiliateLoading = false;
    _affiliateAppend = false;
    _sendAsPeersByPeer.clear();
    _sendAsChosenByPeer.clear();
    _readParticipants = const <MessageReadParticipantItem>[];
    _readParticipantsLoading = false;
    _navBackStack.clear();
    _navForwardStack.clear();
    _paymentForm = null;
    _paymentReceipt = null;
    economyActionNotifier.value = null;
    _boostsByPeer.clear();
    _globalSearchTab = 'all';
    _globalSearchQuery = '';
    _globalSearchTabbedItems = const <GlobalSearchMessageItem>[];
    _globalSearchLoading = false;
    _globalSearchHasMore = false;
    _globalSearchNextRate = 0;
    _globalSearchNextPeerId = 0;
    _globalSearchNextMsgId = 0;
    _globalSearchError = '';
    _exportProgress = const ChatExportProgress.idle();
    _favedStickers = const <StickerEntry>[];
    _recentStickers = const <StickerEntry>[];
    _reactionsList = const MessageReactionsListState.empty();
    _reactionsListLoading = false;
    _reactionsListAppend = false;
    _stickerSetPreview = null;
    _stickerSetPreviewLoading = false;
    _stickerSearchResults = const <StickerSetSearchResultItem>[];
    _stickerSearchQuery = '';
    _stickerSearchLoading = false;
    _availableEffects = const <MessageEffectItem>[];
    _savedReactionTags = const <SavedReactionTagItem>[];
    _savedReactionTagsBySublist.clear();
    _savedTagSearchMessages = const <ChatMessage>[];
    _savedTagHasMore = false;
    _savedTagSearchLoading = false;
    _savedTagNextOffsetId = 0;
    _savedTagSearchAppend = false;
    _savedTagQuerySublistPeerId = 0;
    _savedTagQueryEmoji = '';
    _savedTagQueryDocId = 0;
    _lastBatchSaveResult = null;
    _changePhoneState = const ChangePhoneState.initial();
    _usernamesByPeer.clear();
    _peerColorsPalette = const PeerColorsPaletteState.empty();
    _selfProfile = null;
    _savedRingtones = const <SavedRingtoneItem>[];
    _loginEmailState = const LoginEmailState.initial();
    _ayuStats = const AyuStats.empty();
    _ayuPeerOverrides = const <AyuPeerOverrideItem>[];
    _downloads = const <DownloadEntryItem>[];
    _ayuRegexFilters = const <AyuRegexFilterItem>[];
    _compiledAyuFilters = const [];
    _ayuSpyEnabled = false;
    _ayuSpyLog = const <AyuSpyLogItem>[];
    _addingAccount = false;
    _lastAddContactError = null;
    _lastAddContactOk = false;
    _popoutPeerId = 0;
    _instantViewPage = const InstantViewPage.empty();
    _dataExportProgress = const ExportProgressState.idle();
    _showFilteredMessages = false;
    botCallbackAlertNotifier.value =
        (peerId: 0, msgId: 0, message: '', url: '', seq: 0);
    openChatTargetNotifier.value = null;
    clipboardPasteNotifier.value = null;
    businessActionNotifier.value = null;
    spellcheckSuggestionsNotifier.value = null;
    ayuDbActionNotifier.value = null;
    securityActionNotifier.value = null;
    savePathPickedNotifier.value = null;
    mediaSavedNotifier.value = null;
    textFileLoadedNotifier.value = null;
    textFileSavedNotifier.value = null;
    accountProfileResultNotifier.value = null;
    peerNotifyResultNotifier.value = null;
    deeplinkEventNotifier.value =
        (seq: 0, kind: '', payload: const <String, dynamic>{});
    jumpReadyNotifier.value = (peerId: 0, msgId: 0, seq: 0);
    openSearchQueryNotifier.value = (query: '', seq: 0);
    emojiPickerOpenNotifier.value = false;
    micTestLevel.value = 0.0;
    _pruneUnusedNotifiers(_avatarNotifiers);
    _pruneUnusedNotifiers(_photoNotifiers);
    _pruneUnusedNotifiers(_docThumbNotifiers);
    _pruneUnusedNotifiers(_docThumbByIdNotifiers);
    _pruneUnusedNotifiers(_customEmojiImageNotifiers);
    _pruneUnusedNotifiers(_streamImageNotifiers);
    _pruneUnusedNotifiers(_storyMediaNotifiers);
    _pruneUnusedNotifiers(_peerPhotoNotifiers);
    _pruneUnusedNotifiers(_typingNotifiers);
    _pruneUnusedNotifiers(_onlineNotifiers);
    _clearInAppNotifications();
    TextureRegistry.instance.clear();
  }
}
