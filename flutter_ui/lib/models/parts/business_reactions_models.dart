part of '../chat_models.dart';

class BusinessStateData {
  const BusinessStateData({
    this.isPremium = false,
    this.locationAddress = '',
    this.locationHasPoint = false,
    this.locationLat = 0.0,
    this.locationLon = 0.0,
    this.hoursTimezoneId = '',
    this.hoursOpenNow = false,
    this.hoursWeekly = const <Map<String, dynamic>>[],
    this.greetingLoaded = false,
    this.greetingEnabled = false,
    this.greetingText = '',
    this.greetingNoActivityDays = 0,
    this.greetingShortcutId = 0,
    this.greetingRecipients = const <String, dynamic>{},
    this.awayLoaded = false,
    this.awayEnabled = false,
    this.awayText = '',
    this.awayScheduleType = 0,
    this.awayScheduleMode = '',
    this.awayStartDate = 0,
    this.awayEndDate = 0,
    this.awayShortcutId = 0,
    this.awayOfflineOnly = false,
    this.awayRecipients = const <String, dynamic>{},
    this.quickReplies = const <Map<String, dynamic>>[],
    this.chatbots = const <String, dynamic>{},
    this.bots = const <Map<String, dynamic>>[],
    this.chatLinks = const <Map<String, dynamic>>[],
    this.introTitle = '',
    this.introDescription = '',
    this.introStickerDocId = 0,
    this.folderTags = false,
    this.loading = false,
    this.error = '',
  });

  const BusinessStateData.initial() : this();

  factory BusinessStateData.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> mapList(Object? raw) {
      if (raw is! List) {
        return const <Map<String, dynamic>>[];
      }
      return raw
          .whereType<Map<String, dynamic>>()
          .map((e) => Map<String, dynamic>.unmodifiable(e))
          .toList(growable: false);
    }

    Map<String, dynamic> mapObj(Object? raw) {
      if (raw is! Map) {
        return const <String, dynamic>{};
      }
      return Map<String, dynamic>.unmodifiable(
        raw.map((k, v) => MapEntry('$k', v)),
      );
    }

    final hoursObj = mapObj(json['hours']);
    final locObj = mapObj(json['location']);
    final introObj = mapObj(json['intro']);
    final awayObj = mapObj(json['away']);
    final greetObj = mapObj(json['greeting']);
    final botsObj = mapObj(json['chatbots']);

    final schedType = (awayObj['scheduleType'] as num?)?.toInt() ?? 0;
    final awayMode = (json['awayScheduleMode'] as String?) ??
        switch (schedType) {
          1 => 'always',
          2 => 'outside_hours',
          3 => 'custom',
          _ => 'never',
        };

    final legacyBots = mapList(json['bots']);
    final botIdStr = botsObj['botId']?.toString() ?? '0';
    final botUsername = botsObj['botUsername'] as String? ?? '';
    final botName = botsObj['botName'] as String? ?? '';
    final resolvedBots = legacyBots.isNotEmpty
        ? legacyBots
        : ((botIdStr != '0' && botIdStr.isNotEmpty) || botUsername.isNotEmpty)
            ? <Map<String, dynamic>>[
                Map<String, dynamic>.unmodifiable(<String, dynamic>{
                  'botId': botIdStr,
                  'username': botUsername,
                  'title': botName,
                  'permissionsMask':
                      (botsObj['permissionsMask'] as num?)?.toInt() ?? 0,
                }),
              ]
            : const <Map<String, dynamic>>[];

    return BusinessStateData(
      isPremium: json['isPremium'] as bool? ?? false,
      locationAddress: (locObj['address'] as String?) ??
          (json['locationAddress'] as String?) ??
          '',
      locationHasPoint: (locObj['hasPoint'] as bool?) ?? false,
      locationLat: (locObj['lat'] as num?)?.toDouble() ??
          (json['locationLat'] as num?)?.toDouble() ??
          0.0,
      locationLon: (locObj['lon'] as num?)?.toDouble() ??
          (json['locationLon'] as num?)?.toDouble() ??
          0.0,
      hoursTimezoneId: (hoursObj['timezoneId'] as String?) ??
          (json['hoursTimezoneId'] as String?) ??
          '',
      hoursOpenNow: json['hoursOpenNow'] as bool? ?? false,
      hoursWeekly: hoursObj.isNotEmpty
          ? mapList(hoursObj['intervals'])
          : mapList(json['hoursWeekly']),
      greetingLoaded: greetObj['loaded'] as bool? ?? false,
      greetingEnabled: (greetObj['enabled'] as bool?) ??
          (json['greetingEnabled'] as bool?) ??
          false,
      greetingText: json['greetingText'] as String? ?? '',
      greetingNoActivityDays:
          (greetObj['noActivityDays'] as num?)?.toInt() ??
              (json['greetingNoActivityDays'] as num?)?.toInt() ??
              0,
      greetingShortcutId: (greetObj['shortcutId'] as num?)?.toInt() ?? 0,
      greetingRecipients: mapObj(greetObj['recipients']),
      awayLoaded: awayObj['loaded'] as bool? ?? false,
      awayEnabled: (awayObj['enabled'] as bool?) ??
          (json['awayEnabled'] as bool?) ??
          false,
      awayText: json['awayText'] as String? ?? '',
      awayScheduleType: schedType,
      awayScheduleMode: awayMode,
      awayStartDate: (awayObj['customStart'] as num?)?.toInt() ??
          (json['awayStartDate'] as num?)?.toInt() ??
          0,
      awayEndDate: (awayObj['customEnd'] as num?)?.toInt() ??
          (json['awayEndDate'] as num?)?.toInt() ??
          0,
      awayShortcutId: (awayObj['shortcutId'] as num?)?.toInt() ?? 0,
      awayOfflineOnly: (awayObj['offlineOnly'] as bool?) ??
          (json['awayOfflineOnly'] as bool?) ??
          false,
      awayRecipients: mapObj(awayObj['recipients']),
      quickReplies: mapList(json['shortcuts'] ?? json['quickReplies']),
      chatbots: botsObj,
      bots: resolvedBots,
      chatLinks: mapList(json['chatLinks']),
      introTitle: (introObj['title'] as String?) ??
          (json['introTitle'] as String?) ??
          '',
      introDescription: (introObj['description'] as String?) ??
          (json['introDescription'] as String?) ??
          '',
      introStickerDocId: parseUint64Id(
        introObj['stickerDocId'] ?? json['introStickerDocId'],
      ),
      folderTags: _parseBool(json['folderTags']),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final bool isPremium;
  final String locationAddress;
  final bool locationHasPoint;
  final double locationLat;
  final double locationLon;
  final String hoursTimezoneId;
  final bool hoursOpenNow;
  final List<Map<String, dynamic>> hoursWeekly;
  final bool greetingLoaded;
  final bool greetingEnabled;
  final String greetingText;
  final int greetingNoActivityDays;
  final int greetingShortcutId;
  final Map<String, dynamic> greetingRecipients;
  final bool awayLoaded;
  final bool awayEnabled;
  final String awayText;
  final int awayScheduleType;
  final String awayScheduleMode;
  final int awayStartDate;
  final int awayEndDate;
  final int awayShortcutId;
  final bool awayOfflineOnly;
  final Map<String, dynamic> awayRecipients;
  final List<Map<String, dynamic>> quickReplies;
  final Map<String, dynamic> chatbots;
  final List<Map<String, dynamic>> bots;
  final List<Map<String, dynamic>> chatLinks;
  final String introTitle;
  final String introDescription;
  final int introStickerDocId;
  final bool folderTags;
  final bool loading;
  final String error;
}

class SpellcheckDictItem {
  const SpellcheckDictItem({
    this.id = 0,
    this.locale = '',
    this.name = '',
    this.installed = false,
    this.downloaded = false,
    this.isSystem = false,
    this.downloading = false,
    this.enabled = false,
    this.sizeBytes = 0,
  });

  factory SpellcheckDictItem.fromJson(Map<String, dynamic> json) {
    final isSystem = (json['isSystem'] as bool?) ??
        (json['system'] as bool?) ??
        false;
    final downloaded = json['downloaded'] as bool? ?? false;
    final exists = json['exists'] as bool? ?? false;
    return SpellcheckDictItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      locale: json['locale'] as String? ?? '',
      name: (json['name'] as String?) ?? (json['title'] as String?) ?? '',
      installed: (json['installed'] as bool?) ??
          (exists || downloaded || isSystem),
      downloaded: downloaded,
      isSystem: isSystem,
      downloading: json['downloading'] as bool? ?? false,
      enabled: json['enabled'] as bool? ?? false,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ??
          (json['size'] as num?)?.toInt() ??
          0,
    );
  }

  final int id;
  final String locale;
  final String name;
  final bool installed;
  final bool downloaded;
  final bool isSystem;
  final bool downloading;
  final bool enabled;
  final int sizeBytes;

  String get title => name;
}

class SpellcheckStateData {
  const SpellcheckStateData({
    this.enabled = true,
    this.autoDownload = true,
    this.isSystem = false,
    this.enabledLangs = const <int>[],
    this.activeLocales = const <String>[],
    this.dicts = const <SpellcheckDictItem>[],
    this.loading = false,
    this.error = '',
  });

  const SpellcheckStateData.initial() : this();

  factory SpellcheckStateData.fromJson(Map<String, dynamic> json) {
    final rawLangs = json['enabledLangs'] as List<dynamic>? ?? const [];
    final rawActive = json['activeLocales'] as List<dynamic>? ?? const [];
    final rawDicts = json['dictionaries'] as List<dynamic>? ??
        json['dicts'] as List<dynamic>? ??
        const [];
    return SpellcheckStateData(
      enabled: json['enabled'] as bool? ?? true,
      autoDownload: json['autoDownload'] as bool? ?? true,
      isSystem: (json['isSystem'] as bool?) ??
          (json['system'] as bool?) ??
          false,
      enabledLangs: rawLangs
          .whereType<num>()
          .map((e) => e.toInt())
          .toList(growable: false),
      activeLocales:
          rawActive.map((e) => e.toString()).toList(growable: false),
      dicts: rawDicts
          .whereType<Map<String, dynamic>>()
          .map(SpellcheckDictItem.fromJson)
          .toList(growable: false),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final bool enabled;
  final bool autoDownload;
  final bool isSystem;
  final List<int> enabledLangs;
  final List<String> activeLocales;
  final List<SpellcheckDictItem> dicts;
  final bool loading;
  final String error;
}

class HotkeyItem {
  const HotkeyItem({
    this.command = '',
    this.label = '',
    this.keys = const <String>[],
    this.defaultKeys = const <String>[],
    this.isCustom = false,
  });

  factory HotkeyItem.fromJson(Map<String, dynamic> json) {
    List<String> parseKeys(Object? raw) {
      if (raw is List) {
        return raw
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList(growable: false);
      }
      if (raw is String && raw.trim().isNotEmpty) {
        return <String>[raw.trim()];
      }
      return const <String>[];
    }

    final keys = parseKeys(json['keys']);
    final defaultKeys = parseKeys(json['defaultKeys']);
    bool listsDiffer(List<String> a, List<String> b) {
      if (a.length != b.length) return true;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return true;
      }
      return false;
    }

    return HotkeyItem(
      command: json['command'] as String? ?? '',
      label: json['label'] as String? ?? '',
      keys: keys,
      defaultKeys: defaultKeys,
      isCustom: (json['isCustom'] as bool?) ?? listsDiffer(keys, defaultKeys),
    );
  }

  final String command;
  final String label;
  final List<String> keys;
  final List<String> defaultKeys;
  final bool isCustom;

  String get primaryKey => keys.isNotEmpty ? keys.first : '';
  String get keysText => keys.join(', ');
  String get defaultKeysText => defaultKeys.join(', ');
}

class AyuPeerOverrideItem {
  const AyuPeerOverrideItem({
    this.peerId = 0,
    this.peerTitle = '',
    this.customTitle = '',
    this.hidden = false,
  });

  factory AyuPeerOverrideItem.fromJson(Map<String, dynamic> json) {
    return AyuPeerOverrideItem(
      peerId: parseUint64Id(json['peerId']),
      peerTitle: (json['peerTitle'] as String?) ??
          (json['title'] as String?) ??
          '',
      customTitle: json['customTitle'] as String? ?? '',
      hidden: json['hidden'] as bool? ?? false,
    );
  }

  final int peerId;
  final String peerTitle;
  final String customTitle;
  final bool hidden;

  String get modeLabel {
    if (hidden && customTitle.isNotEmpty) {
      return 'Hidden · Renamed "$customTitle"';
    }
    if (hidden) {
      return 'Hidden';
    }
    if (customTitle.isNotEmpty) {
      return 'Renamed "$customTitle"';
    }
    return '';
  }
}

class MessagePeerReactionItem {
  const MessagePeerReactionItem({
    required this.peerId,
    required this.title,
    this.username = '',
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
    this.reactionEmoji = '',
    this.reactionDocId = 0,
    this.date = 0,
    this.isBig = false,
    this.isUnread = false,
  });

  factory MessagePeerReactionItem.fromJson(Map<String, dynamic> json) {
    return MessagePeerReactionItem(
      peerId: parseUint64Id(json['peerId']),
      title: _parseString(json['title'] ?? json['name']),
      username: _parseString(json['username']),
      colorIndex: _parseInt(json['colorIndex']),
      initials: _parseString(json['initials'], '?'),
      hasAvatar: _parseBool(json['hasAvatar']),
      reactionEmoji: _parseString(
          json['reactionEmoji'] ?? json['emoji'] ?? json['reaction']),
      reactionDocId: parseUint64Id(
          json['reactionDocId'] ?? json['customId'] ?? json['customEmojiId']),
      date: _parseInt(json['date']),
      isBig: _parseBool(json['isBig']),
      isUnread: _parseBool(json['isUnread']),
    );
  }

  final int peerId;
  final String title;
  final String username;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final String reactionEmoji;
  final int reactionDocId;
  final int date;
  final bool isBig;
  final bool isUnread;
}

class MessageReactionsListState {
  const MessageReactionsListState({
    this.peerId = 0,
    this.msgId = 0,
    this.reactionEmoji = '',
    this.reactionDocId = 0,
    this.totalCount = 0,
    this.nextOffset = '',
    this.hasMore = false,
    this.items = const <MessagePeerReactionItem>[],
    this.error = '',
  });

  const MessageReactionsListState.empty() : this();

  factory MessageReactionsListState.fromJson(Map<String, dynamic> json) {
    final rawItems =
        _parseList(json['items'] ?? json['reactions'] ?? json['reactors']);
    final nextOffset = _parseString(json['nextOffset']);
    return MessageReactionsListState(
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      reactionEmoji: _parseString(
          json['reactionEmoji'] ?? json['emoji'] ?? json['reaction']),
      reactionDocId: parseUint64Id(
          json['reactionDocId'] ?? json['customId'] ?? json['customEmojiId']),
      totalCount: _parseInt(json['totalCount'] ?? json['count']),
      nextOffset: nextOffset,
      hasMore: _parseBool(json['hasMore'], nextOffset.isNotEmpty),
      items: rawItems
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(MessagePeerReactionItem.fromJson)
          .where((item) => item.peerId != 0)
          .toList(growable: false),
      error: _parseString(json['error']),
    );
  }

  final int peerId;
  final int msgId;
  final String reactionEmoji;
  final int reactionDocId;
  final int totalCount;
  final String nextOffset;
  final bool hasMore;
  final List<MessagePeerReactionItem> items;
  final String error;

  MessageReactionsListState copyWith({
    String? reactionEmoji,
    int? reactionDocId,
    int? totalCount,
    String? nextOffset,
    bool? hasMore,
    List<MessagePeerReactionItem>? items,
    String? error,
  }) {
    return MessageReactionsListState(
      peerId: peerId,
      msgId: msgId,
      reactionEmoji: reactionEmoji ?? this.reactionEmoji,
      reactionDocId: reactionDocId ?? this.reactionDocId,
      totalCount: totalCount ?? this.totalCount,
      nextOffset: nextOffset ?? this.nextOffset,
      hasMore: hasMore ?? this.hasMore,
      items: items ?? this.items,
      error: error ?? this.error,
    );
  }
}

class StickerSetPreviewState {
  const StickerSetPreviewState({
    this.setId = 0,
    this.accessHash = 0,
    this.title = '',
    this.shortName = '',
    this.thumbDocId = 0,
    this.count = 0,
    this.isInstalled = false,
    this.isArchived = false,
    this.isOfficial = false,
    this.isEmoji = false,
    this.isMasks = false,
    this.stickers = const <StickerEntry>[],
    this.error = '',
  });

  const StickerSetPreviewState.empty() : this();

  factory StickerSetPreviewState.fromJson(Map<String, dynamic> json) {
    final rawStickers = _parseList(json['stickers'] ?? json['items']);
    final stickers = rawStickers
        .map(_parseMap)
        .whereType<Map<String, dynamic>>()
        .map(StickerEntry.fromJson)
        .where((s) => s.docId != 0)
        .toList(growable: false);
    return StickerSetPreviewState(
      setId: parseUint64Id(json['setId'] ?? json['id']),
      accessHash: parseUint64Id(json['accessHash']),
      title: _parseString(json['title']),
      shortName: _parseString(json['shortName']),
      thumbDocId: parseUint64Id(json['thumbDocId']),
      count: _parseInt(json['count'], stickers.length),
      isInstalled: _parseBool(json['isInstalled'] ?? json['installed']),
      isArchived: _parseBool(json['isArchived'] ?? json['archived']),
      isOfficial: _parseBool(json['isOfficial'] ?? json['official']),
      isEmoji: _parseBool(json['isEmoji']),
      isMasks: _parseBool(json['isMasks']),
      stickers: stickers,
      error: _parseString(json['error']),
    );
  }

  final int setId;
  final int accessHash;
  final String title;
  final String shortName;
  final int thumbDocId;
  final int count;
  final bool isInstalled;
  final bool isArchived;
  final bool isOfficial;
  final bool isEmoji;
  final bool isMasks;
  final List<StickerEntry> stickers;
  final String error;

  StickerSetPreviewState copyWith({
    bool? isInstalled,
    bool? isArchived,
    String? error,
  }) {
    return StickerSetPreviewState(
      setId: setId,
      accessHash: accessHash,
      title: title,
      shortName: shortName,
      thumbDocId: thumbDocId,
      count: count,
      isInstalled: isInstalled ?? this.isInstalled,
      isArchived: isArchived ?? this.isArchived,
      isOfficial: isOfficial,
      isEmoji: isEmoji,
      isMasks: isMasks,
      stickers: stickers,
      error: error ?? this.error,
    );
  }
}

class StickerSetSearchResultItem {
  const StickerSetSearchResultItem({
    required this.setId,
    this.accessHash = 0,
    required this.title,
    this.shortName = '',
    this.thumbDocId = 0,
    this.count = 0,
    this.isInstalled = false,
    this.isOfficial = false,
    this.isEmoji = false,
    this.covers = const <StickerEntry>[],
  });

  factory StickerSetSearchResultItem.fromJson(Map<String, dynamic> json) {
    final rawCovers = _parseList(json['covers'] ?? json['stickers']);
    final covers = rawCovers
        .map(_parseMap)
        .whereType<Map<String, dynamic>>()
        .map(StickerEntry.fromJson)
        .where((s) => s.docId != 0)
        .toList(growable: false);
    return StickerSetSearchResultItem(
      setId: parseUint64Id(json['setId'] ?? json['id']),
      accessHash: parseUint64Id(json['accessHash']),
      title: _parseString(json['title']),
      shortName: _parseString(json['shortName']),
      thumbDocId: parseUint64Id(json['thumbDocId']),
      count: _parseInt(json['count'], covers.length),
      isInstalled: _parseBool(json['isInstalled'] ?? json['installed']),
      isOfficial: _parseBool(json['isOfficial']),
      isEmoji: _parseBool(json['isEmoji']),
      covers: covers,
    );
  }

  final int setId;
  final int accessHash;
  final String title;
  final String shortName;
  final int thumbDocId;
  final int count;
  final bool isInstalled;
  final bool isOfficial;
  final bool isEmoji;
  final List<StickerEntry> covers;

  StickerSetSearchResultItem copyWith({bool? isInstalled}) {
    return StickerSetSearchResultItem(
      setId: setId,
      accessHash: accessHash,
      title: title,
      shortName: shortName,
      thumbDocId: thumbDocId,
      count: count,
      isInstalled: isInstalled ?? this.isInstalled,
      isOfficial: isOfficial,
      isEmoji: isEmoji,
      covers: covers,
    );
  }
}

class MessageEffectItem {
  const MessageEffectItem({
    required this.effectId,
    this.emoticon = '',
    this.staticIconId = 0,
    this.effectStickerId = 0,
    this.effectAnimationId = 0,
    this.premiumRequired = false,
  });

  factory MessageEffectItem.fromJson(Map<String, dynamic> json) {
    return MessageEffectItem(
      effectId: parseUint64Id(json['effectId'] ?? json['id']),
      emoticon: _parseString(json['emoticon'] ?? json['emoji']),
      staticIconId: parseUint64Id(json['staticIconId']),
      effectStickerId: parseUint64Id(json['effectStickerId'] ?? json['docId']),
      effectAnimationId: parseUint64Id(json['effectAnimationId']),
      premiumRequired: _parseBool(json['premiumRequired'] ?? json['isPremium']),
    );
  }

  final int effectId;
  final String emoticon;
  final int staticIconId;
  final int effectStickerId;
  final int effectAnimationId;
  final bool premiumRequired;
}

class SavedReactionTagItem {
  const SavedReactionTagItem({
    this.reactionEmoji = '',
    this.reactionDocId = 0,
    this.title = '',
    this.count = 0,
  });

  factory SavedReactionTagItem.fromJson(Map<String, dynamic> json) {
    return SavedReactionTagItem(
      reactionEmoji: _parseString(
          json['reactionEmoji'] ?? json['emoji'] ?? json['reaction']),
      reactionDocId: parseUint64Id(
        json['reactionDocId'] ??
            json['customId'] ??
            json['customEmojiId'] ??
            json['docId'],
      ),
      title: _parseString(json['title']),
      count: _parseInt(json['count']),
    );
  }

  final String reactionEmoji;
  final int reactionDocId;
  final String title;
  final int count;

  bool get isCustomEmoji => reactionDocId != 0;
}

class SavedTagSearchResult {
  const SavedTagSearchResult({
    this.sublistPeerId = 0,
    this.reactionEmoji = '',
    this.reactionDocId = 0,
    this.totalCount = 0,
    this.nextOffsetId = 0,
    this.hasMore = false,
    this.messages = const <ChatMessage>[],
    this.error = '',
  });

  const SavedTagSearchResult.empty() : this();

  factory SavedTagSearchResult.fromJson(Map<String, dynamic> json) {
    final rawMsgs = _parseList(json['messages'] ?? json['items']);
    final messages = rawMsgs
        .map(_parseMap)
        .whereType<Map<String, dynamic>>()
        .map(ChatMessage.fromJson)
        .toList(growable: false);
    final rawNextOffset = parseUint64Id(json['nextOffsetId']);
    final nextOffsetId = rawNextOffset != 0
        ? rawNextOffset
        : (messages.isNotEmpty ? messages.last.msgId : 0);
    return SavedTagSearchResult(
      sublistPeerId: parseUint64Id(json['sublistPeerId']),
      reactionEmoji: _parseString(
          json['reactionEmoji'] ?? json['emoji'] ?? json['reaction']),
      reactionDocId: parseUint64Id(
          json['reactionDocId'] ??
              json['customId'] ??
              json['customEmojiId']),
      totalCount: _parseInt(
          json['totalCount'] ?? json['count'] ?? json['total']),
      nextOffsetId: nextOffsetId,
      hasMore: _parseBool(json['hasMore']),
      messages: messages,
      error: _parseString(json['error']),
    );
  }

  final int sublistPeerId;
  final String reactionEmoji;
  final int reactionDocId;
  final int totalCount;
  final int nextOffsetId;
  final bool hasMore;
  final List<ChatMessage> messages;
  final String error;
}

class ReplyKeyboardButtonModel {
  const ReplyKeyboardButtonModel({
    required this.text,
    this.type = 'text',
    this.url = '',
    this.webAppUrl = '',
    this.callbackData = '',
    this.copyText = '',
    this.switchInline = '',
    this.requestPeerType = '',
    this.buttonId = 0,
    this.isQuiz = false,
    this.iconId = 0,
    this.color = 'normal',
  });

  factory ReplyKeyboardButtonModel.fromDynamic(dynamic raw) {
    if (raw is String) {
      return ReplyKeyboardButtonModel(text: raw);
    }
    final map = _parseMap(raw);
    if (map == null) {
      return const ReplyKeyboardButtonModel(text: '');
    }
    final type = _parseString(map['type'], 'text');
    final data = _parseString(map['data']);
    String nonEmptyOr(dynamic primary, String fallback) {
      final s = _parseString(primary);
      return s.isNotEmpty ? s : fallback;
    }

    final isUrlType =
        type == 'url' || type == 'auth' || type == 'user_profile';
    final isWebAppType =
        type == 'webview' || type == 'simple_webview' || type == 'web_app';
    final isCallbackType =
        type == 'callback' || type == 'callback_password';
    final isCopyType = type == 'copy_text' || type == 'copy';
    final isSwitchInlineType =
        type == 'switch_inline' || type == 'switch_inline_same';
    final resolvedUrl =
        nonEmptyOr(map['url'], (isUrlType || isWebAppType) ? data : '');
    final resolvedWebAppUrl = nonEmptyOr(
        map['webAppUrl'], isWebAppType ? resolvedUrl : '');
    return ReplyKeyboardButtonModel(
      text: _parseString(map['text']),
      type: type,
      url: resolvedUrl,
      webAppUrl: resolvedWebAppUrl,
      callbackData: nonEmptyOr(map['callbackData'], isCallbackType ? data : ''),
      copyText: nonEmptyOr(map['copyText'], isCopyType ? data : ''),
      switchInline:
          nonEmptyOr(map['switchInline'], isSwitchInlineType ? data : ''),
      requestPeerType: _parseString(map['requestPeerType']),
      buttonId: _parseInt(
          map['buttonId'], type == 'request_peer' ? _parseInt(data) : 0),
      isQuiz: _parseBool(map['isQuiz']),
      iconId: parseUint64Id(map['iconId']),
      color: _parseString(map['color'], 'normal'),
    );
  }

  final String text;
  final String type;
  final String url;
  final String webAppUrl;
  final String callbackData;
  final String copyText;
  final String switchInline;
  final String requestPeerType;
  final int buttonId;
  final bool isQuiz;
  final int iconId;
  final String color;
}

class ReplyKeyboardRich {
  const ReplyKeyboardRich({
    this.rows = const <List<ReplyKeyboardButtonModel>>[],
    this.resize = true,
    this.singleUse = false,
    this.selective = false,
    this.isPersistent = false,
    this.placeholder = '',
  });

  const ReplyKeyboardRich.empty() : this();

  factory ReplyKeyboardRich.fromDynamic(dynamic raw) {
    if (raw == null) {
      return const ReplyKeyboardRich.empty();
    }
    final map = _parseMap(raw);
    final rawRows = map != null ? _parseList(map['rows']) : _parseList(raw);
    final rows = rawRows
        .map(_parseList)
        .map(
          (row) => row
              .map(ReplyKeyboardButtonModel.fromDynamic)
              .where((b) => b.text.isNotEmpty)
              .toList(growable: false),
        )
        .where((row) => row.isNotEmpty)
        .toList(growable: false);
    if (rows.isEmpty) {
      return const ReplyKeyboardRich.empty();
    }
    return ReplyKeyboardRich(
      rows: rows,
      resize: map != null ? _parseBool(map['resize'], true) : true,
      singleUse: map != null ? _parseBool(map['singleUse']) : false,
      selective: map != null ? _parseBool(map['selective']) : false,
      isPersistent: map != null
          ? _parseBool(map['isPersistent'] ?? map['persistent'])
          : false,
      placeholder: map != null ? _parseString(map['placeholder']) : '',
    );
  }

  final List<List<ReplyKeyboardButtonModel>> rows;
  final bool resize;
  final bool singleUse;
  final bool selective;
  final bool isPersistent;
  final String placeholder;

  bool get isEmpty => rows.isEmpty;
  bool get isNotEmpty => rows.isNotEmpty;
}

