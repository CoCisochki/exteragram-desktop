part of '../chat_models.dart';

class ChatParticipantItem {
  const ChatParticipantItem({
    required this.peerId,
    required this.name,
    this.username = '',
    this.role = 'member',
    this.rank = '',
    this.canBeEdited = false,
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
    this.adminRightsMask = 0,
    this.restrictedRightsMask = 0,
  });

  factory ChatParticipantItem.fromJson(Map<String, dynamic> json) {
    return ChatParticipantItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      role: json['role'] as String? ?? 'member',
      rank: json['rank'] as String? ?? '',
      canBeEdited: json['canBeEdited'] as bool? ?? false,
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      adminRightsMask: _parseInt(json['adminRightsMask']),
      restrictedRightsMask: _parseInt(json['restrictedRightsMask']),
    );
  }

  final int peerId;
  final String name;
  final String username;
  final String role;
  final String rank;
  final bool canBeEdited;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final int adminRightsMask;
  final int restrictedRightsMask;
}

class InviteLinkItem {
  const InviteLinkItem({
    required this.link,
    this.label = '',
    this.usage = 0,
    this.usageLimit = 0,
    this.expireDate = 0,
    this.date = 0,
    this.permanent = false,
    this.revoked = false,
    this.requestApproval = false,
    this.requested = 0,
  });

  factory InviteLinkItem.fromJson(Map<String, dynamic> json) {
    return InviteLinkItem(
      link: json['link'] as String? ?? '',
      label: json['label'] as String? ?? '',
      usage: (json['usage'] as num?)?.toInt() ?? 0,
      usageLimit: (json['usageLimit'] as num?)?.toInt() ?? 0,
      expireDate: (json['expireDate'] as num?)?.toInt() ?? 0,
      date: (json['date'] as num?)?.toInt() ?? 0,
      permanent: json['permanent'] as bool? ?? false,
      revoked: json['revoked'] as bool? ?? false,
      requestApproval: json['requestApproval'] as bool? ?? false,
      requested: (json['requested'] as num?)?.toInt() ?? 0,
    );
  }

  final String link;
  final String label;
  final int usage;
  final int usageLimit;
  final int expireDate;
  final int date;
  final bool permanent;
  final bool revoked;
  final bool requestApproval;
  final int requested;
}

class ChatAdminState {
  const ChatAdminState({
    required this.peerId,
    required this.title,
    this.about = '',
    this.username = '',
    this.isChannel = false,
    this.isMegagroup = false,
    this.isBasicGroup = false,
    this.isForum = false,
    this.forumTabs = false,
    this.slowMode = 0,
    this.historyTtl = 0,
    this.membersCount = 0,
    this.isCreator = false,
    this.canEditInfo = false,
    this.canManageAdmins = false,
    this.canBanUsers = false,
    this.canInvite = false,
    this.canDeleteMessages = false,
    this.canManageTopics = false,
    this.signatures = false,
    this.signatureProfiles = false,
    this.antiSpam = false,
    this.participantsHidden = false,
    this.chatHistoryHidden = false,
    this.noforwards = false,
    this.discussionPeerId = 0,
    this.discussionTitle = '',
    this.pendingRequestsCount = 0,
    this.canGetStatistics = false,
    this.reactionsMode = '',
    this.reactionsLimit = 0,
    this.paidReactionsEnabled = false,
    this.allowedReactionEmojis = const <String>[],
    this.defaultRightsMask = 0,
    this.inviteLinks = const <InviteLinkItem>[],
  });

  factory ChatAdminState.fromJson(Map<String, dynamic> json) {
    final rawLinks = json['inviteLinks'] as List<dynamic>? ?? const [];
    return ChatAdminState(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      about: json['about'] as String? ?? '',
      username: json['username'] as String? ?? '',
      isChannel: json['isChannel'] as bool? ?? false,
      isMegagroup: json['isMegagroup'] as bool? ?? false,
      isBasicGroup: json['isBasicGroup'] as bool? ?? false,
      isForum: json['isForum'] as bool? ?? false,
      forumTabs: json['forumTabs'] as bool? ?? false,
      slowMode: (json['slowMode'] as num?)?.toInt() ?? 0,
      historyTtl: (json['historyTtl'] as num?)?.toInt() ?? 0,
      membersCount: (json['membersCount'] as num?)?.toInt() ?? 0,
      isCreator: json['isCreator'] as bool? ?? false,
      canEditInfo: json['canEditInfo'] as bool? ?? false,
      canManageAdmins: json['canManageAdmins'] as bool? ?? false,
      canBanUsers: json['canBanUsers'] as bool? ?? false,
      canInvite: json['canInvite'] as bool? ?? false,
      canDeleteMessages: json['canDeleteMessages'] as bool? ?? false,
      canManageTopics: _parseBool(json['canManageTopics']),
      signatures: json['signatures'] as bool? ?? false,
      signatureProfiles: json['signatureProfiles'] as bool? ?? false,
      antiSpam: json['antiSpam'] as bool? ?? false,
      participantsHidden: json['participantsHidden'] as bool? ?? false,
      chatHistoryHidden: _parseBool(json['chatHistoryHidden']),
      noforwards: _parseBool(json['noforwards']),
      discussionPeerId: parseUint64Id(json['discussionPeerId']),
      discussionTitle: json['discussionTitle'] as String? ?? '',
      pendingRequestsCount:
          (json['pendingRequestsCount'] as num?)?.toInt() ?? 0,
      canGetStatistics: json['canGetStatistics'] as bool? ?? false,
      reactionsMode: json['reactionsMode'] as String? ?? '',
      reactionsLimit: (json['reactionsLimit'] as num?)?.toInt() ?? 0,
      paidReactionsEnabled: json['paidReactionsEnabled'] as bool? ?? false,
      allowedReactionEmojis: _parseStringList(json['allowedReactionEmojis']),
      defaultRightsMask: (json['defaultRightsMask'] as num?)?.toInt() ?? 0,
      inviteLinks: rawLinks
          .whereType<Map<String, dynamic>>()
          .map(InviteLinkItem.fromJson)
          .toList(growable: false),
    );
  }

  final int peerId;
  final String title;
  final String about;
  final String username;
  final bool isChannel;
  final bool isMegagroup;
  final bool isBasicGroup;
  final bool isForum;
  final bool forumTabs;
  final int slowMode;
  final int historyTtl;
  final int membersCount;
  final bool isCreator;
  final bool canEditInfo;
  final bool canManageAdmins;
  final bool canBanUsers;
  final bool canInvite;
  final bool canDeleteMessages;
  final bool canManageTopics;
  final bool signatures;
  final bool signatureProfiles;
  final bool antiSpam;
  final bool participantsHidden;
  final bool chatHistoryHidden;
  final bool noforwards;
  final int discussionPeerId;
  final String discussionTitle;
  final int pendingRequestsCount;
  final bool canGetStatistics;
  final String reactionsMode;
  final int reactionsLimit;
  final bool paidReactionsEnabled;
  final List<String> allowedReactionEmojis;
  final int defaultRightsMask;
  final List<InviteLinkItem> inviteLinks;
}

class ScheduledMessageItem {
  const ScheduledMessageItem({
    required this.localMsgId,
    required this.remoteMsgId,
    required this.date,
    required this.text,
    this.hasMedia = false,
  });

  factory ScheduledMessageItem.fromJson(Map<String, dynamic> json) {
    return ScheduledMessageItem(
      localMsgId: parseUint64Id(json['localMsgId']),
      remoteMsgId: parseUint64Id(json['remoteMsgId']),
      date: (json['date'] as num?)?.toInt() ?? 0,
      text: json['text'] as String? ?? '',
      hasMedia: json['hasMedia'] as bool? ?? false,
    );
  }

  final int localMsgId;
  final int remoteMsgId;
  final int date;
  final String text;
  final bool hasMedia;
}

class StorySourceItem {
  const StorySourceItem({
    required this.peerId,
    required this.name,
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
    this.count = 0,
    this.unreadCount = 0,
    this.premium = false,
  });

  factory StorySourceItem.fromJson(Map<String, dynamic> json) {
    return StorySourceItem(
      peerId: parseUint64Id(json['peerId']),
      name: _parseString(json['name']),
      colorIndex: _parseInt(json['colorIndex']),
      initials: _parseString(json['initials'], '?'),
      hasAvatar: _parseBool(json['hasAvatar']),
      count: _parseInt(json['count']),
      unreadCount: _parseInt(json['unreadCount']),
      premium: _parseBool(json['premium']),
    );
  }

  final int peerId;
  final String name;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final int count;
  final int unreadCount;
  final bool premium;
}

class StoryAreaItem {
  const StoryAreaItem({
    required this.type,
    this.x = 0.0,
    this.y = 0.0,
    this.w = 0.0,
    this.h = 0.0,
    this.rotation = 0.0,
    this.radius = 0.0,
    this.title = '',
    this.url = '',
    this.emoji = '',
    this.customEmojiDocId = 0,
    this.count = 0,
    this.flipped = false,
    this.dark = false,
    this.peerId = 0,
    this.msgId = 0,
    this.lat = 0.0,
    this.lon = 0.0,
    this.temperatureC = 0.0,
  });

  factory StoryAreaItem.fromJson(Map<String, dynamic> json) {
    return StoryAreaItem(
      type: json['type'] as String? ?? '',
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      w: (json['w'] as num?)?.toDouble() ??
          (json['width'] as num?)?.toDouble() ??
          0.0,
      h: (json['h'] as num?)?.toDouble() ??
          (json['height'] as num?)?.toDouble() ??
          0.0,
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
      radius: (json['radius'] as num?)?.toDouble() ?? 0.0,
      title: json['title'] as String? ?? '',
      url: json['url'] as String? ?? '',
      emoji: json['emoji'] as String? ?? '',
      customEmojiDocId: parseUint64Id(json['customEmojiDocId']),
      count: (json['count'] as num?)?.toInt() ?? 0,
      flipped: json['flipped'] as bool? ?? false,
      dark: json['dark'] as bool? ?? false,
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      lon: (json['lon'] as num?)?.toDouble() ?? 0.0,
      temperatureC: (json['temperatureC'] as num?)?.toDouble() ?? 0.0,
    );
  }

  final String type;
  final double x;
  final double y;
  final double w;
  final double h;
  final double rotation;
  final double radius;
  final String title;
  final String url;
  final String emoji;
  final int customEmojiDocId;
  final int count;
  final bool flipped;
  final bool dark;
  final int peerId;
  final int msgId;
  final double lat;
  final double lon;
  final double temperatureC;
}

class StoryItem {
  const StoryItem({
    required this.id,
    required this.date,
    required this.expires,
    this.caption = '',
    this.isVideo = false,
    this.unread = false,
    this.views = 0,
    this.reactions = 0,
    this.sentEmoji = '',
    this.canDelete = false,
    this.inProfile = false,
    this.pinned = false,
    this.forwards = 0,
    this.areas = const <StoryAreaItem>[],
  });

  factory StoryItem.fromJson(Map<String, dynamic> json) {
    final rawAreas = json['areas'] as List<dynamic>? ?? const [];
    return StoryItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      date: (json['date'] as num?)?.toInt() ?? 0,
      expires: (json['expires'] as num?)?.toInt() ?? 0,
      caption: json['caption'] as String? ?? '',
      isVideo: json['isVideo'] as bool? ?? false,
      unread: json['unread'] as bool? ?? false,
      views: (json['views'] as num?)?.toInt() ?? 0,
      reactions: (json['reactions'] as num?)?.toInt() ?? 0,
      sentEmoji: json['sentEmoji'] as String? ?? '',
      canDelete: json['canDelete'] as bool? ?? false,
      inProfile: json['inProfile'] as bool? ?? false,
      pinned: json['pinned'] as bool? ?? json['pinnedToTop'] as bool? ?? false,
      forwards: (json['forwards'] as num?)?.toInt() ?? 0,
      areas: rawAreas
          .whereType<Map<String, dynamic>>()
          .map(StoryAreaItem.fromJson)
          .toList(growable: false),
    );
  }

  final int id;
  final int date;
  final int expires;
  final String caption;
  final bool isVideo;
  final bool unread;
  final int views;
  final int reactions;
  final String sentEmoji;
  final bool canDelete;
  final bool inProfile;
  final bool pinned;
  final int forwards;
  final List<StoryAreaItem> areas;
}

class GroupCallParticipantItem {
  const GroupCallParticipantItem({
    required this.peerId,
    required this.name,
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
    this.muted = true,
    this.speaking = false,
    this.raisedHand = false,
    this.volume = 10000,
    this.canSelfUnmute = false,
    this.mutedByMe = false,
    this.videoJoined = false,
    this.videoEndpoint = '',
    this.role = '',
  });

  factory GroupCallParticipantItem.fromJson(Map<String, dynamic> json) {
    return GroupCallParticipantItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      muted: json['muted'] as bool? ?? true,
      speaking: json['speaking'] as bool? ?? false,
      raisedHand: json['raisedHand'] as bool? ?? false,
      volume: (json['volume'] as num?)?.toInt() ?? 10000,
      canSelfUnmute: json['canSelfUnmute'] as bool? ?? false,
      mutedByMe: json['mutedByMe'] as bool? ?? false,
      videoJoined: json['videoJoined'] as bool? ?? false,
      videoEndpoint: json['videoEndpoint'] as String? ?? '',
      role: json['role'] as String? ?? '',
    );
  }

  final int peerId;
  final String name;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool muted;
  final bool speaking;
  final bool raisedHand;
  final int volume;
  final bool canSelfUnmute;
  final bool mutedByMe;
  final bool videoJoined;
  final String videoEndpoint;
  final String role;
}

class GroupCallVideoEndpoint {
  const GroupCallVideoEndpoint({
    required this.peerId,
    required this.endpoint,
    this.type = 'camera',
  });

  factory GroupCallVideoEndpoint.fromJson(Map<String, dynamic> json) {
    return GroupCallVideoEndpoint(
      peerId: parseUint64Id(json['peerId']),
      endpoint: json['endpoint'] as String? ?? '',
      type: json['type'] as String? ?? 'camera',
    );
  }

  final int peerId;
  final String endpoint;
  final String type;
}

class GroupCallStateInfo {
  const GroupCallStateInfo({
    this.active = false,
    this.peerId = 0,
    this.peerName = '',
    this.title = '',
    this.state = 'ended',
    this.muteState = 'muted',
    this.cameraSharing = false,
    this.canManage = false,
    this.participantsCount = 0,
    this.participants = const <GroupCallParticipantItem>[],
    this.noiseSuppression = false,
    this.screenSharing = false,
    this.emojiFingerprint = const <String>[],
    this.activeVideoEndpoints = const <GroupCallVideoEndpoint>[],
    this.isRecording = false,
    this.recordStartDate = 0,
    this.recordVideo = false,
    this.inviteLink = '',
  });

  const GroupCallStateInfo.inactive() : this();

  factory GroupCallStateInfo.fromJson(Map<String, dynamic> json) {
    final raw = json['participants'] as List<dynamic>? ?? const [];
    final groupPeerId = parseUint64Id(json['peerId']);
    final rawEndpoints =
        json['activeVideoEndpoints'] as List<dynamic>? ?? const [];
    final endpoints = <GroupCallVideoEndpoint>[];
    for (final entry in rawEndpoints) {
      if (entry is Map<String, dynamic>) {
        final parsed = GroupCallVideoEndpoint.fromJson(entry);
        if (parsed.endpoint.isNotEmpty) {
          endpoints.add(parsed);
        }
      } else if (entry is String && entry.isNotEmpty) {
        endpoints.add(GroupCallVideoEndpoint(
          peerId: groupPeerId,
          endpoint: entry,
        ));
      }
    }
    return GroupCallStateInfo(
      active: json['active'] as bool? ?? false,
      peerId: groupPeerId,
      peerName: json['peerName'] as String? ?? '',
      title: json['title'] as String? ?? '',
      state: json['state'] as String? ?? 'ended',
      muteState: json['muteState'] as String? ?? 'muted',
      cameraSharing: json['cameraSharing'] as bool? ?? false,
      canManage: json['canManage'] as bool? ?? false,
      participantsCount: (json['participantsCount'] as num?)?.toInt() ?? 0,
      participants: raw
          .whereType<Map<String, dynamic>>()
          .map(GroupCallParticipantItem.fromJson)
          .toList(growable: false),
      noiseSuppression: json['noiseSuppression'] as bool? ?? false,
      screenSharing: json['screenSharing'] as bool? ?? false,
      emojiFingerprint: _parseStringList(json['emojiFingerprint']),
      activeVideoEndpoints: List<GroupCallVideoEndpoint>.unmodifiable(endpoints),
      isRecording: _parseBool(json['isRecording']),
      recordStartDate: _parseInt(json['recordStartDate']),
      recordVideo: _parseBool(json['recordVideo']),
      inviteLink: _parseString(json['inviteLink']),
    );
  }

  GroupCallStateInfo copyWith({
    bool? active,
    int? peerId,
    String? peerName,
    String? title,
    String? state,
    String? muteState,
    bool? cameraSharing,
    bool? canManage,
    int? participantsCount,
    List<GroupCallParticipantItem>? participants,
    bool? noiseSuppression,
    bool? screenSharing,
    List<String>? emojiFingerprint,
    List<GroupCallVideoEndpoint>? activeVideoEndpoints,
    bool? isRecording,
    int? recordStartDate,
    bool? recordVideo,
    String? inviteLink,
  }) {
    return GroupCallStateInfo(
      active: active ?? this.active,
      peerId: peerId ?? this.peerId,
      peerName: peerName ?? this.peerName,
      title: title ?? this.title,
      state: state ?? this.state,
      muteState: muteState ?? this.muteState,
      cameraSharing: cameraSharing ?? this.cameraSharing,
      canManage: canManage ?? this.canManage,
      participantsCount: participantsCount ?? this.participantsCount,
      participants: participants ?? this.participants,
      noiseSuppression: noiseSuppression ?? this.noiseSuppression,
      screenSharing: screenSharing ?? this.screenSharing,
      emojiFingerprint: emojiFingerprint ?? this.emojiFingerprint,
      activeVideoEndpoints: activeVideoEndpoints ?? this.activeVideoEndpoints,
      isRecording: isRecording ?? this.isRecording,
      recordStartDate: recordStartDate ?? this.recordStartDate,
      recordVideo: recordVideo ?? this.recordVideo,
      inviteLink: inviteLink ?? this.inviteLink,
    );
  }

  final bool active;
  final int peerId;
  final String peerName;
  final String title;
  final String state;
  final String muteState;
  final bool cameraSharing;
  final bool canManage;
  final int participantsCount;
  final List<GroupCallParticipantItem> participants;
  final bool noiseSuppression;
  final bool screenSharing;
  final List<String> emojiFingerprint;
  final List<GroupCallVideoEndpoint> activeVideoEndpoints;
  final bool isRecording;
  final int recordStartDate;
  final bool recordVideo;
  final String inviteLink;
}

class MediaDeviceItem {
  const MediaDeviceItem({required this.id, required this.name});

  factory MediaDeviceItem.fromJson(Map<String, dynamic> json) {
    return MediaDeviceItem(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
    );
  }

  final String id;
  final String name;
}

class MediaDevicesState {
  const MediaDevicesState({
    this.playback = const <MediaDeviceItem>[],
    this.capture = const <MediaDeviceItem>[],
    this.camera = const <MediaDeviceItem>[],
    this.playbackId = '',
    this.captureId = '',
    this.cameraId = '',
    this.callPlaybackId = '',
    this.callCaptureId = '',
  });

  const MediaDevicesState.empty() : this();

  factory MediaDevicesState.fromJson(Map<String, dynamic> json) {
    List<MediaDeviceItem> parse(String key) {
      final raw = json[key] as List<dynamic>? ?? const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(MediaDeviceItem.fromJson)
          .toList(growable: false);
    }

    return MediaDevicesState(
      playback: parse('playback'),
      capture: parse('capture'),
      camera: parse('camera'),
      playbackId: json['playbackId'] as String? ?? '',
      captureId: json['captureId'] as String? ?? '',
      cameraId: json['cameraId'] as String? ?? '',
      callPlaybackId: json['callPlaybackId'] as String? ?? '',
      callCaptureId: json['callCaptureId'] as String? ?? '',
    );
  }

  final List<MediaDeviceItem> playback;
  final List<MediaDeviceItem> capture;
  final List<MediaDeviceItem> camera;
  final String playbackId;
  final String captureId;
  final String cameraId;
  final String callPlaybackId;
  final String callCaptureId;
}

class InlineMessageButton {
  const InlineMessageButton({
    required this.text,
    required this.type,
    this.url = '',
    this.callbackData = '',
    this.copyText = '',
    this.switchInline = '',
    this.iconId = 0,
    this.color = 'normal',
  });

  factory InlineMessageButton.fromJson(Map<String, dynamic> json) {
    return InlineMessageButton(
      text: json['text'] as String? ?? '',
      type: json['type'] as String? ?? 'other',
      url: json['url'] as String? ?? '',
      callbackData: json['callbackData'] as String? ?? '',
      copyText: json['copyText'] as String? ?? '',
      switchInline: json['switchInline'] as String? ?? '',
      iconId: parseUint64Id(json['iconId']),
      color: _parseString(json['color'], 'normal'),
    );
  }

  final String text;
  final String type;
  final String url;
  final String callbackData;
  final String copyText;
  final String switchInline;
  final int iconId;
  final String color;

  bool get isWebApp => type == 'webview' || type == 'simple_webview';
}

