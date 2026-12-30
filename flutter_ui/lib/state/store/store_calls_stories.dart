part of '../chat_store.dart';

extension ChatStoreCallsStories on ChatStore {
  void startCall(int peerId, {bool video = false}) =>
      bridge.startCall(peerId, video: video);

  void callAction(String action) => bridge.callAction(action);

  void callToggleCamera(bool enabled) => bridge.callToggleCamera(enabled);

  void callSetVolume(int percent) => bridge.callSetVolume(percent);

  void joinGroupCall(int peerId) => bridge.joinGroupCall(peerId);

  void groupCallAction(String action, {Map<String, dynamic>? extra}) {
    final map = <String, dynamic>{'action': action};
    if (extra != null) map.addAll(extra);
    bridge.groupCallAction(map);
  }

  void loadMediaDevices() => bridge.loadMediaDevices();

  void setMediaDevice(String kind, String deviceId) =>
      bridge.setMediaDevice(kind, deviceId);

  void loadStories({bool hidden = false}) => bridge.loadStories(hidden: hidden);

  void openPeerStories(int peerId) => bridge.openPeerStories(peerId);

  void markStoryRead(int peerId, int storyId) =>
      bridge.markStoryRead(peerId, storyId);

  void reactStory(int peerId, int storyId, String emoji) =>
      bridge.reactStory(peerId, storyId, emoji);

  void createForumTopic(int peerId, String title, int colorId,
          {int iconEmojiId = 0}) =>
      bridge.createForumTopic(peerId, title, colorId, iconEmojiId: iconEmojiId);

  void editForumTopic(int peerId, int rootId,
      {String? title, bool? closed, bool? hidden}) {
    final map = <String, dynamic>{};
    if (title != null) map['title'] = title;
    if (closed != null) map['closed'] = closed;
    if (hidden != null) map['hidden'] = hidden;
    bridge.editForumTopic(peerId, rootId, map);
  }

  void pinForumTopic(int peerId, int rootId, bool pinned) =>
      bridge.pinForumTopic(peerId, rootId, pinned);

  void deleteForumTopic(int peerId, int rootId) =>
      bridge.deleteForumTopic(peerId, rootId);

  void loadChatAdmin(int peerId) => bridge.loadChatAdmin(peerId);

  void loadChatParticipants(int peerId, String filter, {String query = ''}) =>
      bridge.loadChatParticipants(peerId, filter, query: query);

  void updateChatAdmin(int peerId, String action,
      {Map<String, dynamic>? extra}) {
    final map = <String, dynamic>{'peerId': '$peerId', 'action': action};
    if (extra != null) map.addAll(extra);
    bridge.updateChatAdmin(map);
  }

  void createPoll({
    required int peerId,
    int topicRootId = 0,
    required String question,
    required List<({String text, bool correct})> answers,
    bool quiz = false,
    bool multipleChoice = false,
    bool publicVotes = false,
    bool shuffle = false,
    String solution = '',
    int closePeriod = 0,
  }) {
    bridge.createPoll(<String, dynamic>{
      'peerId': '$peerId',
      'topicRootId': '$topicRootId',
      'question': question,
      'answers': answers
          .map((a) => <String, dynamic>{'text': a.text, 'correct': a.correct})
          .toList(growable: false),
      'quiz': quiz,
      'multipleChoice': multipleChoice,
      'publicVotes': publicVotes,
      'shuffle': shuffle,
      'solution': solution,
      'closePeriod': closePeriod,
    });
  }

  void votePoll(int peerId, int msgId, List<String> optionsHex) =>
      bridge.votePoll(peerId, msgId, optionsHex);

  void closePoll(int peerId, int msgId) => bridge.closePoll(peerId, msgId);

  void reloadPoll(int peerId, int msgId) => bridge.reloadPoll(peerId, msgId);

  void loadScheduled(int peerId) => bridge.loadScheduled(peerId);

  void sendScheduledNow(int peerId, int remoteMsgId) =>
      bridge.sendScheduledNow(peerId, remoteMsgId);

  void deleteScheduled(int peerId, int remoteMsgId) =>
      bridge.deleteScheduled(peerId, remoteMsgId);

  void sendScheduledText(
    int peerId,
    String text,
    int scheduleDate, {
    int replyToMsgId = 0,
    int topicRootId = 0,
  }) {
    final resolvedReply =
        replyToMsgId != 0 ? replyToMsgId : (topicRootId > 0 ? topicRootId : 0);
    bridge.sendScheduledText(
      peerId,
      text,
      scheduleDate,
      replyToMsgId: resolvedReply,
    );
  }

  void saveDraft(int peerId, String text,
      {int replyToMsgId = 0, int topicRootId = 0}) {
    if (peerId == _activePeerId && topicRootId == _activeTopicRootId) {
      _activeDraftText = text;
      _activeDraftReplyId = replyToMsgId;
    }
    bridge.saveDraft(peerId, text,
        replyToMsgId: replyToMsgId, topicRootId: topicRootId);
  }

  void loadScreenSources() => bridge.loadScreenSources();

  void callToggleScreenShare(bool enabled, {String sourceId = ''}) =>
      bridge.callToggleScreenShare(enabled, sourceId);

  void loadCallHistory({int offsetId = 0, int limit = 40}) {
    if (offsetId != 0 && _callHistoryLoading) {
      return;
    }
    _callHistoryLoading = true;
    notifyListeners();
    bridge.loadCallHistory(offsetId: offsetId, limit: limit);
  }

  void setCallAudioPrefs({
    required bool noiseSuppression,
    required bool audioDucking,
  }) =>
      bridge.setCallAudioPrefs(noiseSuppression, audioDucking);

  void storyVideoControl(
    int peerId,
    int storyId,
    String action, {
    int argMs = 0,
  }) {
    if (action.isEmpty) {
      return;
    }
    bridge.storyVideoControl(peerId, storyId, action, argMs: argMs);
    if (action == 'close' || action == 'stop') {
      _clearStreamFrame('story');
      _clearStreamFramesByPrefix('story:');
      if (_storyVideoState.active) {
        _storyVideoState = const StoryVideoState.inactive();
        notifyListeners();
      }
    }
  }

  void loadStoryArchive(int peerId, {int albumId = -1}) {
    if (peerId != 0) {
      bridge.loadStoryArchive(peerId, albumId);
    }
  }

  void activateStoryStealth() => bridge.activateStoryStealth();

  void loadStoryViews(int peerId, int storyId, {String offset = ''}) {
    if (peerId != 0 && storyId != 0) {
      bridge.loadStoryViews(peerId, storyId, offset: offset);
    }
  }

  void replyStory(int peerId, int storyId, String text) {
    final trimmed = text.trim();
    if (peerId != 0 && storyId != 0 && trimmed.isNotEmpty) {
      bridge.replyStory(peerId, storyId, trimmed);
    }
  }

  void sendStory({
    required int peerId,
    required String path,
    required bool isVideo,
    String caption = '',
    String privacy = 'everyone',
    int period = 86400,
    bool pinned = false,
    bool noForwards = false,
  }) {
    if (peerId == 0 || path.isEmpty) {
      return;
    }
    storySendResultNotifier.value = null;
    bridge.sendStory(jsonEncode(<String, dynamic>{
      'peerId': formatUint64Id(peerId),
      'path': path,
      'isVideo': isVideo,
      'caption': caption,
      'privacy': privacy,
      'period': period,
      'pinned': pinned,
      'noForwards': noForwards,
    }));
  }

  void storyAction(int peerId, int storyId, String action) {
    if (peerId != 0 && storyId != 0 && action.isNotEmpty) {
      bridge.storyAction(peerId, storyId, action);
    }
  }

  void loadAdminLog(
    int peerId, {
    String query = '',
    int filterMask = 0,
    int maxId = 0,
  }) {
    if (peerId != 0) {
      bridge.loadAdminLog(
        peerId,
        query: query,
        filterMask: filterMask,
        maxId: maxId,
      );
    }
  }

  void loadJoinRequests(
    int peerId, {
    String link = '',
    String query = '',
  }) {
    if (peerId != 0) {
      bridge.loadJoinRequests(peerId, link: link, query: query);
    }
  }

  void processJoinRequest(
    int peerId,
    int userId, {
    String link = '',
    required bool approve,
    bool all = false,
  }) {
    if (peerId != 0) {
      bridge.processJoinRequest(
        peerId,
        userId,
        link: link,
        approve: approve,
        all: all,
      );
    }
  }

  void loadForumDefaultIcons() => bridge.loadForumDefaultIcons();

  void toggleGroupCallRecording({
    bool? enabled,
    String title = '',
    bool video = false,
    bool videoPortrait = false,
  }) {
    final nextEnabled = enabled ?? !_groupCallState.isRecording;
    groupCallAction(
      'toggle_recording',
      extra: <String, dynamic>{
        'enabled': nextEnabled,
        if (title.isNotEmpty) 'title': title,
        'video': video,
        'videoPortrait': videoPortrait,
      },
    );
  }

  void exportGroupCallInvite({bool canSelfUnmute = false}) {
    groupCallAction(
      'export_invite',
      extra: <String, dynamic>{
        'canSelfUnmute': canSelfUnmute,
      },
    );
  }

  void repostStory(
    int fromPeerId,
    int storyId, {
    String caption = '',
    String privacyJson = '{}',
    int periodSec = 86400,
    bool pinned = false,
  }) {
    if (fromPeerId != 0 && storyId != 0) {
      bridge.repostStory(
        fromPeerId,
        storyId,
        caption: caption,
        privacyJson: privacyJson,
        periodSec: periodSec,
        pinned: pinned,
      );
    }
  }
}
