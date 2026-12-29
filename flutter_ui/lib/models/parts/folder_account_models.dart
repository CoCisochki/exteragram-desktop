part of '../chat_models.dart';

class FolderPeerBrief {
  const FolderPeerBrief({
    required this.peerId,
    this.title = '',
    this.peerKind = 'user',
    this.isSelf = false,
    this.isForum = false,
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
  });

  factory FolderPeerBrief.fromJson(Map<String, dynamic> json) {
    return FolderPeerBrief(
      peerId: parseUint64Id(json['peerId']),
      title: _parseString(json['title']),
      peerKind: _parseString(json['peerKind'], 'user'),
      isSelf: _parseBool(json['isSelf']),
      isForum: _parseBool(json['isForum']),
      colorIndex: _parseInt(json['colorIndex']),
      initials: _parseString(json['initials'], '?'),
      hasAvatar: _parseBool(json['hasAvatar']),
    );
  }

  final int peerId;
  final String title;
  final String peerKind;
  final bool isSelf;
  final bool isForum;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
}

typedef ChatFolderPeerBrief = FolderPeerBrief;

class ChatFolderDetail {
  const ChatFolderDetail({
    required this.id,
    required this.title,
    required this.icon,
    this.iconEmoji = '',
    required this.contacts,
    required this.nonContacts,
    required this.groups,
    required this.channels,
    required this.bots,
    required this.excludeMuted,
    required this.excludeRead,
    required this.excludeArchived,
    required this.includeCount,
    required this.excludeCount,
    this.includePeerIds = const <int>[],
    this.excludePeerIds = const <int>[],
    this.includePeers = const <FolderPeerBrief>[],
    this.excludePeers = const <FolderPeerBrief>[],
    this.colorIndex = -1,
    this.titleEntities = const <MessageEntity>[],
    this.titleStatic = true,
  });

  factory ChatFolderDetail.fromJson(Map<String, dynamic> json) {
    final incRaw = json['includePeerIds'] as List<dynamic>? ?? const [];
    final excRaw = json['excludePeerIds'] as List<dynamic>? ?? const [];
    final incPeersRaw = _parseList(json['includePeers']);
    final excPeersRaw = _parseList(json['excludePeers']);
    final incPeers = incPeersRaw
        .map(_parseMap)
        .whereType<Map<String, dynamic>>()
        .map(FolderPeerBrief.fromJson)
        .where((p) => p.peerId != 0)
        .toList(growable: false);
    final excPeers = excPeersRaw
        .map(_parseMap)
        .whereType<Map<String, dynamic>>()
        .map(FolderPeerBrief.fromJson)
        .where((p) => p.peerId != 0)
        .toList(growable: false);
    final incIds = incRaw
        .map(parseUint64Id)
        .where((id) => id != 0)
        .toList(growable: false);
    final excIds = excRaw
        .map(parseUint64Id)
        .where((id) => id != 0)
        .toList(growable: false);
    final rawTitleEntities = _parseList(json['titleEntities']);
    return ChatFolderDetail(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      icon: json['icon'] as String? ?? '',
      iconEmoji: json['iconEmoji'] as String? ?? '',
      contacts: json['contacts'] as bool? ?? false,
      nonContacts: json['nonContacts'] as bool? ?? false,
      groups: json['groups'] as bool? ?? false,
      channels: json['channels'] as bool? ?? false,
      bots: json['bots'] as bool? ?? false,
      excludeMuted: json['excludeMuted'] as bool? ?? false,
      excludeRead: json['excludeRead'] as bool? ?? false,
      excludeArchived: json['excludeArchived'] as bool? ?? false,
      includeCount: json['includeCount'] as int? ?? 0,
      excludeCount: json['excludeCount'] as int? ?? 0,
      includePeerIds: incIds.isNotEmpty
          ? incIds
          : incPeers.map((p) => p.peerId).toList(growable: false),
      excludePeerIds: excIds.isNotEmpty
          ? excIds
          : excPeers.map((p) => p.peerId).toList(growable: false),
      includePeers: incPeers,
      excludePeers: excPeers,
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? -1,
      titleEntities: rawTitleEntities
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(MessageEntity.fromJson)
          .toList(growable: false),
      titleStatic: _parseBool(json['titleStatic'], true),
    );
  }

  final int id;
  final String title;
  final String icon;
  final String iconEmoji;
  final bool contacts;
  final bool nonContacts;
  final bool groups;
  final bool channels;
  final bool bots;
  final bool excludeMuted;
  final bool excludeRead;
  final bool excludeArchived;
  final int includeCount;
  final int excludeCount;
  final List<int> includePeerIds;
  final List<int> excludePeerIds;
  final List<FolderPeerBrief> includePeers;
  final List<FolderPeerBrief> excludePeers;
  final int colorIndex;
  final List<MessageEntity> titleEntities;
  final bool titleStatic;
}

class ContactPeerItem {
  const ContactPeerItem({
    required this.peerId,
    required this.name,
    required this.username,
    required this.isOnline,
    required this.onlineText,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
  });

  factory ContactPeerItem.fromJson(Map<String, dynamic> json) {
    return ContactPeerItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      isOnline: json['isOnline'] as bool? ?? false,
      onlineText: json['onlineText'] as String? ?? '',
      colorIndex: json['colorIndex'] as int? ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
    );
  }

  final int peerId;
  final String name;
  final String username;
  final bool isOnline;
  final String onlineText;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
}

class SessionEntryItem {
  const SessionEntryItem({
    required this.hash,
    required this.isCurrent,
    required this.name,
    this.info = '',
    required this.platform,
    required this.system,
    required this.ip,
    required this.location,
    required this.active,
    required this.activeTime,
    this.callsDisabled = false,
    this.encryptedDisabled = false,
  });

  factory SessionEntryItem.fromJson(Map<String, dynamic> json) {
    return SessionEntryItem(
      hash: json['hash']?.toString() ?? '0',
      isCurrent: _parseBool(json['isCurrent']),
      name: _parseString(json['name']),
      info: _parseString(json['info']),
      platform: _parseString(json['platform']),
      system: _parseString(json['system']),
      ip: _parseString(json['ip']),
      location: _parseString(json['location']),
      active: _parseString(json['active']),
      activeTime: _parseInt(json['activeTime']),
      callsDisabled: _parseBool(json['callsDisabled']),
      encryptedDisabled: _parseBool(json['encryptedDisabled']),
    );
  }

  final String hash;
  final bool isCurrent;
  final String name;
  final String info;
  final String platform;
  final String system;
  final String ip;
  final String location;
  final String active;
  final int activeTime;
  final bool callsDisabled;
  final bool encryptedDisabled;
}

class BlockedPeerItem {
  const BlockedPeerItem({
    required this.peerId,
    required this.title,
    required this.username,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
  });

  factory BlockedPeerItem.fromJson(Map<String, dynamic> json) {
    return BlockedPeerItem(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      username: json['username'] as String? ?? '',
      colorIndex: json['colorIndex'] as int? ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
    );
  }

  final int peerId;
  final String title;
  final String username;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
}

class PrivacyTtlState {
  const PrivacyTtlState({
    required this.historyTtlSec,
    required this.accountTtlDays,
  });

  const PrivacyTtlState.defaults()
      : historyTtlSec = 0,
        accountTtlDays = 180;

  factory PrivacyTtlState.fromJson(Map<String, dynamic> json) {
    return PrivacyTtlState(
      historyTtlSec: json['historyTtlSec'] as int? ?? 0,
      accountTtlDays: json['accountTtlDays'] as int? ?? 180,
    );
  }

  final int historyTtlSec;
  final int accountTtlDays;
}

class ProxyEntryItem {
  const ProxyEntryItem({
    required this.type,
    required this.host,
    required this.port,
    required this.user,
  });

  factory ProxyEntryItem.fromJson(Map<String, dynamic> json) {
    return ProxyEntryItem(
      type: json['type'] as String? ?? 'socks5',
      host: json['host'] as String? ?? '',
      port: json['port'] as int? ?? 1080,
      user: json['user'] as String? ?? '',
    );
  }

  final String type;
  final String host;
  final int port;
  final String user;
}

class ProxiesState {
  const ProxiesState({
    required this.mode,
    required this.selectedIdx,
    required this.proxies,
    this.tryIPv6 = false,
    this.useForCalls = false,
    this.rotationEnabled = false,
    this.rotationTimeout = 0,
  });

  const ProxiesState.initial()
      : mode = 'system',
        selectedIdx = -1,
        proxies = const <ProxyEntryItem>[],
        tryIPv6 = false,
        useForCalls = false,
        rotationEnabled = false,
        rotationTimeout = 0;

  factory ProxiesState.fromJson(Map<String, dynamic> json) {
    final raw = json['proxies'] as List<dynamic>? ?? const [];
    return ProxiesState(
      mode: json['mode'] as String? ?? 'system',
      selectedIdx: (json['selectedIdx'] as num?)?.toInt() ?? -1,
      proxies: raw
          .whereType<Map<String, dynamic>>()
          .map(ProxyEntryItem.fromJson)
          .toList(growable: false),
      tryIPv6: json['tryIPv6'] as bool? ?? false,
      useForCalls: (json['useForCalls'] as bool?) ??
          (json['useProxyForCalls'] as bool?) ??
          false,
      rotationEnabled: (json['rotationEnabled'] as bool?) ??
          (json['proxyRotationEnabled'] as bool?) ??
          false,
      rotationTimeout: (json['rotationTimeout'] as num?)?.toInt() ??
          (json['proxyRotationTimeout'] as num?)?.toInt() ??
          0,
    );
  }

  final String mode;
  final int selectedIdx;
  final List<ProxyEntryItem> proxies;
  final bool tryIPv6;
  final bool useForCalls;
  final bool rotationEnabled;
  final int rotationTimeout;
}

class AccountEntryItem {
  const AccountEntryItem({
    required this.index,
    required this.isActive,
    required this.userId,
    required this.name,
    required this.username,
    required this.phone,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    this.unreadCount = 0,
  });

  factory AccountEntryItem.fromJson(Map<String, dynamic> json) {
    return AccountEntryItem(
      index: json['index'] as int? ?? 0,
      isActive: json['isActive'] as bool? ?? false,
      userId: parseUint64Id(json['userId']),
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      colorIndex: json['colorIndex'] as int? ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
    );
  }

  final int index;
  final bool isActive;
  final int userId;
  final String name;
  final String username;
  final String phone;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final int unreadCount;
}

typedef AccountSummary = AccountEntryItem;

class CallStateInfo {
  const CallStateInfo({
    required this.active,
    required this.peerId,
    required this.peerName,
    required this.colorIndex,
    required this.initials,
    required this.state,
    required this.muted,
    required this.isIncoming,
    this.isVideo = false,
    this.cameraSharing = false,
    this.remoteVideoActive = false,
    this.playbackVolume = 100,
    this.durationMs = 0,
    this.emojiFingerprint = const <String>[],
    this.signalBars = 0,
    this.screenSharing = false,
    this.noiseSuppression = false,
    this.audioDucking = false,
  });

  const CallStateInfo.inactive()
      : active = false,
        peerId = 0,
        peerName = '',
        colorIndex = 0,
        initials = '?',
        state = 'ended',
        muted = false,
        isIncoming = false,
        isVideo = false,
        cameraSharing = false,
        remoteVideoActive = false,
        playbackVolume = 100,
        durationMs = 0,
        emojiFingerprint = const <String>[],
        signalBars = 0,
        screenSharing = false,
        noiseSuppression = false,
        audioDucking = false;

  factory CallStateInfo.fromJson(Map<String, dynamic> json) {
    return CallStateInfo(
      active: json['active'] as bool? ?? false,
      peerId: parseUint64Id(json['peerId']),
      peerName: json['peerName'] as String? ?? '',
      colorIndex: json['colorIndex'] as int? ?? 0,
      initials: json['initials'] as String? ?? '?',
      state: json['state'] as String? ?? 'connecting',
      muted: json['muted'] as bool? ?? false,
      isIncoming: json['isIncoming'] as bool? ?? false,
      isVideo: json['isVideo'] as bool? ?? false,
      cameraSharing: json['cameraSharing'] as bool? ?? false,
      remoteVideoActive: json['remoteVideoActive'] as bool? ?? false,
      playbackVolume: (json['playbackVolume'] as num?)?.toInt() ?? 100,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      emojiFingerprint: _parseStringList(json['emojiFingerprint']),
      signalBars: (json['signalBars'] as num?)?.toInt() ?? 0,
      screenSharing: json['screenSharing'] as bool? ?? false,
      noiseSuppression: json['noiseSuppression'] as bool? ?? false,
      audioDucking: json['audioDucking'] as bool? ?? false,
    );
  }

  final bool active;
  final int peerId;
  final String peerName;
  final int colorIndex;
  final String initials;
  final String state;
  final bool muted;
  final bool isIncoming;
  final bool isVideo;
  final bool cameraSharing;
  final bool remoteVideoActive;
  final int playbackVolume;
  final int durationMs;
  final List<String> emojiFingerprint;
  final int signalBars;
  final bool screenSharing;
  final bool noiseSuppression;
  final bool audioDucking;
}

class StorageStatsInfo {
  const StorageStatsInfo({
    required this.dbBytes,
    required this.mediaBytes,
    required this.totalBytes,
    required this.itemCount,
  });

  const StorageStatsInfo.zero()
      : dbBytes = 0,
        mediaBytes = 0,
        totalBytes = 0,
        itemCount = 0;

  factory StorageStatsInfo.fromJson(Map<String, dynamic> json) {
    return StorageStatsInfo(
      dbBytes: json['dbBytes'] as int? ?? 0,
      mediaBytes: json['mediaBytes'] as int? ?? 0,
      totalBytes: json['totalBytes'] as int? ?? 0,
      itemCount: json['itemCount'] as int? ?? 0,
    );
  }

  final int dbBytes;
  final int mediaBytes;
  final int totalBytes;
  final int itemCount;
}

class LanguageItem {
  const LanguageItem({
    required this.id,
    required this.name,
    required this.nativeName,
    required this.isCurrent,
  });

  factory LanguageItem.fromJson(Map<String, dynamic> json) {
    return LanguageItem(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      nativeName: json['nativeName'] as String? ?? '',
      isCurrent: json['isCurrent'] as bool? ?? false,
    );
  }

  final String id;
  final String name;
  final String nativeName;
  final bool isCurrent;
}

