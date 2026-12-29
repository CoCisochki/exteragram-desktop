part of '../chat_models.dart';

class StickerEntry {
  const StickerEntry({
    required this.docId,
    required this.emoji,
    required this.width,
    required this.height,
    required this.isLottie,
    required this.isWebm,
    this.setId = 0,
    this.accessHash = 0,
    this.shortName = '',
  });

  factory StickerEntry.fromJson(Map<String, dynamic> json) {
    return StickerEntry(
      docId: parseUint64Id(json['docId']),
      emoji: _parseString(json['emoji']),
      width: _parseInt(json['w'] ?? json['width'], 512),
      height: _parseInt(json['h'] ?? json['height'], 512),
      isLottie: _parseBool(json['isLottie'] ?? json['isAnimated']),
      isWebm: _parseBool(json['isWebm'] ?? json['isVideo']),
      setId: parseUint64Id(json['setId']),
      accessHash: parseUint64Id(json['accessHash']),
      shortName: _parseString(json['shortName']),
    );
  }

  final int docId;
  final String emoji;
  final int width;
  final int height;
  final bool isLottie;
  final bool isWebm;
  final int setId;
  final int accessHash;
  final String shortName;
}

class StickerSetItem {
  const StickerSetItem({
    required this.id,
    required this.title,
    required this.shortName,
    required this.thumbDocId,
    required this.stickers,
    this.accessHash = 0,
    this.isInstalled = false,
    this.isFeatured = false,
    this.isOfficial = false,
    this.isEmoji = false,
    this.isMasks = false,
    this.count = 0,
  });

  factory StickerSetItem.fromJson(Map<String, dynamic> json) {
    final raw = json['stickers'] as List<dynamic>? ?? const [];
    final stickers = raw
        .whereType<Map<String, dynamic>>()
        .map(StickerEntry.fromJson)
        .toList(growable: false);
    return StickerSetItem(
      id: parseUint64Id(json['id'] ?? json['setId']),
      title: _parseString(json['title']),
      shortName: _parseString(json['shortName']),
      thumbDocId: parseUint64Id(json['thumbDocId']),
      stickers: stickers,
      accessHash: parseUint64Id(json['accessHash']),
      isInstalled: _parseBool(json['isInstalled']),
      isFeatured: _parseBool(json['isFeatured']),
      isOfficial: _parseBool(json['isOfficial']),
      isEmoji: _parseBool(json['isEmoji']),
      isMasks: _parseBool(json['isMasks']),
      count: _parseInt(json['count'], stickers.length),
    );
  }

  final int id;
  final String title;
  final String shortName;
  final int thumbDocId;
  final List<StickerEntry> stickers;
  final int accessHash;
  final bool isInstalled;
  final bool isFeatured;
  final bool isOfficial;
  final bool isEmoji;
  final bool isMasks;
  final int count;

  int get setId => id;
}

class StickerSetsState {
  const StickerSetsState({
    this.sets = const <StickerSetItem>[],
    this.favedStickers = const <StickerEntry>[],
    this.recentStickers = const <StickerEntry>[],
  });

  const StickerSetsState.empty() : this();

  factory StickerSetsState.fromJson(Map<String, dynamic> json) {
    final rawSets = _parseList(json['sets']);
    final rawFaved = _parseList(json['favedStickers']);
    final rawRecent = _parseList(json['recentStickers']);
    return StickerSetsState(
      sets: rawSets
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(StickerSetItem.fromJson)
          .toList(growable: false),
      favedStickers: rawFaved
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(StickerEntry.fromJson)
          .where((e) => e.docId != 0)
          .toList(growable: false),
      recentStickers: rawRecent
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(StickerEntry.fromJson)
          .where((e) => e.docId != 0)
          .toList(growable: false),
    );
  }

  final List<StickerSetItem> sets;
  final List<StickerEntry> favedStickers;
  final List<StickerEntry> recentStickers;
}

class SavedGifItem {
  const SavedGifItem({
    required this.docId,
    required this.width,
    required this.height,
    required this.mimeType,
  });

  factory SavedGifItem.fromJson(Map<String, dynamic> json) {
    return SavedGifItem(
      docId: parseUint64Id(json['docId']),
      width: json['w'] as int? ?? 320,
      height: json['h'] as int? ?? 240,
      mimeType: json['mimeType'] as String? ?? 'video/mp4',
    );
  }

  final int docId;
  final int width;
  final int height;
  final String mimeType;
}

class CustomEmojiEntryItem {
  const CustomEmojiEntryItem({
    required this.docId,
    required this.emoji,
    this.isColored = false,
  });

  factory CustomEmojiEntryItem.fromJson(Map<String, dynamic> json) {
    return CustomEmojiEntryItem(
      docId: parseUint64Id(json['docId']),
      emoji: json['emoji'] as String? ?? '',
      isColored: _parseBool(json['isColored'], false),
    );
  }

  final int docId;
  final String emoji;
  final bool isColored;
}

class CustomEmojiSetItem {
  const CustomEmojiSetItem({
    required this.id,
    this.accessHash = 0,
    required this.title,
    required this.shortName,
    required this.thumbDocId,
    required this.items,
    this.isInstalled = true,
    this.isFeatured = false,
  });

  factory CustomEmojiSetItem.fromJson(Map<String, dynamic> json) {
    final raw = json['items'] as List<dynamic>? ?? const [];
    return CustomEmojiSetItem(
      id: parseUint64Id(json['id']),
      accessHash: parseUint64Id(json['accessHash']),
      title: json['title'] as String? ?? '',
      shortName: json['shortName'] as String? ?? '',
      thumbDocId: parseUint64Id(json['thumbDocId']),
      items: raw
          .whereType<Map<String, dynamic>>()
          .map(CustomEmojiEntryItem.fromJson)
          .toList(growable: false),
      isInstalled: _parseBool(json['isInstalled'], true),
      isFeatured: _parseBool(json['isFeatured'], false),
    );
  }

  final int id;
  final int accessHash;
  final String title;
  final String shortName;
  final int thumbDocId;
  final List<CustomEmojiEntryItem> items;
  final bool isInstalled;
  final bool isFeatured;
}

class EmojiStatusEntryItem {
  const EmojiStatusEntryItem({
    this.docId = 0,
    this.emoji = '',
    this.isColored = false,
    this.collectibleId = 0,
    this.title = '',
    this.slug = '',
    this.patternDocId = 0,
    this.centerColor = 0,
    this.edgeColor = 0,
    this.patternColor = 0,
    this.textColor = 0,
  });

  factory EmojiStatusEntryItem.fromJson(Map<String, dynamic> json) {
    return EmojiStatusEntryItem(
      docId: parseUint64Id(json['docId']),
      emoji: _parseString(json['emoji']),
      isColored: _parseBool(json['isColored'], false),
      collectibleId: parseUint64Id(json['collectibleId']),
      title: _parseString(json['title']),
      slug: _parseString(json['slug']),
      patternDocId: parseUint64Id(json['patternDocId']),
      centerColor: _parseInt(json['centerColor']),
      edgeColor: _parseInt(json['edgeColor']),
      patternColor: _parseInt(json['patternColor']),
      textColor: _parseInt(json['textColor']),
    );
  }

  final int docId;
  final String emoji;
  final bool isColored;
  final int collectibleId;
  final String title;
  final String slug;
  final int patternDocId;
  final int centerColor;
  final int edgeColor;
  final int patternColor;
  final int textColor;

  bool get isCollectible => collectibleId != 0;
}

class EmojiStatusGroupItem {
  const EmojiStatusGroupItem({
    this.iconDocId = 0,
    this.emoticons = const <String>[],
    this.type = 'normal',
  });

  factory EmojiStatusGroupItem.fromJson(Map<String, dynamic> json) {
    final rawType = _parseString(json['type'], 'normal').trim();
    final type = (rawType == 'greeting' || rawType == 'premium')
        ? rawType
        : 'normal';
    return EmojiStatusGroupItem(
      iconDocId: parseUint64Id(json['iconDocId']),
      emoticons: _parseStringList(json['emoticons']),
      type: type,
    );
  }

  final int iconDocId;
  final List<String> emoticons;
  final String type;
}

class EmojiStatusesData {
  const EmojiStatusesData({
    this.colored = const <EmojiStatusEntryItem>[],
    this.recent = const <EmojiStatusEntryItem>[],
    this.defaultList = const <EmojiStatusEntryItem>[],
    this.collectibles = const <EmojiStatusEntryItem>[],
    this.groups = const <EmojiStatusGroupItem>[],
    this.selfStatusUntil = 0,
  });

  static const EmojiStatusesData empty = EmojiStatusesData();

  static List<EmojiStatusEntryItem> _parseEntries(dynamic raw) {
    return _parseList(raw)
        .map(_parseMap)
        .whereType<Map<String, dynamic>>()
        .map(EmojiStatusEntryItem.fromJson)
        .toList(growable: false);
  }

  factory EmojiStatusesData.fromJson(Map<String, dynamic> json) {
    return EmojiStatusesData(
      colored: _parseEntries(json['colored']),
      recent: _parseEntries(json['recent']),
      defaultList: _parseEntries(json['defaultList'] ?? json['default']),
      collectibles: _parseEntries(json['collectibles']),
      groups: _parseList(json['groups'])
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(EmojiStatusGroupItem.fromJson)
          .toList(growable: false),
      selfStatusUntil: _parseInt(json['selfStatusUntil']),
    );
  }

  final List<EmojiStatusEntryItem> colored;
  final List<EmojiStatusEntryItem> recent;
  final List<EmojiStatusEntryItem> defaultList;
  final List<EmojiStatusEntryItem> collectibles;
  final List<EmojiStatusGroupItem> groups;
  final int selfStatusUntil;
}

class InlineGifResultItem {
  const InlineGifResultItem({
    required this.id,
    required this.queryId,
    required this.docId,
    required this.width,
    required this.height,
    required this.mimeType,
  });

  factory InlineGifResultItem.fromJson(Map<String, dynamic> json) {
    return InlineGifResultItem(
      id: _parseString(json['id']),
      queryId: _parseString(json['queryId']),
      docId: parseUint64Id(json['docId']),
      width: _parseInt(json['w'], 320),
      height: _parseInt(json['h'], 240),
      mimeType: _parseString(json['mimeType'], 'video/mp4'),
    );
  }

  final String id;
  final String queryId;
  final int docId;
  final int width;
  final int height;
  final String mimeType;
}

class VoiceRecordState {
  const VoiceRecordState({
    required this.recording,
    required this.level,
    required this.durationMs,
    this.error = '',
  });

  const VoiceRecordState.idle()
      : recording = false,
        level = 0.0,
        durationMs = 0,
        error = '';

  factory VoiceRecordState.fromJson(Map<String, dynamic> json) {
    return VoiceRecordState(
      recording: json['recording'] as bool? ?? false,
      level: (json['level'] as num?)?.toDouble() ?? 0.0,
      durationMs: json['durationMs'] as int? ?? 0,
      error: json['error'] as String? ?? '',
    );
  }

  final bool recording;
  final double level;
  final int durationMs;
  final String error;
}

