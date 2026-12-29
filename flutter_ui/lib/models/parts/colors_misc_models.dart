part of '../chat_models.dart';

class SaveMediaBatchResult {
  const SaveMediaBatchResult({
    this.peerId = 0,
    this.destDir = '',
    this.savedCount = 0,
    this.failedCount = 0,
    this.totalCount = 0,
    this.ok = false,
    this.savedPaths = const <String>[],
    this.error = '',
  });

  factory SaveMediaBatchResult.fromJson(Map<String, dynamic> json) {
    final savedCount = _parseInt(json['savedCount'] ?? json['saved']);
    final failedCount = _parseInt(json['failedCount'] ?? json['failed']);
    return SaveMediaBatchResult(
      peerId: parseUint64Id(json['peerId']),
      destDir: _parseString(json['destDir']),
      savedCount: savedCount,
      failedCount: failedCount,
      totalCount: _parseInt(json['totalCount'], savedCount + failedCount),
      ok: _parseBool(json['ok'], failedCount == 0 && savedCount > 0),
      savedPaths: _parseStringList(json['savedPaths'] ?? json['paths']),
      error: _parseString(json['error']),
    );
  }

  final int peerId;
  final String destDir;
  final int savedCount;
  final int failedCount;
  final int totalCount;
  final bool ok;
  final List<String> savedPaths;
  final String error;
}

List<int> _parseColorIntList(dynamic raw) {
  if (raw is! List) return const <int>[];
  final result = <int>[];
  for (final item in raw) {
    if (item is num) {
      result.add(item.toInt());
    } else if (item is String) {
      var s = item.trim();
      if (s.startsWith('#')) {
        s = s.substring(1);
        final parsed = int.tryParse(s, radix: 16);
        if (parsed != null) {
          result.add(s.length <= 6 ? (0xFF000000 | parsed) : parsed);
        }
      } else if (s.startsWith('0x') || s.startsWith('0X')) {
        final parsed = int.tryParse(s.substring(2), radix: 16);
        if (parsed != null) result.add(parsed);
      } else {
        final parsed = int.tryParse(s);
        if (parsed != null) result.add(parsed);
      }
    }
  }
  return List<int>.unmodifiable(result);
}

class ChangePhoneState {
  const ChangePhoneState({
    this.step = 'idle',
    this.phone = '',
    this.phoneCodeHash = '',
    this.timeout = 0,
    this.error = '',
  });

  const ChangePhoneState.initial() : this();

  factory ChangePhoneState.fromJson(Map<String, dynamic> json) {
    return ChangePhoneState(
      step: _parseString(json['step'], 'idle'),
      phone: _parseString(json['phone']),
      phoneCodeHash: _parseString(json['phoneCodeHash']),
      timeout: _parseInt(json['timeout']),
      error: _parseString(json['error']),
    );
  }

  final String step;
  final String phone;
  final String phoneCodeHash;
  final int timeout;
  final String error;
}

class UsernameItem {
  const UsernameItem({
    required this.username,
    this.active = false,
    this.editable = false,
  });

  factory UsernameItem.fromJson(Map<String, dynamic> json) {
    return UsernameItem(
      username: _parseString(json['username']),
      active: _parseBool(json['active']),
      editable: _parseBool(json['editable']),
    );
  }

  final String username;
  final bool active;
  final bool editable;
}

class PeerColorEntry {
  const PeerColorEntry({
    required this.index,
    this.colors = const <int>[],
    this.darkColors = const <int>[],
    this.palette = const <int>[],
    this.bgColors = const <int>[],
  });

  factory PeerColorEntry.fromJson(Map<String, dynamic> json) {
    return PeerColorEntry(
      index: _parseInt(json['index'] ?? json['colorIndex']),
      colors: _parseColorIntList(json['colors'] ?? json['palette']),
      darkColors: _parseColorIntList(json['darkColors'] ?? json['darkPalette']),
      palette: _parseColorIntList(json['palette'] ?? json['colors']),
      bgColors: _parseColorIntList(json['bgColors'] ?? json['bg']),
    );
  }

  final int index;
  final List<int> colors;
  final List<int> darkColors;
  final List<int> palette;
  final List<int> bgColors;
}

class PeerColorsPaletteState {
  const PeerColorsPaletteState({
    this.colors = const <PeerColorEntry>[],
    this.profileColors = const <PeerColorEntry>[],
    this.selfAccentIndex = -1,
    this.selfBackgroundEmojiId = 0,
    this.selfProfileColorIndex = -1,
    this.selfProfileBackgroundEmojiId = 0,
  });

  const PeerColorsPaletteState.empty() : this();

  factory PeerColorsPaletteState.fromJson(Map<String, dynamic> json) {
    return PeerColorsPaletteState(
      colors: _parseList(json['colors'])
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(PeerColorEntry.fromJson)
          .toList(growable: false),
      profileColors: _parseList(json['profileColors'])
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(PeerColorEntry.fromJson)
          .toList(growable: false),
      selfAccentIndex: _parseInt(json['selfAccentIndex'], -1),
      selfBackgroundEmojiId: parseUint64Id(json['selfBackgroundEmojiId']),
      selfProfileColorIndex: _parseInt(json['selfProfileColorIndex'], -1),
      selfProfileBackgroundEmojiId:
          parseUint64Id(json['selfProfileBackgroundEmojiId']),
    );
  }

  PeerColorsPaletteState copyWith({
    List<PeerColorEntry>? colors,
    List<PeerColorEntry>? profileColors,
    int? selfAccentIndex,
    int? selfBackgroundEmojiId,
    int? selfProfileColorIndex,
    int? selfProfileBackgroundEmojiId,
  }) {
    return PeerColorsPaletteState(
      colors: colors ?? this.colors,
      profileColors: profileColors ?? this.profileColors,
      selfAccentIndex: selfAccentIndex ?? this.selfAccentIndex,
      selfBackgroundEmojiId:
          selfBackgroundEmojiId ?? this.selfBackgroundEmojiId,
      selfProfileColorIndex:
          selfProfileColorIndex ?? this.selfProfileColorIndex,
      selfProfileBackgroundEmojiId:
          selfProfileBackgroundEmojiId ?? this.selfProfileBackgroundEmojiId,
    );
  }

  final List<PeerColorEntry> colors;
  final List<PeerColorEntry> profileColors;
  final int selfAccentIndex;
  final int selfBackgroundEmojiId;
  final int selfProfileColorIndex;
  final int selfProfileBackgroundEmojiId;
}

class SavedRingtoneItem {
  const SavedRingtoneItem({
    required this.docId,
    this.title = '',
    this.size = 0,
    this.durationMs = 0,
    this.mimeType = '',
  });

  factory SavedRingtoneItem.fromJson(Map<String, dynamic> json) {
    return SavedRingtoneItem(
      docId: parseUint64Id(json['docId']),
      title: _parseString(json['title'] ?? json['fileName']),
      size: _parseInt(json['size']),
      durationMs: _parseInt(json['durationMs']),
      mimeType: _parseString(json['mimeType']),
    );
  }

  final int docId;
  final String title;
  final int size;
  final int durationMs;
  final String mimeType;
}

class LoginEmailState {
  const LoginEmailState({
    this.step = 'idle',
    this.pattern = '',
    this.length = 0,
    this.error = '',
  });

  const LoginEmailState.initial() : this();

  factory LoginEmailState.fromJson(Map<String, dynamic> json) {
    return LoginEmailState(
      step: _parseString(json['step'], 'idle'),
      pattern: _parseString(json['pattern']),
      length: _parseInt(json['length']),
      error: _parseString(json['error']),
    );
  }

  final String step;
  final String pattern;
  final int length;
  final String error;
}

class InAppNotificationItem {
  const InAppNotificationItem({
    required this.peerId,
    required this.msgId,
    this.topicRootId = 0,
    this.title = '',
    this.senderName = '',
    this.preview = '',
    this.isGroup = false,
    this.isChannel = false,
    this.isMuted = false,
    this.receivedAtMs = 0,
  });

  factory InAppNotificationItem.fromJson(Map<String, dynamic> json) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final parsedTs = _parseInt(json['receivedAtMs']);
    return InAppNotificationItem(
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      topicRootId: parseUint64Id(json['topicRootId']),
      title: _parseString(json['title']),
      senderName: _parseString(json['senderName']),
      preview: _parseString(json['preview']),
      isGroup: _parseBool(json['isGroup']),
      isChannel: _parseBool(json['isChannel']),
      isMuted: _parseBool(json['isMuted']),
      receivedAtMs: parsedTs != 0 ? parsedTs : nowMs,
    );
  }

  final int peerId;
  final int msgId;
  final int topicRootId;
  final String title;
  final String senderName;
  final String preview;
  final bool isGroup;
  final bool isChannel;
  final bool isMuted;
  final int receivedAtMs;
}

class AyuRegexFilterItem {
  const AyuRegexFilterItem({
    required this.id,
    this.peerId = 0,
    required this.pattern,
    this.caseInsensitive = true,
    this.isShadowBanUser = false,
    this.targetUserId = 0,
    this.enabled = true,
  });

  factory AyuRegexFilterItem.fromJson(Map<String, dynamic> json) {
    return AyuRegexFilterItem(
      id: parseUint64Id(json['id']),
      peerId: parseUint64Id(json['peerId']),
      pattern: _parseString(json['pattern']),
      caseInsensitive: _parseBool(json['caseInsensitive'], true),
      isShadowBanUser: _parseBool(json['isShadowBanUser']),
      targetUserId: parseUint64Id(json['targetUserId']),
      enabled: _parseBool(json['enabled'], true),
    );
  }

  final int id;
  final int peerId;
  final String pattern;
  final bool caseInsensitive;
  final bool isShadowBanUser;
  final int targetUserId;
  final bool enabled;
}

class AyuSpyLogItem {
  const AyuSpyLogItem({
    required this.id,
    required this.peerId,
    this.peerName = '',
    this.online = false,
    this.ts = 0,
  });

  factory AyuSpyLogItem.fromJson(Map<String, dynamic> json) {
    return AyuSpyLogItem(
      id: parseUint64Id(json['id']),
      peerId: parseUint64Id(json['peerId']),
      peerName: _parseString(json['peerName']),
      online: _parseBool(json['online']),
      ts: _parseInt(json['ts']),
    );
  }

  final int id;
  final int peerId;
  final String peerName;
  final bool online;
  final int ts;
}

class CollectibleFragmentInfo {
  const CollectibleFragmentInfo({
    required this.entity,
    this.ownerPeerId = 0,
    this.purchaseDate = 0,
    this.currency = '',
    this.amount = 0,
    this.cryptoCurrency = '',
    this.cryptoAmount = 0,
    this.url = '',
    this.error = '',
  });

  factory CollectibleFragmentInfo.fromJson(Map<String, dynamic> json) {
    return CollectibleFragmentInfo(
      entity: _parseString(json['entity']),
      ownerPeerId: parseUint64Id(json['ownerPeerId']),
      purchaseDate: _parseInt(json['purchaseDate']),
      currency: _parseString(json['currency']),
      amount: _parseInt(json['amount']),
      cryptoCurrency: _parseString(json['cryptoCurrency']),
      cryptoAmount: _parseInt(json['cryptoAmount']),
      url: _parseString(json['url']),
      error: _parseString(json['error']),
    );
  }

  final String entity;
  final int ownerPeerId;
  final int purchaseDate;
  final String currency;
  final int amount;
  final String cryptoCurrency;
  final int cryptoAmount;
  final String url;
  final String error;

  bool get hasError => error.isNotEmpty;
}

class UniqueGiftValueInfo {
  const UniqueGiftValueInfo({
    required this.slug,
    this.currency = '',
    this.valuePrice = 0,
    this.initialSaleDate = 0,
    this.initialPriceStars = 0,
    this.initialSalePrice = 0,
    this.lastSaleDate = 0,
    this.lastSalePrice = 0,
    this.lastSaleFragment = false,
    this.minimumPrice = 0,
    this.averagePrice = 0,
    this.forSaleOnTelegram = 0,
    this.forSaleOnFragment = 0,
    this.fragmentUrl = '',
    this.error = '',
  });

  factory UniqueGiftValueInfo.fromJson(Map<String, dynamic> json) {
    return UniqueGiftValueInfo(
      slug: _parseString(json['slug']),
      currency: _parseString(json['currency']),
      valuePrice: _parseInt(json['valuePrice']),
      initialSaleDate: _parseInt(json['initialSaleDate']),
      initialPriceStars: _parseInt(json['initialPriceStars']),
      initialSalePrice: _parseInt(json['initialSalePrice']),
      lastSaleDate: _parseInt(json['lastSaleDate']),
      lastSalePrice: _parseInt(json['lastSalePrice']),
      lastSaleFragment: _parseBool(json['lastSaleFragment']),
      minimumPrice: _parseInt(json['minimumPrice']),
      averagePrice: _parseInt(json['averagePrice']),
      forSaleOnTelegram: _parseInt(json['forSaleOnTelegram']),
      forSaleOnFragment: _parseInt(json['forSaleOnFragment']),
      fragmentUrl: _parseString(json['fragmentUrl']),
      error: _parseString(json['error']),
    );
  }

  final String slug;
  final String currency;
  final int valuePrice;
  final int initialSaleDate;
  final int initialPriceStars;
  final int initialSalePrice;
  final int lastSaleDate;
  final int lastSalePrice;
  final bool lastSaleFragment;
  final int minimumPrice;
  final int averagePrice;
  final int forSaleOnTelegram;
  final int forSaleOnFragment;
  final String fragmentUrl;
  final String error;

  bool get hasError => error.isNotEmpty;
}

class DownloadEntryItem {
  const DownloadEntryItem({
    required this.peerId,
    required this.peerTitle,
    required this.msgId,
    required this.path,
    required this.fileName,
    required this.ready,
    required this.total,
    required this.done,
    required this.started,
  });

  factory DownloadEntryItem.fromJson(Map<String, dynamic> json) {
    return DownloadEntryItem(
      peerId: parseUint64Id(json['peerId']),
      peerTitle: _parseString(json['peerTitle']),
      msgId: _parseInt(json['msgId']),
      path: _parseString(json['path']),
      fileName: _parseString(json['fileName'], 'Download'),
      ready: _parseInt(json['ready']),
      total: _parseInt(json['total']),
      done: _parseBool(json['done']),
      started: _parseInt(json['started']),
    );
  }

  final int peerId;
  final String peerTitle;
  final int msgId;
  final String path;
  final String fileName;
  final int ready;
  final int total;
  final bool done;
  final int started;
}
