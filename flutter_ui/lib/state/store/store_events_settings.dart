part of '../chat_store.dart';

extension ChatStoreEventsSettings on ChatStore {
  bool _handleSettingsEvent(BridgeJsonEvent event) {
    switch (event.kind) {
      case 'ayu_stats':
        _ayuStats = AyuStats.fromJson(event.payload);
        _emitListeners();
        break;
      case 'storage_stats':
        _storageStats = StorageStatsInfo.fromJson(event.payload);
        _detailedStorageStats = StorageStatsData.fromJson(event.payload);
        _emitListeners();
        break;
      case 'languages_list':
        _currentLanguageId = event.payload['currentId'] as String? ?? 'en';
        final raw = event.payload['languages'] as List<dynamic>? ?? const [];
        _languages = raw
            .whereType<Map<String, dynamic>>()
            .map(LanguageItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'notifications_state':
        _notificationsState = NotificationsState.fromJson(event.payload);
        _emitListeners();
        break;
      case 'experimental_options':
        _experimentalChanged = event.payload['changed'] as bool? ?? false;
        final raw = event.payload['options'] as List<dynamic>? ?? const [];
        _experimentalOptions = raw
            .whereType<Map<String, dynamic>>()
            .map(ExperimentalOptionItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'privacy_rules':
        final raw = event.payload['rules'] as Map<String, dynamic>? ?? const {};
        final parsed = <String, PrivacyRuleState>{};
        raw.forEach((k, v) {
          if (v is Map<String, dynamic>) {
            parsed[k] = PrivacyRuleState.fromJson(v);
          }
        });
        _privacyRules = Map<String, PrivacyRuleState>.unmodifiable(parsed);
        _emitListeners();
        break;
      case 'cloud_password_state':
        _cloudPassword = CloudPasswordInfo.fromJson(event.payload);
        _emitListeners();
        break;
      case 'cloud_password_result':
        _cloudPasswordResultSeq++;
        _lastCloudPasswordResult = CloudPasswordResult.fromJson(
          event.payload,
          _cloudPasswordResultSeq,
        );
        if (_lastCloudPasswordResult!.ok) {
          bridge.loadCloudPassword();
        } else if (_lastCloudPasswordResult!.error.isNotEmpty) {
          showToast(_lastCloudPasswordResult!.error);
        }
        _emitListeners();
        break;
      case 'passcode_state':
        _passcodeState = LocalPasscodeState.fromJson(event.payload);
        _notifyShell();
        break;
      case 'passcode_result':
        _passcodeResultSeq++;
        _lastPasscodeResult = PasscodeResult.fromJson(
          event.payload,
          _passcodeResultSeq,
        );
        if (!_lastPasscodeResult!.ok &&
            _lastPasscodeResult!.error.isNotEmpty) {
          showToast(_lastPasscodeResult!.error);
        }
        _notifyShell();
        break;
      case 'auth_state':
        _nativeAuth = NativeAuthState.fromJson(event.payload);
        if (_nativeAuth.step == 'authorized') {
          _addingAccount = false;
        }
        _notifyShell();
        break;
      case 'chat_export_progress':
        _exportProgress = ChatExportProgress.fromJson(event.payload);
        _emitListeners();
        break;
      case 'wave5_action_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        final action = event.payload['action'] as String? ?? '';
        final count = (event.payload['count'] as num?)?.toInt() ?? 0;
        if (ok && action == 'apply_boost') {
          showToast('Boost applied');
        } else if (ok && action == 'mark_all_read_server') {
          showToast(
            count > 0
                ? 'Marked $count ${count == 1 ? 'chat' : 'chats'} read on server'
                : 'All chats are already read',
          );
        } else if (ok && action == 'delete_own_messages') {
          showToast(
            count > 0
                ? 'Deleted $count own ${count == 1 ? 'message' : 'messages'}'
                : 'Requested deletion of your messages',
          );
        } else if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        break;
      case 'exported_folder_link':
      case 'folder_link_exported':
        final filterId = (event.payload['filterId'] as num?)?.toInt() ?? 0;
        final link = event.payload['link'] as String? ??
            event.payload['url'] as String? ??
            '';
        final err = event.payload['error'] as String? ?? '';
        _exportedFolderLinkSeq++;
        exportedFolderLinkNotifier.value = (
          filterId: filterId,
          link: link,
          error: err,
          seq: _exportedFolderLinkSeq,
        );
        if (err.isNotEmpty) {
          showToast(err);
        }
        _emitListeners();
        break;
      case 'folder_invite_info':
      case 'folder_link_info':
        _folderInviteInfo = FolderInviteInfo.fromJson(event.payload);
        if (_folderInviteInfo!.error.isNotEmpty) {
          showToast(_folderInviteInfo!.error);
        }
        _emitListeners();
        break;
      case 'folder_link_joined':
        final slug = event.payload['slug'] as String? ?? '';
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        _folderLinkJoinSeq++;
        folderLinkJoinResultNotifier.value = (
          slug: slug,
          ok: ok,
          error: err,
          seq: _folderLinkJoinSeq,
        );
        if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        _emitListeners();
        break;
      case 'saved_sublists':
        final rawSublists = event.payload['sublists'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _savedSublists = rawSublists
            .whereType<Map<String, dynamic>>()
            .map(SavedSublistItem.fromJson)
            .toList(growable: false);
        _notifyDialogs();
        break;
      case 'privacy_settings':
        _archiveAndMute = event.payload['archiveAndMute'] as bool? ?? false;
        _emitListeners();
        break;
      case 'webapp_event':
        _lastWebappEvent = Map<String, dynamic>.unmodifiable(event.payload);
        _emitListeners();
        break;
      case 'instant_view':
        _instantViewPage = InstantViewPage.fromJson(event.payload);
        _emitListeners();
        break;
      case 'export_progress':
        _dataExportProgress = ExportProgressState.fromJson(event.payload);
        _emitListeners();
        break;
      case 'window_state':
        final payload = event.payload;
        _isWindowMaximized = (payload['maximized'] as bool?) ??
            (payload['isMaximized'] as bool?) ??
            _isWindowMaximized;
        final minimized = (payload['minimized'] as bool?) ??
            (payload['isMinimized'] as bool?) ??
            (payload['iconified'] as bool?);
        final hidden =
            (payload['hidden'] as bool?) ?? (payload['isHidden'] as bool?);
        final visible =
            (payload['visible'] as bool?) ?? (payload['isVisible'] as bool?);
        final active =
            (payload['active'] as bool?) ?? (payload['isActive'] as bool?);
        if (minimized == true ||
            hidden == true ||
            visible == false ||
            active == false) {
          pauseMediaOnMinimize();
        }
        _notifyShell();
        break;
      case 'clipboard_paste_result':
        if (event.payload['kind'] == 'image') {
          final rawPaths = event.payload['paths'];
          if (rawPaths is List) {
            for (final p in rawPaths) {
              if (p is String && p.isNotEmpty) {
                _trackClipTempPath(p);
              }
            }
          }
        }
        clipboardPasteNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        _emitListeners();
        break;
      case 'open_chat_target':
        openChatTargetNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        _emitListeners();
        break;
      case 'proxy_ping':
        final rawResults = event.payload['results'];
        if (rawResults is List) {
          for (final item in rawResults) {
            if (item is Map<String, dynamic>) {
              final parsed = ProxyPingResult.fromJson(item);
              if (parsed.index >= 0) {
                _proxyPingResults[parsed.index] = parsed;
              }
            }
          }
        } else {
          final parsed = ProxyPingResult.fromJson(event.payload);
          if (parsed.index >= 0) {
            _proxyPingResults[parsed.index] = parsed;
          }
        }
        _emitListeners();
        break;
      case 'websites_state':
        final raw = event.payload['websites'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _connectedWebsites = raw
            .whereType<Map<String, dynamic>>()
            .map(ConnectedWebsiteItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'sensitive_content_state':
        _sensitiveContentState =
            SensitiveContentState.fromJson(event.payload);
        _emitListeners();
        break;
      case 'global_privacy_state':
        _globalPrivacyState = GlobalPrivacyState.fromJson(event.payload);
        _emitListeners();
        break;
      case 'passkeys_state':
        _passkeysState = PasskeysStateData.fromJson(event.payload);
        _emitListeners();
        break;
      case 'business_state':
        _businessState = BusinessStateData.fromJson(event.payload);
        _emitListeners();
        break;
      case 'business_action_result':
        businessActionNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        if (!(event.payload['ok'] as bool? ?? true)) {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        _emitListeners();
        break;
      case 'spellcheck_state':
        _spellcheckState = SpellcheckStateData.fromJson(event.payload);
        _emitListeners();
        break;
      case 'spellcheck_suggestions':
        spellcheckSuggestionsNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        _emitListeners();
        break;
      case 'hotkeys_state':
        final raw = event.payload['shortcuts'] as List<dynamic>? ??
            event.payload['hotkeys'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _hotkeysList = raw
            .whereType<Map<String, dynamic>>()
            .map(HotkeyItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'ayu_db_result':
        ayuDbActionNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        if (event.payload.containsKey('spyEnabled')) {
          _ayuSpyEnabled = event.payload['spyEnabled'] as bool? ?? _ayuSpyEnabled;
        }
        if (!(event.payload['ok'] as bool? ?? true)) {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        _emitListeners();
        break;
      case 'ayu_peer_overrides':
        final raw = event.payload['overrides'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _ayuPeerOverrides = raw
            .whereType<Map<String, dynamic>>()
            .map(AyuPeerOverrideItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'security_action_result':
        securityActionNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        if (!(event.payload['ok'] as bool? ?? true)) {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        _emitListeners();
        break;
      case 'in_app_notification':
        final item = InAppNotificationItem.fromJson(event.payload);
        if (item.peerId != 0) {
          void enqueueBanner() {
            if (_disposed) {
              return;
            }
            if (item.msgId != 0) {
              final idx = _inAppNotifications.indexWhere(
                (n) => n.peerId == item.peerId && n.msgId == item.msgId,
              );
              if (idx >= 0) {
                final existing = _inAppNotifications.removeAt(idx);
                _inAppNotificationTimers
                    .remove(_inAppNotifKey(existing))
                    ?.cancel();
              }
            }
            while (_inAppNotifications.length >= 5) {
              final oldest = _inAppNotifications.removeAt(0);
              _inAppNotificationTimers.remove(_inAppNotifKey(oldest))?.cancel();
            }
            final key = _inAppNotifKey(item);
            _inAppNotificationTimers.remove(key)?.cancel();
            _inAppNotifications.removeWhere((n) => _inAppNotifKey(n) == key);
            _inAppNotifications.add(item);
            _inAppNotificationTimers[key] = Timer(
              const Duration(seconds: 5),
              () {
                if (!_disposed) {
                  dismissInAppNotification(
                    item.peerId,
                    msgId: item.msgId,
                    receivedAtMs: item.receivedAtMs,
                  );
                }
              },
            );
            _notifyShell();
          }

          if (_config.disableNotificationDelay) {
            enqueueBanner();
          } else {
            late final Timer delayTimer;
            delayTimer = Timer(const Duration(milliseconds: 700), () {
              _delayedInAppTimers.remove(delayTimer);
              if (!_disposed) {
                enqueueBanner();
              }
            });
            _delayedInAppTimers.add(delayTimer);
          }
        }
        break;
      case 'ayu_regex_filters':
        final raw = event.payload['filters'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _ayuRegexFilters = raw
            .whereType<Map<String, dynamic>>()
            .map(AyuRegexFilterItem.fromJson)
            .toList(growable: false);
        _rebuildAyuRegexFiltersCache();
        _notifyMessages();
        break;
      case 'ayu_spy_log':
        final raw = event.payload['entries'] as List<dynamic>? ??
            event.payload['logs'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _ayuSpyLog = raw
            .whereType<Map<String, dynamic>>()
            .map(AyuSpyLogItem.fromJson)
            .toList(growable: false);
        if (event.payload.containsKey('enabled')) {
          _ayuSpyEnabled =
              event.payload['enabled'] as bool? ?? _ayuSpyEnabled;
        }
        _emitListeners();
        break;
      case 'session_settings_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final err = (event.payload['error'] as String? ?? '').trim();
        if (!ok) {
          showToast(err.isNotEmpty ? err : 'Failed to update session settings');
        }
        break;
      default:
        return false;
    }
    return true;
  }

  ValueNotifier<int> get badgesTick => exteraBadges.badgesTick;

  ExteraConfig get config => _config;

  ExteraThemeMode get lastDarkTheme => _lastDarkTheme;

  ExteraPalette get palette {
    if (_cachedPalette != null && identical(_cachedPaletteConfig, _config)) {
      return _cachedPalette!;
    }
    _cachedPaletteConfig = _config;
    return _cachedPalette = ExteraPalette.resolve(
      _config.themeMode,
      monetSeedIndex: _config.monetSeedIndex,
      customColors: _config.customThemeColors,
    );
  }

  CoreSettingsState get coreSettings => _coreSettings;

  int get activeFilterId => _activeFilterId;

  String? get toastMessage => _toastMessage;

  bool get infoPanelOpen => _infoPanelOpen;

  bool get drawerOpen => _drawerOpen;

  ValueNotifier<int> peerPhotoNotifier(int peerId, int photoId) =>
      _peerPhotoNotifiers.putIfAbsent(
        '$peerId:$photoId',
        () => ValueNotifier<int>(0),
      );

  PrivacyTtlState get privacyTtl => _privacyTtl;

  StorageStatsInfo get storageStats => _storageStats;

  List<LanguageItem> get languages => _languages;

  String get currentLanguageId => _currentLanguageId;

  NotificationsState get notificationsState => _notificationsState;

  List<ExperimentalOptionItem> get experimentalOptions => _experimentalOptions;

  bool get experimentalChanged => _experimentalChanged;

  Map<String, PrivacyRuleState> get privacyRules => _privacyRules;

  PrivacyRuleState privacyRuleFor(String key) =>
      _privacyRules[key] ?? PrivacyRuleState.defaultFor(key);

  CloudPasswordInfo get cloudPassword => _cloudPassword;

  CloudPasswordResult? get lastCloudPasswordResult => _lastCloudPasswordResult;

  LocalPasscodeState get passcodeState => _passcodeState;

  PasscodeResult? get lastPasscodeResult => _lastPasscodeResult;

  NativeAuthState get nativeAuth => _nativeAuth;

  ChatExportProgress get exportProgress => _exportProgress;

  FolderInviteInfo? get folderInviteInfo => _folderInviteInfo;

  List<SavedSublistItem> get savedSublists => _savedSublists;

  bool get archiveAndMute => _archiveAndMute;

  Map<String, dynamic>? get lastWebappEvent => _lastWebappEvent;

  AyuStats get ayuStats => _ayuStats;

  bool get isWindowMaximized => _isWindowMaximized;

  InstantViewPage get instantViewPage => _instantViewPage;

  ExportProgressState get dataExportProgress => _dataExportProgress;

  StorageStatsData get detailedStorageStats => _detailedStorageStats;

  List<ConnectedWebsiteItem> get connectedWebsites => _connectedWebsites;

  SensitiveContentState get sensitiveContentState => _sensitiveContentState;

  GlobalPrivacyState get globalPrivacyState => _globalPrivacyState;

  PasskeysStateData get passkeysState => _passkeysState;

  BusinessStateData get businessState => _businessState;

  SpellcheckStateData get spellcheckState => _spellcheckState;

  List<HotkeyItem> get hotkeysList => _hotkeysList;

  List<AyuPeerOverrideItem> get ayuPeerOverrides => _ayuPeerOverrides;

  PeerColorsPaletteState get peerColorsPalette => _peerColorsPalette;

  List<InAppNotificationItem> get inAppNotifications =>
      List<InAppNotificationItem>.unmodifiable(_inAppNotifications);

  List<AyuRegexFilterItem> get ayuRegexFilters => _ayuRegexFilters;

  bool get ayuSpyEnabled => _ayuSpyEnabled;

  List<AyuSpyLogItem> get ayuSpyLog => _ayuSpyLog;

  bool get showFilteredMessages => _showFilteredMessages;

  List<ChatMessage> get visibleMessages {
    if (_showFilteredMessages) {
      return _messages;
    }
    if (_compiledFilters.isEmpty &&
        _compiledAyuFilters.isEmpty &&
        !_messages.any((m) => m.ayuFiltered)) {
      return _messages;
    }
    return _messages.where((m) => !_isMessageFiltered(m)).toList(growable: false);
  }

  int get hiddenFilteredCount {
    var count = 0;
    for (final m in _messages) {
      if (_isMessageFiltered(m)) {
        count++;
      }
    }
    return count;
  }

  bool _isMessageFiltered(ChatMessage m) {
    if (m.ayuFiltered) {
      return true;
    }
    return _matchesFilter(m);
  }

  bool _matchesFilter(ChatMessage m) {
    if (m.isService || m.isOut) {
      return false;
    }
    for (final entry in _compiledAyuFilters) {
      final f = entry.item;
      if (!f.enabled) {
        continue;
      }
      if (f.peerId != 0 && f.peerId != m.peerId) {
        continue;
      }
      if (f.isShadowBanUser &&
          f.targetUserId != 0 &&
          m.fromId == f.targetUserId) {
        return true;
      }
      final re = entry.regex;
      if (re != null && m.text.isNotEmpty && re.hasMatch(m.text)) {
        return true;
      }
    }
    if (m.text.isEmpty) {
      return false;
    }
    for (final re in _compiledFilters) {
      if (re.hasMatch(m.text)) {
        return true;
      }
    }
    return false;
  }

  void _rebuildRegexCache() {
    final next = <RegExp>[];
    for (final raw in _config.ayuRegexFilters) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      try {
        next.add(RegExp(trimmed, caseSensitive: false, multiLine: true));
      } catch (_) {}
    }
    _compiledFilters = List<RegExp>.unmodifiable(next);
  }

  void _rebuildAyuRegexFiltersCache() {
    final next = <({AyuRegexFilterItem item, RegExp? regex})>[];
    for (final item in _ayuRegexFilters) {
      if (!item.enabled) {
        continue;
      }
      RegExp? re;
      final trimmed = item.pattern.trim();
      if (!item.isShadowBanUser && trimmed.isNotEmpty) {
        try {
          re = RegExp(
            trimmed,
            caseSensitive: !item.caseInsensitive,
            multiLine: true,
          );
        } catch (_) {}
      }
      if (item.isShadowBanUser || re != null) {
        next.add((item: item, regex: re));
      }
    }
    _compiledAyuFilters =
        List<({AyuRegexFilterItem item, RegExp? regex})>.unmodifiable(next);
  }

  String _inAppNotifKey(InAppNotificationItem item) =>
      '${item.peerId}:${item.msgId}:${item.receivedAtMs}';

  void _clearInAppNotifications() {
    for (final t in _inAppNotificationTimers.values) {
      t.cancel();
    }
    _inAppNotificationTimers.clear();
    for (final t in _delayedInAppTimers) {
      t.cancel();
    }
    _delayedInAppTimers.clear();
    _inAppNotifications.clear();
  }

  void _syncAyuSettingsToBridge() {
    bridge.setAyuSettings(<String, dynamic>{
      'saveDeletedMessages': _config.ayuSaveDeletedMessages,
      'saveDeletedMedia': _config.ayuSaveDeletedMedia,
      'mediaCacheAuto': _config.ayuMediaCacheAuto,
      'mediaCacheAutoGroups': _config.ayuMediaCacheAutoGroups,
      'mediaQuotaMb': _config.ayuMediaQuotaMb,
      'saveEditHistory': _config.ayuSaveEditHistory,
      'ghostEnabled': _config.ayuGhostEnabled,
      'dontReadMessages': _config.ayuDontReadMessages,
      'readOnSendReply': _config.ayuReadOnSendReply,
      'dontSendTyping': _config.ayuDontSendTyping,
      'dontSendOnline': _config.ayuDontSendOnline,
      'offlineAfterSend': _config.ayuOfflineAfterSend,
      'dontReadStories': _config.ayuDontReadStories,
      'dontIncrementViews': _config.ayuDontIncrementViews,
      'streamerMode': _config.ayuStreamerMode,
    });
  }

  void openSavedSublist(int sublistPeerId) {
    if (sublistPeerId == 0 || _session.selfId == 0) {
      return;
    }
    _activePeerId = _session.selfId;
    _activeTopicRootId = 0;
    _activeTopicTitle = '';
    _activeTopicColorId = 0;
    _activeSavedSublistPeerId = sublistPeerId;
    _replyingTo = null;
    _editingMessage = null;
    _activeDraftText = '';
    _activeDraftReplyId = 0;
    _draftPendingForActiveThread = false;
    clearPendingAttachments();
    _messages = const <ChatMessage>[];
    _readInboxMaxId = 0;
    _inboxReadTillId = 0;
    _firstUnreadMsgId = 0;
    _hasMoreOlder = false;
    _hasMoreNewer = false;
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'load_saved_sublist_messages',
      'sublistPeerId': formatUint64Id(sublistPeerId),
    });
    messagesTick.value++;
    _emitListeners();
  }

  void clearSavedSublistFilter() {
    if (_activeSavedSublistPeerId == 0) {
      return;
    }
    _activeSavedSublistPeerId = 0;
    _emitListeners();
  }

  void openTelegramUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'open_telegram_url',
      'url': trimmed,
    });
  }

  void importChatInvite(String hash) {
    final clean = hash.trim();
    if (clean.isEmpty) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'import_chat_invite',
      'hash': clean,
    });
  }

  void handleAppLifecycleState(ui.AppLifecycleState state) {
    if (state == ui.AppLifecycleState.hidden ||
        state == ui.AppLifecycleState.paused) {
      pauseMediaOnMinimize();
    }
  }

  void pauseMediaOnMinimize() {
    if (!_config.autoPauseOnMinimize) {
      return;
    }
    // Keep ongoing 1-on-1 and group calls uninterrupted when minimized.
    final inCall = (_callState.active &&
            _callState.state != 'ended' &&
            _callState.state != 'discarded') ||
        (_groupCallState.active && _groupCallState.state != 'ended');
    if (inCall) {
      return;
    }
    final video = _videoViewerState;
    if (video.active && video.playing && !video.paused && !video.stopped) {
      videoViewerControl('pause');
    }
    final storyVideo = _storyVideoState;
    if (storyVideo.active &&
        storyVideo.playing &&
        !storyVideo.paused &&
        !storyVideo.stopped) {
      storyVideoControl(storyVideo.peerId, storyVideo.storyId, 'pause');
    }
    final audio = _audioPlayerState;
    if (audio.active &&
        audio.playing &&
        !audio.paused &&
        !audio.stopped &&
        audio.peerId != 0 &&
        audio.msgId != 0) {
      bridge.voicePlayPause(audio.peerId, audio.msgId);
      return;
    }
    final voice = _voicePlayback;
    if (voice != null &&
        voice.playing &&
        !voice.paused &&
        !voice.stopped &&
        voice.peerId != 0 &&
        voice.msgId != 0) {
      bridge.voicePlayPause(voice.peerId, voice.msgId);
    }
  }
}
