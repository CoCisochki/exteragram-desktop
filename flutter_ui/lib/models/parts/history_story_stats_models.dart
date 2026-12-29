part of '../chat_models.dart';

class CallHistoryItem {
  const CallHistoryItem({
    required this.msgId,
    required this.peerId,
    this.peerName = '',
    this.initials = '?',
    this.colorIndex = 0,
    this.hasAvatar = false,
    this.date = 0,
    this.duration = 0,
    this.isOutgoing = false,
    this.isVideo = false,
    this.reason = '',
    this.isMissed = false,
    this.isGroupCall = false,
  });

  factory CallHistoryItem.fromJson(Map<String, dynamic> json) {
    final reason =
        json['reason'] as String? ?? json['state'] as String? ?? '';
    return CallHistoryItem(
      msgId: parseUint64Id(json['msgId']),
      peerId: parseUint64Id(json['peerId']),
      peerName: json['peerName'] as String? ?? '',
      initials: json['initials'] as String? ?? '?',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      date: (json['date'] as num?)?.toInt() ?? 0,
      duration: (json['duration'] as num?)?.toInt() ?? 0,
      isOutgoing:
          json['isOutgoing'] as bool? ?? json['out'] as bool? ?? false,
      isVideo: json['isVideo'] as bool? ?? json['video'] as bool? ?? false,
      reason: reason,
      isMissed: json['isMissed'] as bool? ??
          (reason == 'missed' || reason == 'busy'),
      isGroupCall: json['isGroupCall'] as bool? ?? false,
    );
  }

  final int msgId;
  final int peerId;
  final String peerName;
  final String initials;
  final int colorIndex;
  final bool hasAvatar;
  final int date;
  final int duration;
  final bool isOutgoing;
  final bool isVideo;
  final String reason;
  final bool isMissed;
  final bool isGroupCall;
}

class StoryVideoState {
  const StoryVideoState({
    this.active = false,
    this.peerId = 0,
    this.storyId = 0,
    this.playing = false,
    this.paused = false,
    this.stopped = true,
    this.muted = false,
    this.buffering = false,
    this.positionMs = 0,
    this.durationMs = 0,
    this.width = 0,
    this.height = 0,
    this.error = '',
  });

  const StoryVideoState.inactive() : this();

  factory StoryVideoState.fromJson(Map<String, dynamic> json) {
    return StoryVideoState(
      active: json['active'] as bool? ?? false,
      peerId: parseUint64Id(json['peerId']),
      storyId: (json['storyId'] as num?)?.toInt() ?? 0,
      playing: json['playing'] as bool? ?? false,
      paused: json['paused'] as bool? ?? false,
      stopped: json['stopped'] as bool? ?? true,
      muted: json['muted'] as bool? ?? false,
      buffering: json['buffering'] as bool? ?? false,
      positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      error: json['error'] as String? ?? '',
    );
  }

  final bool active;
  final int peerId;
  final int storyId;
  final bool playing;
  final bool paused;
  final bool stopped;
  final bool muted;
  final bool buffering;
  final int positionMs;
  final int durationMs;
  final int width;
  final int height;
  final String error;
}

class StoryStealthState {
  const StoryStealthState({
    this.active = false,
    this.activeUntil = 0,
    this.cooldownUntil = 0,
    this.canActivate = false,
    this.isPremium = false,
  });

  const StoryStealthState.inactive() : this();

  factory StoryStealthState.fromJson(Map<String, dynamic> json) {
    return StoryStealthState(
      active: json['active'] as bool? ?? false,
      activeUntil: (json['activeUntil'] as num?)?.toInt() ?? 0,
      cooldownUntil: (json['cooldownUntil'] as num?)?.toInt() ?? 0,
      canActivate: json['canActivate'] as bool? ?? false,
      isPremium: json['isPremium'] as bool? ?? false,
    );
  }

  final bool active;
  final int activeUntil;
  final int cooldownUntil;
  final bool canActivate;
  final bool isPremium;
}

class StoryViewerItem {
  const StoryViewerItem({
    required this.peerId,
    this.name = '',
    this.username = '',
    this.initials = '?',
    this.colorIndex = 0,
    this.hasAvatar = false,
    this.date = 0,
    this.reactionEmoji = '',
    this.reactionCustomId = 0,
    this.isBlocked = false,
    this.isBlockedMyStories = false,
    this.isCloseFriend = false,
  });

  factory StoryViewerItem.fromJson(Map<String, dynamic> json) {
    return StoryViewerItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      initials: json['initials'] as String? ?? '?',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      date: (json['date'] as num?)?.toInt() ?? 0,
      reactionEmoji: json['reactionEmoji'] as String? ?? '',
      reactionCustomId: parseUint64Id(json['reactionCustomId']),
      isBlocked: json['isBlocked'] as bool? ?? false,
      isBlockedMyStories: json['isBlockedMyStories'] as bool? ?? false,
      isCloseFriend: json['isCloseFriend'] as bool? ?? false,
    );
  }

  final int peerId;
  final String name;
  final String username;
  final String initials;
  final int colorIndex;
  final bool hasAvatar;
  final int date;
  final String reactionEmoji;
  final int reactionCustomId;
  final bool isBlocked;
  final bool isBlockedMyStories;
  final bool isCloseFriend;
}

class StoryViewsData {
  const StoryViewsData({
    required this.peerId,
    required this.storyId,
    this.viewsCount = 0,
    this.forwardsCount = 0,
    this.reactionsCount = 0,
    this.nextOffset = '',
    this.viewers = const <StoryViewerItem>[],
    this.loading = false,
    this.error = '',
  });

  const StoryViewsData.empty()
      : peerId = 0,
        storyId = 0,
        viewsCount = 0,
        forwardsCount = 0,
        reactionsCount = 0,
        nextOffset = '',
        viewers = const <StoryViewerItem>[],
        loading = false,
        error = '';

  factory StoryViewsData.fromJson(Map<String, dynamic> json) {
    final rawViewers = json['viewers'] as List<dynamic>? ??
        json['items'] as List<dynamic>? ??
        const [];
    return StoryViewsData(
      peerId: parseUint64Id(json['peerId']),
      storyId: (json['storyId'] as num?)?.toInt() ?? 0,
      viewsCount: (json['viewsCount'] as num?)?.toInt() ?? 0,
      forwardsCount: (json['forwardsCount'] as num?)?.toInt() ?? 0,
      reactionsCount: (json['reactionsCount'] as num?)?.toInt() ?? 0,
      nextOffset: json['nextOffset'] as String? ?? '',
      viewers: rawViewers
          .whereType<Map<String, dynamic>>()
          .map(StoryViewerItem.fromJson)
          .toList(growable: false),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final int peerId;
  final int storyId;
  final int viewsCount;
  final int forwardsCount;
  final int reactionsCount;
  final String nextOffset;
  final List<StoryViewerItem> viewers;
  final bool loading;
  final String error;
}

class AdminLogEventItem {
  const AdminLogEventItem({
    required this.id,
    this.date = 0,
    this.actorPeerId = 0,
    this.actorName = '',
    this.actorInitials = '?',
    this.actorColorIndex = 0,
    this.action = '',
    this.summary = '',
    this.detail = '',
    this.targetPeerId = 0,
    this.targetName = '',
    this.oldText = '',
    this.newText = '',
  });

  factory AdminLogEventItem.fromJson(Map<String, dynamic> json) {
    return AdminLogEventItem(
      id: parseUint64Id(json['id']),
      date: (json['date'] as num?)?.toInt() ?? 0,
      actorPeerId: parseUint64Id(json['actorPeerId'] ?? json['userId']),
      actorName: json['actorName'] as String? ?? '',
      actorInitials: json['actorInitials'] as String? ?? '?',
      actorColorIndex: (json['actorColorIndex'] as num?)?.toInt() ?? 0,
      action: json['action'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      detail: json['detail'] as String? ?? '',
      targetPeerId: parseUint64Id(json['targetPeerId']),
      targetName: json['targetName'] as String? ?? '',
      oldText: json['oldText'] as String? ?? '',
      newText: json['newText'] as String? ?? '',
    );
  }

  final int id;
  final int date;
  final int actorPeerId;
  final String actorName;
  final String actorInitials;
  final int actorColorIndex;
  final String action;
  final String summary;
  final String detail;
  final int targetPeerId;
  final String targetName;
  final String oldText;
  final String newText;
}

class JoinRequestItem {
  const JoinRequestItem({
    required this.userId,
    this.name = '',
    this.username = '',
    this.bio = '',
    this.initials = '?',
    this.colorIndex = 0,
    this.hasAvatar = false,
    this.date = 0,
    this.inviteLink = '',
    this.viaChatlist = false,
  });

  factory JoinRequestItem.fromJson(Map<String, dynamic> json) {
    return JoinRequestItem(
      userId: parseUint64Id(json['userId'] ?? json['peerId']),
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      bio: json['bio'] as String? ?? '',
      initials: json['initials'] as String? ?? '?',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      date: (json['date'] as num?)?.toInt() ?? 0,
      inviteLink:
          json['inviteLink'] as String? ?? json['link'] as String? ?? '',
      viaChatlist: json['viaChatlist'] as bool? ?? false,
    );
  }

  final int userId;
  final String name;
  final String username;
  final String bio;
  final String initials;
  final int colorIndex;
  final bool hasAvatar;
  final int date;
  final String inviteLink;
  final bool viaChatlist;
}

class SimilarChannelItem {
  const SimilarChannelItem({
    required this.peerId,
    this.title = '',
    this.username = '',
    this.initials = '?',
    this.colorIndex = 0,
    this.hasAvatar = false,
    this.subscribersCount = 0,
    this.isVerified = false,
  });

  factory SimilarChannelItem.fromJson(Map<String, dynamic> json) {
    return SimilarChannelItem(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      username: json['username'] as String? ?? '',
      initials: json['initials'] as String? ?? '?',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      subscribersCount: (json['subscribersCount'] as num?)?.toInt() ??
          (json['membersCount'] as num?)?.toInt() ??
          0,
      isVerified: json['isVerified'] as bool? ?? false,
    );
  }

  final int peerId;
  final String title;
  final String username;
  final String initials;
  final int colorIndex;
  final bool hasAvatar;
  final int subscribersCount;
  final bool isVerified;
}

class ChannelStatsGraphSeries {
  const ChannelStatsGraphSeries({
    required this.id,
    this.name = '',
    this.color = '',
    this.values = const <double>[],
  });

  factory ChannelStatsGraphSeries.fromJson(Map<String, dynamic> json) {
    final rawValues = json['values'] as List<dynamic>? ?? const [];
    return ChannelStatsGraphSeries(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      color: json['color'] as String? ?? '',
      values: rawValues
          .map((v) => (v as num?)?.toDouble() ?? 0.0)
          .toList(growable: false),
    );
  }

  final String id;
  final String name;
  final String color;
  final List<double> values;
}

class ChannelStatsGraph {
  const ChannelStatsGraph({
    required this.id,
    this.title = '',
    this.type = 'line',
    this.isPercentage = false,
    this.isStacked = false,
    this.hasZoom = false,
    this.token = '',
    this.error = '',
    this.xTimestamps = const <int>[],
    this.series = const <ChannelStatsGraphSeries>[],
  });

  factory ChannelStatsGraph.fromJson(Map<String, dynamic> json) {
    final rawX = json['xTimestamps'] as List<dynamic>? ??
        json['x'] as List<dynamic>? ??
        const [];
    final rawSeries = json['series'] as List<dynamic>? ?? const [];
    return ChannelStatsGraph(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      type: json['type'] as String? ?? 'line',
      isPercentage: json['isPercentage'] as bool? ?? false,
      isStacked: json['isStacked'] as bool? ?? false,
      hasZoom: json['hasZoom'] as bool? ?? false,
      token: json['token'] as String? ?? '',
      error: json['error'] as String? ?? '',
      xTimestamps: rawX
          .map((v) => (v as num?)?.toInt() ?? 0)
          .toList(growable: false),
      series: rawSeries
          .whereType<Map<String, dynamic>>()
          .map(ChannelStatsGraphSeries.fromJson)
          .toList(growable: false),
    );
  }

  final String id;
  final String title;
  final String type;
  final bool isPercentage;
  final bool isStacked;
  final bool hasZoom;
  final String token;
  final String error;
  final List<int> xTimestamps;
  final List<ChannelStatsGraphSeries> series;
}

class ChannelStatsPostItem {
  const ChannelStatsPostItem({
    required this.msgId,
    this.date = 0,
    this.views = 0,
    this.forwards = 0,
    this.reactions = 0,
    this.preview = '',
    this.isStory = false,
  });

  factory ChannelStatsPostItem.fromJson(Map<String, dynamic> json) {
    return ChannelStatsPostItem(
      msgId: parseUint64Id(json['msgId']),
      date: (json['date'] as num?)?.toInt() ?? 0,
      views: (json['views'] as num?)?.toInt() ?? 0,
      forwards: (json['forwards'] as num?)?.toInt() ?? 0,
      reactions: (json['reactions'] as num?)?.toInt() ?? 0,
      preview:
          json['preview'] as String? ?? json['text'] as String? ?? '',
      isStory: json['isStory'] as bool? ?? false,
    );
  }

  final int msgId;
  final int date;
  final int views;
  final int forwards;
  final int reactions;
  final String preview;
  final bool isStory;
}

class ChannelStatsPosterItem {
  const ChannelStatsPosterItem({
    required this.peerId,
    this.name = '',
    this.initials = '?',
    this.colorIndex = 0,
    this.messagesCount = 0,
    this.avgChars = 0,
  });

  factory ChannelStatsPosterItem.fromJson(Map<String, dynamic> json) {
    return ChannelStatsPosterItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      initials: json['initials'] as String? ?? '?',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      messagesCount: (json['messagesCount'] as num?)?.toInt() ?? 0,
      avgChars: (json['avgChars'] as num?)?.toInt() ?? 0,
    );
  }

  final int peerId;
  final String name;
  final String initials;
  final int colorIndex;
  final int messagesCount;
  final int avgChars;
}

class ChannelStatsData {
  const ChannelStatsData({
    required this.peerId,
    this.isMegagroup = false,
    this.periodFrom = 0,
    this.periodTo = 0,
    this.followersCurrent = 0.0,
    this.followersPrevious = 0.0,
    this.viewsPerPostCurrent = 0.0,
    this.viewsPerPostPrevious = 0.0,
    this.sharesPerPostCurrent = 0.0,
    this.sharesPerPostPrevious = 0.0,
    this.reactionsPerPostCurrent = 0.0,
    this.reactionsPerPostPrevious = 0.0,
    this.messagesCurrent = 0.0,
    this.messagesPrevious = 0.0,
    this.viewersCurrent = 0.0,
    this.viewersPrevious = 0.0,
    this.postersCurrent = 0.0,
    this.postersPrevious = 0.0,
    this.enabledNotificationsPart = 0.0,
    this.enabledNotificationsTotal = 0.0,
    this.graphs = const <ChannelStatsGraph>[],
    this.recentPosts = const <ChannelStatsPostItem>[],
    this.topPosters = const <ChannelStatsPosterItem>[],
    this.loading = false,
    this.error = '',
  });

  const ChannelStatsData.empty()
      : peerId = 0,
        isMegagroup = false,
        periodFrom = 0,
        periodTo = 0,
        followersCurrent = 0.0,
        followersPrevious = 0.0,
        viewsPerPostCurrent = 0.0,
        viewsPerPostPrevious = 0.0,
        sharesPerPostCurrent = 0.0,
        sharesPerPostPrevious = 0.0,
        reactionsPerPostCurrent = 0.0,
        reactionsPerPostPrevious = 0.0,
        messagesCurrent = 0.0,
        messagesPrevious = 0.0,
        viewersCurrent = 0.0,
        viewersPrevious = 0.0,
        postersCurrent = 0.0,
        postersPrevious = 0.0,
        enabledNotificationsPart = 0.0,
        enabledNotificationsTotal = 0.0,
        graphs = const <ChannelStatsGraph>[],
        recentPosts = const <ChannelStatsPostItem>[],
        topPosters = const <ChannelStatsPosterItem>[],
        loading = false,
        error = '';

  factory ChannelStatsData.fromJson(Map<String, dynamic> json) {
    final rawGraphs = json['graphs'] as List<dynamic>? ?? const [];
    final rawPosts = json['recentPosts'] as List<dynamic>? ?? const [];
    final rawPosters = json['topPosters'] as List<dynamic>? ?? const [];
    return ChannelStatsData(
      peerId: parseUint64Id(json['peerId']),
      isMegagroup: json['isMegagroup'] as bool? ?? false,
      periodFrom: (json['periodFrom'] as num?)?.toInt() ?? 0,
      periodTo: (json['periodTo'] as num?)?.toInt() ?? 0,
      followersCurrent: (json['followersCurrent'] as num?)?.toDouble() ?? 0.0,
      followersPrevious: (json['followersPrevious'] as num?)?.toDouble() ?? 0.0,
      viewsPerPostCurrent:
          (json['viewsPerPostCurrent'] as num?)?.toDouble() ?? 0.0,
      viewsPerPostPrevious:
          (json['viewsPerPostPrevious'] as num?)?.toDouble() ?? 0.0,
      sharesPerPostCurrent:
          (json['sharesPerPostCurrent'] as num?)?.toDouble() ?? 0.0,
      sharesPerPostPrevious:
          (json['sharesPerPostPrevious'] as num?)?.toDouble() ?? 0.0,
      reactionsPerPostCurrent:
          (json['reactionsPerPostCurrent'] as num?)?.toDouble() ?? 0.0,
      reactionsPerPostPrevious:
          (json['reactionsPerPostPrevious'] as num?)?.toDouble() ?? 0.0,
      messagesCurrent: (json['messagesCurrent'] as num?)?.toDouble() ?? 0.0,
      messagesPrevious: (json['messagesPrevious'] as num?)?.toDouble() ?? 0.0,
      viewersCurrent: (json['viewersCurrent'] as num?)?.toDouble() ?? 0.0,
      viewersPrevious: (json['viewersPrevious'] as num?)?.toDouble() ?? 0.0,
      postersCurrent: (json['postersCurrent'] as num?)?.toDouble() ?? 0.0,
      postersPrevious: (json['postersPrevious'] as num?)?.toDouble() ?? 0.0,
      enabledNotificationsPart:
          (json['enabledNotificationsPart'] as num?)?.toDouble() ??
              (json['enabledNotificationsPct'] as num?)?.toDouble() ??
              0.0,
      enabledNotificationsTotal:
          (json['enabledNotificationsTotal'] as num?)?.toDouble() ?? 0.0,
      graphs: rawGraphs
          .whereType<Map<String, dynamic>>()
          .map(ChannelStatsGraph.fromJson)
          .toList(growable: false),
      recentPosts: rawPosts
          .whereType<Map<String, dynamic>>()
          .map(ChannelStatsPostItem.fromJson)
          .toList(growable: false),
      topPosters: rawPosters
          .whereType<Map<String, dynamic>>()
          .map(ChannelStatsPosterItem.fromJson)
          .toList(growable: false),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final int peerId;
  final bool isMegagroup;
  final int periodFrom;
  final int periodTo;
  final double followersCurrent;
  final double followersPrevious;
  final double viewsPerPostCurrent;
  final double viewsPerPostPrevious;
  final double sharesPerPostCurrent;
  final double sharesPerPostPrevious;
  final double reactionsPerPostCurrent;
  final double reactionsPerPostPrevious;
  final double messagesCurrent;
  final double messagesPrevious;
  final double viewersCurrent;
  final double viewersPrevious;
  final double postersCurrent;
  final double postersPrevious;
  final double enabledNotificationsPart;
  final double enabledNotificationsTotal;
  final List<ChannelStatsGraph> graphs;
  final List<ChannelStatsPostItem> recentPosts;
  final List<ChannelStatsPosterItem> topPosters;
  final bool loading;
  final String error;
}

