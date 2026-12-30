part of '../chat_store.dart';

extension ChatStoreEventsSocial on ChatStore {
  bool _handleSocialEvent(BridgeJsonEvent event) {
    switch (event.kind) {
      case 'folders_detail':
        final raw = event.payload['folders'] as List<dynamic>? ?? const [];
        _foldersDetail = raw
            .whereType<Map<String, dynamic>>()
            .map(ChatFolderDetail.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'profile_updated':
        if (event.payload['ok'] as bool? ?? false) {
          showToast('Profile updated');
        } else {
          final err = event.payload['error'] as String? ?? 'Update failed';
          showToast(err);
        }
        break;
      case 'contacts_list':
        final raw = event.payload['contacts'] as List<dynamic>? ?? const [];
        _contacts = raw
            .whereType<Map<String, dynamic>>()
            .map(ContactPeerItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'chat_created':
        if (!(event.payload['ok'] as bool? ?? false)) {
          final err = event.payload['error'] as String? ?? 'Failed to create';
          showToast(err);
        } else {
          final peerId = parseUint64Id(event.payload['peerId']);
          if (peerId != 0) {
            openChat(peerId);
          }
          showToast('Chat created');
        }
        break;
      case 'sessions_list':
        final raw = event.payload['sessions'] as List<dynamic>? ?? const [];
        _sessions = raw
            .whereType<Map<String, dynamic>>()
            .map(SessionEntryItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'blocked_list':
        final raw = event.payload['peers'] as List<dynamic>? ?? const [];
        _blockedPeers = raw
            .whereType<Map<String, dynamic>>()
            .map(BlockedPeerItem.fromJson)
            .toList(growable: false);
        _blockedTotal =
            (event.payload['total'] as num?)?.toInt() ?? _blockedPeers.length;
        _emitListeners();
        break;
      case 'privacy_ttl':
        _privacyTtl = PrivacyTtlState.fromJson(event.payload);
        _emitListeners();
        break;
      case 'proxies_state':
        final prevProxies = _proxies.proxies;
        final nextProxies = ProxiesState.fromJson(event.payload);
        _proxies = nextProxies;
        _remapProxyPingResults(prevProxies, nextProxies.proxies);
        _emitListeners();
        break;
      case 'message_translated':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        final msgId =
            parseUint64Id(event.payload['msgId']);
        final err = event.payload['error'] as String? ?? '';
        if (err.isNotEmpty) {
          showToast('Translation failed: $err');
        } else if (peerId != 0 && msgId > 0) {
          final txt = event.payload['text'] as String? ?? '';
          if (txt.isNotEmpty) {
            _translatedMessages['$peerId:$msgId'] = txt;
            _notifyMessages();
          }
        }
        break;
      case 'accounts_list':
        final raw = event.payload['accounts'] as List<dynamic>? ?? const [];
        _accounts = raw
            .whereType<Map<String, dynamic>>()
            .map(AccountEntryItem.fromJson)
            .toList(growable: false);
        _notifyShell();
        break;
      case 'call_state':
        _callState = CallStateInfo.fromJson(event.payload);
        if (!_callState.active ||
            _callState.state == 'ended' ||
            _callState.state == 'discarded') {
          _clearStreamFrame('call:in');
          _clearStreamFrame('call:out');
        }
        _notifyShell();
        break;
      case 'profile_photo_updated':
        if (event.payload['ok'] as bool? ?? false) {
          final selfId = _session.selfId;
          if (selfId != 0) {
            _avatarBytes.remove(selfId);
            _requestedAvatarAt.remove(selfId);
          }
          showToast('Profile photo updated');
          _emitListeners();
        } else {
          final err =
              event.payload['error'] as String? ?? 'Photo update failed';
          showToast(err);
        }
        break;
      case 'contact_added':
        _addContactSeq++;
        _lastAddContactOk = event.payload['ok'] as bool? ?? false;
        _lastAddContactError = event.payload['error'] as String?;
        if (_lastAddContactOk) {
          showToast('Contact added');
        } else if ((_lastAddContactError ?? '').isNotEmpty) {
          showToast(_lastAddContactError!);
        }
        _emitListeners();
        break;
      case 'chat_admin_state':
        _chatAdmin = ChatAdminState.fromJson(event.payload);
        _notifyPeerInfo();
        break;
      case 'chat_participants':
        final pid =
            parseUint64Id(event.payload['peerId']);
        final filter = event.payload['filter'] as String? ?? 'recent';
        final raw = event.payload['participants'] as List<dynamic>? ?? const [];
        _chatParticipants['$pid:$filter'] = raw
            .whereType<Map<String, dynamic>>()
            .map(ChatParticipantItem.fromJson)
            .toList(growable: false);
        _notifyPeerInfo();
        break;
      case 'scheduled_messages':
        final pid =
            parseUint64Id(event.payload['peerId']);
        final raw = event.payload['messages'] as List<dynamic>? ?? const [];
        _scheduledMessages[pid] = raw
            .whereType<Map<String, dynamic>>()
            .map(ScheduledMessageItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'stories_sources':
        final raw = event.payload['sources'] as List<dynamic>? ?? const [];
        _storySources = raw
            .whereType<Map<String, dynamic>>()
            .map(StorySourceItem.fromJson)
            .toList(growable: false);
        _notifyDialogs();
        break;
      case 'peer_stories':
        final pid =
            parseUint64Id(event.payload['peerId']);
        final raw = event.payload['stories'] as List<dynamic>? ?? const [];
        _peerStories[pid] = raw
            .whereType<Map<String, dynamic>>()
            .map(StoryItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'group_call_state':
        _groupCallState = GroupCallStateInfo.fromJson(event.payload);
        if (!_groupCallState.active || _groupCallState.state == 'ended') {
          _clearStreamFramesByPrefix('gcall:');
        }
        _notifyShell();
        break;
      case 'media_devices_state':
        _mediaDevices = MediaDevicesState.fromJson(event.payload);
        _emitListeners();
        break;
      case 'wave4_action_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        break;
      case 'screen_sources':
        final raw = event.payload['sources'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _screenSources = raw
            .whereType<Map<String, dynamic>>()
            .map(ScreenSourceItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'call_history':
        final raw = event.payload['items'] as List<dynamic>? ??
            event.payload['calls'] as List<dynamic>? ??
            const [];
        final parsed = raw
            .whereType<Map<String, dynamic>>()
            .map(CallHistoryItem.fromJson)
            .toList(growable: false);
        final append = event.payload['append'] as bool? ?? false;
        if (append && _callHistory.isNotEmpty) {
          final seen = _callHistory
              .map((c) => c.msgId)
              .where((id) => id != 0)
              .toSet();
          _callHistory = <CallHistoryItem>[
            ..._callHistory,
            ...parsed.where((c) => c.msgId == 0 || !seen.contains(c.msgId)),
          ];
        } else {
          _callHistory = parsed;
        }
        _callHistoryLoading = false;
        _callHistoryHasMore = event.payload['hasMore'] as bool? ?? false;
        _callHistoryNextOffsetId =
            (event.payload['nextOffsetId'] as num?)?.toInt() ?? 0;
        _emitListeners();
        break;
      case 'story_video_state':
        _storyVideoState = StoryVideoState.fromJson(event.payload);
        if (!_storyVideoState.active || _storyVideoState.stopped) {
          _clearStreamFrame('story');
          _clearStreamFramesByPrefix('story:');
        }
        _emitListeners();
        break;
      case 'story_archive':
        final rawArchive = event.payload['archive'] as List<dynamic>?;
        final rawSaved = event.payload['savedProfile'] as List<dynamic>?;
        if (rawArchive != null || rawSaved != null) {
          if (rawArchive != null) {
            _storyArchive = rawArchive
                .whereType<Map<String, dynamic>>()
                .map(StoryItem.fromJson)
                .toList(growable: false);
          }
          if (rawSaved != null) {
            _storySavedProfile = rawSaved
                .whereType<Map<String, dynamic>>()
                .map(StoryItem.fromJson)
                .toList(growable: false);
          }
        } else {
          final albumId = (event.payload['albumId'] as num?)?.toInt() ?? -1;
          final kind = event.payload['kind'] as String? ?? '';
          final raw = event.payload['stories'] as List<dynamic>? ??
              event.payload['items'] as List<dynamic>? ??
              const [];
          final parsed = raw
              .whereType<Map<String, dynamic>>()
              .map(StoryItem.fromJson)
              .toList(growable: false);
          if (kind == 'profile' || kind == 'saved' || albumId >= 0) {
            _storySavedProfile = parsed;
          } else {
            _storyArchive = parsed;
          }
        }
        _emitListeners();
        break;
      case 'story_stealth_state':
        _storyStealthState = StoryStealthState.fromJson(event.payload);
        _emitListeners();
        break;
      case 'story_views':
        final incoming = StoryViewsData.fromJson(event.payload);
        final append = event.payload['append'] as bool? ?? false;
        final prev = _storyViews;
        if (append &&
            prev != null &&
            prev.peerId == incoming.peerId &&
            prev.storyId == incoming.storyId) {
          final seen = prev.viewers.map((v) => v.peerId).toSet();
          _storyViews = StoryViewsData(
            peerId: incoming.peerId,
            storyId: incoming.storyId,
            viewsCount: incoming.viewsCount != 0
                ? incoming.viewsCount
                : prev.viewsCount,
            forwardsCount: incoming.forwardsCount != 0
                ? incoming.forwardsCount
                : prev.forwardsCount,
            reactionsCount: incoming.reactionsCount != 0
                ? incoming.reactionsCount
                : prev.reactionsCount,
            nextOffset: incoming.nextOffset,
            viewers: <StoryViewerItem>[
              ...prev.viewers,
              ...incoming.viewers
                  .where((v) => v.peerId == 0 || !seen.contains(v.peerId)),
            ],
            loading: incoming.loading,
            error: incoming.error,
          );
        } else {
          _storyViews = incoming;
        }
        _emitListeners();
        break;
      case 'story_send_result':
        final copy = Map<String, dynamic>.unmodifiable(event.payload);
        storySendResultNotifier.value = copy;
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        final isRepost = event.payload['kind'] == 'repost';
        if (ok) {
          if (!isRepost) {
            showToast('Story posted');
          }
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        _emitListeners();
        break;
      case 'admin_log':
        final raw = event.payload['events'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final parsed = raw
            .whereType<Map<String, dynamic>>()
            .map(AdminLogEventItem.fromJson)
            .toList(growable: false);
        final append = event.payload['append'] as bool? ?? false;
        if (append && _adminLogEvents.isNotEmpty) {
          final seen = _adminLogEvents
              .map((e) => e.id)
              .where((id) => id != 0)
              .toSet();
          _adminLogEvents = <AdminLogEventItem>[
            ..._adminLogEvents,
            ...parsed.where((e) => e.id == 0 || !seen.contains(e.id)),
          ];
        } else {
          _adminLogEvents = parsed;
        }
        _emitListeners();
        break;
      case 'join_requests':
        final raw = event.payload['requests'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _joinRequests = raw
            .whereType<Map<String, dynamic>>()
            .map(JoinRequestItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'forum_default_icons':
        final raw = event.payload['docIds'] as List<dynamic>? ??
            event.payload['icons'] as List<dynamic>? ??
            const [];
        _forumDefaultIcons = raw
            .map((e) => parseUint64Id(
                  e is Map ? (e['docId'] ?? e['id']) : e,
                ))
            .where((id) => id != 0)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'similar_channels':
        final pid = parseUint64Id(event.payload['peerId']);
        final raw = event.payload['channels'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        if (pid != 0) {
          _similarChannels[pid] = raw
              .whereType<Map<String, dynamic>>()
              .map(SimilarChannelItem.fromJson)
              .toList(growable: false);
          _notifyPeerInfo();
        }
        break;
      case 'channel_stats':
        _channelStats = ChannelStatsData.fromJson(event.payload);
        _emitListeners();
        break;
      case 'change_phone_state':
        _changePhoneState = ChangePhoneState.fromJson(event.payload);
        if (_changePhoneState.error.isNotEmpty) {
          showToast(_changePhoneState.error);
        }
        _notifyShell();
        break;
      case 'usernames_list':
        final rawPid = parseUint64Id(event.payload['peerId']);
        final pid = rawPid != 0 ? rawPid : _session.selfId;
        final raw = event.payload['usernames'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _usernamesByPeer[pid] = raw
            .whereType<Map<String, dynamic>>()
            .map(UsernameItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'account_profile_result':
        accountProfileResultNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        if (!(event.payload['ok'] as bool? ?? true)) {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        _emitListeners();
        break;
      case 'peer_colors_palette':
        _peerColorsPalette = PeerColorsPaletteState.fromJson(event.payload);
        _emitListeners();
        break;
      case 'peer_notify_result':
        peerNotifyResultNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        final ok = event.payload['ok'] as bool? ?? true;
        if (!ok) {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        _notifyPeerInfo();
        break;
      case 'saved_ringtones':
        final raw = event.payload['ringtones'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _savedRingtones = raw
            .whereType<Map<String, dynamic>>()
            .map(SavedRingtoneItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'login_email_state':
        _loginEmailState = LoginEmailState.fromJson(event.payload);
        if (_loginEmailState.error.isNotEmpty) {
          showToast(_loginEmailState.error);
        }
        _emitListeners();
        break;
      case 'group_call_invite':
        final link = event.payload['link'] as String? ??
            event.payload['inviteLink'] as String? ??
            '';
        final err = event.payload['error'] as String? ?? '';
        final ok = event.payload['ok'] as bool? ?? link.isNotEmpty;
        if (link.isNotEmpty) {
          _groupCallInviteLink = link;
          groupCallInviteNotifier.value = link;
          final pid = parseUint64Id(event.payload['peerId']);
          if (pid == 0 || pid == _groupCallState.peerId) {
            _groupCallState = _groupCallState.copyWith(inviteLink: link);
          }
        }
        if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        _notifyShell();
        break;
      default:
        return false;
    }
    return true;
  }

  SessionState get session => _session;

  List<ChatFolderDetail> get foldersDetail => _foldersDetail;

  List<ContactPeerItem> get contacts => _contacts;

  List<SessionEntryItem> get sessions => _sessions;

  List<BlockedPeerItem> get blockedPeers => _blockedPeers;

  int get blockedTotal =>
      _blockedTotal > _blockedPeers.length ? _blockedTotal : _blockedPeers.length;

  ProxiesState get proxies => _proxies;

  List<AccountEntryItem> get accounts => _accounts;

  CallStateInfo get callState => _callState;

  bool get addingAccount => _addingAccount;

  String? get lastAddContactError => _lastAddContactError;

  int get addContactSeq => _addContactSeq;

  bool get lastAddContactOk => _lastAddContactOk;

  ChatAdminState? get chatAdmin => _chatAdmin;

  List<ChatParticipantItem> chatParticipantsFor(int peerId, String filter) =>
      _chatParticipants['$peerId:$filter'] ?? const <ChatParticipantItem>[];

  List<ScheduledMessageItem> scheduledFor(int peerId) =>
      _scheduledMessages[peerId] ?? const <ScheduledMessageItem>[];

  List<StorySourceItem> get storySources => _storySources;

  List<StoryItem> peerStoriesFor(int peerId) =>
      _peerStories[peerId] ?? const <StoryItem>[];

  GroupCallStateInfo get groupCallState => _groupCallState;

  List<MessageReadParticipantItem> get readParticipants => _readParticipants;

  bool get readParticipantsLoading => _readParticipantsLoading;

  bool chatTranslationEnabledFor(int peerId) =>
      _chatTranslationEnabled[peerId] ?? false;

  String? translatedTextFor(int peerIdOrMsgId, [int? msgId]) {
    if (msgId != null) {
      final key = '$peerIdOrMsgId:$msgId';
      return _translatedMessages[key] ?? _chatTranslatedMessages[key];
    }
    final key = '$_activePeerId:$peerIdOrMsgId';
    return _chatTranslatedMessages[key] ?? _translatedMessages[key];
  }

  List<ScreenSourceItem> get screenSources => _screenSources;

  List<CallHistoryItem> get callHistory => _callHistory;

  bool get callHistoryLoading => _callHistoryLoading;

  bool get callHistoryHasMore => _callHistoryHasMore;

  int get callHistoryNextOffsetId => _callHistoryNextOffsetId;

  List<StoryItem> get storyArchive => _storyArchive;

  StoryStealthState get storyStealthState => _storyStealthState;

  StoryViewsData? get storyViews => _storyViews;

  List<AdminLogEventItem> get adminLogEvents => _adminLogEvents;

  List<JoinRequestItem> get joinRequests => _joinRequests;

  List<int> get forumDefaultIcons => _forumDefaultIcons;

  List<SimilarChannelItem> similarChannelsFor(int peerId) =>
      _similarChannels[peerId] ?? const <SimilarChannelItem>[];

  ChannelStatsData? get channelStats => _channelStats;

  Map<int, ProxyPingResult> get proxyPingResults =>
      Map<int, ProxyPingResult>.unmodifiable(_proxyPingResults);

  ChangePhoneState get changePhoneState => _changePhoneState;

  List<UsernameItem> usernamesFor(int peerId) {
    final target = peerId != 0 ? peerId : _session.selfId;
    return _usernamesByPeer[target] ?? const <UsernameItem>[];
  }

  PeerInfo? get selfProfile => _selfProfile;

  List<SavedRingtoneItem> get savedRingtones => _savedRingtones;

  LoginEmailState get loginEmailState => _loginEmailState;

  String get groupCallInviteLink => _groupCallInviteLink;

  List<EditHistoryEntry> editHistoryFor(int peerId, int msgId) =>
      _editHistory['$peerId:$msgId'] ?? const <EditHistoryEntry>[];

  void _remapProxyPingResults(
    List<ProxyEntryItem> prev,
    List<ProxyEntryItem> next,
  ) {
    if (_proxyPingResults.isEmpty) {
      return;
    }
    if (next.isEmpty) {
      _proxyPingResults.clear();
      return;
    }
    if (prev.isEmpty) {
      return;
    }
    String keyOf(ProxyEntryItem p) =>
        '${p.type}\u0000${p.host}\u0000${p.port}\u0000${p.user}';
    var identicalList = prev.length == next.length;
    if (identicalList) {
      for (var i = 0; i < prev.length; i++) {
        if (keyOf(prev[i]) != keyOf(next[i])) {
          identicalList = false;
          break;
        }
      }
      if (identicalList) {
        return;
      }
    }
    final oldIndicesByKey = <String, Queue<int>>{};
    for (var i = 0; i < prev.length; i++) {
      oldIndicesByKey.putIfAbsent(keyOf(prev[i]), Queue<int>.new).add(i);
    }
    final remapped = <int, ProxyPingResult>{};
    for (var i = 0; i < next.length; i++) {
      final queue = oldIndicesByKey[keyOf(next[i])];
      if (queue == null || queue.isEmpty) {
        continue;
      }
      final existing = _proxyPingResults[queue.removeFirst()];
      if (existing != null) {
        remapped[i] = ProxyPingResult(
          index: i,
          status: existing.status,
          host: existing.host,
          port: existing.port,
          pingMs: existing.pingMs,
          available: existing.available,
          checking: existing.checking,
          error: existing.error,
        );
      }
    }
    _proxyPingResults
      ..clear()
      ..addAll(remapped);
  }
}
