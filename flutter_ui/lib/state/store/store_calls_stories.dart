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

  void sendScheduledText(int peerId, String text, int scheduleDate,
          {int replyToMsgId = 0}) =>
      bridge.sendScheduledText(peerId, text, scheduleDate,
          replyToMsgId: replyToMsgId);

  void saveDraft(int peerId, String text,
      {int replyToMsgId = 0, int topicRootId = 0}) {
    if (peerId == _activePeerId && topicRootId == _activeTopicRootId) {
      _activeDraftText = text;
      _activeDraftReplyId = replyToMsgId;
    }
    bridge.saveDraft(peerId, text,
        replyToMsgId: replyToMsgId, topicRootId: topicRootId);
  }
}
