part of '../chat_models.dart';

class SavedMusicTrack {
  const SavedMusicTrack({
    required this.docId,
    this.title = '',
    this.performer = '',
    this.durationSec = 0,
    this.fileName = '',
  });

  factory SavedMusicTrack.fromJson(Map<String, dynamic> json) {
    return SavedMusicTrack(
      docId: parseUint64Id(json['docId']),
      title: _parseString(json['title']),
      performer: _parseString(json['performer']),
      durationSec: _parseInt(json['durationSec']),
      fileName: _parseString(json['fileName']),
    );
  }

  final int docId;
  final String title;
  final String performer;
  final int durationSec;
  final String fileName;
}

class PeerInfo {
  const PeerInfo({
    required this.peerId,
    required this.bareId,
    required this.botApiId,
    required this.title,
    required this.username,
    required this.subtitle,
    required this.about,
    required this.peerKind,
    required this.isMuted,
    required this.isVerified,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    this.isOnline = false,
    this.isForum = false,
    this.hasMainApp = false,
    this.botMenuButtonText = '',
    this.botMenuButtonUrl = '',
    this.emojiStatusDocId = 0,
    this.emojiStatusUntil = 0,
    this.canJoin = false,
    this.canWrite = true,
    this.linkedChatId = 0,
    this.starsRatingLevel = 0,
    this.starsRatingStars = 0,
    this.starsRatingThisLevelStars = 0,
    this.starsRatingNextStars = 0,
    this.starsRatingPendingLevel = 0,
    this.starsRatingPendingStars = 0,
    this.starsRatingPendingNextStars = 0,
    this.starsRatingPendingDate = 0,
    this.isArchived = false,
    this.botCommands = const <BotCommandItem>[],
    this.isSelf = false,
    this.membersCount = -1,
    this.phone = '',
    this.isPremium = false,
    this.commonChatsCount = 0,
    this.commonGroupsCount = -1,
    this.giftsCount = -1,
    this.sharedMediaCount = -1,
    this.sharedFilesCount = -1,
    this.sharedLinksCount = -1,
    this.sharedMusicCount = -1,
    this.sharedVoiceCount = -1,
    this.sharedGifsCount = -1,
    this.chatHistoryHidden = false,
    this.noforwards = false,
    this.birthday = '',
    this.slowmodeSeconds = 0,
    this.slowmodeSecondsLeft = 0,
    this.muteUntil = 0,
    this.silentPosts = false,
    this.soundId = 0,
    this.personalChannelId = 0,
    this.personalChannelTitle = '',
    this.birthdayDay = 0,
    this.birthdayMonth = 0,
    this.birthdayYear = 0,
    this.accentColorIndex = -1,
    this.profileColorIndex = -1,
    this.backgroundEmojiId = 0,
    this.profileBackgroundEmojiId = 0,
    this.usernames = const <String>[],
    this.dcId = 0,
    this.dcLocation = '',
    this.personalChannelSubscribers = 0,
    this.personalChannelPreview = '',
    this.personalChannelDate = 0,
    this.personalChannelPhotoId = 0,
    this.businessWorkHoursSummary = '',
    this.businessIsOpen,
    this.businessHoursWeek = const <String>[],
    this.businessLocationAddress = '',
    this.businessLocationLat,
    this.businessLocationLon,
    this.starsPerMessage = 0,
    this.wornCollectibleId = 0,
    this.wornCollectibleSlug = '',
    this.wornCollectibleTitle = '',
    this.wornCollectibleDocId = 0,
    this.wornCollectiblePatternDocId = 0,
    this.wornCollectibleCenterColor = 0,
    this.wornCollectibleEdgeColor = 0,
    this.wornCollectiblePatternColor = 0,
    this.wornCollectibleTextColor = 0,
    this.wornCollectibleFromStatus = false,
    this.topicRootId = 0,
    this.topicTitle = '',
    this.topicColorId = 0,
    this.topicIconId = 0,
    this.topicMessagesCount = -1,
    this.topicUnreadCount = 0,
    this.topicIsMuted = false,
    this.topicClosed = false,
    this.topicHidden = false,
    this.topicIsGeneral = false,
    this.topicLink = '',
    this.topicCreatorId = 0,
    this.topicCreatorName = '',
    this.topicCreationDate = 0,
    this.topicCanEdit = false,
    this.topicCanTogglePinned = false,
    this.topicCanToggleClosed = false,
    this.topicCanDelete = false,
    this.isScam = false,
    this.isFake = false,
    this.isContact = false,
    this.canEditInfo = false,
    this.personalChannelPostMsgId = 0,
    this.savedMusic = const <SavedMusicTrack>[],
  });

  factory PeerInfo.fromJson(Map<String, dynamic> json) {
    final peerIdStr = _parseString(json['peerId'], '0');
    final rawBotCmds = _parseList(json['botCommands']);
    final botCommands = rawBotCmds
        .map(_parseMap)
        .whereType<Map<String, dynamic>>()
        .map(BotCommandItem.fromJson)
        .where((c) => c.command.isNotEmpty)
        .toList(growable: false);
    final rawSavedMusic = _parseList(json['savedMusic']);
    final savedMusic = rawSavedMusic
        .map(_parseMap)
        .whereType<Map<String, dynamic>>()
        .map(SavedMusicTrack.fromJson)
        .where((t) => t.docId != 0)
        .toList(growable: false);
    return PeerInfo(
      peerId: parseUint64Id(json['peerId']),
      bareId: _parseString(json['bareId'], peerIdStr),
      botApiId: _parseString(json['botApiId'], peerIdStr),
      title: _parseString(json['title']),
      username: _parseString(json['username']),
      subtitle: _parseString(json['subtitle']),
      about: _parseString(json['about']),
      peerKind: _parseString(json['peerKind'], 'user'),
      isMuted: _parseBool(json['isMuted']),
      isVerified: _parseBool(json['isVerified']),
      colorIndex: _parseInt(json['colorIndex']),
      initials: _parseString(json['initials'], '?'),
      hasAvatar: _parseBool(json['hasAvatar']),
      isOnline: _parseBool(json['isOnline']),
      isForum: _parseBool(json['isForum']),
      hasMainApp: _parseBool(json['hasMainApp']),
      botMenuButtonText: _parseString(json['botMenuButtonText']),
      botMenuButtonUrl: _parseString(json['botMenuButtonUrl']),
      emojiStatusDocId: parseUint64Id(json['emojiStatusDocId']),
      emojiStatusUntil: _parseInt(json['emojiStatusUntil']),
      canJoin: _parseBool(json['canJoin']),
      canWrite:
          json.containsKey('canWrite') ? _parseBool(json['canWrite']) : true,
      linkedChatId: parseUint64Id(json['linkedChatId']),
      starsRatingLevel: _parseInt(json['starsRatingLevel']),
      starsRatingStars: _parseInt(json['starsRatingStars']),
      starsRatingThisLevelStars: _parseInt(json['starsRatingThisLevelStars']),
      starsRatingNextStars: _parseInt(json['starsRatingNextStars']),
      starsRatingPendingLevel: _parseInt(json['starsRatingPendingLevel']),
      starsRatingPendingStars: _parseInt(json['starsRatingPendingStars']),
      starsRatingPendingNextStars:
          _parseInt(json['starsRatingPendingNextStars']),
      starsRatingPendingDate: _parseInt(json['starsRatingPendingDate']),
      isArchived: _parseBool(json['isArchived']),
      botCommands: botCommands,
      isSelf: _parseBool(json['isSelf']),
      membersCount: _parseInt(json['membersCount'], -1),
      phone: _parseString(json['phone']),
      isPremium: _parseBool(json['isPremium']),
      commonChatsCount: _parseInt(json['commonChatsCount']),
      commonGroupsCount: _parseInt(json['commonGroupsCount'], -1),
      giftsCount: _parseInt(json['giftsCount'], -1),
      sharedMediaCount: _parseInt(json['sharedMediaCount'], -1),
      sharedFilesCount: _parseInt(json['sharedFilesCount'], -1),
      sharedLinksCount: _parseInt(json['sharedLinksCount'], -1),
      sharedMusicCount: _parseInt(json['sharedMusicCount'], -1),
      sharedVoiceCount: _parseInt(json['sharedVoiceCount'], -1),
      sharedGifsCount: _parseInt(json['sharedGifsCount'], -1),
      chatHistoryHidden: _parseBool(json['chatHistoryHidden']),
      noforwards: _parseBool(json['noforwards']),
      birthday: _parseString(json['birthday']),
      slowmodeSeconds: _parseInt(json['slowmodeSeconds']),
      slowmodeSecondsLeft: _parseInt(json['slowmodeSecondsLeft']),
      muteUntil: _parseInt(json['muteUntil']),
      silentPosts: _parseBool(json['silentPosts']),
      soundId: parseUint64Id(json['soundId']),
      personalChannelId: parseUint64Id(json['personalChannelId']),
      personalChannelTitle: _parseString(json['personalChannelTitle']),
      birthdayDay: _parseInt(json['birthdayDay']),
      birthdayMonth: _parseInt(json['birthdayMonth']),
      birthdayYear: _parseInt(json['birthdayYear']),
      accentColorIndex: _parseInt(json['accentColorIndex'], -1),
      profileColorIndex: _parseInt(json['profileColorIndex'], -1),
      backgroundEmojiId: parseUint64Id(json['backgroundEmojiId']),
      profileBackgroundEmojiId:
          parseUint64Id(json['profileBackgroundEmojiId']),
      usernames: _parseStringList(json['usernames']),
      dcId: _parseInt(json['dcId']),
      dcLocation: _parseString(json['dcLocation']),
      personalChannelSubscribers: _parseInt(json['personalChannelSubscribers']),
      personalChannelPreview: _parseString(json['personalChannelPreview']),
      personalChannelDate: _parseInt(json['personalChannelDate']),
      personalChannelPhotoId: parseUint64Id(json['personalChannelPhotoId']),
      businessWorkHoursSummary: _parseString(json['businessWorkHoursSummary']),
      businessIsOpen: json.containsKey('businessIsOpen') &&
              json['businessIsOpen'] != null
          ? _parseBool(json['businessIsOpen'])
          : null,
      businessHoursWeek: (json['businessHoursWeek'] is List)
          ? (json['businessHoursWeek'] as List)
              .map((e) => e.toString())
              .toList(growable: false)
          : const <String>[],
      businessLocationAddress: _parseString(json['businessLocationAddress']),
      businessLocationLat: json.containsKey('businessLocationLat') &&
              json['businessLocationLat'] != null
          ? _parseDouble(json['businessLocationLat'])
          : null,
      businessLocationLon: json.containsKey('businessLocationLon') &&
              json['businessLocationLon'] != null
          ? _parseDouble(json['businessLocationLon'])
          : null,
      starsPerMessage: _parseInt(json['starsPerMessage']),
      wornCollectibleId: parseUint64Id(json['wornCollectibleId']),
      wornCollectibleSlug: _parseString(json['wornCollectibleSlug']),
      wornCollectibleTitle: _parseString(json['wornCollectibleTitle']),
      wornCollectibleDocId: parseUint64Id(json['wornCollectibleDocId']),
      wornCollectiblePatternDocId:
          parseUint64Id(json['wornCollectiblePatternDocId']),
      wornCollectibleCenterColor:
          _parseInt(json['wornCollectibleCenterColor']),
      wornCollectibleEdgeColor: _parseInt(json['wornCollectibleEdgeColor']),
      wornCollectiblePatternColor:
          _parseInt(json['wornCollectiblePatternColor']),
      wornCollectibleTextColor: _parseInt(json['wornCollectibleTextColor']),
      wornCollectibleFromStatus: _parseBool(json['wornCollectibleFromStatus']),
      topicRootId: parseUint64Id(json['topicRootId']),
      topicTitle: _parseString(json['topicTitle']),
      topicColorId: _parseInt(json['topicColorId']),
      topicIconId: parseUint64Id(json['topicIconId']),
      topicMessagesCount: _parseInt(json['topicMessagesCount'], -1),
      topicUnreadCount: _parseInt(json['topicUnreadCount']),
      topicIsMuted: _parseBool(json['topicIsMuted']),
      topicClosed: _parseBool(json['topicClosed']),
      topicHidden: _parseBool(json['topicHidden']),
      topicIsGeneral: _parseBool(json['topicIsGeneral']),
      topicLink: _parseString(json['topicLink']),
      topicCreatorId: parseUint64Id(json['topicCreatorId']),
      topicCreatorName: _parseString(json['topicCreatorName']),
      topicCreationDate: _parseInt(json['topicCreationDate']),
      topicCanEdit: _parseBool(json['topicCanEdit']),
      topicCanTogglePinned: _parseBool(json['topicCanTogglePinned']),
      topicCanToggleClosed: _parseBool(json['topicCanToggleClosed']),
      topicCanDelete: _parseBool(json['topicCanDelete']),
      isScam: _parseBool(json['isScam']),
      isFake: _parseBool(json['isFake']),
      isContact: _parseBool(json['isContact']),
      canEditInfo: _parseBool(json['canEditInfo']),
      personalChannelPostMsgId:
          parseUint64Id(json['personalChannelPostMsgId']),
      savedMusic: savedMusic,
    );
  }

  final int peerId;
  final String bareId;
  final String botApiId;
  final String title;
  final String username;
  final String subtitle;
  final String about;
  final String peerKind;
  final bool isMuted;
  final bool isVerified;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isOnline;
  final bool isForum;
  final bool hasMainApp;
  final String botMenuButtonText;
  final String botMenuButtonUrl;
  final int emojiStatusDocId;
  final int emojiStatusUntil;
  final bool canJoin;
  final bool canWrite;
  final int linkedChatId;
  final int starsRatingLevel;
  final int starsRatingStars;
  final int starsRatingThisLevelStars;
  final int starsRatingNextStars;
  final int starsRatingPendingLevel;
  final int starsRatingPendingStars;
  final int starsRatingPendingNextStars;
  final int starsRatingPendingDate;
  final bool isArchived;
  final List<BotCommandItem> botCommands;
  final bool isSelf;
  final int membersCount;
  final String phone;
  final bool isPremium;
  final int commonChatsCount;
  final int commonGroupsCount;
  final int giftsCount;
  final int sharedMediaCount;
  final int sharedFilesCount;
  final int sharedLinksCount;
  final int sharedMusicCount;
  final int sharedVoiceCount;
  final int sharedGifsCount;
  final bool chatHistoryHidden;
  final bool noforwards;
  final String birthday;
  final int slowmodeSeconds;
  final int slowmodeSecondsLeft;
  final int muteUntil;
  final bool silentPosts;
  final int soundId;
  final int personalChannelId;
  final String personalChannelTitle;
  final int birthdayDay;
  final int birthdayMonth;
  final int birthdayYear;
  final int accentColorIndex;
  final int profileColorIndex;
  final int backgroundEmojiId;
  final int profileBackgroundEmojiId;
  final List<String> usernames;
  final int dcId;
  final String dcLocation;
  final int personalChannelSubscribers;
  final String personalChannelPreview;
  final int personalChannelDate;
  final int personalChannelPhotoId;
  final String businessWorkHoursSummary;
  final bool? businessIsOpen;
  final List<String> businessHoursWeek;
  final String businessLocationAddress;
  final double? businessLocationLat;
  final double? businessLocationLon;
  final int starsPerMessage;
  final int wornCollectibleId;
  final String wornCollectibleSlug;
  final String wornCollectibleTitle;
  final int wornCollectibleDocId;
  final int wornCollectiblePatternDocId;
  final int wornCollectibleCenterColor;
  final int wornCollectibleEdgeColor;
  final int wornCollectiblePatternColor;
  final int wornCollectibleTextColor;
  final bool wornCollectibleFromStatus;
  final int topicRootId;
  final String topicTitle;
  final int topicColorId;
  final int topicIconId;
  final int topicMessagesCount;
  final int topicUnreadCount;
  final bool topicIsMuted;
  final bool topicClosed;
  final bool topicHidden;
  final bool topicIsGeneral;
  final String topicLink;
  final int topicCreatorId;
  final String topicCreatorName;
  final int topicCreationDate;
  final bool topicCanEdit;
  final bool topicCanTogglePinned;
  final bool topicCanToggleClosed;
  final bool topicCanDelete;
  final bool isScam;
  final bool isFake;
  final bool isContact;
  final bool canEditInfo;
  final int personalChannelPostMsgId;
  final List<SavedMusicTrack> savedMusic;
}

class PeerPhotoItem {
  const PeerPhotoItem({
    required this.photoId,
    required this.date,
    required this.isVideo,
    required this.isCurrent,
  });

  factory PeerPhotoItem.fromJson(Map<String, dynamic> json) {
    return PeerPhotoItem(
      photoId: parseUint64Id(json['photoId']),
      date: _parseInt(json['date']),
      isVideo: _parseBool(json['isVideo']),
      isCurrent: _parseBool(json['isCurrent']),
    );
  }

  final int photoId;
  final int date;
  final bool isVideo;
  final bool isCurrent;
}

class GlobalSearchPeer {
  const GlobalSearchPeer({
    required this.peerId,
    required this.title,
    required this.username,
    required this.peerKind,
    required this.isVerified,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    this.isForum = false,
    this.isSelf = false,
  });

  factory GlobalSearchPeer.fromJson(Map<String, dynamic> json) {
    return GlobalSearchPeer(
      peerId: parseUint64Id(json['peerId']),
      title: _parseString(json['title']),
      username: _parseString(json['username']),
      peerKind: _parseString(json['peerKind'], 'user'),
      isVerified: _parseBool(json['isVerified']),
      colorIndex: _parseInt(json['colorIndex']),
      initials: _parseString(json['initials'], '?'),
      hasAvatar: _parseBool(json['hasAvatar']),
      isForum: _parseBool(json['isForum']),
      isSelf: _parseBool(json['isSelf']),
    );
  }

  final int peerId;
  final String title;
  final String username;
  final String peerKind;
  final bool isVerified;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isForum;
  final bool isSelf;
}

class VoicePlaybackState {
  const VoicePlaybackState({
    required this.peerId,
    required this.msgId,
    required this.playing,
    required this.paused,
    required this.stopped,
    required this.positionMs,
    required this.durationMs,
  });

  factory VoicePlaybackState.fromJson(Map<String, dynamic> json) {
    return VoicePlaybackState(
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      playing: json['playing'] as bool? ?? false,
      paused: json['paused'] as bool? ?? false,
      stopped: json['stopped'] as bool? ?? true,
      positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
    );
  }

  final int peerId;
  final int msgId;
  final bool playing;
  final bool paused;
  final bool stopped;
  final int positionMs;
  final int durationMs;
}

class EditHistoryEntry {
  const EditHistoryEntry({
    required this.editedAt,
    required this.prevText,
    required this.prevMediaLabel,
  });

  factory EditHistoryEntry.fromJson(Map<String, dynamic> json) {
    return EditHistoryEntry(
      editedAt: (json['editedAt'] as num?)?.toInt() ?? 0,
      prevText: json['prevText'] as String? ?? '',
      prevMediaLabel: json['prevMediaLabel'] as String? ?? '',
    );
  }

  final int editedAt;
  final String prevText;
  final String prevMediaLabel;
}

class AyuStats {
  const AyuStats({
    required this.deletedCount,
    required this.editCount,
    required this.mediaCacheMb,
  });

  const AyuStats.empty()
      : deletedCount = 0,
        editCount = 0,
        mediaCacheMb = 0.0;

  factory AyuStats.fromJson(Map<String, dynamic> json) {
    return AyuStats(
      deletedCount: (json['deletedCount'] as num?)?.toInt() ?? 0,
      editCount: (json['editCount'] as num?)?.toInt() ?? 0,
      mediaCacheMb: (json['mediaCacheMb'] as num?)?.toDouble() ?? 0.0,
    );
  }

  final int deletedCount;
  final int editCount;
  final double mediaCacheMb;
}

abstract final class PowerSavingBits {
  static const int animations = 1 << 0;
  static const int stickersPanel = 1 << 1;
  static const int stickersChat = 1 << 2;
  static const int emojiPanel = 1 << 3;
  static const int emojiReactions = 1 << 4;
  static const int emojiChat = 1 << 5;
  static const int chatBackground = 1 << 6;
  static const int chatSpoiler = 1 << 7;
  static const int calls = 1 << 8;
  static const int emojiStatus = 1 << 9;
  static const int chatEffects = 1 << 10;
  static const int chatUserpics = 1 << 11;
}

class CoreSettingsState {
  const CoreSettingsState({
    required this.desktopNotify,
    required this.flashBounceNotify,
    required this.soundNotify,
    required this.notificationsVolume,
    required this.notifyView,
    required this.notifyAboutPinned,
    required this.includeMutedCounter,
    required this.includeMutedCounterFolders,
    required this.countUnreadMessages,
    required this.nativeNotifications,
    required this.sendWithCtrlEnter,
    required this.sendSilentByDefault,
    required this.loopAnimatedStickers,
    required this.largeEmoji,
    required this.replaceEmoji,
    required this.suggestEmoji,
    required this.adaptiveForWide,
    required this.askDownloadPath,
    required this.spellcheckerEnabled,
    required this.hardwareAcceleratedVideo,
    required this.translateButtonEnabled,
    required this.translateChatEnabled,
    required this.powerSavingFlags,
    this.notifyFromAll = true,
    this.autoDownloadPrivate = true,
    this.autoDownloadGroups = true,
    this.autoDownloadChannels = true,
  });

  const CoreSettingsState.defaults()
      : desktopNotify = true,
        flashBounceNotify = true,
        soundNotify = true,
        notificationsVolume = 100,
        notifyView = 0,
        notifyAboutPinned = true,
        includeMutedCounter = true,
        includeMutedCounterFolders = true,
        countUnreadMessages = true,
        nativeNotifications = false,
        sendWithCtrlEnter = false,
        sendSilentByDefault = false,
        loopAnimatedStickers = true,
        largeEmoji = true,
        replaceEmoji = true,
        suggestEmoji = true,
        adaptiveForWide = true,
        askDownloadPath = false,
        spellcheckerEnabled = true,
        hardwareAcceleratedVideo = true,
        translateButtonEnabled = false,
        translateChatEnabled = true,
        powerSavingFlags = 0,
        notifyFromAll = true,
        autoDownloadPrivate = true,
        autoDownloadGroups = true,
        autoDownloadChannels = true;

  factory CoreSettingsState.fromJson(Map<String, dynamic> json) {
    return CoreSettingsState(
      desktopNotify: _parseBool(json['desktopNotify'], true),
      flashBounceNotify: _parseBool(json['flashBounceNotify'], true),
      soundNotify: _parseBool(json['soundNotify'], true),
      notificationsVolume: _parseInt(json['notificationsVolume'], 100),
      notifyView: _parseInt(json['notifyView']),
      notifyAboutPinned: _parseBool(json['notifyAboutPinned'], true),
      includeMutedCounter: _parseBool(json['includeMutedCounter'], true),
      includeMutedCounterFolders:
          _parseBool(json['includeMutedCounterFolders'], true),
      countUnreadMessages: _parseBool(json['countUnreadMessages'], true),
      nativeNotifications: _parseBool(json['nativeNotifications']),
      sendWithCtrlEnter: _parseBool(json['sendWithCtrlEnter']),
      sendSilentByDefault: _parseBool(json['sendSilentByDefault']),
      loopAnimatedStickers: _parseBool(json['loopAnimatedStickers'], true),
      largeEmoji: _parseBool(json['largeEmoji'], true),
      replaceEmoji: _parseBool(json['replaceEmoji'], true),
      suggestEmoji: _parseBool(json['suggestEmoji'], true),
      adaptiveForWide: _parseBool(json['adaptiveForWide'], true),
      askDownloadPath: _parseBool(json['askDownloadPath']),
      spellcheckerEnabled: _parseBool(json['spellcheckerEnabled'], true),
      hardwareAcceleratedVideo:
          _parseBool(json['hardwareAcceleratedVideo'], true),
      translateButtonEnabled: _parseBool(json['translateButtonEnabled']),
      translateChatEnabled: _parseBool(json['translateChatEnabled'], true),
      powerSavingFlags: _parseInt(json['powerSavingFlags']),
      notifyFromAll: _parseBool(json['notifyFromAll'], true),
      autoDownloadPrivate: _parseBool(json['autoDownloadPrivate'], true),
      autoDownloadGroups: _parseBool(json['autoDownloadGroups'], true),
      autoDownloadChannels: _parseBool(json['autoDownloadChannels'], true),
    );
  }

  final bool desktopNotify;
  final bool flashBounceNotify;
  final bool soundNotify;
  final int notificationsVolume;
  final int notifyView; // 0=ShowPreview, 1=ShowName, 2=ShowNothing
  final bool notifyAboutPinned;
  final bool includeMutedCounter;
  final bool includeMutedCounterFolders;
  final bool countUnreadMessages;
  final bool nativeNotifications;
  final bool sendWithCtrlEnter;
  final bool sendSilentByDefault;
  final bool loopAnimatedStickers;
  final bool largeEmoji;
  final bool replaceEmoji;
  final bool suggestEmoji;
  final bool adaptiveForWide;
  final bool askDownloadPath;
  final bool spellcheckerEnabled;
  final bool hardwareAcceleratedVideo;
  final bool translateButtonEnabled;
  final bool translateChatEnabled;
  final int powerSavingFlags;
  final bool notifyFromAll;
  final bool autoDownloadPrivate;
  final bool autoDownloadGroups;
  final bool autoDownloadChannels;

  bool isAnimationEnabled(int bit) => (powerSavingFlags & bit) == 0;
}

