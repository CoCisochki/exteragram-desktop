part of '../chat_store.dart';

extension ChatStoreEventsPeers on ChatStore {
  bool _handlePeerEvent(BridgeJsonEvent event) {
    switch (event.kind) {
      case 'peer_info':
        final rawPid = event.payload['peerId'];
        final peerId = parseUint64Id(rawPid);
        if (peerId == 0) {
          _peerInfo = null;
        } else {
          final parsed = PeerInfo.fromJson(event.payload);
          final existing = _profileCache[peerId];
          final merged = existing == null
              ? parsed
              : PeerInfo(
                  peerId: parsed.peerId,
                  bareId: parsed.bareId,
                  botApiId: parsed.botApiId,
                  title: parsed.title,
                  username: parsed.username,
                  subtitle: parsed.subtitle,
                  about: parsed.about.isNotEmpty ? parsed.about : existing.about,
                  peerKind: parsed.peerKind,
                  isMuted: parsed.isMuted,
                  isVerified: parsed.isVerified,
                  colorIndex: parsed.colorIndex,
                  initials: parsed.initials,
                  hasAvatar: parsed.hasAvatar,
                  isOnline: parsed.isOnline,
                  isForum: parsed.isForum,
                  hasMainApp: parsed.hasMainApp,
                  botMenuButtonText: parsed.botMenuButtonText,
                  botMenuButtonUrl: parsed.botMenuButtonUrl,
                  emojiStatusDocId: parsed.emojiStatusDocId,
                  emojiStatusUntil: event.payload.containsKey('emojiStatusUntil')
                      ? parsed.emojiStatusUntil
                      : (parsed.emojiStatusDocId == existing.emojiStatusDocId
                          ? existing.emojiStatusUntil
                          : 0),
                  canJoin: parsed.canJoin,
                  isArchived: parsed.isArchived,
                  botCommands: parsed.botCommands.isNotEmpty
                      ? parsed.botCommands
                      : existing.botCommands,
                  isSelf: parsed.isSelf || existing.isSelf,
                  membersCount: parsed.membersCount > 0
                      ? parsed.membersCount
                      : (existing.membersCount > 0
                          ? existing.membersCount
                          : (parsed.membersCount >= 0
                              ? parsed.membersCount
                              : existing.membersCount)),
                  phone:
                      parsed.phone.isNotEmpty ? parsed.phone : existing.phone,
                  isPremium: parsed.isPremium || existing.isPremium,
                  commonChatsCount: parsed.commonChatsCount != 0
                      ? parsed.commonChatsCount
                      : existing.commonChatsCount,
                  commonGroupsCount: parsed.commonGroupsCount >= 0
                      ? parsed.commonGroupsCount
                      : existing.commonGroupsCount,
                  giftsCount: parsed.giftsCount > 0
                      ? parsed.giftsCount
                      : (existing.giftsCount > 0
                          ? existing.giftsCount
                          : (parsed.giftsCount >= 0
                              ? parsed.giftsCount
                              : existing.giftsCount)),
                  sharedMediaCount: parsed.sharedMediaCount >= 0
                      ? parsed.sharedMediaCount
                      : existing.sharedMediaCount,
                  sharedFilesCount: parsed.sharedFilesCount >= 0
                      ? parsed.sharedFilesCount
                      : existing.sharedFilesCount,
                  sharedLinksCount: parsed.sharedLinksCount >= 0
                      ? parsed.sharedLinksCount
                      : existing.sharedLinksCount,
                  sharedMusicCount: parsed.sharedMusicCount >= 0
                      ? parsed.sharedMusicCount
                      : existing.sharedMusicCount,
                  sharedVoiceCount: parsed.sharedVoiceCount >= 0
                      ? parsed.sharedVoiceCount
                      : existing.sharedVoiceCount,
                  sharedGifsCount: parsed.sharedGifsCount >= 0
                      ? parsed.sharedGifsCount
                      : existing.sharedGifsCount,
                  chatHistoryHidden:
                      event.payload.containsKey('chatHistoryHidden')
                          ? parsed.chatHistoryHidden
                          : existing.chatHistoryHidden,
                  noforwards: event.payload.containsKey('noforwards')
                      ? parsed.noforwards
                      : existing.noforwards,
                  birthday: parsed.birthday.isNotEmpty
                      ? parsed.birthday
                      : existing.birthday,
                  slowmodeSeconds: event.payload.containsKey('slowmodeSeconds')
                      ? parsed.slowmodeSeconds
                      : existing.slowmodeSeconds,
                  slowmodeSecondsLeft:
                      event.payload.containsKey('slowmodeSecondsLeft')
                          ? parsed.slowmodeSecondsLeft
                          : existing.slowmodeSecondsLeft,
                  muteUntil: event.payload.containsKey('muteUntil')
                      ? parsed.muteUntil
                      : existing.muteUntil,
                  silentPosts: event.payload.containsKey('silentPosts')
                      ? parsed.silentPosts
                      : existing.silentPosts,
                  soundId: event.payload.containsKey('soundId')
                      ? parsed.soundId
                      : existing.soundId,
                  personalChannelId:
                      event.payload.containsKey('personalChannelId')
                          ? parsed.personalChannelId
                          : existing.personalChannelId,
                  personalChannelTitle:
                      event.payload.containsKey('personalChannelTitle')
                          ? parsed.personalChannelTitle
                          : existing.personalChannelTitle,
                  personalChannelSubscribers:
                      event.payload.containsKey('personalChannelSubscribers')
                          ? parsed.personalChannelSubscribers
                          : existing.personalChannelSubscribers,
                  personalChannelPreview:
                      event.payload.containsKey('personalChannelPreview')
                          ? parsed.personalChannelPreview
                          : existing.personalChannelPreview,
                  personalChannelDate:
                      event.payload.containsKey('personalChannelDate')
                          ? parsed.personalChannelDate
                          : existing.personalChannelDate,
                  personalChannelPhotoId:
                      event.payload.containsKey('personalChannelPhotoId')
                          ? parsed.personalChannelPhotoId
                          : existing.personalChannelPhotoId,
                  personalChannelPostMsgId:
                      event.payload.containsKey('personalChannelPostMsgId')
                          ? parsed.personalChannelPostMsgId
                          : existing.personalChannelPostMsgId,
                  isContact: event.payload.containsKey('isContact')
                      ? parsed.isContact
                      : existing.isContact,
                  canEditInfo: event.payload.containsKey('canEditInfo')
                      ? parsed.canEditInfo
                      : existing.canEditInfo,
                  birthdayDay: event.payload.containsKey('birthdayDay')
                      ? parsed.birthdayDay
                      : existing.birthdayDay,
                  birthdayMonth: event.payload.containsKey('birthdayMonth')
                      ? parsed.birthdayMonth
                      : existing.birthdayMonth,
                  birthdayYear: event.payload.containsKey('birthdayYear')
                      ? parsed.birthdayYear
                      : existing.birthdayYear,
                  accentColorIndex:
                      event.payload.containsKey('accentColorIndex')
                          ? parsed.accentColorIndex
                          : existing.accentColorIndex,
                  profileColorIndex:
                      event.payload.containsKey('profileColorIndex')
                          ? parsed.profileColorIndex
                          : existing.profileColorIndex,
                  backgroundEmojiId:
                      event.payload.containsKey('backgroundEmojiId')
                          ? parsed.backgroundEmojiId
                          : existing.backgroundEmojiId,
                  profileBackgroundEmojiId:
                      event.payload.containsKey('profileBackgroundEmojiId')
                          ? parsed.profileBackgroundEmojiId
                          : existing.profileBackgroundEmojiId,
                  wornCollectibleId:
                      event.payload.containsKey('wornCollectibleId')
                          ? parsed.wornCollectibleId
                          : existing.wornCollectibleId,
                  wornCollectibleSlug:
                      event.payload.containsKey('wornCollectibleSlug')
                          ? parsed.wornCollectibleSlug
                          : existing.wornCollectibleSlug,
                  wornCollectibleTitle:
                      event.payload.containsKey('wornCollectibleTitle')
                          ? parsed.wornCollectibleTitle
                          : existing.wornCollectibleTitle,
                  wornCollectibleDocId:
                      event.payload.containsKey('wornCollectibleDocId')
                          ? parsed.wornCollectibleDocId
                          : existing.wornCollectibleDocId,
                  wornCollectiblePatternDocId:
                      event.payload.containsKey('wornCollectiblePatternDocId')
                          ? parsed.wornCollectiblePatternDocId
                          : existing.wornCollectiblePatternDocId,
                  wornCollectibleCenterColor:
                      event.payload.containsKey('wornCollectibleCenterColor')
                          ? parsed.wornCollectibleCenterColor
                          : existing.wornCollectibleCenterColor,
                  wornCollectibleEdgeColor:
                      event.payload.containsKey('wornCollectibleEdgeColor')
                          ? parsed.wornCollectibleEdgeColor
                          : existing.wornCollectibleEdgeColor,
                  wornCollectiblePatternColor:
                      event.payload.containsKey('wornCollectiblePatternColor')
                          ? parsed.wornCollectiblePatternColor
                          : existing.wornCollectiblePatternColor,
                  wornCollectibleTextColor:
                      event.payload.containsKey('wornCollectibleTextColor')
                          ? parsed.wornCollectibleTextColor
                          : existing.wornCollectibleTextColor,
                  wornCollectibleFromStatus:
                      event.payload.containsKey('wornCollectibleFromStatus')
                          ? parsed.wornCollectibleFromStatus
                          : existing.wornCollectibleFromStatus,
                  isScam: event.payload.containsKey('isScam')
                      ? parsed.isScam
                      : existing.isScam,
                  isFake: event.payload.containsKey('isFake')
                      ? parsed.isFake
                      : existing.isFake,
                  starsRatingLevel: event.payload.containsKey('starsRatingLevel')
                      ? parsed.starsRatingLevel
                      : existing.starsRatingLevel,
                  starsRatingStars: event.payload.containsKey('starsRatingStars')
                      ? parsed.starsRatingStars
                      : existing.starsRatingStars,
                  starsRatingThisLevelStars:
                      event.payload.containsKey('starsRatingThisLevelStars')
                          ? parsed.starsRatingThisLevelStars
                          : existing.starsRatingThisLevelStars,
                  starsRatingNextStars:
                      event.payload.containsKey('starsRatingNextStars')
                          ? parsed.starsRatingNextStars
                          : existing.starsRatingNextStars,
                  starsRatingPendingLevel:
                      event.payload.containsKey('starsRatingPendingLevel')
                          ? parsed.starsRatingPendingLevel
                          : existing.starsRatingPendingLevel,
                  starsRatingPendingStars:
                      event.payload.containsKey('starsRatingPendingStars')
                          ? parsed.starsRatingPendingStars
                          : existing.starsRatingPendingStars,
                  starsRatingPendingNextStars:
                      event.payload.containsKey('starsRatingPendingNextStars')
                          ? parsed.starsRatingPendingNextStars
                          : existing.starsRatingPendingNextStars,
                  starsRatingPendingDate:
                      event.payload.containsKey('starsRatingPendingDate')
                          ? parsed.starsRatingPendingDate
                          : existing.starsRatingPendingDate,
                  businessWorkHoursSummary:
                      event.payload.containsKey('businessWorkHoursSummary')
                          ? parsed.businessWorkHoursSummary
                          : existing.businessWorkHoursSummary,
                  businessIsOpen: event.payload.containsKey('businessIsOpen')
                      ? parsed.businessIsOpen
                      : existing.businessIsOpen,
                  businessHoursWeek:
                      event.payload.containsKey('businessHoursWeek')
                          ? parsed.businessHoursWeek
                          : existing.businessHoursWeek,
                  businessLocationAddress:
                      event.payload.containsKey('businessLocationAddress')
                          ? parsed.businessLocationAddress
                          : existing.businessLocationAddress,
                  businessLocationLat:
                      event.payload.containsKey('businessLocationLat')
                          ? parsed.businessLocationLat
                          : existing.businessLocationLat,
                  businessLocationLon:
                      event.payload.containsKey('businessLocationLon')
                          ? parsed.businessLocationLon
                          : existing.businessLocationLon,
                  dcId: event.payload.containsKey('dcId')
                      ? parsed.dcId
                      : existing.dcId,
                  dcLocation: event.payload.containsKey('dcLocation')
                      ? parsed.dcLocation
                      : existing.dcLocation,
                  savedMusic: event.payload.containsKey('savedMusic')
                      ? parsed.savedMusic
                      : existing.savedMusic,
                );
          _profileCache[peerId] = merged;
          _peerOnline[peerId] = parsed.isOnline;
          _onlineNotifiers[peerId]?.value = (
            isOnline: parsed.isOnline,
            onlineText: _peerOnlineText[peerId] ?? parsed.subtitle,
          );
          if (merged.botCommands.isNotEmpty) {
            _botCommandsByPeer[peerId] = merged.botCommands;
          }
          if (peerId == _activePeerId) {
            _peerInfo = merged;
          }
          if (_session.selfId != 0 && peerId == _session.selfId) {
            _selfProfile = merged;
            _syncSelfEmojiStatusFromPeer(merged, event.payload);
          }
        }
        messagesTick.value++;
        _notifyPeerInfo();
        break;
      case 'dialog_meta':
        final peerId = parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          final rawCmds =
              event.payload['botCommands'] as List<dynamic>? ?? const [];
          final cmds = rawCmds
              .whereType<Map<String, dynamic>>()
              .map(BotCommandItem.fromJson)
              .where((c) => c.command.isNotEmpty)
              .toList(growable: false);
          _botCommandsByPeer[peerId] = cmds;
          _notifyComposer();
        }
        break;
      case 'profile_info':
        final profileTopicRootId = parseUint64Id(event.payload['topicRootId']);
        if (profileTopicRootId != 0) {
          break;
        }
        final profileInfo = PeerInfo.fromJson(event.payload);
        if (profileInfo.peerId != 0) {
          _profileCache[profileInfo.peerId] = profileInfo;
          _peerOnline[profileInfo.peerId] = profileInfo.isOnline;
          _onlineNotifiers[profileInfo.peerId]?.value = (
            isOnline: profileInfo.isOnline,
            onlineText: _peerOnlineText[profileInfo.peerId] ?? profileInfo.subtitle,
          );
          if (profileInfo.peerId == _activePeerId) {
            _peerInfo = profileInfo;
          }
          if (_session.selfId != 0 && profileInfo.peerId == _session.selfId) {
            _selfProfile = profileInfo;
            _syncSelfEmojiStatusFromPeer(profileInfo, event.payload);
          }
          _notifyPeerInfo();
        }
        break;
      case 'topic_info':
        _topicInfo = PeerInfo.fromJson(event.payload);
        _notifyPeerInfo();
        break;
      case 'deeplink_action':
      case 'chat_invite_info':
      case 'deeplink_unique_gift':
        final prev = deeplinkEventNotifier.value;
        deeplinkEventNotifier.value = (
          seq: prev.seq + 1,
          kind: event.kind,
          payload: event.payload,
        );
        break;
      case 'avatar_cleared':
        final clearedPeerId = parseUint64Id(event.payload['peerId']);
        if (clearedPeerId != 0) {
          _avatarBytes.remove(clearedPeerId);
          _requestedAvatarAt.remove(clearedPeerId);
          _avatarNotifiers[clearedPeerId]?.value++;
        }
        break;
      case 'peer_photos':
        final peerId = parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          final raw = event.payload['photos'] as List<dynamic>? ?? const [];
          _peerPhotos[peerId] = raw
              .whereType<Map<String, dynamic>>()
              .map(PeerPhotoItem.fromJson)
              .where((p) => p.photoId != 0)
              .toList(growable: false);
          peerPhotosTick.value++;
          _emitListeners();
        }
        break;
      case 'collectible_info':
        final info = CollectibleFragmentInfo.fromJson(event.payload);
        if (info.entity.isNotEmpty) {
          _collectibleInfoCache[info.entity] = info;
          collectibleInfoTick.value++;
        }
        break;
      case 'unique_gift_value_info':
        final info = UniqueGiftValueInfo.fromJson(event.payload);
        if (info.slug.isNotEmpty) {
          _uniqueGiftValueCache[info.slug] = info;
          uniqueGiftValueTick.value++;
        }
        break;
      case 'common_groups':
        final rawPid = event.payload['peerId'];
        final peerId = parseUint64Id(rawPid);
        if (peerId != 0) {
          final raw = event.payload['groups'] as List<dynamic>? ??
              event.payload['items'] as List<dynamic>? ??
              const [];
          _commonGroupsCache[peerId] = raw
              .whereType<Map<String, dynamic>>()
              .map(CommonGroupItem.fromJson)
              .toList(growable: false);
          _notifyPeerInfo();
        }
        break;
      case 'qr_encoded':
        final qr = EncodedQrData.fromJson(event.payload);
        if (qr.text.isNotEmpty) {
          _qrCache[qr.text] = qr;
          _notifyPeerInfo();
        }
        break;
      case 'peer_status':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          final isOnline = event.payload['isOnline'] as bool? ?? false;
          final onlineText = event.payload['onlineText'] as String? ?? '';
          if (_peerOnline[peerId] != isOnline ||
              _peerOnlineText[peerId] != onlineText) {
            _peerOnline[peerId] = isOnline;
            _peerOnlineText[peerId] = onlineText;
            _onlineNotifiers[peerId]?.value = (
              isOnline: isOnline,
              onlineText: onlineText,
            );
          }
        }
        break;
      case 'typing_update':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          final rawTyping = event.payload['typingText'];
          final typingText = rawTyping is String ? rawTyping : '';
          if (_peerTyping[peerId] != typingText) {
            _peerTyping[peerId] = typingText;
            _typingNotifiers[peerId]?.value = typingText;
          }
        }
        break;
      case 'global_search_results':
        final raw = event.payload['results'];
        _globalSearchResults = raw is List
            ? raw
                .whereType<Map<String, dynamic>>()
                .map(GlobalSearchPeer.fromJson)
                .toList(growable: false)
            : const <GlobalSearchPeer>[];
        _notifyDialogs();
        break;
      case 'chat_search_results':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        if (peerId == _activePeerId) {
          final raw = event.payload['messages'];
          _chatSearchResults = raw is List
              ? raw
                  .whereType<Map<String, dynamic>>()
                  .map(ChatMessage.fromJson)
                  .toList(growable: false)
              : const <ChatMessage>[];
          _notifyMessages();
        }
        break;
      case 'shared_media':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        final topicId = parseUint64Id(event.payload['topicRootId']);
        final rawKind = event.payload['kind'];
        final kind = rawKind is String ? rawKind : 'photos';
        if (peerId != 0) {
          final raw = event.payload['messages'];
          final parsed = raw is List
              ? raw
                  .whereType<Map<String, dynamic>>()
                  .map(ChatMessage.fromJson)
                  .toList(growable: false)
              : const <ChatMessage>[];
          if (topicId > 0) {
            final tKey = '$peerId:$topicId:$kind';
            final fullCnt =
                (event.payload['fullCount'] as num?)?.toInt() ?? parsed.length;
            _topicSharedMedia[tKey] = parsed;
            _topicSharedMediaCounts[tKey] = fullCnt;
            _notifyPeerInfo();
            break;
          }
          final key = '$peerId:$kind';
          final existing = _sharedMedia[key];
          if (parsed.isEmpty && existing != null && existing.isNotEmpty) {
            break;
          }
          _sharedMedia[key] = parsed;
          _notifyPeerInfo();
        }
        break;
      case 'edit_history':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        final msgId =
            parseUint64Id(event.payload['msgId']);
        if (peerId != 0 && msgId > 0) {
          final raw = event.payload['entries'];
          _editHistory['$peerId:$msgId'] = raw is List
              ? raw
                  .whereType<Map<String, dynamic>>()
                  .map(EditHistoryEntry.fromJson)
                  .toList(growable: false)
              : const <EditHistoryEntry>[];
          _notifyMessages();
        }
        break;
      case 'global_search_tabbed_results':
        final rawTab = event.payload['tab'];
        final tab = rawTab is String ? rawTab : 'all';
        final rawQuery = event.payload['query'];
        final query = rawQuery is String ? rawQuery : '';
        final append = event.payload['append'] == true;
        if (tab != _globalSearchTab || query.trim() != _globalSearchQuery.trim()) {
          return true;
        }
        final raw = event.payload['items'];
        final parsed = raw is List
            ? raw
                .whereType<Map<String, dynamic>>()
                .map(GlobalSearchMessageItem.fromJson)
                .toList(growable: false)
            : const <GlobalSearchMessageItem>[];
        _globalSearchLoading = false;
        _globalSearchHasMore = event.payload['hasMore'] == true;
        _globalSearchNextRate =
            (event.payload['nextRate'] as num?)?.toInt() ?? 0;
        _globalSearchNextPeerId =
            parseUint64Id(event.payload['nextOffsetPeerId']);
        _globalSearchNextMsgId =
            parseUint64Id(event.payload['nextOffsetId']);
        _globalSearchError = event.payload['error'] as String? ?? '';
        if (append) {
          _globalSearchTabbedItems = <GlobalSearchMessageItem>[
            ..._globalSearchTabbedItems,
            ...parsed,
          ];
        } else {
          _globalSearchTabbedItems = parsed;
        }
        _notifyDialogs();
        break;
      case 'send_as_peers':
        final peerId = parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          if (event.payload.containsKey('peers') ||
              event.payload.containsKey('items')) {
            final rawPeers = event.payload['peers'] as List<dynamic>? ??
                event.payload['items'] as List<dynamic>? ??
                const [];
            _sendAsPeersByPeer[peerId] = rawPeers
                .whereType<Map<String, dynamic>>()
                .map(SendAsPeerItem.fromJson)
                .toList(growable: false);
          }
          if (event.payload.containsKey('chosenPeerId') ||
              event.payload.containsKey('chosen')) {
            _sendAsChosenByPeer[peerId] = parseUint64Id(
              event.payload['chosenPeerId'] ?? event.payload['chosen'],
            );
          }
        }
        final sendAsOk = event.payload['ok'] as bool? ?? true;
        final sendAsErr = event.payload['error'] as String? ?? '';
        if (!sendAsOk && sendAsErr.isNotEmpty) {
          showToast(sendAsErr);
        }
        _notifyComposer();
        break;
      case 'message_read_participants':
        final rawParticipants =
            event.payload['readers'] as List<dynamic>? ??
                event.payload['participants'] as List<dynamic>? ??
                event.payload['items'] as List<dynamic>? ??
                const [];
        _readParticipants = rawParticipants
            .whereType<Map<String, dynamic>>()
            .map(MessageReadParticipantItem.fromJson)
            .toList(growable: false);
        _readParticipantsLoading = false;
        final rpErr = event.payload['error'] as String? ?? '';
        if (rpErr.isNotEmpty) {
          showToast(rpErr);
        }
        _notifyMessages();
        break;
      case 'poll_voters':
        final msgId = parseUint64Id(event.payload['msgId']);
        final optionHex = event.payload['optionHex'] as String? ?? '';
        final rawVoters = event.payload['voters'] as List<dynamic>? ?? const [];
        if (msgId != 0) {
          _pollVoters['$msgId:$optionHex'] = rawVoters
              .whereType<Map<String, dynamic>>()
              .map(PollVoterItem.fromJson)
              .toList(growable: false);
          _notifyMessages();
        }
        break;
      case 'inline_bot_results':
        final wasAppending = _inlineBotAppending;
        _inlineBotAppending = false;
        final incoming = InlineBotResultsState.fromJson(event.payload);
        if (wasAppending &&
            incoming.error.isEmpty &&
            incoming.peerId == _inlineBotResults.peerId &&
            incoming.botUsername == _inlineBotResults.botUsername &&
            incoming.query == _inlineBotResults.query &&
            _inlineBotResults.results.isNotEmpty) {
          final seen = _inlineBotResults.results.map((r) => r.id).toSet();
          final merged = <InlineBotResultItem>[
            ..._inlineBotResults.results,
            ...incoming.results.where((r) => r.id.isEmpty || !seen.contains(r.id)),
          ];
          _inlineBotResults = InlineBotResultsState(
            peerId: incoming.peerId,
            botId: incoming.botId,
            queryId: incoming.queryId,
            botUsername: incoming.botUsername,
            query: incoming.query,
            nextOffset: incoming.nextOffset,
            isGallery: incoming.isGallery,
            switchPmText: incoming.switchPmText,
            switchPmParam: incoming.switchPmParam,
            results: merged,
            loading: false,
            error: incoming.error,
          );
        } else {
          _inlineBotResults = incoming;
        }
        if (_inlineBotResults.error.isNotEmpty) {
          showToast(_inlineBotResults.error);
        }
        _notifyComposer();
        break;
      case 'chat_translation_state':
        final peerId = parseUint64Id(event.payload['peerId']);
        final enabled = event.payload['enabled'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        if (err.isNotEmpty) {
          showToast(err);
        }
        if (peerId != 0) {
          _chatTranslationEnabled[peerId] = enabled;
          if (!enabled) {
            final prefix = '$peerId:';
            _chatTranslatedMessages.removeWhere((k, _) => k.startsWith(prefix));
          }
        }
        if (enabled && peerId != 0) {
          final rawMap = event.payload['translations'];
          if (rawMap is Map<String, dynamic>) {
            rawMap.forEach((k, v) {
              final msgId = parseUint64Id(k);
              final txt = v?.toString() ?? '';
              if (msgId != 0 && txt.isNotEmpty) {
                _chatTranslatedMessages['$peerId:$msgId'] = txt;
              }
            });
          } else if (rawMap is List<dynamic>) {
            for (final item in rawMap.whereType<Map<String, dynamic>>()) {
              final msgId = parseUint64Id(item['msgId']);
              final txt = item['text'] as String? ?? '';
              if (msgId != 0 && txt.isNotEmpty) {
                _chatTranslatedMessages['$peerId:$msgId'] = txt;
              }
            }
          }
        }
        _notifyMessages();
        break;
      case 'paid_media_unlocked':
        final ok = event.payload['ok'] as bool? ?? false;
        final peerId = parseUint64Id(event.payload['peerId']);
        final msgId = parseUint64Id(event.payload['msgId']);
        final err = event.payload['error'] as String? ?? '';
        if (!ok) {
          if (err.isNotEmpty) {
            showToast(err);
          }
        } else if (peerId != 0 && msgId != 0) {
          var updated = false;
          _messages = _messages.map((m) {
            if (m.peerId == peerId && m.msgId == msgId && m.paidMedia != null) {
              updated = true;
              return m.copyWith(
                paidMedia: m.paidMedia!.copyWith(unlocked: true),
              );
            }
            return m;
          }).toList(growable: false);
          if (updated) {
            _notifyMessages();
          }
        }
        break;
      case 'username_resolved':
        final payload = <String, dynamic>{
          ...event.payload,
          'seq': ++_resolvedUsernameSeq,
        };
        final rawPeer = event.payload['peer'];
        if (rawPeer is Map) {
          final info = PeerInfo.fromJson(Map<String, dynamic>.from(rawPeer));
          if (info.peerId != 0) {
            _profileCache[info.peerId] = info;
          }
        } else if (event.payload['peerId'] != null &&
            event.payload.containsKey('title')) {
          final info = PeerInfo.fromJson(event.payload);
          if (info.peerId != 0) {
            _profileCache[info.peerId] = info;
          }
        }
        resolvedUsernameNotifier.value =
            Map<String, dynamic>.unmodifiable(payload);
        _emitListeners();
        break;
      default:
        return false;
    }
    return true;
  }

  List<int> get mruPeers => List<int>.unmodifiable(_mruPeers);

  String get dialogSearch => _dialogSearch;

  int get activePeerId => _activePeerId;

  int get activeForumPeerId => _activeForumPeerId;

  PeerInfo? profileFor(int peerId) => _profileCache[peerId];

  List<CommonGroupItem> commonGroupsFor(int peerId) =>
      _commonGroupsCache[peerId] ?? const <CommonGroupItem>[];

  EncodedQrData? encodedQrFor(String text) => _qrCache[text];

  PeerInfo? get peerInfo => _peerInfo;

  bool isPeerOnline(int peerId, {bool fallback = false}) =>
      _peerOnline[peerId] ?? fallback;

  String onlineTextFor(int peerId, {String fallback = ''}) =>
      _peerOnlineText[peerId] ?? fallback;

  String typingFor(int peerId, {String fallback = ''}) =>
      _peerTyping[peerId] ?? fallback;

  List<GlobalSearchPeer> get globalSearchResults => _globalSearchResults;

  List<ChatMessage> get chatSearchResults => _chatSearchResults;

  bool get inChatSearchOpen => _inChatSearchOpen;

  String get inChatSearchQuery => _inChatSearchQuery;

  List<PeerPhotoItem> peerPhotosFor(int peerId) =>
      _peerPhotos[peerId] ?? const <PeerPhotoItem>[];

  void loadPeerPhotos(int peerId) {
    if (peerId == 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'load_peer_photos',
      'peerId': ChatStore._u64(peerId),
    });
  }

  Uint8List? peerPhotoBytesFor(int peerId, int photoId) =>
      _peerPhotoBytes['$peerId:$photoId'];

  void deleteProfilePhoto(int photoId) {
    if (photoId == 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'delete_profile_photo',
      'photoId': ChatStore._u64(photoId),
    });
  }

  void setMainProfilePhoto(int photoId) {
    if (photoId == 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'set_main_photo',
      'photoId': ChatStore._u64(photoId),
    });
  }

  CollectibleFragmentInfo? collectibleInfoFor(String entity) =>
      _collectibleInfoCache[entity.trim()];

  void requestCollectibleInfo(int ownerPeerId, String entity) {
    final key = entity.trim();
    if (key.isEmpty) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'get_collectible_info',
      'arg1': key,
      'peerId': ChatStore._u64(ownerPeerId),
    });
  }

  List<SendAsPeerItem> sendAsPeersFor(int peerId) =>
      _sendAsPeersByPeer[peerId] ?? const <SendAsPeerItem>[];

  int sendAsChosenFor(int peerId) => _sendAsChosenByPeer[peerId] ?? 0;

  String get globalSearchTab => _globalSearchTab;

  String get globalSearchQuery => _globalSearchQuery;

  List<GlobalSearchMessageItem> get globalSearchTabbedItems =>
      _globalSearchTabbedItems;

  bool get globalSearchLoading => _globalSearchLoading;

  bool get globalSearchHasMore => _globalSearchHasMore;

  String get globalSearchError => _globalSearchError;

  List<PollVoterItem> pollVotersFor(int msgId, String optionHex) =>
      _pollVoters['$msgId:$optionHex'] ?? const <PollVoterItem>[];

  InlineBotResultsState get inlineBotResults => _inlineBotResults;

  int get activeSavedSublistPeerId => _activeSavedSublistPeerId;

  int get popoutPeerId => _popoutPeerId;

  List<BotCommandItem> get botCommands =>
      _botCommandsByPeer[_activePeerId] ??
      (_peerInfo?.botCommands ?? const <BotCommandItem>[]);

  List<BotCommandItem> botCommandsFor(int peerId) =>
      _botCommandsByPeer[peerId] ??
      (_profileCache[peerId]?.botCommands ?? const <BotCommandItem>[]);
}
