part of '../chat_models.dart';

int parseUint64Id(dynamic raw) {
  if (raw is int) return raw;
  if (raw is String) {
    return BigInt.tryParse(raw.trim())?.toSigned(64).toInt() ?? 0;
  }
  if (raw is num) return raw.toInt();
  return 0;
}

int _parseInt(dynamic raw, [int fallback = 0]) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim()) ?? fallback;
  return fallback;
}

String _parseString(dynamic raw, [String fallback = '']) {
  if (raw is String) return raw;
  if (raw is num || raw is bool) return raw.toString();
  return fallback;
}

bool _parseBool(dynamic raw, [bool fallback = false]) {
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  if (raw is String) {
    final s = raw.trim().toLowerCase();
    if (s == 'true' || s == '1') return true;
    if (s == 'false' || s == '0') return false;
  }
  return fallback;
}

double _parseDouble(dynamic raw, [double fallback = 0.0]) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw.trim()) ?? fallback;
  return fallback;
}

List<dynamic> _parseList(dynamic raw) =>
    raw is List ? raw : const <dynamic>[];

Map<String, dynamic>? _parseMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  return null;
}

String formatUint64Id(int id) => BigInt.from(id).toUnsigned(64).toString();

String formatGroupedInt(int value, {String sep = ' '}) {
  final isNeg = value < 0;
  final digits = isNeg ? value.toString().substring(1) : value.toString();
  if (digits.length <= 3) {
    return isNeg ? '-$digits' : digits;
  }
  final buf = StringBuffer(isNeg ? '-' : '');
  final firstLen = digits.length % 3;
  var i = firstLen == 0 ? 3 : firstLen;
  buf.write(digits.substring(0, i));
  while (i < digits.length) {
    buf.write(sep);
    buf.write(digits.substring(i, i + 3));
    i += 3;
  }
  return buf.toString();
}

List<String> _parseStringList(dynamic raw) {
  if (raw is List) {
    return raw
        .map((e) => e.toString())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }
  if (raw is String && raw.trim().isNotEmpty) {
    return raw
        .trim()
        .split(RegExp(r'[\s,]+'))
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }
  return const <String>[];
}

class SessionState {
  const SessionState({
    required this.authorized,
    required this.connectionState,
    required this.selfId,
    required this.selfName,
    this.selfFirstName = '',
    this.selfLastName = '',
    required this.selfUsername,
    required this.selfPhone,
    this.selfBio = '',
    required this.selfColorIndex,
    this.selfIsPremium = false,
    this.bioLimit = 70,
  });

  const SessionState.initial()
      : authorized = false,
        connectionState = 'unauthorized',
        selfId = 0,
        selfName = '',
        selfFirstName = '',
        selfLastName = '',
        selfUsername = '',
        selfPhone = '',
        selfBio = '',
        selfColorIndex = 0,
        selfIsPremium = false,
        bioLimit = 70;

  factory SessionState.fromJson(Map<String, dynamic> json) {
    final isPrem = _parseBool(json['selfIsPremium']);
    return SessionState(
      authorized: _parseBool(json['authorized']),
      connectionState: _parseString(json['connectionState'], 'unauthorized'),
      selfId: parseUint64Id(json['selfId']),
      selfName: _parseString(json['selfName']),
      selfFirstName: _parseString(json['selfFirstName']),
      selfLastName: _parseString(json['selfLastName']),
      selfUsername: _parseString(json['selfUsername']),
      selfPhone: _parseString(json['selfPhone']),
      selfBio: _parseString(json['selfBio']),
      selfColorIndex: _parseInt(json['selfColorIndex']),
      selfIsPremium: isPrem,
      bioLimit: _parseInt(json['bioLimit'], isPrem ? 140 : 70),
    );
  }

  final bool authorized;
  final String connectionState;
  final int selfId;
  final String selfName;
  final String selfFirstName;
  final String selfLastName;
  final String selfUsername;
  final String selfPhone;
  final String selfBio;
  final int selfColorIndex;
  final bool selfIsPremium;
  final int bioLimit;
}

class FolderItem {
  const FolderItem({
    required this.kind,
    required this.filterId,
    required this.title,
    required this.icon,
    this.iconEmoji = '',
    required this.unreadCount,
    required this.unmutedUnreadCount,
    required this.mutedUnreadCount,
    this.colorIndex = -1,
    this.titleEntities = const <MessageEntity>[],
    this.titleStatic = true,
  });

  factory FolderItem.fromJson(Map<String, dynamic> json) {
    final rawTitleEntities = _parseList(json['titleEntities']);
    return FolderItem(
      kind: _parseInt(json['kind']),
      filterId: _parseInt(json['filterId']),
      title: _parseString(json['title']),
      icon: _parseString(json['icon'], 'folder'),
      iconEmoji: _parseString(json['iconEmoji']),
      unreadCount: _parseInt(json['unreadCount']),
      unmutedUnreadCount: _parseInt(json['unmutedUnreadCount']),
      mutedUnreadCount: _parseInt(json['mutedUnreadCount']),
      colorIndex: _parseInt(json['colorIndex'], -1),
      titleEntities: rawTitleEntities
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(MessageEntity.fromJson)
          .toList(growable: false),
      titleStatic: _parseBool(json['titleStatic'], true),
    );
  }

  final int kind;
  final int filterId;
  final String title;
  final String icon;
  final String iconEmoji;
  final int unreadCount;
  final int unmutedUnreadCount;
  final int mutedUnreadCount;
  final int colorIndex;
  final List<MessageEntity> titleEntities;
  final bool titleStatic;
}

class DialogRecentTopicItem {
  const DialogRecentTopicItem({
    required this.rootMsgId,
    required this.title,
    this.iconEmojiId = 0,
    this.iconColor = 0,
    this.unreadCount = 0,
    this.isMuted = false,
  });

  factory DialogRecentTopicItem.fromJson(Map<String, dynamic> json) {
    return DialogRecentTopicItem(
      rootMsgId: parseUint64Id(json['rootMsgId'] ?? json['rootId']),
      title: _parseString(json['title']),
      iconEmojiId: parseUint64Id(json['iconEmojiId'] ?? json['iconId']),
      iconColor: _parseInt(json['iconColor'] ?? json['colorId']),
      unreadCount: _parseInt(json['unreadCount']),
      isMuted: _parseBool(json['isMuted']),
    );
  }

  final int rootMsgId;
  final String title;
  final int iconEmojiId;
  final int iconColor;
  final int unreadCount;
  final bool isMuted;
}

class DialogItem {
  const DialogItem({
    required this.peerId,
    required this.title,
    required this.peerKind,
    required this.isVerified,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    required this.isPinned,
    required this.isMuted,
    required this.unreadCount,
    this.unreadTopicsCount = 0,
    this.unreadMessagesCount = 0,
    required this.unreadMentions,
    this.unreadReactionsCount = 0,
    this.ttlPeriod = 0,
    required this.lastDate,
    required this.lastOut,
    required this.lastRead,
    required this.lastPreview,
    required this.lastSenderId,
    required this.lastSenderName,
    required this.lastSenderColorIndex,
    required this.lastSenderHasAvatar,
    this.isOnline = false,
    this.typingText = '',
    this.isForum = false,
    this.emojiStatusDocId = 0,
    this.isArchived = false,
    this.draftText = '',
    this.recentTopics = const <DialogRecentTopicItem>[],
    this.lastMessageEntities = const <MessageEntity>[],
    this.lastMediaKind = '',
    this.lastMediaDocId = 0,
    this.lastMediaMsgId = 0,
    this.isPremium = false,
    this.isScam = false,
    this.isFake = false,
    this.isSelf = false,
    this.hasStories = false,
    this.hasUnreadStories = false,
  });

  factory DialogItem.fromJson(Map<String, dynamic> json) {
    final rawRecentTopics = _parseList(json['recentTopics']);
    final rawLastEntities = _parseList(json['lastMessageEntities']);
    return DialogItem(
      peerId: parseUint64Id(json['peerId']),
      title: _parseString(json['title']),
      peerKind: _parseString(json['peerKind'], 'user'),
      isVerified: _parseBool(json['isVerified']),
      colorIndex: _parseInt(json['colorIndex']),
      initials: _parseString(json['initials'], '?'),
      hasAvatar: _parseBool(json['hasAvatar']),
      isPinned: _parseBool(json['isPinned']),
      isMuted: _parseBool(json['isMuted']),
      unreadCount: _parseInt(json['unreadCount']),
      unreadTopicsCount: _parseInt(json['unreadTopicsCount']),
      unreadMessagesCount: _parseInt(json['unreadMessagesCount']),
      unreadMentions: _parseInt(json['unreadMentions']),
      unreadReactionsCount: _parseInt(json['unreadReactionsCount']),
      ttlPeriod: _parseInt(json['ttlPeriod']),
      lastDate: _parseInt(json['lastDate']),
      lastOut: _parseBool(json['lastOut']),
      lastRead: _parseBool(json['lastRead'], true),
      lastPreview: _parseString(json['lastPreview']),
      lastSenderId: parseUint64Id(json['lastSenderId']),
      lastSenderName: _parseString(json['lastSenderName']),
      lastSenderColorIndex: _parseInt(json['lastSenderColorIndex']),
      lastSenderHasAvatar: _parseBool(json['lastSenderHasAvatar']),
      isOnline: _parseBool(json['isOnline']),
      typingText: _parseString(json['typingText']),
      isForum: _parseBool(json['isForum']),
      emojiStatusDocId: parseUint64Id(json['emojiStatusDocId']),
      isArchived: _parseBool(json['isArchived']),
      draftText: _parseString(json['draftText']),
      recentTopics: rawRecentTopics
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(DialogRecentTopicItem.fromJson)
          .toList(growable: false),
      lastMessageEntities: rawLastEntities
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(MessageEntity.fromJson)
          .toList(growable: false),
      lastMediaKind: _parseString(json['lastMediaKind']),
      lastMediaDocId: parseUint64Id(json['lastMediaDocId']),
      lastMediaMsgId: parseUint64Id(json['lastMediaMsgId']),
      isPremium: _parseBool(json['isPremium']),
      isScam: _parseBool(json['isScam']),
      isFake: _parseBool(json['isFake']),
      isSelf: _parseBool(json['isSelf']),
      hasStories: _parseBool(json['hasStories']),
      hasUnreadStories: _parseBool(json['hasUnreadStories']),
    );
  }

  final int peerId;
  final String title;
  final String peerKind;
  final bool isVerified;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isPinned;
  final bool isMuted;
  final int unreadCount;
  final int unreadTopicsCount;
  final int unreadMessagesCount;
  final int unreadMentions;
  final int unreadReactionsCount;
  final int ttlPeriod;
  final int lastDate;
  final bool lastOut;
  final bool lastRead;
  final String lastPreview;
  final int lastSenderId;
  final String lastSenderName;
  final int lastSenderColorIndex;
  final bool lastSenderHasAvatar;
  final bool isOnline;
  final String typingText;
  final bool isForum;
  final int emojiStatusDocId;
  final bool isArchived;
  final String draftText;
  final List<DialogRecentTopicItem> recentTopics;
  final List<MessageEntity> lastMessageEntities;
  final String lastMediaKind;
  final int lastMediaDocId;
  final int lastMediaMsgId;
  final bool isPremium;
  final bool isScam;
  final bool isFake;
  final bool isSelf;
  final bool hasStories;
  final bool hasUnreadStories;
}

class MessageEntity {
  const MessageEntity({
    required this.type,
    required this.offset,
    required this.length,
    required this.data,
  });

  factory MessageEntity.fromJson(Map<String, dynamic> json) {
    var type = _parseString(json['type']);
    var data = _parseString(json['data']);
    final rawDocId = json['documentId'];
    if (data.isEmpty && rawDocId != null) {
      final docId = rawDocId.toString().trim();
      if (docId.isNotEmpty && docId != '0') {
        data = docId;
        if (type.isEmpty) {
          type = 'custom_emoji';
        }
      }
    }
    return MessageEntity(
      type: type,
      offset: _parseInt(json['offset']),
      length: _parseInt(json['length']),
      data: data,
    );
  }

  final String type;
  final int offset;
  final int length;
  final String data;
}

typedef TextEntity = MessageEntity;

class BotCommandItem {
  const BotCommandItem({
    required this.command,
    this.description = '',
    this.botUserId = 0,
  });

  factory BotCommandItem.fromJson(Map<String, dynamic> json) {
    return BotCommandItem(
      command: _parseString(json['command']),
      description: _parseString(json['description']),
      botUserId: parseUint64Id(json['botUserId']),
    );
  }

  final String command;
  final String description;
  final int botUserId;
}

class MessageReaction {
  const MessageReaction({
    required this.emoji,
    required this.customId,
    required this.count,
    required this.chosen,
  });

  factory MessageReaction.fromJson(Map<String, dynamic> json) {
    return MessageReaction(
      emoji: _parseString(json['emoji']),
      customId: parseUint64Id(json['customId']),
      count: _parseInt(json['count']),
      chosen: _parseBool(json['chosen']),
    );
  }

  final String emoji;
  final int customId;
  final int count;
  final bool chosen;
}

