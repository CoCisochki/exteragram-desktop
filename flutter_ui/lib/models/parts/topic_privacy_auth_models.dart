part of '../chat_models.dart';

class ForumTopicItem {
  const ForumTopicItem({
    required this.rootId,
    required this.title,
    required this.colorId,
    required this.iconId,
    required this.isGeneral,
    required this.closed,
    required this.isPinned,
    required this.unreadCount,
    required this.isMuted,
    required this.lastPreview,
    required this.lastDate,
    required this.lastFromName,
    this.lastMsgOut = false,
    this.lastMsgRead = true,
    this.lastMsgSenderIsSelf = false,
    this.unreadMentions = 0,
    this.unreadReactions = 0,
    this.inboxReadTillId = 0,
    this.hidden = false,
    this.lastMessageEntities = const <MessageEntity>[],
    this.lastMediaKind = '',
    this.lastMediaDocId = 0,
    this.lastMediaMsgId = 0,
    this.lastSenderId = 0,
    this.lastSenderName = '',
    this.messagesCount = -1,
    this.link = '',
    this.creatorId = 0,
    this.creationDate = 0,
  });

  factory ForumTopicItem.fromJson(Map<String, dynamic> json) {
    final rawLastEntities = _parseList(json['lastMessageEntities']);
    return ForumTopicItem(
      rootId: parseUint64Id(json['rootId']),
      title: json['title'] as String? ?? '',
      colorId: json['colorId'] as int? ?? 0,
      iconId: parseUint64Id(json['iconId']),
      isGeneral: json['isGeneral'] as bool? ?? false,
      closed: json['closed'] as bool? ?? false,
      isPinned: json['isPinned'] as bool? ?? false,
      unreadCount: json['unreadCount'] as int? ?? 0,
      isMuted: json['isMuted'] as bool? ?? false,
      lastPreview: json['lastPreview'] as String? ?? '',
      lastDate: json['lastDate'] as int? ?? 0,
      lastFromName: json['lastFromName'] as String? ?? '',
      lastMsgOut: json['lastMsgOut'] as bool? ?? false,
      lastMsgRead: json['lastMsgRead'] as bool? ?? true,
      lastMsgSenderIsSelf: json['lastMsgSenderIsSelf'] as bool? ?? false,
      unreadMentions: (json['unreadMentions'] as num?)?.toInt() ?? 0,
      unreadReactions: (json['unreadReactions'] as num?)?.toInt() ?? 0,
      inboxReadTillId: parseUint64Id(json['inboxReadTillId']),
      hidden: json['hidden'] as bool? ?? false,
      lastMessageEntities: rawLastEntities
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(MessageEntity.fromJson)
          .toList(growable: false),
      lastMediaKind: _parseString(json['lastMediaKind']),
      lastMediaDocId: parseUint64Id(json['lastMediaDocId']),
      lastMediaMsgId: parseUint64Id(json['lastMediaMsgId']),
      lastSenderId: parseUint64Id(json['lastSenderId']),
      lastSenderName: _parseString(json['lastSenderName']),
      messagesCount: _parseInt(json['messagesCount'], -1),
      link: _parseString(json['link']),
      creatorId: parseUint64Id(json['creatorId']),
      creationDate: _parseInt(json['creationDate']),
    );
  }

  final int rootId;
  final String title;
  final int colorId;
  final int iconId;
  final bool isGeneral;
  final bool closed;
  final bool isPinned;
  final int unreadCount;
  final bool isMuted;
  final String lastPreview;
  final int lastDate;
  final String lastFromName;
  final bool lastMsgOut;
  final bool lastMsgRead;
  final bool lastMsgSenderIsSelf;
  final int unreadMentions;
  final int unreadReactions;
  final int inboxReadTillId;
  final bool hidden;
  final List<MessageEntity> lastMessageEntities;
  final String lastMediaKind;
  final int lastMediaDocId;
  final int lastMediaMsgId;
  final int lastSenderId;
  final String lastSenderName;
  final int messagesCount;
  final String link;
  final int creatorId;
  final int creationDate;

  ForumTopicItem copyWith({
    int? unreadCount,
    int? unreadMentions,
    int? unreadReactions,
    int? inboxReadTillId,
    bool? isMuted,
    bool? closed,
    bool? isPinned,
    int? messagesCount,
  }) {
    return ForumTopicItem(
      rootId: rootId,
      title: title,
      colorId: colorId,
      iconId: iconId,
      isGeneral: isGeneral,
      closed: closed ?? this.closed,
      isPinned: isPinned ?? this.isPinned,
      unreadCount: unreadCount ?? this.unreadCount,
      isMuted: isMuted ?? this.isMuted,
      lastPreview: lastPreview,
      lastDate: lastDate,
      lastFromName: lastFromName,
      lastMsgOut: lastMsgOut,
      lastMsgRead: lastMsgRead,
      lastMsgSenderIsSelf: lastMsgSenderIsSelf,
      unreadMentions: unreadMentions ?? this.unreadMentions,
      unreadReactions: unreadReactions ?? this.unreadReactions,
      inboxReadTillId: inboxReadTillId ?? this.inboxReadTillId,
      hidden: hidden,
      lastMessageEntities: lastMessageEntities,
      lastMediaKind: lastMediaKind,
      lastMediaDocId: lastMediaDocId,
      lastMediaMsgId: lastMediaMsgId,
      lastSenderId: lastSenderId,
      lastSenderName: lastSenderName,
      messagesCount: messagesCount ?? this.messagesCount,
      link: link,
      creatorId: creatorId,
      creationDate: creationDate,
    );
  }
}

class NotifyExceptionItem {
  const NotifyExceptionItem({
    required this.peerId,
    required this.title,
    required this.muted,
  });

  factory NotifyExceptionItem.fromJson(Map<String, dynamic> json) {
    return NotifyExceptionItem(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      muted: json['muted'] as bool? ?? false,
    );
  }

  final int peerId;
  final String title;
  final bool muted;
}

class NotifyScopeState {
  const NotifyScopeState({
    required this.scope,
    required this.enabled,
    required this.exceptionsCount,
    required this.exceptions,
  });

  const NotifyScopeState.defaults(this.scope)
      : enabled = true,
        exceptionsCount = 0,
        exceptions = const <NotifyExceptionItem>[];

  factory NotifyScopeState.fromJson(String scope, Map<String, dynamic>? json) {
    if (json == null) {
      return NotifyScopeState.defaults(scope);
    }
    final raw = json['exceptions'] as List<dynamic>? ?? const [];
    return NotifyScopeState(
      scope: scope,
      enabled: json['enabled'] as bool? ?? true,
      exceptionsCount: json['exceptionsCount'] as int? ?? 0,
      exceptions: raw
          .whereType<Map<String, dynamic>>()
          .map(NotifyExceptionItem.fromJson)
          .toList(growable: false),
    );
  }

  final String scope;
  final bool enabled;
  final int exceptionsCount;
  final List<NotifyExceptionItem> exceptions;
}

class NotificationsState {
  const NotificationsState({
    required this.user,
    required this.group,
    required this.broadcast,
  });

  const NotificationsState.defaults()
      : user = const NotifyScopeState.defaults('user'),
        group = const NotifyScopeState.defaults('group'),
        broadcast = const NotifyScopeState.defaults('broadcast');

  factory NotificationsState.fromJson(Map<String, dynamic> json) {
    return NotificationsState(
      user: NotifyScopeState.fromJson(
        'user',
        json['user'] as Map<String, dynamic>?,
      ),
      group: NotifyScopeState.fromJson(
        'group',
        json['group'] as Map<String, dynamic>?,
      ),
      broadcast: NotifyScopeState.fromJson(
        'broadcast',
        json['broadcast'] as Map<String, dynamic>?,
      ),
    );
  }

  final NotifyScopeState user;
  final NotifyScopeState group;
  final NotifyScopeState broadcast;

  NotifyScopeState scopeFor(String scope) {
    switch (scope) {
      case 'group':
        return group;
      case 'broadcast':
        return broadcast;
      default:
        return user;
    }
  }
}

class ExperimentalOptionItem {
  const ExperimentalOptionItem({
    required this.id,
    required this.category,
    required this.name,
    required this.description,
    required this.value,
    required this.defaultValue,
    required this.restartRequired,
  });

  factory ExperimentalOptionItem.fromJson(Map<String, dynamic> json) {
    return ExperimentalOptionItem(
      id: json['id'] as String? ?? '',
      category: json['category'] as String? ?? 'Other',
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      value: json['value'] as bool? ?? false,
      defaultValue: json['defaultValue'] as bool? ?? false,
      restartRequired: json['restartRequired'] as bool? ?? false,
    );
  }

  final String id;
  final String category;
  final String name;
  final String description;
  final bool value;
  final bool defaultValue;
  final bool restartRequired;
}

class PrivacyRuleState {
  const PrivacyRuleState({
    required this.key,
    required this.option,
    this.alwaysPeerIds = const <int>[],
    this.alwaysNames = const <String>[],
    this.neverPeerIds = const <int>[],
    this.neverNames = const <String>[],
    this.alwaysPremiums = false,
    this.alwaysMiniapps = false,
    this.neverMiniapps = false,
  });

  factory PrivacyRuleState.defaultFor(String key) => PrivacyRuleState(
        key: key,
        option: key == 'phone_number' ? 'contacts' : 'everyone',
      );

  factory PrivacyRuleState.fromJson(Map<String, dynamic> json) {
    final alwaysIdsRaw = json['alwaysPeerIds'] is List
        ? json['alwaysPeerIds'] as List<dynamic>
        : const <dynamic>[];
    final alwaysNamesRaw = json['alwaysNames'] is List
        ? json['alwaysNames'] as List<dynamic>
        : const <dynamic>[];
    final neverIdsRaw = json['neverPeerIds'] is List
        ? json['neverPeerIds'] as List<dynamic>
        : const <dynamic>[];
    final neverNamesRaw = json['neverNames'] is List
        ? json['neverNames'] as List<dynamic>
        : const <dynamic>[];

    final alwaysPeerIds = <int>[];
    final alwaysNames = <String>[];
    for (var i = 0; i < alwaysIdsRaw.length; i++) {
      final id = parseUint64Id(alwaysIdsRaw[i]);
      if (id == 0) continue;
      alwaysPeerIds.add(id);
      alwaysNames.add(i < alwaysNamesRaw.length ? '${alwaysNamesRaw[i]}' : '$id');
    }

    final neverPeerIds = <int>[];
    final neverNames = <String>[];
    for (var i = 0; i < neverIdsRaw.length; i++) {
      final id = parseUint64Id(neverIdsRaw[i]);
      if (id == 0) continue;
      neverPeerIds.add(id);
      neverNames.add(i < neverNamesRaw.length ? '${neverNamesRaw[i]}' : '$id');
    }

    return PrivacyRuleState(
      key: json['key'] as String? ?? '',
      option: json['option'] as String? ?? 'everyone',
      alwaysPeerIds: List<int>.unmodifiable(alwaysPeerIds),
      alwaysNames: List<String>.unmodifiable(alwaysNames),
      neverPeerIds: List<int>.unmodifiable(neverPeerIds),
      neverNames: List<String>.unmodifiable(neverNames),
      alwaysPremiums: json['alwaysPremiums'] as bool? ?? false,
      alwaysMiniapps: json['alwaysMiniapps'] as bool? ?? false,
      neverMiniapps: json['neverMiniapps'] as bool? ?? false,
    );
  }

  final String key;
  final String option; // 'everyone', 'contacts', 'close_friends', 'nobody'
  final List<int> alwaysPeerIds;
  final List<String> alwaysNames;
  final List<int> neverPeerIds;
  final List<String> neverNames;
  final bool alwaysPremiums;
  final bool alwaysMiniapps;
  final bool neverMiniapps;

  String get displayOption {
    switch (option) {
      case 'contacts':
        return 'My Contacts';
      case 'close_friends':
        return 'Close Friends';
      case 'nobody':
        return 'Nobody';
      default:
        return 'Everybody';
    }
  }

  String get summaryLabel {
    final parts = <String>[displayOption];
    final inc = alwaysPeerIds.length +
        (alwaysPremiums ? 1 : 0) +
        (alwaysMiniapps ? 1 : 0);
    final exc = neverPeerIds.length + (neverMiniapps ? 1 : 0);
    if (inc > 0 && exc > 0) {
      parts.add('(+$inc, -$exc)');
    } else if (inc > 0) {
      parts.add('(+$inc)');
    } else if (exc > 0) {
      parts.add('(-$exc)');
    }
    return parts.join(' ');
  }

  PrivacyRuleState copyWith({
    String? option,
    List<int>? alwaysPeerIds,
    List<String>? alwaysNames,
    List<int>? neverPeerIds,
    List<String>? neverNames,
    bool? alwaysPremiums,
    bool? alwaysMiniapps,
    bool? neverMiniapps,
  }) {
    return PrivacyRuleState(
      key: key,
      option: option ?? this.option,
      alwaysPeerIds: alwaysPeerIds ?? this.alwaysPeerIds,
      alwaysNames: alwaysNames ?? this.alwaysNames,
      neverPeerIds: neverPeerIds ?? this.neverPeerIds,
      neverNames: neverNames ?? this.neverNames,
      alwaysPremiums: alwaysPremiums ?? this.alwaysPremiums,
      alwaysMiniapps: alwaysMiniapps ?? this.alwaysMiniapps,
      neverMiniapps: neverMiniapps ?? this.neverMiniapps,
    );
  }
}

class CloudPasswordInfo {
  const CloudPasswordInfo({
    this.loaded = false,
    this.hasPassword = false,
    this.hasRecovery = false,
    this.hint = '',
    this.unconfirmedPattern = '',
    this.loginEmailPattern = '',
    this.pendingResetDate = 0,
    this.unknownAlgorithm = false,
  });

  const CloudPasswordInfo.initial() : this();

  factory CloudPasswordInfo.fromJson(Map<String, dynamic> json) {
    return CloudPasswordInfo(
      loaded: true,
      hasPassword: json['hasPassword'] as bool? ?? false,
      hasRecovery: json['hasRecovery'] as bool? ?? false,
      hint: json['hint'] as String? ?? '',
      unconfirmedPattern: json['unconfirmedPattern'] as String? ?? '',
      loginEmailPattern: json['loginEmailPattern'] as String? ?? '',
      pendingResetDate: (json['pendingResetDate'] as num?)?.toInt() ?? 0,
      unknownAlgorithm: json['unknownAlgorithm'] as bool? ?? false,
    );
  }

  final bool loaded;
  final bool hasPassword;
  final bool hasRecovery;
  final String hint;
  final String unconfirmedPattern;
  final String loginEmailPattern;
  final int pendingResetDate;
  final bool unknownAlgorithm;
}

class CloudPasswordResult {
  const CloudPasswordResult({
    required this.ok,
    required this.action,
    this.error = '',
    this.unconfirmedEmailLengthCode = 0,
    this.retryDate = 0,
    this.seq = 0,
  });

  factory CloudPasswordResult.fromJson(Map<String, dynamic> json, int seq) {
    return CloudPasswordResult(
      ok: json['ok'] as bool? ?? false,
      action: json['action'] as String? ?? '',
      error: json['error'] as String? ?? '',
      unconfirmedEmailLengthCode:
          (json['unconfirmedEmailLengthCode'] as num?)?.toInt() ?? 0,
      retryDate: (json['retryDate'] as num?)?.toInt() ?? 0,
      seq: seq,
    );
  }

  final bool ok;
  final String action;
  final String error;
  final int unconfirmedEmailLengthCode;
  final int retryDate;
  final int seq;
}

typedef PasscodeState = LocalPasscodeState;

class LocalPasscodeState {
  const LocalPasscodeState({
    this.hasPasscode = false,
    this.locked = false,
    this.autoLockSeconds = 0,
  });

  const LocalPasscodeState.initial() : this();

  factory LocalPasscodeState.fromJson(Map<String, dynamic> json) {
    return LocalPasscodeState(
      hasPasscode: json['hasPasscode'] as bool? ?? false,
      locked: json['locked'] as bool? ?? false,
      autoLockSeconds: (json['autoLockSeconds'] as num?)?.toInt() ??
          (json['autoLock'] as num?)?.toInt() ??
          0,
    );
  }

  final bool hasPasscode;
  final bool locked;
  final int autoLockSeconds;
}

class PasscodeResult {
  const PasscodeResult({
    required this.ok,
    this.action = '',
    this.error = '',
    this.seq = 0,
  });

  factory PasscodeResult.fromJson(Map<String, dynamic> json, int seq) {
    return PasscodeResult(
      ok: json['ok'] as bool? ?? false,
      action: json['action'] as String? ?? '',
      error: json['error'] as String? ?? '',
      seq: seq,
    );
  }

  final bool ok;
  final String action;
  final String error;
  final int seq;
}

class NativeAuthState {
  const NativeAuthState({
    this.step = 'idle',
    this.url = '',
    this.qrSize = 0,
    this.qrBits = '',
    this.expiresIn = 0,
    this.phone = '',
    this.codeLength = 5,
    this.hint = '',
    this.info = '',
    this.error = '',
  });

  const NativeAuthState.initial() : this();

  factory NativeAuthState.fromJson(Map<String, dynamic> json) {
    return NativeAuthState(
      step: json['step'] as String? ?? 'idle',
      url: json['url'] as String? ?? '',
      qrSize: (json['qrSize'] as num?)?.toInt() ?? 0,
      qrBits: json['qrBits'] as String? ?? '',
      expiresIn: (json['expiresIn'] as num?)?.toInt() ?? 0,
      phone: json['phone'] as String? ?? '',
      codeLength: (json['codeLength'] as num?)?.toInt() ?? 5,
      hint: json['hint'] as String? ?? '',
      info: json['info'] as String? ?? '',
      error: json['error'] as String? ?? '',
    );
  }

  final String step; // 'idle', 'qr', 'phone', 'code', 'password', 'authorized', 'error'
  final String url;
  final int qrSize;
  final String qrBits;
  final int expiresIn;
  final String phone;
  final int codeLength;
  final String hint;
  final String info;
  final String error;
}

class ManagedStickerSet {
  const ManagedStickerSet({
    required this.id,
    required this.accessHash,
    required this.title,
    required this.shortName,
    required this.count,
    required this.isEmoji,
    required this.isArchived,
    required this.isInstalled,
    required this.thumbDocId,
  });

  factory ManagedStickerSet.fromJson(Map<String, dynamic> json) {
    return ManagedStickerSet(
      id: json['id']?.toString() ?? '0',
      accessHash: json['accessHash']?.toString() ?? '0',
      title: _parseString(json['title']),
      shortName: _parseString(json['shortName']),
      count: _parseInt(json['count']),
      isEmoji: _parseBool(json['isEmoji']),
      isArchived: _parseBool(json['isArchived']),
      isInstalled: _parseBool(json['isInstalled']),
      thumbDocId: parseUint64Id(json['thumbDocId']),
    );
  }

  final String id;
  final String accessHash;
  final String title;
  final String shortName;
  final int count;
  final bool isEmoji;
  final bool isArchived;
  final bool isInstalled;
  final int thumbDocId;
}

class StickerManagerState {
  const StickerManagerState({
    this.installedStickers = const <ManagedStickerSet>[],
    this.installedEmoji = const <ManagedStickerSet>[],
    this.archivedStickers = const <ManagedStickerSet>[],
    this.featuredStickers = const <ManagedStickerSet>[],
  });

  const StickerManagerState.empty() : this();

  factory StickerManagerState.fromJson(Map<String, dynamic> json) {
    List<ManagedStickerSet> parseList(String key) {
      final raw = json[key] as List<dynamic>? ?? const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(ManagedStickerSet.fromJson)
          .toList(growable: false);
    }

    return StickerManagerState(
      installedStickers: parseList('installedStickers'),
      installedEmoji: parseList('installedEmoji'),
      archivedStickers: parseList('archivedStickers'),
      featuredStickers: parseList('featuredStickers'),
    );
  }

  final List<ManagedStickerSet> installedStickers;
  final List<ManagedStickerSet> installedEmoji;
  final List<ManagedStickerSet> archivedStickers;
  final List<ManagedStickerSet> featuredStickers;
}

class PollAnswerInfo {
  const PollAnswerInfo({
    required this.text,
    required this.optionHex,
    this.votes = 0,
    this.chosen = false,
    this.correct = false,
  });

  factory PollAnswerInfo.fromJson(Map<String, dynamic> json) {
    return PollAnswerInfo(
      text: json['text'] as String? ?? '',
      optionHex: json['optionHex'] as String? ?? '',
      votes: (json['votes'] as num?)?.toInt() ?? 0,
      chosen: json['chosen'] as bool? ?? false,
      correct: json['correct'] as bool? ?? false,
    );
  }

  final String text;
  final String optionHex;
  final int votes;
  final bool chosen;
  final bool correct;
}

class PollInfo {
  const PollInfo({
    required this.id,
    required this.question,
    this.closed = false,
    this.quiz = false,
    this.multiChoice = false,
    this.publicVotes = false,
    this.totalVoters = 0,
    this.solution = '',
    this.closeDate = 0,
    this.answers = const <PollAnswerInfo>[],
  });

  factory PollInfo.fromJson(Map<String, dynamic> json) {
    final raw = json['answers'] as List<dynamic>? ?? const [];
    return PollInfo(
      id: json['id'] as String? ?? '0',
      question: json['question'] as String? ?? '',
      closed: json['closed'] as bool? ?? false,
      quiz: json['quiz'] as bool? ?? false,
      multiChoice: json['multiChoice'] as bool? ?? false,
      publicVotes: json['publicVotes'] as bool? ?? false,
      totalVoters: (json['totalVoters'] as num?)?.toInt() ?? 0,
      solution: json['solution'] as String? ?? '',
      closeDate: (json['closeDate'] as num?)?.toInt() ?? 0,
      answers: raw
          .whereType<Map<String, dynamic>>()
          .map(PollAnswerInfo.fromJson)
          .toList(growable: false),
    );
  }

  final String id;
  final String question;
  final bool closed;
  final bool quiz;
  final bool multiChoice;
  final bool publicVotes;
  final int totalVoters;
  final String solution;
  final int closeDate;
  final List<PollAnswerInfo> answers;

  bool get hasVoted => answers.any((a) => a.chosen);
}

