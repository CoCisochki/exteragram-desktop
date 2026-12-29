part of '../chat_models.dart';

class AyuSettings {
  const AyuSettings({
    this.saveDeletedMessages = true,
    this.saveDeletedMedia = true,
    this.mediaCacheAuto = true,
    this.mediaCacheAutoGroups = true,
    this.mediaQuotaMb = 2048,
    this.saveEditHistory = true,
    this.ghostEnabled = false,
    this.dontReadMessages = true,
    this.readOnSendReply = false,
    this.dontSendTyping = true,
    this.dontSendOnline = true,
    this.offlineAfterSend = true,
    this.dontReadStories = true,
    this.dontIncrementViews = true,
    this.streamerMode = false,
  });

  factory AyuSettings.fromJson(Map<String, dynamic> json) {
    return AyuSettings(
      saveDeletedMessages: json['saveDeletedMessages'] as bool? ?? true,
      saveDeletedMedia: json['saveDeletedMedia'] as bool? ?? true,
      mediaCacheAuto: json['mediaCacheAuto'] as bool? ?? true,
      mediaCacheAutoGroups: json['mediaCacheAutoGroups'] as bool? ?? true,
      mediaQuotaMb: (json['mediaQuotaMb'] as num?)?.toInt() ?? 2048,
      saveEditHistory: json['saveEditHistory'] as bool? ?? true,
      ghostEnabled: json['ghostEnabled'] as bool? ?? false,
      dontReadMessages: json['dontReadMessages'] as bool? ?? true,
      readOnSendReply: json['readOnSendReply'] as bool? ?? false,
      dontSendTyping: json['dontSendTyping'] as bool? ?? true,
      dontSendOnline: json['dontSendOnline'] as bool? ?? true,
      offlineAfterSend: json['offlineAfterSend'] as bool? ?? true,
      dontReadStories: json['dontReadStories'] as bool? ?? true,
      dontIncrementViews: json['dontIncrementViews'] as bool? ?? true,
      streamerMode: json['streamerMode'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'saveDeletedMessages': saveDeletedMessages,
        'saveDeletedMedia': saveDeletedMedia,
        'mediaCacheAuto': mediaCacheAuto,
        'mediaCacheAutoGroups': mediaCacheAutoGroups,
        'mediaQuotaMb': mediaQuotaMb,
        'saveEditHistory': saveEditHistory,
        'ghostEnabled': ghostEnabled,
        'dontReadMessages': dontReadMessages,
        'readOnSendReply': readOnSendReply,
        'dontSendTyping': dontSendTyping,
        'dontSendOnline': dontSendOnline,
        'offlineAfterSend': offlineAfterSend,
        'dontReadStories': dontReadStories,
        'dontIncrementViews': dontIncrementViews,
        'streamerMode': streamerMode,
      };

  final bool saveDeletedMessages;
  final bool saveDeletedMedia;
  final bool mediaCacheAuto;
  final bool mediaCacheAutoGroups;
  final int mediaQuotaMb;
  final bool saveEditHistory;
  final bool ghostEnabled;
  final bool dontReadMessages;
  final bool readOnSendReply;
  final bool dontSendTyping;
  final bool dontSendOnline;
  final bool offlineAfterSend;
  final bool dontReadStories;
  final bool dontIncrementViews;
  final bool streamerMode;
}

class InstantViewBlock {
  const InstantViewBlock({
    this.type = 'paragraph',
    this.text = '',
    this.entities = const <MessageEntity>[],
    this.url = '',
    this.caption = '',
    this.embedHtml = '',
    this.author = '',
    this.date = 0,
    this.docId = 0,
    this.photoId = 0,
    this.width = 0,
    this.height = 0,
    this.name = '',
    this.language = '',
    this.open = false,
    this.items = const <String>[],
    this.children = const <InstantViewBlock>[],
    this.rows = const <List<String>>[],
    this.channelPeerId = 0,
    this.channelTitle = '',
    this.channelUsername = '',
  });

  factory InstantViewBlock.fromJson(Map<String, dynamic> json) {
    final rawEntities = json['entities'] as List<dynamic>? ?? const [];
    final rawListSource = (json['items'] as List<dynamic>?) ??
        (json['listItems'] as List<dynamic>?) ??
        const [];
    final rawChildrenSource = (json['subBlocks'] as List<dynamic>?) ??
        (json['children'] as List<dynamic>?) ??
        (json['mediaItems'] as List<dynamic>?) ??
        (json['articles'] as List<dynamic>?) ??
        const [];
    final rawRows = json['rows'] as List<dynamic>? ?? const [];

    final parsedItems = rawListSource
        .map((e) => e is Map ? (e['text']?.toString() ?? '') : e.toString())
        .toList(growable: false);

    var parsedChildren = rawChildrenSource
        .whereType<Map<String, dynamic>>()
        .map(InstantViewBlock.fromJson)
        .toList(growable: false);
    if (parsedChildren.isEmpty && json['listItems'] is List) {
      final listMaps = (json['listItems'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
      if (listMaps.isNotEmpty) {
        parsedChildren = listMaps
            .map(
              (li) => InstantViewBlock.fromJson(<String, dynamic>{
                'kind': 'paragraph',
                ...li,
              }),
            )
            .toList(growable: false);
      }
    }

    final parsedRows = rawRows
        .whereType<List<dynamic>>()
        .map(
          (row) => row
              .map(
                (c) => c is Map ? (c['text']?.toString() ?? '') : c.toString(),
              )
              .toList(growable: false),
        )
        .toList(growable: false);

    return InstantViewBlock(
      type: (json['kind'] as String?) ??
          (json['type'] as String?) ??
          'paragraph',
      text: (json['text'] as String?) ??
          (json['title'] as String?) ??
          (json['formula'] as String?) ??
          '',
      entities: rawEntities
          .whereType<Map<String, dynamic>>()
          .map(MessageEntity.fromJson)
          .toList(growable: false),
      url: json['url'] as String? ?? '',
      caption: (json['caption'] as String?) ??
          (json['description'] as String?) ??
          '',
      embedHtml: (json['embedHtml'] as String?) ??
          (json['html'] as String?) ??
          '',
      author: json['author'] as String? ?? '',
      date: (json['date'] as num?)?.toInt() ??
          (json['publishedDate'] as num?)?.toInt() ??
          0,
      docId: parseUint64Id(json['docId']),
      photoId: parseUint64Id(json['photoId']),
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      name: (json['name'] as String?) ??
          (json['anchor'] as String?) ??
          (json['fileName'] as String?) ??
          (json['audioTitle'] as String?) ??
          '',
      language: json['language'] as String? ?? '',
      open: (json['open'] as bool?) ??
          (json['ordered'] as bool?) ??
          false,
      items: parsedItems,
      children: parsedChildren,
      rows: parsedRows,
      channelPeerId: parseUint64Id(
        json['channelId'] ?? json['channelPeerId'],
      ),
      channelTitle: json['channelTitle'] as String? ?? '',
      channelUsername: (json['channelUsername'] as String?) ??
          (json['username'] as String?) ??
          '',
    );
  }

  final String type;
  final String text;
  final List<MessageEntity> entities;
  final String url;
  final String caption;
  final String embedHtml;
  final String author;
  final int date;
  final int docId;
  final int photoId;
  final int width;
  final int height;
  final String name;
  final String language;
  final bool open;
  final List<String> items;
  final List<InstantViewBlock> children;
  final List<List<String>> rows;
  final int channelPeerId;
  final String channelTitle;
  final String channelUsername;
}

class InstantViewPage {
  const InstantViewPage({
    this.url = '',
    this.hash = 0,
    this.siteName = '',
    this.title = '',
    this.subtitle = '',
    this.author = '',
    this.publishedDate = 0,
    this.viewsCount = 0,
    this.isRtl = false,
    this.partial = false,
    this.loading = false,
    this.error = '',
    this.blocks = const <InstantViewBlock>[],
  });

  const InstantViewPage.empty() : this();

  factory InstantViewPage.fromJson(Map<String, dynamic> json) {
    final rawBlocks = json['blocks'] as List<dynamic>? ?? const [];
    return InstantViewPage(
      url: json['url'] as String? ?? '',
      hash: parseUint64Id(json['hash']),
      siteName: json['siteName'] as String? ?? '',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      author: json['author'] as String? ?? '',
      publishedDate: (json['publishedDate'] as num?)?.toInt() ?? 0,
      viewsCount: (json['viewsCount'] as num?)?.toInt() ??
          (json['views'] as num?)?.toInt() ??
          0,
      isRtl: (json['isRtl'] as bool?) ?? (json['rtl'] as bool?) ?? false,
      partial: json['partial'] as bool? ?? false,
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
      blocks: rawBlocks
          .whereType<Map<String, dynamic>>()
          .map(InstantViewBlock.fromJson)
          .toList(growable: false),
    );
  }

  final String url;
  final int hash;
  final String siteName;
  final String title;
  final String subtitle;
  final String author;
  final int publishedDate;
  final int viewsCount;
  final bool isRtl;
  final bool partial;
  final bool loading;
  final String error;
  final List<InstantViewBlock> blocks;
}

class ExportProgressState {
  const ExportProgressState({
    this.state = 'idle',
    this.step = '',
    this.entityName = '',
    this.entityIndex = 0,
    this.entityCount = 0,
    this.itemIndex = 0,
    this.itemCount = 0,
    this.bytesName = '',
    this.bytesLoaded = 0,
    this.bytesCount = 0,
    this.bytesRandomId = '',
    this.filesCount = 0,
    this.totalBytes = 0,
    this.currentItem = '',
    this.done = 0,
    this.total = 0,
    this.bytesDone = 0,
    this.bytesTotal = 0,
    this.outputPath = '',
    this.error = '',
  });

  const ExportProgressState.idle() : this();

  factory ExportProgressState.fromJson(Map<String, dynamic> json) {
    final state = json['state'] as String? ?? 'idle';
    final entityName = json['entityName'] as String? ?? '';
    final entityIndex = (json['entityIndex'] as num?)?.toInt() ?? 0;
    final entityCount = (json['entityCount'] as num?)?.toInt() ?? 0;
    final itemIndex = (json['itemIndex'] as num?)?.toInt() ?? 0;
    final itemCount = (json['itemCount'] as num?)?.toInt() ?? 0;
    final bytesName = json['bytesName'] as String? ?? '';
    final bytesLoaded = (json['bytesLoaded'] as num?)?.toInt() ?? 0;
    final bytesCount = (json['bytesCount'] as num?)?.toInt() ?? 0;
    final bytesRandomId = json['bytesRandomId']?.toString() ?? '';
    final filesCount = (json['filesCount'] as num?)?.toInt() ?? 0;
    final totalBytes = (json['totalBytes'] as num?)?.toInt() ?? bytesCount;
    final outputPath = (json['outputPath'] as String?) ??
        (json['path'] as String?) ??
        '';
    final substepsPassed = (json['substepsPassed'] as num?)?.toInt() ?? 0;
    final substepsTotal = (json['substepsTotal'] as num?)?.toInt() ?? 0;

    final currentItem = (json['currentItem'] as String?) ??
        (bytesName.isNotEmpty
            ? (entityName.isNotEmpty ? '$entityName · $bytesName' : bytesName)
            : entityName);

    final done = (json['done'] as num?)?.toInt() ??
        (itemCount > 0
            ? itemIndex
            : (entityCount > 0
                ? entityIndex
                : (filesCount > 0 ? filesCount : substepsPassed)));
    final total = (json['total'] as num?)?.toInt() ??
        (itemCount > 0
            ? itemCount
            : (entityCount > 0 ? entityCount : substepsTotal));
    final bytesDone = (json['bytesDone'] as num?)?.toInt() ??
        (bytesLoaded > 0
            ? bytesLoaded
            : (state == 'finished' || state == 'done' ? totalBytes : 0));
    final bytesTotal = (json['bytesTotal'] as num?)?.toInt() ?? totalBytes;
    final rawError = json['error'] as String? ?? '';
    final error = rawError.isNotEmpty
        ? rawError
        : (state == 'output_error' && outputPath.isNotEmpty
            ? 'Failed writing to $outputPath'
            : '');

    return ExportProgressState(
      state: state,
      step: json['step'] as String? ?? '',
      entityName: entityName,
      entityIndex: entityIndex,
      entityCount: entityCount,
      itemIndex: itemIndex,
      itemCount: itemCount,
      bytesName: bytesName,
      bytesLoaded: bytesLoaded,
      bytesCount: bytesCount,
      bytesRandomId: bytesRandomId,
      filesCount: filesCount,
      totalBytes: totalBytes,
      currentItem: currentItem,
      done: done,
      total: total,
      bytesDone: bytesDone,
      bytesTotal: bytesTotal,
      outputPath: outputPath,
      error: error,
    );
  }

  final String state;
  final String step;
  final String entityName;
  final int entityIndex;
  final int entityCount;
  final int itemIndex;
  final int itemCount;
  final String bytesName;
  final int bytesLoaded;
  final int bytesCount;
  final String bytesRandomId;
  final int filesCount;
  final int totalBytes;
  final String currentItem;
  final int done;
  final int total;
  final int bytesDone;
  final int bytesTotal;
  final String outputPath;
  final String error;

  String get path => outputPath;
  bool get isRunning =>
      state == 'running' || state == 'processing' || state == 'password_check';
  bool get isDone => state == 'done' || state == 'finished';
  bool get isError =>
      state == 'error' || state == 'api_error' || state == 'output_error';
  bool get isCancelled => state == 'cancelled';
  double get progress =>
      total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;
}

class StorageCategoryStat {
  const StorageCategoryStat({
    this.tag = 0,
    this.category = '',
    this.label = '',
    this.bytes = 0,
    this.count = 0,
  });

  factory StorageCategoryStat.fromJson(Map<String, dynamic> json) {
    final tagVal = json['tag'];
    final tagInt = tagVal is num ? tagVal.toInt() : 0;
    final category = (json['category'] as String?) ??
        (tagVal is String ? tagVal : null) ??
        (json['key'] as String?) ??
        '';
    final label = (json['label'] as String?) ??
        (json['name'] as String?) ??
        category;
    return StorageCategoryStat(
      tag: tagInt,
      category: category,
      label: label,
      bytes: (json['bytes'] as num?)?.toInt() ?? 0,
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }

  final int tag;
  final String category;
  final String label;
  final int bytes;
  final int count;

  String get name => label;
}

class StorageStatsData {
  const StorageStatsData({
    this.totalBytes = 0,
    this.cacheSizeLimitBytes = 0,
    this.timeLimitSeconds = 0,
    this.filesCount = 0,
    this.bigFilesBytes = 0,
    this.bigFilesCount = 0,
    this.ayuCacheBytes = 0,
    this.clearing = false,
    this.categories = const <StorageCategoryStat>[],
    this.loading = false,
    this.error = '',
  });

  const StorageStatsData.empty() : this();

  factory StorageStatsData.fromJson(Map<String, dynamic> json) {
    final rawCats = json['categories'];
    final parsedCats = <StorageCategoryStat>[];
    if (rawCats is List) {
      for (final entry in rawCats) {
        if (entry is Map<String, dynamic>) {
          parsedCats.add(StorageCategoryStat.fromJson(entry));
        }
      }
    } else if (rawCats is Map) {
      rawCats.forEach((k, v) {
        if (v is Map) {
          parsedCats.add(
            StorageCategoryStat.fromJson(<String, dynamic>{
              'category': '$k',
              ...v.map((ck, cv) => MapEntry('$ck', cv)),
            }),
          );
        }
      });
    }
    final limits = json['limits'] as Map<String, dynamic>?;
    final sizeLimitBytes = (json['cacheSizeLimitBytes'] as num?)?.toInt() ??
        (json['sizeLimitBytes'] as num?)?.toInt() ??
        (limits?['totalSizeLimit'] as num?)?.toInt() ??
        ((json['sizeLimitMb'] as num?) != null
            ? (json['sizeLimitMb'] as num).toInt() * 1024 * 1024
            : 0);
    final timeLimitSeconds = (json['timeLimitSeconds'] as num?)?.toInt() ??
        (limits?['timeLimitSeconds'] as num?)?.toInt() ??
        ((json['timeLimitDays'] as num?) != null
            ? (json['timeLimitDays'] as num).toInt() * 86400
            : 0);
    return StorageStatsData(
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      cacheSizeLimitBytes: sizeLimitBytes,
      timeLimitSeconds: timeLimitSeconds,
      filesCount: (json['filesCount'] as num?)?.toInt() ??
          (json['totalCount'] as num?)?.toInt() ??
          (json['itemCount'] as num?)?.toInt() ??
          0,
      bigFilesBytes: (json['bigFilesBytes'] as num?)?.toInt() ?? 0,
      bigFilesCount: (json['bigFilesCount'] as num?)?.toInt() ?? 0,
      ayuCacheBytes: (json['ayuCacheBytes'] as num?)?.toInt() ?? 0,
      clearing: json['clearing'] as bool? ?? false,
      categories: List<StorageCategoryStat>.unmodifiable(parsedCats),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final int totalBytes;
  final int cacheSizeLimitBytes;
  final int timeLimitSeconds;
  final int filesCount;
  final int bigFilesBytes;
  final int bigFilesCount;
  final int ayuCacheBytes;
  final bool clearing;
  final List<StorageCategoryStat> categories;
  final bool loading;
  final String error;

  int get totalCount => filesCount;
  int get sizeLimitBytes => cacheSizeLimitBytes;
}

class ProxyPingResult {
  const ProxyPingResult({
    this.index = -1,
    this.status = '',
    this.host = '',
    this.port = 0,
    this.pingMs = -1,
    this.available = false,
    this.checking = false,
    this.error = '',
  });

  factory ProxyPingResult.fromJson(Map<String, dynamic> json) {
    final status = json['status'] as String? ?? '';
    return ProxyPingResult(
      index: (json['index'] as num?)?.toInt() ?? -1,
      status: status,
      host: json['host'] as String? ?? '',
      port: (json['port'] as num?)?.toInt() ?? 0,
      pingMs: (json['pingMs'] as num?)?.toInt() ?? -1,
      available: (json['available'] as bool?) ?? (status == 'available'),
      checking: (json['checking'] as bool?) ?? (status == 'checking'),
      error: json['error'] as String? ?? '',
    );
  }

  final int index;
  final String status;
  final String host;
  final int port;
  final int pingMs;
  final bool available;
  final bool checking;
  final String error;
}

class ConnectedWebsiteItem {
  const ConnectedWebsiteItem({
    this.hash = 0,
    this.botId = 0,
    this.domain = '',
    this.botName = '',
    this.botUsername = '',
    this.browser = '',
    this.platform = '',
    this.ip = '',
    this.region = '',
    this.active = '',
    this.dateCreated = 0,
    this.dateActive = 0,
  });

  factory ConnectedWebsiteItem.fromJson(Map<String, dynamic> json) {
    return ConnectedWebsiteItem(
      hash: parseUint64Id(json['hash']),
      botId: parseUint64Id(json['botId']),
      domain: json['domain'] as String? ?? '',
      botName: json['botName'] as String? ?? '',
      botUsername: json['botUsername'] as String? ?? '',
      browser: json['browser'] as String? ?? '',
      platform: json['platform'] as String? ?? '',
      ip: json['ip'] as String? ?? '',
      region: (json['region'] as String?) ??
          (json['location'] as String?) ??
          '',
      active: json['active'] as String? ?? '',
      dateCreated: (json['dateCreated'] as num?)?.toInt() ?? 0,
      dateActive: (json['dateActive'] as num?)?.toInt() ??
          (json['activeTime'] as num?)?.toInt() ??
          0,
    );
  }

  final int hash;
  final int botId;
  final String domain;
  final String botName;
  final String botUsername;
  final String browser;
  final String platform;
  final String ip;
  final String region;
  final String active;
  final int dateCreated;
  final int dateActive;

  String get location => region;
  int get activeTime => dateActive;
}

class SensitiveContentState {
  const SensitiveContentState({
    this.enabled = false,
    this.canChange = false,
    this.loaded = true,
    this.loading = false,
    this.error = '',
  });

  const SensitiveContentState.initial() : this();

  factory SensitiveContentState.fromJson(Map<String, dynamic> json) {
    final loaded = json['loaded'] as bool? ?? true;
    return SensitiveContentState(
      enabled: json['enabled'] as bool? ?? false,
      canChange: json['canChange'] as bool? ?? false,
      loaded: loaded,
      loading: (json['loading'] as bool?) ?? !loaded,
      error: json['error'] as String? ?? '',
    );
  }

  final bool enabled;
  final bool canChange;
  final bool loaded;
  final bool loading;
  final String error;
}

class GlobalPrivacyState {
  const GlobalPrivacyState({
    this.archiveAndMute = false,
    this.unarchiveOnNew = 0,
    this.hideReadTime = false,
    this.requirePremium = false,
    this.chargeStars = 0,
    this.disallowedGiftsMask = 0,
    this.keepArchivedFolders = false,
    this.displayGiftsButton = false,
    this.disallowedGifts = const <String, bool>{},
    this.loading = false,
    this.error = '',
  });

  const GlobalPrivacyState.initial() : this();

  factory GlobalPrivacyState.fromJson(Map<String, dynamic> json) {
    final rawGifts = json['disallowedGifts'];
    final gifts = <String, bool>{};
    if (rawGifts is Map) {
      rawGifts.forEach((k, v) {
        if (v is bool) {
          gifts['$k'] = v;
        }
      });
    }
    var mask = (json['disallowedGiftsMask'] as num?)?.toInt() ?? 0;
    if (mask != 0 && gifts.isEmpty) {
      gifts['limited'] = (mask & 0x01) != 0;
      gifts['unlimited'] = (mask & 0x02) != 0;
      gifts['unique'] = (mask & 0x04) != 0;
      gifts['channels'] = (mask & 0x08) != 0;
      gifts['premium'] = (mask & 0x10) != 0;
    } else if (mask == 0 && gifts.isNotEmpty) {
      if (gifts['limited'] == true) mask |= 0x01;
      if (gifts['unlimited'] == true) mask |= 0x02;
      if (gifts['unique'] == true) mask |= 0x04;
      if (gifts['channels'] == true) mask |= 0x08;
      if (gifts['premium'] == true) mask |= 0x10;
    }
    final rawUnarchive = json['unarchiveOnNew'];
    final unarchiveOnNew = rawUnarchive is num
        ? rawUnarchive.toInt()
        : ((json['keepArchivedUnmuted'] as bool? ?? true) ? 0 : 2);
    return GlobalPrivacyState(
      archiveAndMute: (json['archiveAndMute'] as bool?) ??
          (json['archiveAndMuteNewNoncontactPeers'] as bool?) ??
          false,
      unarchiveOnNew: unarchiveOnNew,
      hideReadTime: (json['hideReadTime'] as bool?) ??
          (json['hideReadMarks'] as bool?) ??
          false,
      requirePremium: (json['requirePremium'] as bool?) ??
          (json['newNoncontactPeersRequirePremium'] as bool?) ??
          false,
      chargeStars: (json['chargeStars'] as num?)?.toInt() ??
          (json['noncontactPeersPaidStars'] as num?)?.toInt() ??
          0,
      disallowedGiftsMask: mask,
      keepArchivedFolders: json['keepArchivedFolders'] as bool? ?? false,
      displayGiftsButton: json['displayGiftsButton'] as bool? ?? false,
      disallowedGifts: Map<String, bool>.unmodifiable(gifts),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final bool archiveAndMute;
  final int unarchiveOnNew;
  final bool hideReadTime;
  final bool requirePremium;
  final int chargeStars;
  final int disallowedGiftsMask;
  final bool keepArchivedFolders;
  final bool displayGiftsButton;
  final Map<String, bool> disallowedGifts;
  final bool loading;
  final String error;

  bool get archiveAndMuteNewNoncontactPeers => archiveAndMute;
  bool get keepArchivedUnmuted => unarchiveOnNew == 0;
  bool get hideReadMarks => hideReadTime;
  bool get newNoncontactPeersRequirePremium => requirePremium;
  int get noncontactPeersPaidStars => chargeStars;
}

class PasskeyEntryItem {
  const PasskeyEntryItem({
    this.id = '',
    this.name = '',
    this.date = 0,
    this.lastUsageDate = 0,
    this.softwareEmojiId = 0,
  });

  factory PasskeyEntryItem.fromJson(Map<String, dynamic> json) {
    return PasskeyEntryItem(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? '',
      date: (json['date'] as num?)?.toInt() ??
          (json['dateCreated'] as num?)?.toInt() ??
          0,
      lastUsageDate: (json['lastUsageDate'] as num?)?.toInt() ?? 0,
      softwareEmojiId: parseUint64Id(
        json['softwareEmojiId'] ?? json['softwareIconId'],
      ),
    );
  }

  final String id;
  final String name;
  final int date;
  final int lastUsageDate;
  final int softwareEmojiId;

  int get dateCreated => date;
  int get softwareIconId => softwareEmojiId;
}

class PasskeysStateData {
  const PasskeysStateData({
    this.possible = false,
    this.canRegister = false,
    this.known = false,
    this.items = const <PasskeyEntryItem>[],
    this.loading = false,
    this.error = '',
  });

  const PasskeysStateData.initial() : this();

  factory PasskeysStateData.fromJson(Map<String, dynamic> json) {
    final raw = json['passkeys'] as List<dynamic>? ??
        json['items'] as List<dynamic>? ??
        const [];
    return PasskeysStateData(
      possible: (json['possible'] as bool?) ??
          (json['supported'] as bool?) ??
          false,
      canRegister: (json['canRegister'] as bool?) ??
          (json['canAdd'] as bool?) ??
          false,
      known: json['known'] as bool? ?? false,
      items: raw
          .whereType<Map<String, dynamic>>()
          .map(PasskeyEntryItem.fromJson)
          .toList(growable: false),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final bool possible;
  final bool canRegister;
  final bool known;
  final List<PasskeyEntryItem> items;
  final bool loading;
  final String error;

  bool get supported => possible;
  bool get canAdd => canRegister;
}

