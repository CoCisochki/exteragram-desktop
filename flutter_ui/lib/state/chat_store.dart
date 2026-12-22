import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../bridge/native_bridge.dart';
import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../services/currency_converter_service.dart';
import '../services/extera_badges_service.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'extera_config.dart';

part 'store/store_dialogs.dart';
part 'store/store_messages.dart';
part 'store/store_media.dart';
part 'store/store_settings.dart';
part 'store/store_social.dart';
part 'store/store_calls_stories.dart';
part 'store/store_ecosystem.dart';

typedef _NavEntry = ({
  int peerId,
  int topicRootId,
  String topicTitle,
  int topicColorId,
});

class _PendingRgbaDecode {
  const _PendingRgbaDecode({
    required this.isCustomEmoji,
    required this.docId,
    required this.streamKey,
    required this.isPushStream,
    required this.rgba,
    required this.width,
    required this.height,
  });

  final bool isCustomEmoji;
  final int docId;
  final String streamKey;
  final bool isPushStream;
  final Uint8List rgba;
  final int width;
  final int height;
}

class ChatStore extends ChangeNotifier {
  ChatStore(this.bridge)
      : _config = ExteraConfig.loadSync(),
        dialogsWidthNotifier = ValueNotifier<double>(310.0) {
    dialogsWidthNotifier.value = _config.dialogsWidth;
    ExteraSectionHeader.separatedHeaders = _config.sectionsSeparatedHeaders;
    if (ExteraPalette.of(_config.themeMode).isDark) {
      _lastDarkTheme = _config.themeMode;
    }
    _jsonSub = bridge.jsonStream.listen(_onJsonEvent);
    _mediaSub = bridge.mediaStream.listen(_onMediaEvent);
    _rebuildRegexCache();
    _syncAyuSettingsToBridge();
    bridge.setDownloadBoost(_config.downloadBoostLevel);
    bridge.requestInitialState();
    bridge.getAyuStats();
    exteraBadges.init();
    CurrencyConverterService.instance.ensureFresh();
  }

  static const int _maxAvatarCache = 600;
  static const int _maxPhotoCache = 60;
  static const int _maxDocIdThumbCache = 450;

  // Coarse slice ticks avoid rebuilding the root MaterialApp and sibling panes.
  final ValueNotifier<int> shellTick = ValueNotifier<int>(0);
  final ValueNotifier<int> dialogsTick = ValueNotifier<int>(0);
  final ValueNotifier<int> messagesTick = ValueNotifier<int>(0);
  final ValueNotifier<int> composerTick = ValueNotifier<int>(0);
  final ValueNotifier<int> peerInfoTick = ValueNotifier<int>(0);
  final ValueNotifier<int> peerPhotosTick = ValueNotifier<int>(0);
  final ValueNotifier<int> collectibleInfoTick = ValueNotifier<int>(0);
  final ValueNotifier<int> uniqueGiftValueTick = ValueNotifier<int>(0);
  final ValueNotifier<({int seq, String kind, Map<String, dynamic> payload})>
      deeplinkEventNotifier =
      ValueNotifier<({int seq, String kind, Map<String, dynamic> payload})>((
    seq: 0,
    kind: '',
    payload: const <String, dynamic>{},
  ));
  final ValueNotifier<double> dialogsWidthNotifier;
  final ValueNotifier<VoiceRecordState> voiceRecordNotifier =
      ValueNotifier<VoiceRecordState>(const VoiceRecordState.idle());
  final ValueNotifier<VoicePlaybackState?> voicePlaybackNotifier =
      ValueNotifier<VoicePlaybackState?>(null);

  final List<int> _mruPeers = <int>[];
  List<int> get mruPeers => List<int>.unmodifiable(_mruPeers);
  final List<_NavEntry> _navBackStack = <_NavEntry>[];
  final List<_NavEntry> _navForwardStack = <_NavEntry>[];
  bool _navigatingHistory = false;
  VoidCallback? activeModalBackHandler;
  final ValueNotifier<int> focusDialogsSearchTick = ValueNotifier<int>(0);
  final ValueNotifier<int> clearDialogSearchTick = ValueNotifier<int>(0);
  final ValueNotifier<int> closeEmojiPickerTick = ValueNotifier<int>(0);
  final ValueNotifier<int> chatJumpTick = ValueNotifier<int>(0);
  final ValueNotifier<bool> emojiPickerOpenNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<({int peerId, int msgId, int seq})> jumpReadyNotifier =
      ValueNotifier<({int peerId, int msgId, int seq})>(
          (peerId: 0, msgId: 0, seq: 0));
  final ValueNotifier<({String query, int seq})> openSearchQueryNotifier =
      ValueNotifier<({String query, int seq})>((query: '', seq: 0));
  final ValueNotifier<
      ({int peerId, int msgId, String message, String url, int seq})>
      botCallbackAlertNotifier = ValueNotifier<
          ({int peerId, int msgId, String message, String url, int seq})>(
          (peerId: 0, msgId: 0, message: '', url: '', seq: 0));
  final ValueNotifier<
      ({bool ok, int peerId, int giftId, String error, int seq})?>
      starGiftSendResultNotifier = ValueNotifier<
          ({bool ok, int peerId, int giftId, String error, int seq})?>(null);
  final ValueNotifier<VideoViewerState> videoViewerStateNotifier =
      ValueNotifier<VideoViewerState>(const VideoViewerState.inactive());
  final ValueNotifier<AudioPlayerState> audioPlayerStateNotifier =
      ValueNotifier<AudioPlayerState>(const AudioPlayerState.stopped());
  final ValueNotifier<({int filterId, String link, String error, int seq})?>
      exportedFolderLinkNotifier = ValueNotifier<
          ({int filterId, String link, String error, int seq})?>(null);
  final ValueNotifier<({String slug, bool ok, String error, int seq})?>
      folderLinkJoinResultNotifier = ValueNotifier<
          ({String slug, bool ok, String error, int seq})?>(null);
  final ValueNotifier<Map<String, dynamic>?> storySendResultNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> walletActionResultNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> starGiftActionNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> starsWithdrawalNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> economyActionNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> openChatTargetNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> clipboardPasteNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> businessActionNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> spellcheckSuggestionsNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> ayuDbActionNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> securityActionNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> savePathPickedNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> mediaSavedNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> textFileLoadedNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> textFileSavedNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> accountProfileResultNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> peerNotifyResultNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<String> groupCallInviteNotifier =
      ValueNotifier<String>('');
  final ValueNotifier<Map<String, dynamic>?> resolvedUsernameNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  int _resolvedUsernameSeq = 0;
  final ValueNotifier<Map<String, dynamic>> emojiStatusActionNotifier =
      ValueNotifier<Map<String, dynamic>>(const <String, dynamic>{});
  int _emojiStatusActionSeq = 0;

  final ExteraBadgesService exteraBadges = ExteraBadgesService();
  ValueNotifier<int> get badgesTick => exteraBadges.badgesTick;

  final Map<int, ValueNotifier<int>> _avatarNotifiers =
      <int, ValueNotifier<int>>{};
  final Map<String, ValueNotifier<int>> _photoNotifiers =
      <String, ValueNotifier<int>>{};
  final Map<String, ValueNotifier<int>> _docThumbNotifiers =
      <String, ValueNotifier<int>>{};
  final Map<int, ValueNotifier<int>> _docThumbByIdNotifiers =
      <int, ValueNotifier<int>>{};
  final Map<int, ValueNotifier<int>> _customEmojiImageNotifiers =
      <int, ValueNotifier<int>>{};
  final Map<String, ValueNotifier<int>> _streamImageNotifiers =
      <String, ValueNotifier<int>>{};
  final Map<String, ValueNotifier<int>> _storyMediaNotifiers =
      <String, ValueNotifier<int>>{};
  final Map<int, ValueNotifier<String>> _typingNotifiers =
      <int, ValueNotifier<String>>{};
  final Map<int, ValueNotifier<({bool isOnline, String onlineText})>>
      _onlineNotifiers =
      <int, ValueNotifier<({bool isOnline, String onlineText})>>{};

  ValueListenable<int> avatarNotifier(int peerId) =>
      _avatarNotifiers.putIfAbsent(peerId, () => ValueNotifier<int>(0));

  ValueListenable<int> photoNotifier(int peerId, int msgId) =>
      _photoNotifiers.putIfAbsent('$peerId:$msgId', () => ValueNotifier<int>(0));

  ValueListenable<int> docThumbNotifier(int peerId, int msgId) =>
      _docThumbNotifiers.putIfAbsent(
          '$peerId:$msgId', () => ValueNotifier<int>(0));

  ValueListenable<int> docThumbByIdNotifier(int docId) =>
      _docThumbByIdNotifiers.putIfAbsent(docId, () => ValueNotifier<int>(0));

  ValueListenable<int> customEmojiNotifier(int docId) =>
      _customEmojiImageNotifiers.putIfAbsent(docId, () => ValueNotifier<int>(0));

  ValueListenable<int> streamFrameNotifier(String streamKey) =>
      _streamImageNotifiers.putIfAbsent(streamKey, () => ValueNotifier<int>(0));

  ValueListenable<int> storyMediaNotifier(int peerId, int storyId) =>
      _storyMediaNotifiers.putIfAbsent(
          '$peerId:$storyId', () => ValueNotifier<int>(0));

  ValueListenable<String> typingNotifier(int peerId) =>
      _typingNotifiers.putIfAbsent(
          peerId, () => ValueNotifier<String>(_peerTyping[peerId] ?? ''));

  ValueListenable<({bool isOnline, String onlineText})> onlineNotifier(
          int peerId) =>
      _onlineNotifiers.putIfAbsent(
        peerId,
        () => ValueNotifier<({bool isOnline, String onlineText})>((
          isOnline: _peerOnline[peerId] ?? false,
          onlineText: _peerOnlineText[peerId] ?? '',
        )),
      );

  final NativeBridge bridge;
  StreamSubscription<BridgeJsonEvent>? _jsonSub;
  StreamSubscription<BridgeMediaEvent>? _mediaSub;
  Timer? _saveTimer;

  ExteraConfig _config;
  ExteraConfig get config => _config;
  ExteraThemeMode get lastDarkTheme => _lastDarkTheme;
  ExteraThemeMode _lastDarkTheme = ExteraThemeMode.darkBlue;

  ExteraPalette? _cachedPalette;
  ExteraConfig? _cachedPaletteConfig;

  ExteraPalette get palette {
    if (_cachedPalette != null && identical(_cachedPaletteConfig, _config)) {
      return _cachedPalette!;
    }
    _cachedPaletteConfig = _config;
    return _cachedPalette = ExteraPalette.resolve(
      _config.themeMode,
      monetSeedIndex: _config.monetSeedIndex,
      customColors: _config.customThemeColors,
    );
  }

  SessionState _session = const SessionState.initial();
  SessionState get session => _session;

  CoreSettingsState _coreSettings = const CoreSettingsState.defaults();
  CoreSettingsState get coreSettings => _coreSettings;

  List<FolderItem> _folders = const <FolderItem>[];
  List<FolderItem> get folders => _folders;

  bool _hasArchive = false;
  bool get hasArchive => _hasArchive;

  int _archiveUnreadCount = 0;
  int get archiveUnreadCount => _archiveUnreadCount;

  int _archiveUnmutedCount = 0;
  int get archiveUnmutedCount => _archiveUnmutedCount;

  int _activeFolderKind = 0;
  int get activeFolderKind => _activeFolderKind;

  int _activeFilterId = 0;
  int get activeFilterId => _activeFilterId;

  String _dialogSearch = '';
  String get dialogSearch => _dialogSearch;

  List<DialogItem> _dialogs = const <DialogItem>[];
  List<DialogItem> get dialogs => _dialogs;

  int _activePeerId = 0;
  int get activePeerId => _activePeerId;

  int _activeForumPeerId = 0;
  int get activeForumPeerId => _activeForumPeerId;

  int _activeTopicRootId = 0;
  int get activeTopicRootId => _activeTopicRootId;

  String _activeTopicTitle = '';
  String get activeTopicTitle => _activeTopicTitle;

  int _activeTopicColorId = 0;
  int get activeTopicColorId => _activeTopicColorId;

  final Map<int, List<ForumTopicItem>> _forumTopics =
      <int, List<ForumTopicItem>>{};
  List<ForumTopicItem> forumTopicsFor(int peerId) =>
      _forumTopics[peerId] ?? const <ForumTopicItem>[];

  int _activeForumMembersCount = 0;
  int get activeForumMembersCount => _activeForumMembersCount;

  final Map<int, PeerInfo> _profileCache = <int, PeerInfo>{};
  PeerInfo? profileFor(int peerId) => _profileCache[peerId];

  final Map<int, List<CommonGroupItem>> _commonGroupsCache =
      <int, List<CommonGroupItem>>{};
  List<CommonGroupItem> commonGroupsFor(int peerId) =>
      _commonGroupsCache[peerId] ?? const <CommonGroupItem>[];

  final Map<String, EncodedQrData> _qrCache = <String, EncodedQrData>{};
  EncodedQrData? encodedQrFor(String text) => _qrCache[text];

  List<ChatMessage> _messages = const <ChatMessage>[];
  List<ChatMessage> get messages => _messages;

  bool _hasMoreOlder = false;
  bool get hasMoreOlder => _hasMoreOlder;

  bool _hasMoreNewer = false;
  bool get hasMoreNewer => _hasMoreNewer;

  List<List<String>> _replyKeyboard = const <List<String>>[];
  List<List<String>> get replyKeyboard => _replyKeyboard;

  final Map<String, List<ChatMessage>> _pinnedMessagesByKey =
      <String, List<ChatMessage>>{};
  List<ChatMessage> pinnedMessagesFor(int peerId, {int topicRootId = 0}) =>
      _pinnedMessagesByKey['$peerId:$topicRootId'] ??
      (topicRootId == 0 ? _pinnedMessagesByKey['$peerId'] : null) ??
      const <ChatMessage>[];

  void loadPinnedMessages(int peerId, {int topicRootId = 0}) {
    if (peerId == 0) {
      return;
    }
    if (topicRootId != 0) {
      bridge.messageExtraAction(<String, dynamic>{
        'action': 'load_pinned_messages',
        'peerId': _u64(peerId),
        'arg1': '$topicRootId',
        'topicRootId': '$topicRootId',
      });
    } else {
      bridge.loadPinnedMessages(peerId);
    }
  }

  PeerInfo? _peerInfo;
  PeerInfo? get peerInfo => _peerInfo;

  PeerInfo? _topicInfo;
  PeerInfo? get topicInfo => _topicInfo;

  ChatMessage? _replyingTo;
  ChatMessage? get replyingTo => _replyingTo;

  ChatMessage? _editingMessage;
  ChatMessage? get editingMessage => _editingMessage;

  VoicePlaybackState? _voicePlayback;
  VoicePlaybackState? get voicePlayback => _voicePlayback;

  final Map<int, bool> _peerOnline = <int, bool>{};
  final Map<int, String> _peerOnlineText = <int, String>{};
  final Map<int, String> _peerTyping = <int, String>{};

  bool isPeerOnline(int peerId, {bool fallback = false}) =>
      _peerOnline[peerId] ?? fallback;

  String onlineTextFor(int peerId, {String fallback = ''}) =>
      _peerOnlineText[peerId] ?? fallback;

  String typingFor(int peerId, {String fallback = ''}) =>
      _peerTyping[peerId] ?? fallback;

  List<GlobalSearchPeer> _globalSearchResults = const <GlobalSearchPeer>[];
  List<GlobalSearchPeer> get globalSearchResults => _globalSearchResults;

  List<ChatMessage> _chatSearchResults = const <ChatMessage>[];
  List<ChatMessage> get chatSearchResults => _chatSearchResults;

  final Map<String, List<ChatMessage>> _sharedMedia =
      <String, List<ChatMessage>>{};
  List<ChatMessage> sharedMediaFor(int peerId, String kind) =>
      _sharedMedia['$peerId:$kind'] ?? const <ChatMessage>[];

  final Map<String, List<ChatMessage>> _topicSharedMedia =
      <String, List<ChatMessage>>{};
  final Map<String, int> _topicSharedMediaCounts = <String, int>{};

  List<ChatMessage> topicSharedMediaFor(
    int peerId,
    int topicRootId,
    String kind,
  ) =>
      _topicSharedMedia['$peerId:$topicRootId:$kind'] ?? const <ChatMessage>[];

  int topicSharedMediaCountFor(int peerId, int topicRootId, String kind) =>
      _topicSharedMediaCounts['$peerId:$topicRootId:$kind'] ?? -1;

  String? _toastMessage;
  String? get toastMessage => _toastMessage;
  Timer? _toastTimer;
  Timer? _globalSearchTimer;
  DateTime? _lastTypingSent;
  int _nextPickReqId = 1;

  final List<String> _pendingAttachments = <String>[];
  List<String> get pendingAttachments =>
      List<String>.unmodifiable(_pendingAttachments);

  bool _dragHoverActive = false;
  bool get dragHoverActive => _dragHoverActive;

  bool _infoPanelOpen = false;
  bool get infoPanelOpen => _infoPanelOpen;

  bool _drawerOpen = false;
  bool get drawerOpen => _drawerOpen;

  bool _inChatSearchOpen = false;
  bool get inChatSearchOpen => _inChatSearchOpen;

  String _inChatSearchQuery = '';
  String get inChatSearchQuery => _inChatSearchQuery;

  final LinkedHashMap<int, Uint8List> _avatarBytes =
      LinkedHashMap<int, Uint8List>();
  final Map<int, DateTime> _requestedAvatarAt = <int, DateTime>{};

  final LinkedHashMap<String, Uint8List> _photoBytes =
      LinkedHashMap<String, Uint8List>();
  final Set<String> _requestedThumbPhotos = <String>{};
  final Set<String> _requestedFullPhotos = <String>{};

  final LinkedHashMap<String, Uint8List> _docThumbBytes =
      LinkedHashMap<String, Uint8List>();
  final Set<String> _requestedDocThumbs = <String>{};

  final LinkedHashMap<int, Uint8List> _docIdThumbs =
      LinkedHashMap<int, Uint8List>();
  final Set<int> _requestedDocIds = <int>{};
  final Map<int, DateTime> _requestedDocIdAt = <int, DateTime>{};

  static const int _maxInFlightDecodes = 6;
  int _inFlightDecodes = 0;
  final LinkedHashMap<String, _PendingRgbaDecode> _pendingRgbaDecodes =
      LinkedHashMap<String, _PendingRgbaDecode>();

  final LinkedHashMap<int, ui.Image> _customEmojiFrames =
      LinkedHashMap<int, ui.Image>();
  final Set<int> _decodingCustomEmojiFrames = <int>{};
  final Map<int, DateTime> _requestedCustomEmojiAt = <int, DateTime>{};
  final Map<int, bool> _customEmojiColored = <int, bool>{};
  final Map<int, Timer> _customEmojiRetryTimers = <int, Timer>{};
  final Map<int, int> _customEmojiRetryCounts = <int, int>{};
  final Map<int, int> _customEmojiRefCounts = <int, int>{};
  final Map<int, Timer> _customEmojiReleaseTimers = <int, Timer>{};
  bool customEmojiIsColored(int docId) => _customEmojiColored[docId] ?? false;
  bool _disposed = false;

  final Map<int, List<PeerPhotoItem>> _peerPhotos =
      <int, List<PeerPhotoItem>>{};
  final LinkedHashMap<String, Uint8List> _peerPhotoBytes =
      LinkedHashMap<String, Uint8List>();
  final Map<String, ValueNotifier<int>> _peerPhotoNotifiers =
      <String, ValueNotifier<int>>{};
  final Map<String, CollectibleFragmentInfo> _collectibleInfoCache =
      <String, CollectibleFragmentInfo>{};
  final Map<String, UniqueGiftValueInfo> _uniqueGiftValueCache =
      <String, UniqueGiftValueInfo>{};

  List<PeerPhotoItem> peerPhotosFor(int peerId) =>
      _peerPhotos[peerId] ?? const <PeerPhotoItem>[];

  static String _u64(int id) => BigInt.from(id).toUnsigned(64).toString();

  static int _parseInt(dynamic raw, [int fallback = 0]) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim()) ?? fallback;
    return fallback;
  }

  void loadPeerPhotos(int peerId) {
    if (peerId == 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'load_peer_photos',
      'peerId': _u64(peerId),
    });
  }

  ValueNotifier<int> peerPhotoNotifier(int peerId, int photoId) =>
      _peerPhotoNotifiers.putIfAbsent(
        '$peerId:$photoId',
        () => ValueNotifier<int>(0),
      );

  Uint8List? peerPhotoBytesFor(int peerId, int photoId) =>
      _peerPhotoBytes['$peerId:$photoId'];

  void deleteProfilePhoto(int photoId) {
    if (photoId == 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'delete_profile_photo',
      'photoId': _u64(photoId),
    });
  }

  void setMainProfilePhoto(int photoId) {
    if (photoId == 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'set_main_photo',
      'photoId': _u64(photoId),
    });
  }

  CollectibleFragmentInfo? collectibleInfoFor(String entity) =>
      _collectibleInfoCache[entity.trim()];

  void requestCollectibleInfo(int ownerPeerId, String entity) {
    final key = entity.trim();
    if (key.isEmpty) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'get_collectible_info',
      'arg1': key,
      'peerId': _u64(ownerPeerId),
    });
  }

  UniqueGiftValueInfo? uniqueGiftValueFor(String slug) =>
      _uniqueGiftValueCache[slug.trim()];

  void requestUniqueGiftValueInfo(String slug) {
    final key = slug.trim();
    if (key.isEmpty) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'get_unique_gift_value_info',
      'arg1': key,
    });
  }

  void updateEmojiStatus({
    required String documentId,
    int until = 0,
    String? collectibleId,
    int? peerId,
  }) {
    final trimmedCol = collectibleId?.trim() ?? '';
    final arg1 = (trimmedCol.isNotEmpty && trimmedCol != '0')
        ? 'collectible:$trimmedCol'
        : (documentId.trim().isEmpty ? '0' : documentId.trim());
    final isSelf = peerId == null ||
        peerId == 0 ||
        (_session.selfId != 0 && peerId == _session.selfId);
    if (isSelf) {
      _selfEmojiStatusUntil = until;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'update_emoji_status',
      'arg1': arg1,
      'arg2': '$until',
      if (peerId != null && peerId != 0) 'peerId': formatUint64Id(peerId),
    });
  }

  void loadEmojiStatuses({bool force = false}) {
    if (!force && _emojiStatusesLoading) {
      return;
    }
    _emojiStatusesLoading = true;
    _notifyListenersSafe();
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'load_emoji_statuses',
      if (force) 'force': true,
    });
    if (customEmojiSets.isEmpty) {
      loadStickers();
    }
  }

  void searchEmojiStatuses({
    String query = '',
    String emoticon = '',
    List<String> emoticons = const <String>[],
  }) {
    final q = query.trim();
    final emo = emoticon.trim();
    final emos = emoticons
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    _emojiStatusSearchQuery = q;
    _emojiStatusSearchEmoticon = emo;
    _emojiStatusSearchEmoticons = emos;
    if (q.isEmpty && emo.isEmpty && emos.isEmpty) {
      _emojiStatusSearchLoading = false;
      _emojiStatusSearchResults = const <EmojiStatusEntryItem>[];
      _notifyListenersSafe();
      return;
    }
    _emojiStatusSearchLoading = true;
    _notifyListenersSafe();
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'search_emoji_statuses',
      'query': q,
      'emoticon': emo,
      if (emos.isNotEmpty) 'emoticons': emos,
    });
  }

  void toggleCustomEmojiSet(
    int setId, {
    required bool install,
    int accessHash = 0,
  }) {
    if (setId == 0) {
      return;
    }
    var resolvedHash = accessHash;
    if (resolvedHash == 0) {
      for (final s in _customEmojiSets) {
        if (s.id == setId && s.accessHash != 0) {
          resolvedHash = s.accessHash;
          break;
        }
      }
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'toggle_custom_emoji_set',
      'setId': formatUint64Id(setId),
      'install': install,
      if (resolvedHash != 0) 'accessHash': formatUint64Id(resolvedHash),
    });
  }

  void acquireCustomEmoji(int docId, {int sizePx = 64}) {
    if (docId == 0 || _disposed) {
      return;
    }
    _customEmojiReleaseTimers.remove(docId)?.cancel();
    final prev = _customEmojiRefCounts[docId] ?? 0;
    _customEmojiRefCounts[docId] = prev + 1;
    if (prev == 0 && !_customEmojiFrames.containsKey(docId)) {
      final now = DateTime.now();
      final lastRequested = _requestedCustomEmojiAt[docId];
      if (lastRequested == null ||
          now.difference(lastRequested) >= const Duration(seconds: 3)) {
        _requestedCustomEmojiAt[docId] = now;
        bridge.requestCustomEmoji(docId, sizePx: sizePx);
      }
    }
  }

  void releaseCustomEmoji(int docId) {
    if (docId == 0) {
      return;
    }
    final curr = _customEmojiRefCounts[docId] ?? 0;
    if (curr <= 1) {
      _customEmojiRefCounts.remove(docId);
      _customEmojiReleaseTimers.remove(docId)?.cancel();
      _customEmojiReleaseTimers[docId] = Timer(
        const Duration(milliseconds: 400),
        () {
          _customEmojiReleaseTimers.remove(docId);
          if (_disposed || (_customEmojiRefCounts[docId] ?? 0) > 0) {
            return;
          }
          _pendingRgbaDecodes.remove('ce:$docId');
          _decodingCustomEmojiFrames.remove(docId);
          _requestedCustomEmojiAt.remove(docId);
          _customEmojiRetryTimers.remove(docId)?.cancel();
          _customEmojiRetryCounts.remove(docId);
          _customEmojiColored.remove(docId);
          final stale = _customEmojiFrames.remove(docId);
          _deferImageDispose(stale);
          bridge.messageExtraAction(<String, dynamic>{
            'action': 'release_custom_emoji',
            'docId': '$docId',
          });
        },
      );
    } else {
      _customEmojiRefCounts[docId] = curr - 1;
    }
  }

  final Map<String, ui.Image> _streamFrames = <String, ui.Image>{};
  final Map<String, int> _streamRefCounts = <String, int>{};
  final Set<String> _decodingStreamFrames = <String>{};

  List<StickerSetItem> _stickerSets = const <StickerSetItem>[];
  List<StickerSetItem> get stickerSets => _stickerSets;

  List<StickerEntry> _favedStickers = const <StickerEntry>[];
  List<StickerEntry> get favedStickers => _favedStickers;

  List<StickerEntry> _recentStickers = const <StickerEntry>[];
  List<StickerEntry> get recentStickers => _recentStickers;

  List<SavedGifItem> _savedGifs = const <SavedGifItem>[];
  List<SavedGifItem> get savedGifs => _savedGifs;

  List<CustomEmojiSetItem> _customEmojiSets = const <CustomEmojiSetItem>[];
  List<CustomEmojiSetItem> get customEmojiSets => _customEmojiSets;

  EmojiStatusesData _emojiStatuses = EmojiStatusesData.empty;
  EmojiStatusesData get emojiStatuses => _emojiStatuses;

  bool _emojiStatusesLoading = false;
  bool get emojiStatusesLoading => _emojiStatusesLoading;

  String _emojiStatusSearchQuery = '';
  String get emojiStatusSearchQuery => _emojiStatusSearchQuery;

  String _emojiStatusSearchEmoticon = '';
  String get emojiStatusSearchEmoticon => _emojiStatusSearchEmoticon;

  List<String> _emojiStatusSearchEmoticons = const <String>[];
  List<String> get emojiStatusSearchEmoticons => _emojiStatusSearchEmoticons;

  List<EmojiStatusEntryItem> _emojiStatusSearchResults =
      const <EmojiStatusEntryItem>[];
  List<EmojiStatusEntryItem> get emojiStatusSearchResults =>
      _emojiStatusSearchResults;

  bool _emojiStatusSearchLoading = false;
  bool get emojiStatusSearchLoading => _emojiStatusSearchLoading;

  int _selfEmojiStatusCollectibleId = 0;
  int get selfEmojiStatusCollectibleId => _selfEmojiStatusCollectibleId;

  int _selfEmojiStatusUntil = 0;
  int get selfEmojiStatusUntil => _selfEmojiStatusUntil;

  int _confirmedSelfEmojiStatusUntil = 0;

  List<String> _gifTrendingEmojis = const <String>[
    '👍',
    '😘',
    '😍',
    '😡',
    '🥳',
    '😂',
    '😮',
    '🙄',
    '😎',
    '👎',
  ];
  List<String> get gifTrendingEmojis => _gifTrendingEmojis;

  String _gifSearchQuery = '';
  String get gifSearchQuery => _gifSearchQuery;
  String _gifSearchQueryId = '';
  String get gifSearchQueryId => _gifSearchQueryId;
  String _gifSearchNextOffset = '';
  String get gifSearchNextOffset => _gifSearchNextOffset;
  bool _gifSearchLoading = false;
  bool get gifSearchLoading => _gifSearchLoading;
  bool _gifSearchAppending = false;
  List<InlineGifResultItem> _gifSearchResults = const <InlineGifResultItem>[];
  List<InlineGifResultItem> get gifSearchResults => _gifSearchResults;

  VoiceRecordState _voiceRecord = const VoiceRecordState.idle();
  VoiceRecordState get voiceRecord => _voiceRecord;

  List<ChatFolderDetail> _foldersDetail = const <ChatFolderDetail>[];
  List<ChatFolderDetail> get foldersDetail => _foldersDetail;

  List<ContactPeerItem> _contacts = const <ContactPeerItem>[];
  List<ContactPeerItem> get contacts => _contacts;

  List<SessionEntryItem> _sessions = const <SessionEntryItem>[];
  List<SessionEntryItem> get sessions => _sessions;

  List<BlockedPeerItem> _blockedPeers = const <BlockedPeerItem>[];
  List<BlockedPeerItem> get blockedPeers => _blockedPeers;

  int _blockedTotal = 0;
  int get blockedTotal =>
      _blockedTotal > _blockedPeers.length ? _blockedTotal : _blockedPeers.length;

  PrivacyTtlState _privacyTtl = const PrivacyTtlState.defaults();
  PrivacyTtlState get privacyTtl => _privacyTtl;

  ProxiesState _proxies = const ProxiesState.initial();
  ProxiesState get proxies => _proxies;

  List<AccountEntryItem> _accounts = const <AccountEntryItem>[];
  List<AccountEntryItem> get accounts => _accounts;

  CallStateInfo _callState = const CallStateInfo.inactive();
  CallStateInfo get callState => _callState;

  StorageStatsInfo _storageStats = const StorageStatsInfo.zero();
  StorageStatsInfo get storageStats => _storageStats;

  List<LanguageItem> _languages = const <LanguageItem>[];
  List<LanguageItem> get languages => _languages;

  String _currentLanguageId = 'en';
  String get currentLanguageId => _currentLanguageId;

  NotificationsState _notificationsState = const NotificationsState.defaults();
  NotificationsState get notificationsState => _notificationsState;

  List<ExperimentalOptionItem> _experimentalOptions =
      const <ExperimentalOptionItem>[];
  List<ExperimentalOptionItem> get experimentalOptions => _experimentalOptions;

  bool _experimentalChanged = false;
  bool get experimentalChanged => _experimentalChanged;

  Map<String, PrivacyRuleState> _privacyRules =
      const <String, PrivacyRuleState>{};
  Map<String, PrivacyRuleState> get privacyRules => _privacyRules;
  PrivacyRuleState privacyRuleFor(String key) =>
      _privacyRules[key] ?? PrivacyRuleState.defaultFor(key);

  CloudPasswordInfo _cloudPassword = const CloudPasswordInfo.initial();
  CloudPasswordInfo get cloudPassword => _cloudPassword;

  CloudPasswordResult? _lastCloudPasswordResult;
  CloudPasswordResult? get lastCloudPasswordResult => _lastCloudPasswordResult;
  int _cloudPasswordResultSeq = 0;

  LocalPasscodeState _passcodeState = const LocalPasscodeState.initial();
  LocalPasscodeState get passcodeState => _passcodeState;

  PasscodeResult? _lastPasscodeResult;
  PasscodeResult? get lastPasscodeResult => _lastPasscodeResult;
  int _passcodeResultSeq = 0;

  NativeAuthState _nativeAuth = const NativeAuthState.initial();
  NativeAuthState get nativeAuth => _nativeAuth;

  bool _addingAccount = false;
  bool get addingAccount => _addingAccount;

  StickerManagerState _stickerManager = const StickerManagerState.empty();
  StickerManagerState get stickerManager => _stickerManager;

  String? _lastAddContactError;
  String? get lastAddContactError => _lastAddContactError;
  int _addContactSeq = 0;
  int get addContactSeq => _addContactSeq;
  bool _lastAddContactOk = false;
  bool get lastAddContactOk => _lastAddContactOk;

  String _activeDraftText = '';
  String get activeDraftText => _activeDraftText;

  int _activeDraftReplyId = 0;
  int get activeDraftReplyId => _activeDraftReplyId;

  int _draftSyncSeq = 0;
  int get draftSyncSeq => _draftSyncSeq;

  bool _draftPendingForActiveThread = false;
  bool get draftPendingForActiveThread => _draftPendingForActiveThread;

  ChatAdminState? _chatAdmin;
  ChatAdminState? get chatAdmin => _chatAdmin;

  final Map<String, List<ChatParticipantItem>> _chatParticipants =
      <String, List<ChatParticipantItem>>{};
  List<ChatParticipantItem> chatParticipantsFor(int peerId, String filter) =>
      _chatParticipants['$peerId:$filter'] ?? const <ChatParticipantItem>[];

  final Map<int, List<ScheduledMessageItem>> _scheduledMessages =
      <int, List<ScheduledMessageItem>>{};
  List<ScheduledMessageItem> scheduledFor(int peerId) =>
      _scheduledMessages[peerId] ?? const <ScheduledMessageItem>[];

  List<StorySourceItem> _storySources = const <StorySourceItem>[];
  List<StorySourceItem> get storySources => _storySources;

  final Map<int, List<StoryItem>> _peerStories = <int, List<StoryItem>>{};
  List<StoryItem> peerStoriesFor(int peerId) =>
      _peerStories[peerId] ?? const <StoryItem>[];

  final Map<String, Uint8List> _storyMediaBytes = <String, Uint8List>{};
  final Set<String> _requestedStoryMedia = <String>{};
  Uint8List? storyMediaFor(int peerId, int storyId) {
    final key = '$peerId:$storyId';
    final hit = _storyMediaBytes[key];
    if (hit != null) {
      return hit;
    }
    if (_requestedStoryMedia.add(key)) {
      bridge.requestStoryMedia(peerId, storyId);
    }
    return null;
  }

  GroupCallStateInfo _groupCallState = const GroupCallStateInfo.inactive();
  GroupCallStateInfo get groupCallState => _groupCallState;

  MediaDevicesState _mediaDevices = const MediaDevicesState.empty();
  MediaDevicesState get mediaDevices => _mediaDevices;

  PremiumStarsState _premiumStars = const PremiumStarsState.empty();
  PremiumStarsState get premiumStars => _premiumStars;

  final Map<int, List<StarGiftItem>> _starGifts = <int, List<StarGiftItem>>{};
  final Map<int, String> _starGiftsNextOffset = <int, String>{};
  final Map<int, int> _starGiftsTotalCount = <int, int>{};
  final Set<int> _starGiftsLoadingMore = <int>{};
  final Set<int> _starGiftsAppendPending = <int>{};
  List<StarGiftItem> starGiftsFor(int peerId) =>
      _starGifts[peerId] ?? const <StarGiftItem>[];
  String starGiftsNextOffsetFor(int peerId) =>
      _starGiftsNextOffset[peerId] ?? '';
  bool hasMoreStarGiftsFor(int peerId) =>
      starGiftsNextOffsetFor(peerId).isNotEmpty;
  int starGiftsTotalCountFor(int peerId) =>
      _starGiftsTotalCount[peerId] ?? (_starGifts[peerId]?.length ?? 0);
  bool starGiftsLoadingMoreFor(int peerId) =>
      _starGiftsLoadingMore.contains(peerId);

  static String _starGiftDedupKey(StarGiftItem g) {
    if (g.savedId.isNotEmpty) return 's:${g.savedId}';
    if (g.uniqueId != 0) return 'u:${formatUint64Id(g.uniqueId)}';
    if (g.id != 0) return 'g:${formatUint64Id(g.id)}:${g.date}:${g.number}';
    return 'r:${g.slug}:${g.title}:${g.date}';
  }

  List<StarGiftCatalogItem> _starGiftCatalog = const <StarGiftCatalogItem>[];
  List<StarGiftCatalogItem> get starGiftCatalog => _starGiftCatalog;

  ({bool ok, int peerId, int giftId, String error, int seq})?
      _lastGiftSendResult;
  ({bool ok, int peerId, int giftId, String error, int seq})?
      get lastGiftSendResult => _lastGiftSendResult;

  final Map<int, AvailableReactionsState> _availableReactionsByPeer =
      <int, AvailableReactionsState>{};
  AvailableReactionsState availableReactionsFor(int peerId) =>
      _availableReactionsByPeer[peerId] ??
      const AvailableReactionsState.empty();
  AvailableReactionsState get activeAvailableReactions =>
      availableReactionsFor(_activePeerId);

  WalletState _walletState = const WalletState.empty();
  WalletState get walletState => _walletState;

  ({bool ok, int feeNano, String error, int seq})? _walletFeeEstimate;
  ({bool ok, int feeNano, String error, int seq})? get walletFeeEstimate =>
      _walletFeeEstimate;

  ({bool ok, String hash, String error, int seq})? _walletSendResult;
  ({bool ok, String hash, String error, int seq})? get walletSendResult =>
      _walletSendResult;

  List<String> _walletWordSuggestions = const <String>[];
  List<String> get walletWordSuggestions => _walletWordSuggestions;

  List<String> _walletRevealedPhrase = const <String>[];
  List<String> get walletRevealedPhrase => _walletRevealedPhrase;

  WalletStakingInfo? _walletStakingInfo;
  WalletStakingInfo? get walletStakingInfo => _walletStakingInfo;

  String _walletOnrampUrl = '';
  String get walletOnrampUrl => _walletOnrampUrl;

  int _walletActionSeq = 0;

  List<StarGiftItem> _resaleStarGifts = const <StarGiftItem>[];
  List<StarGiftItem> get resaleStarGifts => _resaleStarGifts;
  bool _resaleStarGiftsHasMore = false;
  bool get resaleStarGiftsHasMore => _resaleStarGiftsHasMore;
  String _resaleStarGiftsNextOffset = '';
  String get resaleStarGiftsNextOffset => _resaleStarGiftsNextOffset;
  bool _resaleAppendNext = false;

  StarGiftUpgradePreview? _starGiftUpgradePreview;
  StarGiftUpgradePreview? get starGiftUpgradePreview => _starGiftUpgradePreview;

  List<StarGiftAuctionState> _activeStarGiftAuctions =
      const <StarGiftAuctionState>[];
  List<StarGiftAuctionState> get activeStarGiftAuctions =>
      _activeStarGiftAuctions;

  StarGiftAuctionState? _starGiftAuctionState;
  StarGiftAuctionState? get starGiftAuctionState => _starGiftAuctionState;

  List<StarGiftItem> _craftEligibleGifts = const <StarGiftItem>[];
  List<StarGiftItem> get craftEligibleGifts => _craftEligibleGifts;

  final Map<int, List<StarGiftCollectionItem>> _starGiftCollections =
      <int, List<StarGiftCollectionItem>>{};
  List<StarGiftCollectionItem> starGiftCollectionsFor(int peerId) =>
      _starGiftCollections[peerId] ?? const <StarGiftCollectionItem>[];

  int _starGiftActionSeq = 0;

  List<PremiumGiftOptionItem> _premiumGiftOptions =
      const <PremiumGiftOptionItem>[];
  List<PremiumGiftOptionItem> get premiumGiftOptions => _premiumGiftOptions;

  GiftCodeInfo? _giftCodeInfo;
  GiftCodeInfo? get giftCodeInfo => _giftCodeInfo;

  GiveawayInfoData? _giveawayInfo;
  GiveawayInfoData? get giveawayInfo => _giveawayInfo;

  List<StarsOptionItem> _starsTopupOptions = const <StarsOptionItem>[];
  List<StarsOptionItem> get starsTopupOptions => _starsTopupOptions;

  List<StarsOptionItem> _starsGiftOptions = const <StarsOptionItem>[];
  List<StarsOptionItem> get starsGiftOptions => _starsGiftOptions;

  StarsRevenueStatsData? _starsRevenueStats;
  StarsRevenueStatsData? get starsRevenueStats => _starsRevenueStats;

  int _starsWithdrawalSeq = 0;

  List<StarSubscriptionItem> _starsSubscriptions =
      const <StarSubscriptionItem>[];
  List<StarSubscriptionItem> get starsSubscriptions => _starsSubscriptions;

  List<StarsTransactionItem> _starsTransactionsPage =
      const <StarsTransactionItem>[];
  List<StarsTransactionItem> get starsTransactionsPage =>
      _starsTransactionsPage;
  String _starsTransactionsFilter = '';
  String get starsTransactionsFilter => _starsTransactionsFilter;
  String _starsTransactionsNextOffset = '';
  String get starsTransactionsNextOffset => _starsTransactionsNextOffset;
  bool _starsTransactionsAllLoaded = false;
  bool get starsTransactionsAllLoaded => _starsTransactionsAllLoaded;
  bool _starsTransactionsLoading = false;
  bool get starsTransactionsLoading => _starsTransactionsLoading;
  bool _starsTransactionsAppend = false;

  List<StarsAffiliateProgramItem> _affiliatePrograms =
      const <StarsAffiliateProgramItem>[];
  List<StarsAffiliateProgramItem> get affiliatePrograms => _affiliatePrograms;
  String _affiliateMode = '';
  String get affiliateMode => _affiliateMode;
  bool _affiliateLoading = false;
  bool get affiliateLoading => _affiliateLoading;
  bool _affiliateAppend = false;

  final Map<int, List<SendAsPeerItem>> _sendAsPeersByPeer =
      <int, List<SendAsPeerItem>>{};
  List<SendAsPeerItem> sendAsPeersFor(int peerId) =>
      _sendAsPeersByPeer[peerId] ?? const <SendAsPeerItem>[];
  final Map<int, int> _sendAsChosenByPeer = <int, int>{};
  int sendAsChosenFor(int peerId) => _sendAsChosenByPeer[peerId] ?? 0;

  List<MessageReadParticipantItem> _readParticipants =
      const <MessageReadParticipantItem>[];
  List<MessageReadParticipantItem> get readParticipants => _readParticipants;
  bool _readParticipantsLoading = false;
  bool get readParticipantsLoading => _readParticipantsLoading;

  PaymentFormData? _paymentForm;
  PaymentFormData? get paymentForm => _paymentForm;

  PaymentReceiptData? _paymentReceipt;
  PaymentReceiptData? get paymentReceipt => _paymentReceipt;

  int _economyActionSeq = 0;

  final Map<int, BoostsState> _boostsByPeer = <int, BoostsState>{};
  BoostsState? boostsFor(int peerId) => _boostsByPeer[peerId];

  String _globalSearchTab = 'all';
  String get globalSearchTab => _globalSearchTab;
  String _globalSearchQuery = '';
  String get globalSearchQuery => _globalSearchQuery;
  List<GlobalSearchMessageItem> _globalSearchTabbedItems =
      const <GlobalSearchMessageItem>[];
  List<GlobalSearchMessageItem> get globalSearchTabbedItems =>
      _globalSearchTabbedItems;
  bool _globalSearchLoading = false;
  bool get globalSearchLoading => _globalSearchLoading;
  bool _globalSearchHasMore = false;
  bool get globalSearchHasMore => _globalSearchHasMore;
  int _globalSearchNextRate = 0;
  int _globalSearchNextPeerId = 0;
  int _globalSearchNextMsgId = 0;
  String _globalSearchError = '';
  String get globalSearchError => _globalSearchError;

  ChatExportProgress _exportProgress = const ChatExportProgress.idle();
  ChatExportProgress get exportProgress => _exportProgress;

  final Map<String, String> _translatedMessages = <String, String>{};
  final Map<String, String> _chatTranslatedMessages = <String, String>{};
  final Map<int, bool> _chatTranslationEnabled = <int, bool>{};

  bool chatTranslationEnabledFor(int peerId) =>
      _chatTranslationEnabled[peerId] ?? false;

  String? translatedTextFor(int peerIdOrMsgId, [int? msgId]) {
    if (msgId != null) {
      final key = '$peerIdOrMsgId:$msgId';
      return _translatedMessages[key] ?? _chatTranslatedMessages[key];
    }
    final key = '$_activePeerId:$peerIdOrMsgId';
    return _chatTranslatedMessages[key] ?? _translatedMessages[key];
  }

  VideoViewerState _videoViewerState = const VideoViewerState.inactive();
  VideoViewerState get videoViewerState => _videoViewerState;

  AudioPlayerState _audioPlayerState = const AudioPlayerState.stopped();
  AudioPlayerState get audioPlayerState => _audioPlayerState;

  int _readInboxMaxId = 0;
  int get readInboxMaxId => _readInboxMaxId;

  int _inboxReadTillId = 0;
  int get inboxReadTillId => _inboxReadTillId;

  int _firstUnreadMsgId = 0;
  int get firstUnreadMsgId => _firstUnreadMsgId;

  int effectiveInboxReadTillId(int peerId) {
    if (_activeTopicRootId != 0 && peerId == _activePeerId) {
      final topics = _forumTopics[peerId];
      if (topics != null) {
        for (final t in topics) {
          if (t.rootId == _activeTopicRootId && t.inboxReadTillId > 0) {
            return t.inboxReadTillId;
          }
        }
      }
    }
    if (peerId == _activePeerId) {
      if (_inboxReadTillId > 0) {
        return _inboxReadTillId;
      }
      if (_readInboxMaxId > 0) {
        return _readInboxMaxId;
      }
    }
    return 0;
  }

  final Map<String, List<PollVoterItem>> _pollVoters =
      <String, List<PollVoterItem>>{};
  List<PollVoterItem> pollVotersFor(int msgId, String optionHex) =>
      _pollVoters['$msgId:$optionHex'] ?? const <PollVoterItem>[];

  bool _inlineBotAppending = false;
  InlineBotResultsState _inlineBotResults =
      const InlineBotResultsState.empty();
  InlineBotResultsState get inlineBotResults => _inlineBotResults;

  FolderInviteInfo? _folderInviteInfo;
  FolderInviteInfo? get folderInviteInfo => _folderInviteInfo;
  int _exportedFolderLinkSeq = 0;
  int _folderLinkJoinSeq = 0;

  List<SavedSublistItem> _savedSublists = const <SavedSublistItem>[];
  List<SavedSublistItem> get savedSublists => _savedSublists;

  int _activeSavedSublistPeerId = 0;
  int get activeSavedSublistPeerId => _activeSavedSublistPeerId;

  bool _archiveAndMute = false;
  bool get archiveAndMute => _archiveAndMute;

  List<ScreenSourceItem> _screenSources = const <ScreenSourceItem>[];
  List<ScreenSourceItem> get screenSources => _screenSources;

  List<CallHistoryItem> _callHistory = const <CallHistoryItem>[];
  List<CallHistoryItem> get callHistory => _callHistory;

  bool _callHistoryLoading = false;
  bool get callHistoryLoading => _callHistoryLoading;

  bool _callHistoryHasMore = false;
  bool get callHistoryHasMore => _callHistoryHasMore;

  int _callHistoryNextOffsetId = 0;
  int get callHistoryNextOffsetId => _callHistoryNextOffsetId;

  StoryVideoState _storyVideoState = const StoryVideoState.inactive();
  StoryVideoState get storyVideoState => _storyVideoState;

  List<StoryItem> _storyArchive = const <StoryItem>[];
  List<StoryItem> get storyArchive => _storyArchive;

  List<StoryItem> _storySavedProfile = const <StoryItem>[];
  List<StoryItem> get storySavedProfile => _storySavedProfile;

  StoryStealthState _storyStealthState = const StoryStealthState.inactive();
  StoryStealthState get storyStealthState => _storyStealthState;

  StoryViewsData? _storyViews;
  StoryViewsData? get storyViews => _storyViews;

  List<AdminLogEventItem> _adminLogEvents = const <AdminLogEventItem>[];
  List<AdminLogEventItem> get adminLogEvents => _adminLogEvents;

  List<JoinRequestItem> _joinRequests = const <JoinRequestItem>[];
  List<JoinRequestItem> get joinRequests => _joinRequests;

  List<int> _forumDefaultIcons = const <int>[];
  List<int> get forumDefaultIcons => _forumDefaultIcons;

  final Map<int, List<SimilarChannelItem>> _similarChannels =
      <int, List<SimilarChannelItem>>{};
  List<SimilarChannelItem> similarChannelsFor(int peerId) =>
      _similarChannels[peerId] ?? const <SimilarChannelItem>[];

  ChannelStatsData? _channelStats;
  ChannelStatsData? get channelStats => _channelStats;

  Map<String, dynamic>? _lastWebappEvent;
  Map<String, dynamic>? get lastWebappEvent => _lastWebappEvent;

  AyuStats _ayuStats = const AyuStats.empty();
  AyuStats get ayuStats => _ayuStats;

  bool _isWindowMaximized = false;
  bool get isWindowMaximized => _isWindowMaximized;

  int _popoutPeerId = 0;
  int get popoutPeerId => _popoutPeerId;

  InstantViewPage _instantViewPage = const InstantViewPage.empty();
  InstantViewPage get instantViewPage => _instantViewPage;

  ExportProgressState _dataExportProgress = const ExportProgressState.idle();
  ExportProgressState get dataExportProgress => _dataExportProgress;

  StorageStatsData _detailedStorageStats = const StorageStatsData.empty();
  StorageStatsData get detailedStorageStats => _detailedStorageStats;

  final Map<int, ProxyPingResult> _proxyPingResults =
      <int, ProxyPingResult>{};
  Map<int, ProxyPingResult> get proxyPingResults =>
      Map<int, ProxyPingResult>.unmodifiable(_proxyPingResults);

  List<ConnectedWebsiteItem> _connectedWebsites =
      const <ConnectedWebsiteItem>[];
  List<ConnectedWebsiteItem> get connectedWebsites => _connectedWebsites;

  SensitiveContentState _sensitiveContentState =
      const SensitiveContentState.initial();
  SensitiveContentState get sensitiveContentState => _sensitiveContentState;

  GlobalPrivacyState _globalPrivacyState = const GlobalPrivacyState.initial();
  GlobalPrivacyState get globalPrivacyState => _globalPrivacyState;

  PasskeysStateData _passkeysState = const PasskeysStateData.initial();
  PasskeysStateData get passkeysState => _passkeysState;

  BusinessStateData _businessState = const BusinessStateData.initial();
  BusinessStateData get businessState => _businessState;

  SpellcheckStateData _spellcheckState = const SpellcheckStateData.initial();
  SpellcheckStateData get spellcheckState => _spellcheckState;

  List<HotkeyItem> _hotkeysList = const <HotkeyItem>[];
  List<HotkeyItem> get hotkeysList => _hotkeysList;

  List<AyuPeerOverrideItem> _ayuPeerOverrides =
      const <AyuPeerOverrideItem>[];
  List<AyuPeerOverrideItem> get ayuPeerOverrides => _ayuPeerOverrides;

  // Phase 2 state
  MessageReactionsListState _reactionsList =
      const MessageReactionsListState.empty();
  MessageReactionsListState get reactionsList => _reactionsList;

  bool _reactionsListLoading = false;
  bool get reactionsListLoading => _reactionsListLoading;
  bool _reactionsListAppend = false;

  StickerSetPreviewState? _stickerSetPreview;
  StickerSetPreviewState? get stickerSetPreview => _stickerSetPreview;

  bool _stickerSetPreviewLoading = false;
  bool get stickerSetPreviewLoading => _stickerSetPreviewLoading;

  List<StickerSetSearchResultItem> _stickerSearchResults =
      const <StickerSetSearchResultItem>[];
  List<StickerSetSearchResultItem> get stickerSearchResults =>
      _stickerSearchResults;

  String _stickerSearchQuery = '';
  String get stickerSearchQuery => _stickerSearchQuery;

  bool _stickerSearchLoading = false;
  bool get stickerSearchLoading => _stickerSearchLoading;

  List<MessageEffectItem> _availableEffects = const <MessageEffectItem>[];
  List<MessageEffectItem> get availableEffects => _availableEffects;

  List<SavedReactionTagItem> _savedReactionTags =
      const <SavedReactionTagItem>[];
  List<SavedReactionTagItem> get savedReactionTags => _savedReactionTags;

  final Map<int, List<SavedReactionTagItem>> _savedReactionTagsBySublist =
      <int, List<SavedReactionTagItem>>{};
  List<SavedReactionTagItem> savedReactionTagsFor(int sublistPeerId) =>
      _savedReactionTagsBySublist[sublistPeerId] ??
      const <SavedReactionTagItem>[];

  List<ChatMessage> _savedTagSearchMessages = const <ChatMessage>[];
  List<ChatMessage> get savedTagSearchMessages => _savedTagSearchMessages;

  bool _savedTagHasMore = false;
  bool get savedTagHasMore => _savedTagHasMore;

  bool _savedTagSearchLoading = false;
  bool get savedTagSearchLoading => _savedTagSearchLoading;

  int _savedTagNextOffsetId = 0;
  int get savedTagNextOffsetId => _savedTagNextOffsetId;
  bool _savedTagSearchAppend = false;
  int _savedTagQuerySublistPeerId = 0;
  String _savedTagQueryEmoji = '';
  int _savedTagQueryDocId = 0;

  ReplyKeyboardRich _replyKeyboardRich = const ReplyKeyboardRich.empty();
  ReplyKeyboardRich get replyKeyboardRich => _replyKeyboardRich;

  SaveMediaBatchResult? _lastBatchSaveResult;
  SaveMediaBatchResult? get lastBatchSaveResult => _lastBatchSaveResult;

  // Phase 3 state
  ChangePhoneState _changePhoneState = const ChangePhoneState.initial();
  ChangePhoneState get changePhoneState => _changePhoneState;

  final Map<int, List<UsernameItem>> _usernamesByPeer =
      <int, List<UsernameItem>>{};
  List<UsernameItem> usernamesFor(int peerId) {
    final target = peerId != 0 ? peerId : _session.selfId;
    return _usernamesByPeer[target] ?? const <UsernameItem>[];
  }

  PeerColorsPaletteState _peerColorsPalette =
      const PeerColorsPaletteState.empty();
  PeerColorsPaletteState get peerColorsPalette => _peerColorsPalette;

  PeerInfo? _selfProfile;
  PeerInfo? get selfProfile => _selfProfile;

  List<SavedRingtoneItem> _savedRingtones = const <SavedRingtoneItem>[];
  List<SavedRingtoneItem> get savedRingtones => _savedRingtones;

  LoginEmailState _loginEmailState = const LoginEmailState.initial();
  LoginEmailState get loginEmailState => _loginEmailState;

  String _groupCallInviteLink = '';
  String get groupCallInviteLink => _groupCallInviteLink;

  final List<InAppNotificationItem> _inAppNotifications =
      <InAppNotificationItem>[];
  final Map<String, Timer> _inAppNotificationTimers = <String, Timer>{};
  final List<Timer> _delayedInAppTimers = <Timer>[];
  List<InAppNotificationItem> get inAppNotifications =>
      List<InAppNotificationItem>.unmodifiable(_inAppNotifications);

  final ValueNotifier<double> micTestLevel = ValueNotifier<double>(0.0);
  List<DownloadEntryItem> _downloads = const <DownloadEntryItem>[];
  List<DownloadEntryItem> get downloads => _downloads;

  List<AyuRegexFilterItem> _ayuRegexFilters = const <AyuRegexFilterItem>[];
  List<AyuRegexFilterItem> get ayuRegexFilters => _ayuRegexFilters;
  List<({AyuRegexFilterItem item, RegExp? regex})> _compiledAyuFilters =
      const <({AyuRegexFilterItem item, RegExp? regex})>[];

  bool _ayuSpyEnabled = false;
  bool get ayuSpyEnabled => _ayuSpyEnabled;

  List<AyuSpyLogItem> _ayuSpyLog = const <AyuSpyLogItem>[];
  List<AyuSpyLogItem> get ayuSpyLog => _ayuSpyLog;

  final Map<String, int> _pinnedTotalCountByKey = <String, int>{};
  int pinnedTotalCountFor(int peerId, {int topicRootId = 0}) =>
      _pinnedTotalCountByKey['$peerId:$topicRootId'] ??
      (topicRootId == 0 ? _pinnedTotalCountByKey['$peerId'] : null) ??
      pinnedMessagesFor(peerId, topicRootId: topicRootId).length;

  final Map<int, List<BotCommandItem>> _botCommandsByPeer =
      <int, List<BotCommandItem>>{};
  List<BotCommandItem> get botCommands =>
      _botCommandsByPeer[_activePeerId] ??
      (_peerInfo?.botCommands ?? const <BotCommandItem>[]);
  List<BotCommandItem> botCommandsFor(int peerId) =>
      _botCommandsByPeer[peerId] ??
      (_profileCache[peerId]?.botCommands ?? const <BotCommandItem>[]);

  List<ChatMessage> get audioPlaylistMessages => _messages
      .where(
        (m) =>
            !m.isService &&
            !m.isDeletedLocally &&
            (m.mediaType == 'audio' || m.mediaType == 'voice'),
      )
      .toList(growable: false);

  int get activeAudioPlaylistIndex {
    final st = _audioPlayerState;
    if (!st.active || st.stopped || st.msgId == 0) {
      return -1;
    }
    return audioPlaylistMessages.indexWhere(
      (m) => m.peerId == st.peerId && m.msgId == st.msgId,
    );
  }

  final Map<String, List<EditHistoryEntry>> _editHistory =
      <String, List<EditHistoryEntry>>{};
  List<EditHistoryEntry> editHistoryFor(int peerId, int msgId) =>
      _editHistory['$peerId:$msgId'] ?? const <EditHistoryEntry>[];

  List<RegExp> _compiledFilters = const <RegExp>[];
  bool _showFilteredMessages = false;
  bool get showFilteredMessages => _showFilteredMessages;

  List<ChatMessage> get visibleMessages {
    if (_showFilteredMessages) {
      return _messages;
    }
    if (_compiledFilters.isEmpty &&
        _compiledAyuFilters.isEmpty &&
        !_messages.any((m) => m.ayuFiltered)) {
      return _messages;
    }
    return _messages.where((m) => !_isMessageFiltered(m)).toList(growable: false);
  }

  int get hiddenFilteredCount {
    var count = 0;
    for (final m in _messages) {
      if (_isMessageFiltered(m)) {
        count++;
      }
    }
    return count;
  }

  bool _isMessageFiltered(ChatMessage m) {
    if (m.ayuFiltered) {
      return true;
    }
    return _matchesFilter(m);
  }

  bool _matchesFilter(ChatMessage m) {
    if (m.isService || m.isOut) {
      return false;
    }
    for (final entry in _compiledAyuFilters) {
      final f = entry.item;
      if (!f.enabled) {
        continue;
      }
      if (f.peerId != 0 && f.peerId != m.peerId) {
        continue;
      }
      if (f.isShadowBanUser &&
          f.targetUserId != 0 &&
          m.fromId == f.targetUserId) {
        return true;
      }
      final re = entry.regex;
      if (re != null && m.text.isNotEmpty && re.hasMatch(m.text)) {
        return true;
      }
    }
    if (m.text.isEmpty) {
      return false;
    }
    for (final re in _compiledFilters) {
      if (re.hasMatch(m.text)) {
        return true;
      }
    }
    return false;
  }

  void _notify() {
    dialogsTick.value++;
    messagesTick.value++;
    composerTick.value++;
    peerInfoTick.value++;
    notifyListeners();
  }

  void _notifyShell() {
    _cachedPalette = null;
    _cachedPaletteConfig = null;
    shellTick.value++;
    _notify();
  }

  void _notifyDialogs() {
    dialogsTick.value++;
    notifyListeners();
  }

  void _notifyMessages() {
    messagesTick.value++;
    notifyListeners();
  }

  void _notifyComposer() {
    composerTick.value++;
    notifyListeners();
  }

  void _notifyPeerInfo() {
    peerInfoTick.value++;
    notifyListeners();
  }

  void _notifyListenersSafe() {
    if (_disposed) {
      return;
    }
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) {
          notifyListeners();
        }
      });
      return;
    }
    notifyListeners();
  }

  void _syncSelfEmojiStatusFromPeer(
    PeerInfo info,
    Map<String, dynamic> payload,
  ) {
    if (payload.containsKey('emojiStatusUntil')) {
      _selfEmojiStatusUntil = info.emojiStatusUntil;
      _confirmedSelfEmojiStatusUntil = info.emojiStatusUntil;
    } else if (payload.containsKey('emojiStatusDocId') &&
        info.emojiStatusDocId == 0) {
      _selfEmojiStatusUntil = 0;
      _confirmedSelfEmojiStatusUntil = 0;
    }
    if (payload.containsKey('wornCollectibleFromStatus') ||
        payload.containsKey('wornCollectibleId')) {
      _selfEmojiStatusCollectibleId =
          info.wornCollectibleFromStatus ? info.wornCollectibleId : 0;
    }
  }

  void _rebuildRegexCache() {
    final next = <RegExp>[];
    for (final raw in _config.ayuRegexFilters) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      try {
        next.add(RegExp(trimmed, caseSensitive: false, multiLine: true));
      } catch (_) {}
    }
    _compiledFilters = List<RegExp>.unmodifiable(next);
  }

  void _rebuildAyuRegexFiltersCache() {
    final next = <({AyuRegexFilterItem item, RegExp? regex})>[];
    for (final item in _ayuRegexFilters) {
      if (!item.enabled) {
        continue;
      }
      RegExp? re;
      final trimmed = item.pattern.trim();
      if (!item.isShadowBanUser && trimmed.isNotEmpty) {
        try {
          re = RegExp(
            trimmed,
            caseSensitive: !item.caseInsensitive,
            multiLine: true,
          );
        } catch (_) {}
      }
      if (item.isShadowBanUser || re != null) {
        next.add((item: item, regex: re));
      }
    }
    _compiledAyuFilters =
        List<({AyuRegexFilterItem item, RegExp? regex})>.unmodifiable(next);
  }

  String _inAppNotifKey(InAppNotificationItem item) =>
      '${item.peerId}:${item.msgId}:${item.receivedAtMs}';

  void _clearInAppNotifications() {
    for (final t in _inAppNotificationTimers.values) {
      t.cancel();
    }
    _inAppNotificationTimers.clear();
    for (final t in _delayedInAppTimers) {
      t.cancel();
    }
    _delayedInAppTimers.clear();
    _inAppNotifications.clear();
  }

  void _syncAyuSettingsToBridge() {
    bridge.setAyuSettings(<String, dynamic>{
      'saveDeletedMessages': _config.ayuSaveDeletedMessages,
      'saveDeletedMedia': _config.ayuSaveDeletedMedia,
      'mediaCacheAuto': _config.ayuMediaCacheAuto,
      'mediaCacheAutoGroups': _config.ayuMediaCacheAutoGroups,
      'mediaQuotaMb': _config.ayuMediaQuotaMb,
      'saveEditHistory': _config.ayuSaveEditHistory,
      'ghostEnabled': _config.ayuGhostEnabled,
      'dontReadMessages': _config.ayuDontReadMessages,
      'readOnSendReply': _config.ayuReadOnSendReply,
      'dontSendTyping': _config.ayuDontSendTyping,
      'dontSendOnline': _config.ayuDontSendOnline,
      'offlineAfterSend': _config.ayuOfflineAfterSend,
      'dontReadStories': _config.ayuDontReadStories,
      'dontIncrementViews': _config.ayuDontIncrementViews,
      'streamerMode': _config.ayuStreamerMode,
    });
  }

  void _deferImageDispose(ui.Image? image) {
    if (image == null) {
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      image.dispose();
    });
  }

  void _clearStreamFrame(String key) {
    _pendingRgbaDecodes.remove('st:$key');
    _decodingStreamFrames.remove(key);
    final stale = _streamFrames.remove(key);
    if (stale != null) {
      _deferImageDispose(stale);
      _streamImageNotifiers[key]?.value++;
    }
  }

  void _clearStreamFramesByPrefix(String prefix) {
    final keys = _streamFrames.keys
        .where((k) => k.startsWith(prefix))
        .toList(growable: false);
    for (final k in keys) {
      _clearStreamFrame(k);
    }
    _decodingStreamFrames.removeWhere((k) => k.startsWith(prefix));
    _pendingRgbaDecodes.removeWhere((k, _) => k.startsWith('st:$prefix'));
  }

  void _scheduleConfigSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), () {
      _config.saveSync();
    });
  }

  void _onJsonEvent(BridgeJsonEvent event) {
    switch (event.kind) {
      case 'session_state':
        final next = SessionState.fromJson(event.payload);
        if (!next.authorized) {
          _folders = const <FolderItem>[];
          _hasArchive = false;
          _archiveUnreadCount = 0;
          _archiveUnmutedCount = 0;
          _dialogs = const <DialogItem>[];
          _messages = const <ChatMessage>[];
          _readInboxMaxId = 0;
          _inboxReadTillId = 0;
          _firstUnreadMsgId = 0;
          _hasMoreOlder = false;
          _hasMoreNewer = false;
          _replyKeyboard = const <List<String>>[];
          _replyKeyboardRich = const ReplyKeyboardRich.empty();
          _pinnedMessagesByKey.clear();
          _pinnedTotalCountByKey.clear();
          _botCommandsByPeer.clear();
          _mruPeers.clear();
          _activePeerId = 0;
          _peerInfo = null;
          _replyingTo = null;
          _editingMessage = null;
          _voicePlayback = null;
          _videoViewerState = const VideoViewerState.inactive();
          videoViewerStateNotifier.value = _videoViewerState;
          _audioPlayerState = const AudioPlayerState.stopped();
          audioPlayerStateNotifier.value = _audioPlayerState;
          _readInboxMaxId = 0;
          _pollVoters.clear();
          _inlineBotAppending = false;
          _inlineBotResults = const InlineBotResultsState.empty();
          _chatTranslationEnabled.clear();
          _chatTranslatedMessages.clear();
          _folderInviteInfo = null;
          folderLinkJoinResultNotifier.value = null;
          _savedSublists = const <SavedSublistItem>[];
          _activeSavedSublistPeerId = 0;
          _archiveAndMute = false;
          _peerOnline.clear();
          _peerOnlineText.clear();
          _peerTyping.clear();
          _globalSearchResults = const <GlobalSearchPeer>[];
          _chatSearchResults = const <ChatMessage>[];
          _sharedMedia.clear();
          _drawerOpen = false;
          _inChatSearchOpen = false;
          _inChatSearchQuery = '';
          _avatarBytes.clear();
          _requestedAvatarAt.clear();
          _photoBytes.clear();
          _requestedThumbPhotos.clear();
          _requestedFullPhotos.clear();
          _docThumbBytes.clear();
          _requestedDocThumbs.clear();
          final staleCustomImgs = _customEmojiFrames.values.toList();
          _customEmojiFrames.clear();
          for (final img in staleCustomImgs) {
            _deferImageDispose(img);
          }
          _requestedCustomEmojiAt.clear();
          _customEmojiColored.clear();
          for (final t in _customEmojiRetryTimers.values) {
            t.cancel();
          }
          _customEmojiRetryTimers.clear();
          _customEmojiRetryCounts.clear();
          for (final t in _customEmojiReleaseTimers.values) {
            t.cancel();
          }
          _customEmojiReleaseTimers.clear();
          _customEmojiRefCounts.clear();
          _pendingRgbaDecodes.clear();
          _peerPhotos.clear();
          _peerPhotoBytes.clear();
          _requestedDocIds.clear();
          _requestedDocIdAt.clear();
          _decodingCustomEmojiFrames.clear();
          _customEmojiSets = const <CustomEmojiSetItem>[];
          _emojiStatuses = EmojiStatusesData.empty;
          _emojiStatusesLoading = false;
          _emojiStatusSearchQuery = '';
          _emojiStatusSearchEmoticon = '';
          _emojiStatusSearchEmoticons = const <String>[];
          _emojiStatusSearchResults = const <EmojiStatusEntryItem>[];
          _emojiStatusSearchLoading = false;
          _selfEmojiStatusCollectibleId = 0;
          _selfEmojiStatusUntil = 0;
          _confirmedSelfEmojiStatusUntil = 0;
          emojiStatusActionNotifier.value = const <String, dynamic>{};
          _availableReactionsByPeer.clear();
          _gifSearchQuery = '';
          _gifSearchQueryId = '';
          _gifSearchNextOffset = '';
          _gifSearchLoading = false;
          _gifSearchAppending = false;
          _gifSearchResults = const <InlineGifResultItem>[];
          _premiumStars = const PremiumStarsState.empty();
          _starGifts.clear();
          _starGiftsNextOffset.clear();
          _starGiftsTotalCount.clear();
          _starGiftsLoadingMore.clear();
          _starGiftsAppendPending.clear();
          resolvedUsernameNotifier.value = null;
          _starGiftCatalog = const <StarGiftCatalogItem>[];
          _lastGiftSendResult = null;
          starGiftSendResultNotifier.value = null;
          _walletState = const WalletState.empty();
          _walletFeeEstimate = null;
          _walletSendResult = null;
          _walletWordSuggestions = const <String>[];
          _walletRevealedPhrase = const <String>[];
          _walletStakingInfo = null;
          _walletOnrampUrl = '';
          walletActionResultNotifier.value = null;
          _resaleStarGifts = const <StarGiftItem>[];
          _resaleStarGiftsHasMore = false;
          _resaleStarGiftsNextOffset = '';
          _resaleAppendNext = false;
          _starGiftUpgradePreview = null;
          _activeStarGiftAuctions = const <StarGiftAuctionState>[];
          _starGiftAuctionState = null;
          _craftEligibleGifts = const <StarGiftItem>[];
          _starGiftCollections.clear();
          starGiftActionNotifier.value = null;
          _premiumGiftOptions = const <PremiumGiftOptionItem>[];
          _giftCodeInfo = null;
          _giveawayInfo = null;
          _starsTopupOptions = const <StarsOptionItem>[];
          _starsGiftOptions = const <StarsOptionItem>[];
          _starsRevenueStats = null;
          starsWithdrawalNotifier.value = null;
          _starsSubscriptions = const <StarSubscriptionItem>[];
          _starsTransactionsPage = const <StarsTransactionItem>[];
          _starsTransactionsFilter = '';
          _starsTransactionsNextOffset = '';
          _starsTransactionsAllLoaded = false;
          _starsTransactionsLoading = false;
          _starsTransactionsAppend = false;
          _affiliatePrograms = const <StarsAffiliateProgramItem>[];
          _affiliateMode = '';
          _affiliateLoading = false;
          _affiliateAppend = false;
          _sendAsPeersByPeer.clear();
          _sendAsChosenByPeer.clear();
          _readParticipants = const <MessageReadParticipantItem>[];
          _readParticipantsLoading = false;
          _navBackStack.clear();
          _navForwardStack.clear();
          _paymentForm = null;
          _paymentReceipt = null;
          economyActionNotifier.value = null;
          _boostsByPeer.clear();
          _globalSearchTab = 'all';
          _globalSearchQuery = '';
          _globalSearchTabbedItems = const <GlobalSearchMessageItem>[];
          _globalSearchLoading = false;
          _globalSearchHasMore = false;
          _globalSearchNextRate = 0;
          _globalSearchNextPeerId = 0;
          _globalSearchNextMsgId = 0;
          _globalSearchError = '';
          _exportProgress = const ChatExportProgress.idle();
          _favedStickers = const <StickerEntry>[];
          _recentStickers = const <StickerEntry>[];
          _reactionsList = const MessageReactionsListState.empty();
          _reactionsListLoading = false;
          _reactionsListAppend = false;
          _stickerSetPreview = null;
          _stickerSetPreviewLoading = false;
          _stickerSearchResults = const <StickerSetSearchResultItem>[];
          _stickerSearchQuery = '';
          _stickerSearchLoading = false;
          _availableEffects = const <MessageEffectItem>[];
          _savedReactionTags = const <SavedReactionTagItem>[];
          _savedReactionTagsBySublist.clear();
          _savedTagSearchMessages = const <ChatMessage>[];
          _savedTagHasMore = false;
          _savedTagSearchLoading = false;
          _savedTagNextOffsetId = 0;
          _savedTagSearchAppend = false;
          _savedTagQuerySublistPeerId = 0;
          _savedTagQueryEmoji = '';
          _savedTagQueryDocId = 0;
          _lastBatchSaveResult = null;
          _changePhoneState = const ChangePhoneState.initial();
          _usernamesByPeer.clear();
          _peerColorsPalette = const PeerColorsPaletteState.empty();
          _selfProfile = null;
          _savedRingtones = const <SavedRingtoneItem>[];
          _loginEmailState = const LoginEmailState.initial();
          _groupCallInviteLink = '';
          _clearInAppNotifications();
          _ayuRegexFilters = const <AyuRegexFilterItem>[];
          _compiledAyuFilters = const [];
          _ayuSpyEnabled = false;
          _ayuSpyLog = const <AyuSpyLogItem>[];
        }
        _session = next;
        if (next.authorized) {
          if (next.selfId != 0) {
            final p = event.payload;
            final existing = _selfProfile ?? _profileCache[next.selfId];
            if (p.containsKey('selfEmojiStatusUntil')) {
              _selfEmojiStatusUntil = _parseInt(p['selfEmojiStatusUntil']);
              _confirmedSelfEmojiStatusUntil = _selfEmojiStatusUntil;
            }
            if (p.containsKey('selfEmojiStatusCollectibleId')) {
              _selfEmojiStatusCollectibleId =
                  parseUint64Id(p['selfEmojiStatusCollectibleId']);
            }
            final nextEmojiStatusDocId = p.containsKey('selfEmojiStatusDocId')
                ? parseUint64Id(p['selfEmojiStatusDocId'])
                : (existing?.emojiStatusDocId ?? 0);
            final nextEmojiStatusUntil = p.containsKey('selfEmojiStatusUntil')
                ? _selfEmojiStatusUntil
                : (existing?.emojiStatusUntil ?? 0);
            final hasColKey = p.containsKey('selfEmojiStatusCollectibleId');
            final preserveWornCollectible = existing != null &&
                existing.wornCollectibleId != 0 &&
                (!hasColKey ||
                    (_selfEmojiStatusCollectibleId == 0 &&
                        !existing.wornCollectibleFromStatus) ||
                    (_selfEmojiStatusCollectibleId != 0 &&
                        existing.wornCollectibleId ==
                            _selfEmojiStatusCollectibleId));
            final PeerInfo? wornSource =
                preserveWornCollectible ? existing : null;
            final title = next.selfName.isNotEmpty
                ? next.selfName
                : (existing?.title ?? '');
            final username = next.selfUsername.isNotEmpty
                ? next.selfUsername
                : (existing?.username ?? '');
            final phone = next.selfPhone.isNotEmpty
                ? next.selfPhone
                : (existing?.phone ?? '');
            final about = next.selfBio.isNotEmpty
                ? next.selfBio
                : (existing?.about ?? '');
            final seeded = PeerInfo(
              peerId: next.selfId,
              bareId: existing?.bareId.isNotEmpty == true
                  ? existing!.bareId
                  : formatUint64Id(next.selfId),
              botApiId: existing?.botApiId.isNotEmpty == true
                  ? existing!.botApiId
                  : formatUint64Id(next.selfId),
              title: title,
              username: username,
              subtitle: existing?.subtitle ?? '',
              about: about,
              peerKind: existing?.peerKind ?? 'user',
              isMuted: existing?.isMuted ?? false,
              isVerified: existing?.isVerified ?? false,
              colorIndex: next.selfColorIndex,
              initials: existing?.initials.isNotEmpty == true
                  ? existing!.initials
                  : (title.runes.isNotEmpty
                      ? String.fromCharCode(title.runes.first).toUpperCase()
                      : '?'),
              hasAvatar: existing?.hasAvatar ?? false,
              isOnline: existing?.isOnline ?? true,
              isForum: existing?.isForum ?? false,
              hasMainApp: existing?.hasMainApp ?? false,
              botMenuButtonText: existing?.botMenuButtonText ?? '',
              botMenuButtonUrl: existing?.botMenuButtonUrl ?? '',
              emojiStatusDocId: nextEmojiStatusDocId,
              emojiStatusUntil: nextEmojiStatusUntil,
              canJoin: existing?.canJoin ?? false,
              isArchived: existing?.isArchived ?? false,
              botCommands: existing?.botCommands ?? const <BotCommandItem>[],
              isSelf: true,
              membersCount: existing?.membersCount ?? -1,
              phone: phone,
              isPremium: next.selfIsPremium,
              commonChatsCount: existing?.commonChatsCount ?? 0,
              commonGroupsCount: existing?.commonGroupsCount ?? -1,
              giftsCount: existing?.giftsCount ?? -1,
              sharedMediaCount: existing?.sharedMediaCount ?? -1,
              sharedFilesCount: existing?.sharedFilesCount ?? -1,
              sharedLinksCount: existing?.sharedLinksCount ?? -1,
              sharedMusicCount: existing?.sharedMusicCount ?? -1,
              sharedVoiceCount: existing?.sharedVoiceCount ?? -1,
              sharedGifsCount: existing?.sharedGifsCount ?? -1,
              chatHistoryHidden: existing?.chatHistoryHidden ?? false,
              noforwards: existing?.noforwards ?? false,
              birthday: existing?.birthday ?? '',
              slowmodeSeconds: existing?.slowmodeSeconds ?? 0,
              slowmodeSecondsLeft: existing?.slowmodeSecondsLeft ?? 0,
              muteUntil: existing?.muteUntil ?? 0,
              silentPosts: existing?.silentPosts ?? false,
              soundId: existing?.soundId ?? 0,
              personalChannelId: p.containsKey('selfPersonalChannelId')
                  ? parseUint64Id(p['selfPersonalChannelId'])
                  : (existing?.personalChannelId ?? 0),
              personalChannelTitle: p.containsKey('selfPersonalChannelTitle')
                  ? (p['selfPersonalChannelTitle'] as String? ?? '')
                  : (existing?.personalChannelTitle ?? ''),
              birthdayDay: p.containsKey('selfBirthdayDay')
                  ? (p['selfBirthdayDay'] as num?)?.toInt() ?? 0
                  : (existing?.birthdayDay ?? 0),
              birthdayMonth: p.containsKey('selfBirthdayMonth')
                  ? (p['selfBirthdayMonth'] as num?)?.toInt() ?? 0
                  : (existing?.birthdayMonth ?? 0),
              birthdayYear: p.containsKey('selfBirthdayYear')
                  ? (p['selfBirthdayYear'] as num?)?.toInt() ?? 0
                  : (existing?.birthdayYear ?? 0),
              accentColorIndex: p.containsKey('selfAccentColorIndex')
                  ? (p['selfAccentColorIndex'] as num?)?.toInt() ??
                      next.selfColorIndex
                  : (existing?.accentColorIndex ?? next.selfColorIndex),
              profileColorIndex: p.containsKey('selfProfileColorIndex')
                  ? (p['selfProfileColorIndex'] as num?)?.toInt() ?? -1
                  : (existing?.profileColorIndex ?? -1),
              backgroundEmojiId: p.containsKey('selfBackgroundEmojiId')
                  ? parseUint64Id(p['selfBackgroundEmojiId'])
                  : (existing?.backgroundEmojiId ?? 0),
              profileBackgroundEmojiId:
                  p.containsKey('selfProfileBackgroundEmojiId')
                      ? parseUint64Id(p['selfProfileBackgroundEmojiId'])
                      : (existing?.profileBackgroundEmojiId ?? 0),
              wornCollectibleId:
                  wornSource?.wornCollectibleId ?? _selfEmojiStatusCollectibleId,
              wornCollectibleSlug: wornSource?.wornCollectibleSlug ?? '',
              wornCollectibleTitle: wornSource?.wornCollectibleTitle ?? '',
              wornCollectibleDocId: wornSource?.wornCollectibleDocId ??
                  (_selfEmojiStatusCollectibleId != 0
                      ? nextEmojiStatusDocId
                      : 0),
              wornCollectiblePatternDocId:
                  wornSource?.wornCollectiblePatternDocId ?? 0,
              wornCollectibleCenterColor:
                  wornSource?.wornCollectibleCenterColor ?? 0,
              wornCollectibleEdgeColor:
                  wornSource?.wornCollectibleEdgeColor ?? 0,
              wornCollectiblePatternColor:
                  wornSource?.wornCollectiblePatternColor ?? 0,
              wornCollectibleTextColor:
                  wornSource?.wornCollectibleTextColor ?? 0,
              wornCollectibleFromStatus:
                  wornSource?.wornCollectibleFromStatus ??
                      (_selfEmojiStatusCollectibleId != 0),
              savedMusic:
                  existing?.savedMusic ?? const <SavedMusicTrack>[],
            );
            _selfProfile = seeded;
            _profileCache[next.selfId] = seeded;
            if (_activePeerId == next.selfId) {
              _peerInfo = seeded;
            }
          }
          _addingAccount = false;
          _nativeAuth = const NativeAuthState(step: 'authorized');
          bridge.loadPasscodeState();
          bridge.setDownloadBoost(_config.downloadBoostLevel);
          final selfBare = ExteraBadgesService.peerIdToBareId(next.selfId);
          if (selfBare > 0) {
            unawaited(exteraBadges.fetchProfileDetail(selfBare));
          }
        }
        _notifyShell();
        break;
      case 'core_settings':
        _coreSettings = CoreSettingsState.fromJson(event.payload);
        _notifyShell();
        break;
      case 'folders':
      case 'folders_list':
        _activeFolderKind = event.payload['activeKind'] as int? ?? 0;
        _activeFilterId = event.payload['activeFilterId'] as int? ?? 0;
        _hasArchive = event.payload['hasArchive'] as bool? ?? false;
        _archiveUnreadCount = event.payload['archiveUnreadCount'] as int? ?? 0;
        _archiveUnmutedCount = event.payload['archiveUnmutedCount'] as int? ?? 0;
        final raw = event.payload['folders'] as List<dynamic>? ?? const [];
        _folders = raw
            .map((e) => FolderItem.fromJson(e as Map<String, dynamic>))
            .toList(growable: false);
        _notifyDialogs();
        break;
      case 'dialogs_snapshot':
        final raw = event.payload['dialogs'] as List<dynamic>? ?? const [];
        _dialogs = raw
            .map((e) => DialogItem.fromJson(e as Map<String, dynamic>))
            .toList(growable: false);
        _notifyDialogs();
        break;
      case 'chat_activated':
        final nextPeerId =
            parseUint64Id(event.payload['peerId']);
        final nextTopicId =
            parseUint64Id(event.payload['topicRootId']);
        if (nextPeerId != 0) {
          _mruPeers.remove(nextPeerId);
          _mruPeers.insert(0, nextPeerId);
          if (_mruPeers.length > 32) {
            _mruPeers.removeLast();
          }
          _activePeerId = nextPeerId;
          _activeTopicRootId = nextTopicId;
          _activeTopicTitle = '';
          _activeTopicColorId = 0;
          _messages = const <ChatMessage>[];
          _readInboxMaxId = 0;
          _inboxReadTillId = 0;
          _firstUnreadMsgId = 0;
          _hasMoreOlder = false;
          _hasMoreNewer = false;
          _replyKeyboard = const <List<String>>[];
          _replyKeyboardRich = const ReplyKeyboardRich.empty();
          _replyingTo = null;
          _editingMessage = null;
          _activeDraftText = '';
          _activeDraftReplyId = 0;
          _draftPendingForActiveThread = true;
          _pendingAttachments.clear();
          _lastTypingSent = null;
          _peerInfo = null;
          _inChatSearchOpen = false;
          _inChatSearchQuery = '';
          _chatSearchResults = const <ChatMessage>[];
          _notify();
        }
        break;
      case 'history':
      case 'history_slice':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        final sublistPeerId =
            parseUint64Id(event.payload['savedSublistPeerId']);
        if (peerId != _activePeerId) {
          return;
        }
        if (sublistPeerId != 0) {
          if (sublistPeerId != _activeSavedSublistPeerId) {
            return;
          }
        } else if (_activeSavedSublistPeerId != 0) {
          _activeSavedSublistPeerId = 0;
        }
        _activeTopicRootId =
            parseUint64Id(event.payload['topicRootId']);
        _activeTopicTitle = event.payload['topicTitle'] as String? ?? '';
        _activeTopicColorId = event.payload['topicColorId'] as int? ?? 0;
        _activeDraftText = event.payload['draftText'] as String? ?? '';
        _activeDraftReplyId =
            parseUint64Id(event.payload['draftReplyId']);
        _draftPendingForActiveThread = false;
        _draftSyncSeq++;
        final rawReadInboxMax = parseUint64Id(event.payload['readInboxMaxId']);
        final rawInboxReadTill =
            parseUint64Id(event.payload['inboxReadTillId']);
        _inboxReadTillId =
            rawInboxReadTill > 0 ? rawInboxReadTill : rawReadInboxMax;
        _readInboxMaxId =
            rawReadInboxMax > 0 ? rawReadInboxMax : _inboxReadTillId;
        _firstUnreadMsgId = parseUint64Id(event.payload['firstUnreadMsgId']);
        _hasMoreOlder = event.payload['hasMoreOlder'] as bool? ?? false;
        _hasMoreNewer = event.payload['hasMoreNewer'] as bool? ?? false;
        final rawRk = event.payload['replyKeyboard'] as List<dynamic>? ?? const [];
        _replyKeyboard = rawRk
            .whereType<List<dynamic>>()
            .map((row) => row
                .map((c) => c.toString())
                .where((c) => c.isNotEmpty)
                .toList(growable: false))
            .where((row) => row.isNotEmpty)
            .toList(growable: false);
        _replyKeyboardRich =
            ReplyKeyboardRich.fromDynamic(event.payload['replyKeyboardRich']);
        final rawHistCmds = event.payload['botCommands'];
        if (rawHistCmds is List) {
          _botCommandsByPeer[peerId] = rawHistCmds
              .whereType<Map<String, dynamic>>()
              .map(BotCommandItem.fromJson)
              .where((c) => c.command.isNotEmpty)
              .toList(growable: false);
        }
        final raw = event.payload['messages'] as List<dynamic>? ?? const [];
        _messages = raw
            .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
            .toList(growable: false);
        messagesTick.value++;
        composerTick.value++;
        notifyListeners();
        break;
      case 'pinned_messages':
        final peerId = parseUint64Id(event.payload['peerId']);
        final topicRootId = parseUint64Id(event.payload['topicRootId']);
        if (peerId != 0) {
          final raw = event.payload['messages'] as List<dynamic>? ?? const [];
          final parsedPins = raw
              .whereType<Map<String, dynamic>>()
              .map(ChatMessage.fromJson)
              .toList(growable: false);
          final totalCount =
              (event.payload['totalCount'] as num?)?.toInt() ??
                  parsedPins.length;
          _pinnedMessagesByKey['$peerId:$topicRootId'] = parsedPins;
          _pinnedTotalCountByKey['$peerId:$topicRootId'] = totalCount;
          if (topicRootId == 0) {
            _pinnedMessagesByKey['$peerId'] = parsedPins;
            _pinnedTotalCountByKey['$peerId'] = totalCount;
          }
          _notifyMessages();
        }
        break;
      case 'jump_ready':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        final msgId =
            parseUint64Id(event.payload['msgId']);
        if (peerId != 0 && msgId > 0) {
          final prev = jumpReadyNotifier.value;
          jumpReadyNotifier.value =
              (peerId: peerId, msgId: msgId, seq: prev.seq + 1);
        }
        break;
      case 'bot_callback_answer':
        final peerId = parseUint64Id(event.payload['peerId']);
        final msgId = parseUint64Id(event.payload['msgId']);
        final msg = event.payload['message'] as String? ?? '';
        final url = event.payload['url'] as String? ?? '';
        final alert = event.payload['alert'] as bool? ?? false;
        if (url.isNotEmpty) {
          openExternalUrl(url);
        }
        if (alert && msg.isNotEmpty) {
          final prev = botCallbackAlertNotifier.value;
          botCallbackAlertNotifier.value = (
            peerId: peerId,
            msgId: msgId,
            message: msg,
            url: url,
            seq: prev.seq + 1,
          );
        } else if (msg.isNotEmpty) {
          showToast(msg);
        }
        break;
      case 'available_reactions':
        final parsed = AvailableReactionsState.fromJson(event.payload);
        if (parsed.peerId != 0) {
          _availableReactionsByPeer[parsed.peerId] = parsed;
          _notifyMessages();
        }
        break;
      case 'forum_topics':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          if (peerId == _activeForumPeerId || _activeForumPeerId == 0) {
            _activeForumMembersCount =
                (event.payload['membersCount'] as num?)?.toInt() ?? 0;
          }
          final raw = event.payload['topics'] as List<dynamic>? ?? const [];
          _forumTopics[peerId] = raw
              .whereType<Map<String, dynamic>>()
              .map(ForumTopicItem.fromJson)
              .toList(growable: false);
          _notifyDialogs();
        }
        break;
      case 'peer_info':
        final rawPid = event.payload['peerId'];
        final peerId = parseUint64Id(rawPid);
        if (peerId == 0) {
          _peerInfo = null;
        } else {
          final parsed = PeerInfo.fromJson(event.payload);
          final existing = _profileCache[peerId];
          final merged = existing == null
              ? parsed
              : PeerInfo(
                  peerId: parsed.peerId,
                  bareId: parsed.bareId,
                  botApiId: parsed.botApiId,
                  title: parsed.title,
                  username: parsed.username,
                  subtitle: parsed.subtitle,
                  about: parsed.about.isNotEmpty ? parsed.about : existing.about,
                  peerKind: parsed.peerKind,
                  isMuted: parsed.isMuted,
                  isVerified: parsed.isVerified,
                  colorIndex: parsed.colorIndex,
                  initials: parsed.initials,
                  hasAvatar: parsed.hasAvatar,
                  isOnline: parsed.isOnline,
                  isForum: parsed.isForum,
                  hasMainApp: parsed.hasMainApp,
                  botMenuButtonText: parsed.botMenuButtonText,
                  botMenuButtonUrl: parsed.botMenuButtonUrl,
                  emojiStatusDocId: parsed.emojiStatusDocId,
                  emojiStatusUntil: event.payload.containsKey('emojiStatusUntil')
                      ? parsed.emojiStatusUntil
                      : (parsed.emojiStatusDocId == existing.emojiStatusDocId
                          ? existing.emojiStatusUntil
                          : 0),
                  canJoin: parsed.canJoin,
                  isArchived: parsed.isArchived,
                  botCommands: parsed.botCommands.isNotEmpty
                      ? parsed.botCommands
                      : existing.botCommands,
                  isSelf: parsed.isSelf || existing.isSelf,
                  membersCount: parsed.membersCount > 0
                      ? parsed.membersCount
                      : (existing.membersCount > 0
                          ? existing.membersCount
                          : (parsed.membersCount >= 0
                              ? parsed.membersCount
                              : existing.membersCount)),
                  phone:
                      parsed.phone.isNotEmpty ? parsed.phone : existing.phone,
                  isPremium: parsed.isPremium || existing.isPremium,
                  commonChatsCount: parsed.commonChatsCount != 0
                      ? parsed.commonChatsCount
                      : existing.commonChatsCount,
                  commonGroupsCount: parsed.commonGroupsCount >= 0
                      ? parsed.commonGroupsCount
                      : existing.commonGroupsCount,
                  giftsCount: parsed.giftsCount > 0
                      ? parsed.giftsCount
                      : (existing.giftsCount > 0
                          ? existing.giftsCount
                          : (parsed.giftsCount >= 0
                              ? parsed.giftsCount
                              : existing.giftsCount)),
                  sharedMediaCount: parsed.sharedMediaCount >= 0
                      ? parsed.sharedMediaCount
                      : existing.sharedMediaCount,
                  sharedFilesCount: parsed.sharedFilesCount >= 0
                      ? parsed.sharedFilesCount
                      : existing.sharedFilesCount,
                  sharedLinksCount: parsed.sharedLinksCount >= 0
                      ? parsed.sharedLinksCount
                      : existing.sharedLinksCount,
                  sharedMusicCount: parsed.sharedMusicCount >= 0
                      ? parsed.sharedMusicCount
                      : existing.sharedMusicCount,
                  sharedVoiceCount: parsed.sharedVoiceCount >= 0
                      ? parsed.sharedVoiceCount
                      : existing.sharedVoiceCount,
                  sharedGifsCount: parsed.sharedGifsCount >= 0
                      ? parsed.sharedGifsCount
                      : existing.sharedGifsCount,
                  chatHistoryHidden:
                      event.payload.containsKey('chatHistoryHidden')
                          ? parsed.chatHistoryHidden
                          : existing.chatHistoryHidden,
                  noforwards: event.payload.containsKey('noforwards')
                      ? parsed.noforwards
                      : existing.noforwards,
                  birthday: parsed.birthday.isNotEmpty
                      ? parsed.birthday
                      : existing.birthday,
                  slowmodeSeconds: event.payload.containsKey('slowmodeSeconds')
                      ? parsed.slowmodeSeconds
                      : existing.slowmodeSeconds,
                  slowmodeSecondsLeft:
                      event.payload.containsKey('slowmodeSecondsLeft')
                          ? parsed.slowmodeSecondsLeft
                          : existing.slowmodeSecondsLeft,
                  muteUntil: event.payload.containsKey('muteUntil')
                      ? parsed.muteUntil
                      : existing.muteUntil,
                  silentPosts: event.payload.containsKey('silentPosts')
                      ? parsed.silentPosts
                      : existing.silentPosts,
                  soundId: event.payload.containsKey('soundId')
                      ? parsed.soundId
                      : existing.soundId,
                  personalChannelId:
                      event.payload.containsKey('personalChannelId')
                          ? parsed.personalChannelId
                          : existing.personalChannelId,
                  personalChannelTitle:
                      event.payload.containsKey('personalChannelTitle')
                          ? parsed.personalChannelTitle
                          : existing.personalChannelTitle,
                  personalChannelSubscribers:
                      event.payload.containsKey('personalChannelSubscribers')
                          ? parsed.personalChannelSubscribers
                          : existing.personalChannelSubscribers,
                  personalChannelPreview:
                      event.payload.containsKey('personalChannelPreview')
                          ? parsed.personalChannelPreview
                          : existing.personalChannelPreview,
                  personalChannelDate:
                      event.payload.containsKey('personalChannelDate')
                          ? parsed.personalChannelDate
                          : existing.personalChannelDate,
                  personalChannelPhotoId:
                      event.payload.containsKey('personalChannelPhotoId')
                          ? parsed.personalChannelPhotoId
                          : existing.personalChannelPhotoId,
                  personalChannelPostMsgId:
                      event.payload.containsKey('personalChannelPostMsgId')
                          ? parsed.personalChannelPostMsgId
                          : existing.personalChannelPostMsgId,
                  isContact: event.payload.containsKey('isContact')
                      ? parsed.isContact
                      : existing.isContact,
                  canEditInfo: event.payload.containsKey('canEditInfo')
                      ? parsed.canEditInfo
                      : existing.canEditInfo,
                  birthdayDay: event.payload.containsKey('birthdayDay')
                      ? parsed.birthdayDay
                      : existing.birthdayDay,
                  birthdayMonth: event.payload.containsKey('birthdayMonth')
                      ? parsed.birthdayMonth
                      : existing.birthdayMonth,
                  birthdayYear: event.payload.containsKey('birthdayYear')
                      ? parsed.birthdayYear
                      : existing.birthdayYear,
                  accentColorIndex:
                      event.payload.containsKey('accentColorIndex')
                          ? parsed.accentColorIndex
                          : existing.accentColorIndex,
                  profileColorIndex:
                      event.payload.containsKey('profileColorIndex')
                          ? parsed.profileColorIndex
                          : existing.profileColorIndex,
                  backgroundEmojiId:
                      event.payload.containsKey('backgroundEmojiId')
                          ? parsed.backgroundEmojiId
                          : existing.backgroundEmojiId,
                  profileBackgroundEmojiId:
                      event.payload.containsKey('profileBackgroundEmojiId')
                          ? parsed.profileBackgroundEmojiId
                          : existing.profileBackgroundEmojiId,
                  wornCollectibleId:
                      event.payload.containsKey('wornCollectibleId')
                          ? parsed.wornCollectibleId
                          : existing.wornCollectibleId,
                  wornCollectibleSlug:
                      event.payload.containsKey('wornCollectibleSlug')
                          ? parsed.wornCollectibleSlug
                          : existing.wornCollectibleSlug,
                  wornCollectibleTitle:
                      event.payload.containsKey('wornCollectibleTitle')
                          ? parsed.wornCollectibleTitle
                          : existing.wornCollectibleTitle,
                  wornCollectibleDocId:
                      event.payload.containsKey('wornCollectibleDocId')
                          ? parsed.wornCollectibleDocId
                          : existing.wornCollectibleDocId,
                  wornCollectiblePatternDocId:
                      event.payload.containsKey('wornCollectiblePatternDocId')
                          ? parsed.wornCollectiblePatternDocId
                          : existing.wornCollectiblePatternDocId,
                  wornCollectibleCenterColor:
                      event.payload.containsKey('wornCollectibleCenterColor')
                          ? parsed.wornCollectibleCenterColor
                          : existing.wornCollectibleCenterColor,
                  wornCollectibleEdgeColor:
                      event.payload.containsKey('wornCollectibleEdgeColor')
                          ? parsed.wornCollectibleEdgeColor
                          : existing.wornCollectibleEdgeColor,
                  wornCollectiblePatternColor:
                      event.payload.containsKey('wornCollectiblePatternColor')
                          ? parsed.wornCollectiblePatternColor
                          : existing.wornCollectiblePatternColor,
                  wornCollectibleTextColor:
                      event.payload.containsKey('wornCollectibleTextColor')
                          ? parsed.wornCollectibleTextColor
                          : existing.wornCollectibleTextColor,
                  wornCollectibleFromStatus:
                      event.payload.containsKey('wornCollectibleFromStatus')
                          ? parsed.wornCollectibleFromStatus
                          : existing.wornCollectibleFromStatus,
                  isScam: event.payload.containsKey('isScam')
                      ? parsed.isScam
                      : existing.isScam,
                  isFake: event.payload.containsKey('isFake')
                      ? parsed.isFake
                      : existing.isFake,
                  starsRatingLevel: event.payload.containsKey('starsRatingLevel')
                      ? parsed.starsRatingLevel
                      : existing.starsRatingLevel,
                  starsRatingStars: event.payload.containsKey('starsRatingStars')
                      ? parsed.starsRatingStars
                      : existing.starsRatingStars,
                  starsRatingThisLevelStars:
                      event.payload.containsKey('starsRatingThisLevelStars')
                          ? parsed.starsRatingThisLevelStars
                          : existing.starsRatingThisLevelStars,
                  starsRatingNextStars:
                      event.payload.containsKey('starsRatingNextStars')
                          ? parsed.starsRatingNextStars
                          : existing.starsRatingNextStars,
                  starsRatingPendingLevel:
                      event.payload.containsKey('starsRatingPendingLevel')
                          ? parsed.starsRatingPendingLevel
                          : existing.starsRatingPendingLevel,
                  starsRatingPendingStars:
                      event.payload.containsKey('starsRatingPendingStars')
                          ? parsed.starsRatingPendingStars
                          : existing.starsRatingPendingStars,
                  starsRatingPendingNextStars:
                      event.payload.containsKey('starsRatingPendingNextStars')
                          ? parsed.starsRatingPendingNextStars
                          : existing.starsRatingPendingNextStars,
                  starsRatingPendingDate:
                      event.payload.containsKey('starsRatingPendingDate')
                          ? parsed.starsRatingPendingDate
                          : existing.starsRatingPendingDate,
                  businessWorkHoursSummary:
                      event.payload.containsKey('businessWorkHoursSummary')
                          ? parsed.businessWorkHoursSummary
                          : existing.businessWorkHoursSummary,
                  businessIsOpen: event.payload.containsKey('businessIsOpen')
                      ? parsed.businessIsOpen
                      : existing.businessIsOpen,
                  businessHoursWeek:
                      event.payload.containsKey('businessHoursWeek')
                          ? parsed.businessHoursWeek
                          : existing.businessHoursWeek,
                  businessLocationAddress:
                      event.payload.containsKey('businessLocationAddress')
                          ? parsed.businessLocationAddress
                          : existing.businessLocationAddress,
                  businessLocationLat:
                      event.payload.containsKey('businessLocationLat')
                          ? parsed.businessLocationLat
                          : existing.businessLocationLat,
                  businessLocationLon:
                      event.payload.containsKey('businessLocationLon')
                          ? parsed.businessLocationLon
                          : existing.businessLocationLon,
                  dcId: event.payload.containsKey('dcId')
                      ? parsed.dcId
                      : existing.dcId,
                  dcLocation: event.payload.containsKey('dcLocation')
                      ? parsed.dcLocation
                      : existing.dcLocation,
                  savedMusic: event.payload.containsKey('savedMusic')
                      ? parsed.savedMusic
                      : existing.savedMusic,
                );
          _profileCache[peerId] = merged;
          _peerOnline[peerId] = parsed.isOnline;
          _onlineNotifiers[peerId]?.value = (
            isOnline: parsed.isOnline,
            onlineText: _peerOnlineText[peerId] ?? parsed.subtitle,
          );
          if (merged.botCommands.isNotEmpty) {
            _botCommandsByPeer[peerId] = merged.botCommands;
          }
          if (peerId == _activePeerId) {
            _peerInfo = merged;
          }
          if (_session.selfId != 0 && peerId == _session.selfId) {
            _selfProfile = merged;
            _syncSelfEmojiStatusFromPeer(merged, event.payload);
          }
        }
        messagesTick.value++;
        _notifyPeerInfo();
        break;
      case 'dialog_meta':
        final peerId = parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          final rawCmds =
              event.payload['botCommands'] as List<dynamic>? ?? const [];
          final cmds = rawCmds
              .whereType<Map<String, dynamic>>()
              .map(BotCommandItem.fromJson)
              .where((c) => c.command.isNotEmpty)
              .toList(growable: false);
          _botCommandsByPeer[peerId] = cmds;
          _notifyComposer();
        }
        break;
      case 'profile_info':
        final profileTopicRootId = parseUint64Id(event.payload['topicRootId']);
        if (profileTopicRootId != 0) {
          break;
        }
        final profileInfo = PeerInfo.fromJson(event.payload);
        if (profileInfo.peerId != 0) {
          _profileCache[profileInfo.peerId] = profileInfo;
          _peerOnline[profileInfo.peerId] = profileInfo.isOnline;
          _onlineNotifiers[profileInfo.peerId]?.value = (
            isOnline: profileInfo.isOnline,
            onlineText: _peerOnlineText[profileInfo.peerId] ?? profileInfo.subtitle,
          );
          if (profileInfo.peerId == _activePeerId) {
            _peerInfo = profileInfo;
          }
          if (_session.selfId != 0 && profileInfo.peerId == _session.selfId) {
            _selfProfile = profileInfo;
            _syncSelfEmojiStatusFromPeer(profileInfo, event.payload);
          }
          _notifyPeerInfo();
        }
        break;
      case 'topic_info':
        _topicInfo = PeerInfo.fromJson(event.payload);
        _notifyPeerInfo();
        break;
      case 'deeplink_action':
      case 'chat_invite_info':
      case 'deeplink_unique_gift':
        final prev = deeplinkEventNotifier.value;
        deeplinkEventNotifier.value = (
          seq: prev.seq + 1,
          kind: event.kind,
          payload: event.payload,
        );
        break;
      case 'avatar_cleared':
        final clearedPeerId = parseUint64Id(event.payload['peerId']);
        if (clearedPeerId != 0) {
          _avatarBytes.remove(clearedPeerId);
          _requestedAvatarAt.remove(clearedPeerId);
          _avatarNotifiers[clearedPeerId]?.value++;
        }
        break;
      case 'peer_photos':
        final peerId = parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          final raw = event.payload['photos'] as List<dynamic>? ?? const [];
          _peerPhotos[peerId] = raw
              .whereType<Map<String, dynamic>>()
              .map(PeerPhotoItem.fromJson)
              .where((p) => p.photoId != 0)
              .toList(growable: false);
          peerPhotosTick.value++;
          notifyListeners();
        }
        break;
      case 'collectible_info':
        final info = CollectibleFragmentInfo.fromJson(event.payload);
        if (info.entity.isNotEmpty) {
          _collectibleInfoCache[info.entity] = info;
          collectibleInfoTick.value++;
        }
        break;
      case 'unique_gift_value_info':
        final info = UniqueGiftValueInfo.fromJson(event.payload);
        if (info.slug.isNotEmpty) {
          _uniqueGiftValueCache[info.slug] = info;
          uniqueGiftValueTick.value++;
        }
        break;
      case 'common_groups':
        final rawPid = event.payload['peerId'];
        final peerId = parseUint64Id(rawPid);
        if (peerId != 0) {
          final raw = event.payload['groups'] as List<dynamic>? ??
              event.payload['items'] as List<dynamic>? ??
              const [];
          _commonGroupsCache[peerId] = raw
              .whereType<Map<String, dynamic>>()
              .map(CommonGroupItem.fromJson)
              .toList(growable: false);
          _notifyPeerInfo();
        }
        break;
      case 'qr_encoded':
        final qr = EncodedQrData.fromJson(event.payload);
        if (qr.text.isNotEmpty) {
          _qrCache[qr.text] = qr;
          _notifyPeerInfo();
        }
        break;
      case 'peer_status':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          final isOnline = event.payload['isOnline'] as bool? ?? false;
          final onlineText = event.payload['onlineText'] as String? ?? '';
          if (_peerOnline[peerId] != isOnline ||
              _peerOnlineText[peerId] != onlineText) {
            _peerOnline[peerId] = isOnline;
            _peerOnlineText[peerId] = onlineText;
            _onlineNotifiers[peerId]?.value = (
              isOnline: isOnline,
              onlineText: onlineText,
            );
          }
        }
        break;
      case 'typing_update':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          final typingText = event.payload['typingText'] as String? ?? '';
          if (_peerTyping[peerId] != typingText) {
            _peerTyping[peerId] = typingText;
            _typingNotifiers[peerId]?.value = typingText;
          }
        }
        break;
      case 'voice_playback':
        _voicePlayback = VoicePlaybackState.fromJson(event.payload);
        voicePlaybackNotifier.value = _voicePlayback;
        break;
      case 'file_picked':
      case 'files_dropped':
        // Non-composer modal pickers (e.g. profile photo) reserve requestId >= 900000.
        if (event.kind == 'file_picked') {
          final reqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
          if (reqId >= 900000) {
            break;
          }
        }
        final rawPaths = event.payload['paths'] as List<dynamic>? ?? const [];
        final paths = rawPaths.whereType<String>().toList(growable: false);
        if (paths.isNotEmpty) {
          addPendingAttachments(paths);
        }
        break;
      case 'drag_hover':
        final active = event.payload['active'] as bool? ?? false;
        if (_dragHoverActive != active) {
          _dragHoverActive = active;
          _notifyShell();
        }
        break;
      case 'clipboard_image':
        final path = event.payload['path'] as String? ?? '';
        if (path.isNotEmpty) {
          addPendingAttachments(<String>[path]);
        } else {
          showToast('No image found in clipboard');
        }
        break;
      case 'media_saved':
        final savedPath = event.payload['path'] as String? ?? '';
        if (savedPath.isNotEmpty) {
          showToast('Saved to Downloads');
        }
        break;
      case 'global_search_results':
        final raw = event.payload['results'] as List<dynamic>? ?? const [];
        _globalSearchResults = raw
            .map((e) => GlobalSearchPeer.fromJson(e as Map<String, dynamic>))
            .toList(growable: false);
        _notifyDialogs();
        break;
      case 'chat_search_results':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        if (peerId == _activePeerId) {
          final raw = event.payload['messages'] as List<dynamic>? ?? const [];
          _chatSearchResults = raw
              .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
              .toList(growable: false);
          _notifyMessages();
        }
        break;
      case 'shared_media':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        final topicId = parseUint64Id(event.payload['topicRootId']);
        final kind = event.payload['kind'] as String? ?? 'photos';
        if (peerId != 0) {
          final raw = event.payload['messages'] as List<dynamic>? ?? const [];
          final parsed = raw
              .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
              .toList(growable: false);
          if (topicId > 0) {
            final tKey = '$peerId:$topicId:$kind';
            final fullCnt =
                (event.payload['fullCount'] as num?)?.toInt() ?? parsed.length;
            _topicSharedMedia[tKey] = parsed;
            _topicSharedMediaCounts[tKey] = fullCnt;
            _notifyPeerInfo();
            break;
          }
          final key = '$peerId:$kind';
          final existing = _sharedMedia[key];
          if (parsed.isEmpty && existing != null && existing.isNotEmpty) {
            break;
          }
          _sharedMedia[key] = parsed;
          _notifyPeerInfo();
        }
        break;
      case 'edit_history':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        final msgId =
            parseUint64Id(event.payload['msgId']);
        if (peerId != 0 && msgId > 0) {
          final raw = event.payload['entries'] as List<dynamic>? ?? const [];
          _editHistory['$peerId:$msgId'] = raw
              .map((e) => EditHistoryEntry.fromJson(e as Map<String, dynamic>))
              .toList(growable: false);
          _notifyMessages();
        }
        break;
      case 'ayu_stats':
        _ayuStats = AyuStats.fromJson(event.payload);
        notifyListeners();
        break;
      case 'sticker_sets':
        final parsedSets = StickerSetsState.fromJson(event.payload);
        _stickerSets = parsedSets.sets;
        if (event.payload.containsKey('favedStickers')) {
          _favedStickers = parsedSets.favedStickers;
        }
        if (event.payload.containsKey('recentStickers')) {
          _recentStickers = parsedSets.recentStickers;
        }
        _notifyComposer();
        break;
      case 'saved_gifs':
        final rawGifs = event.payload['gifs'] as List<dynamic>? ?? const [];
        _savedGifs = rawGifs
            .whereType<Map<String, dynamic>>()
            .map(SavedGifItem.fromJson)
            .toList(growable: false);
        _notifyComposer();
        break;
      case 'custom_emoji_sets':
        final rawSets = event.payload['sets'] as List<dynamic>? ?? const [];
        _customEmojiSets = rawSets
            .whereType<Map<String, dynamic>>()
            .map(CustomEmojiSetItem.fromJson)
            .toList(growable: false);
        _notifyComposer();
        break;
      case 'emoji_statuses':
        _emojiStatuses = EmojiStatusesData.fromJson(event.payload);
        _emojiStatusesLoading = false;
        _selfEmojiStatusUntil = _emojiStatuses.selfStatusUntil;
        _confirmedSelfEmojiStatusUntil = _emojiStatuses.selfStatusUntil;
        _notifyPeerInfo();
        break;
      case 'emoji_status_search_results':
        final q = (event.payload['query'] as String? ?? '').trim();
        final emo = (event.payload['emoticon'] as String? ?? '').trim();
        final rawEmos = event.payload['emoticons'];
        final emos = rawEmos is List
            ? rawEmos
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList(growable: false)
            : const <String>[];
        final hasActiveFilter = _emojiStatusSearchQuery.isNotEmpty ||
            _emojiStatusSearchEmoticon.isNotEmpty ||
            _emojiStatusSearchEmoticons.isNotEmpty;
        final emoMatches = emo == _emojiStatusSearchEmoticon ||
            (_emojiStatusSearchEmoticon.isEmpty &&
                _emojiStatusSearchEmoticons.isNotEmpty &&
                (emo == _emojiStatusSearchEmoticons.join(',') ||
                    emo == _emojiStatusSearchEmoticons.first));
        final matchesActive = q == _emojiStatusSearchQuery &&
            emoMatches &&
            (emos.isEmpty
                ? (_emojiStatusSearchEmoticons.isEmpty ||
                    !event.payload.containsKey('emoticons'))
                : listEquals(emos, _emojiStatusSearchEmoticons));
        if (!hasActiveFilter) {
          _emojiStatusSearchLoading = false;
          _emojiStatusSearchResults = const <EmojiStatusEntryItem>[];
          notifyListeners();
        } else if (matchesActive) {
          _emojiStatusSearchLoading = false;
          final raw = (event.payload['results'] ??
                  event.payload['items'] ??
                  event.payload['statuses']) as List<dynamic>? ??
              const [];
          _emojiStatusSearchResults = raw
              .whereType<Map<String, dynamic>>()
              .map(EmojiStatusEntryItem.fromJson)
              .toList(growable: false);
          notifyListeners();
        }
        break;
      case 'emoji_status_result':
        final err = (event.payload['error'] as String? ?? '').trim();
        final ok = (event.payload['ok'] as bool?) ?? err.isEmpty;
        if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        final resultPeerId = parseUint64Id(event.payload['peerId']);
        final isSelf = resultPeerId == 0 ||
            (_session.selfId != 0 && resultPeerId == _session.selfId);
        if (isSelf) {
          if (ok) {
            if (event.payload.containsKey('until')) {
              _selfEmojiStatusUntil = _parseInt(event.payload['until']);
            }
            _confirmedSelfEmojiStatusUntil = _selfEmojiStatusUntil;
            if (event.payload.containsKey('collectibleId')) {
              _selfEmojiStatusCollectibleId =
                  parseUint64Id(event.payload['collectibleId']);
            }
          } else {
            _selfEmojiStatusUntil = _confirmedSelfEmojiStatusUntil;
          }
        }
        emojiStatusActionNotifier.value = Map<String, dynamic>.unmodifiable(
          <String, dynamic>{
            ...event.payload,
            'ok': ok,
            'seq': ++_emojiStatusActionSeq,
          },
        );
        notifyListeners();
        break;
      case 'gif_trending_emojis':
        final raw = event.payload['emojis'] as List<dynamic>? ?? const [];
        final parsed = raw
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList(growable: false);
        if (parsed.isNotEmpty) {
          _gifTrendingEmojis = parsed;
          _notifyComposer();
        }
        break;
      case 'gif_search_results':
        final q = event.payload['query'] as String? ?? '';
        if (q == _gifSearchQuery || q.isEmpty) {
          _gifSearchLoading = false;
          final wasAppending = _gifSearchAppending;
          _gifSearchAppending = false;
          final qid = event.payload['queryId'] as String? ?? '';
          final nextOff = event.payload['nextOffset'] as String? ?? '';
          final raw = event.payload['results'] as List<dynamic>? ?? const [];
          final parsed = raw
              .whereType<Map<String, dynamic>>()
              .map(InlineGifResultItem.fromJson)
              .where((g) => g.docId != 0)
              .toList(growable: false);
          if (wasAppending &&
              parsed.isNotEmpty &&
              _gifSearchResults.isNotEmpty) {
            final seen = _gifSearchResults.map((e) => e.id).toSet();
            _gifSearchResults = <InlineGifResultItem>[
              ..._gifSearchResults,
              ...parsed.where((e) => !seen.contains(e.id)),
            ];
          } else {
            _gifSearchResults = parsed;
          }
          _gifSearchQueryId = qid;
          _gifSearchNextOffset = nextOff;
          _notifyComposer();
        }
        break;
      case 'voice_record_level':
        final st = VoiceRecordState.fromJson(event.payload);
        _voiceRecord = st;
        voiceRecordNotifier.value = st;
        if (st.error.isNotEmpty) {
          showToast(st.error);
        }
        break;
      case 'folders_detail':
        final raw = event.payload['folders'] as List<dynamic>? ?? const [];
        _foldersDetail = raw
            .whereType<Map<String, dynamic>>()
            .map(ChatFolderDetail.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'profile_updated':
        if (event.payload['ok'] as bool? ?? false) {
          showToast('Profile updated');
        } else {
          final err = event.payload['error'] as String? ?? 'Update failed';
          showToast(err);
        }
        break;
      case 'contacts_list':
        final raw = event.payload['contacts'] as List<dynamic>? ?? const [];
        _contacts = raw
            .whereType<Map<String, dynamic>>()
            .map(ContactPeerItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'chat_created':
        if (!(event.payload['ok'] as bool? ?? false)) {
          final err = event.payload['error'] as String? ?? 'Failed to create';
          showToast(err);
        } else {
          final peerId = parseUint64Id(event.payload['peerId']);
          if (peerId != 0) {
            openChat(peerId);
          }
          showToast('Chat created');
        }
        break;
      case 'sessions_list':
        final raw = event.payload['sessions'] as List<dynamic>? ?? const [];
        _sessions = raw
            .whereType<Map<String, dynamic>>()
            .map(SessionEntryItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'blocked_list':
        final raw = event.payload['peers'] as List<dynamic>? ?? const [];
        _blockedPeers = raw
            .whereType<Map<String, dynamic>>()
            .map(BlockedPeerItem.fromJson)
            .toList(growable: false);
        _blockedTotal =
            (event.payload['total'] as num?)?.toInt() ?? _blockedPeers.length;
        notifyListeners();
        break;
      case 'privacy_ttl':
        _privacyTtl = PrivacyTtlState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'proxies_state':
        _proxies = ProxiesState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'message_translated':
        final peerId =
            parseUint64Id(event.payload['peerId']);
        final msgId =
            parseUint64Id(event.payload['msgId']);
        final err = event.payload['error'] as String? ?? '';
        if (err.isNotEmpty) {
          showToast('Translation failed: $err');
        } else if (peerId != 0 && msgId > 0) {
          final txt = event.payload['text'] as String? ?? '';
          if (txt.isNotEmpty) {
            _translatedMessages['$peerId:$msgId'] = txt;
            _notifyMessages();
          }
        }
        break;
      case 'accounts_list':
        final raw = event.payload['accounts'] as List<dynamic>? ?? const [];
        _accounts = raw
            .whereType<Map<String, dynamic>>()
            .map(AccountEntryItem.fromJson)
            .toList(growable: false);
        _notifyShell();
        break;
      case 'call_state':
        _callState = CallStateInfo.fromJson(event.payload);
        if (!_callState.active ||
            _callState.state == 'ended' ||
            _callState.state == 'discarded') {
          _clearStreamFrame('call:in');
          _clearStreamFrame('call:out');
        }
        _notifyShell();
        break;
      case 'storage_stats':
        _storageStats = StorageStatsInfo.fromJson(event.payload);
        _detailedStorageStats = StorageStatsData.fromJson(event.payload);
        notifyListeners();
        break;
      case 'languages_list':
        _currentLanguageId = event.payload['currentId'] as String? ?? 'en';
        final raw = event.payload['languages'] as List<dynamic>? ?? const [];
        _languages = raw
            .whereType<Map<String, dynamic>>()
            .map(LanguageItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'notifications_state':
        _notificationsState = NotificationsState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'experimental_options':
        _experimentalChanged = event.payload['changed'] as bool? ?? false;
        final raw = event.payload['options'] as List<dynamic>? ?? const [];
        _experimentalOptions = raw
            .whereType<Map<String, dynamic>>()
            .map(ExperimentalOptionItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'profile_photo_updated':
        if (event.payload['ok'] as bool? ?? false) {
          final selfId = _session.selfId;
          if (selfId != 0) {
            _avatarBytes.remove(selfId);
            _requestedAvatarAt.remove(selfId);
          }
          showToast('Profile photo updated');
          notifyListeners();
        } else {
          final err =
              event.payload['error'] as String? ?? 'Photo update failed';
          showToast(err);
        }
        break;
      case 'privacy_rules':
        final raw = event.payload['rules'] as Map<String, dynamic>? ?? const {};
        final parsed = <String, PrivacyRuleState>{};
        raw.forEach((k, v) {
          if (v is Map<String, dynamic>) {
            parsed[k] = PrivacyRuleState.fromJson(v);
          }
        });
        _privacyRules = Map<String, PrivacyRuleState>.unmodifiable(parsed);
        notifyListeners();
        break;
      case 'cloud_password_state':
        _cloudPassword = CloudPasswordInfo.fromJson(event.payload);
        notifyListeners();
        break;
      case 'cloud_password_result':
        _cloudPasswordResultSeq++;
        _lastCloudPasswordResult = CloudPasswordResult.fromJson(
          event.payload,
          _cloudPasswordResultSeq,
        );
        if (_lastCloudPasswordResult!.ok) {
          bridge.loadCloudPassword();
        } else if (_lastCloudPasswordResult!.error.isNotEmpty) {
          showToast(_lastCloudPasswordResult!.error);
        }
        notifyListeners();
        break;
      case 'passcode_state':
        _passcodeState = LocalPasscodeState.fromJson(event.payload);
        _notifyShell();
        break;
      case 'passcode_result':
        _passcodeResultSeq++;
        _lastPasscodeResult = PasscodeResult.fromJson(
          event.payload,
          _passcodeResultSeq,
        );
        if (!_lastPasscodeResult!.ok &&
            _lastPasscodeResult!.error.isNotEmpty) {
          showToast(_lastPasscodeResult!.error);
        }
        _notifyShell();
        break;
      case 'auth_state':
        _nativeAuth = NativeAuthState.fromJson(event.payload);
        if (_nativeAuth.step == 'authorized') {
          _addingAccount = false;
        }
        _notifyShell();
        break;
      case 'sticker_manager':
        _stickerManager = StickerManagerState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'sticker_set_result':
        if (!(event.payload['ok'] as bool? ?? false)) {
          final err =
              event.payload['error'] as String? ?? 'Sticker pack action failed';
          showToast(err);
        }
        break;
      case 'contact_added':
        _addContactSeq++;
        _lastAddContactOk = event.payload['ok'] as bool? ?? false;
        _lastAddContactError = event.payload['error'] as String?;
        if (_lastAddContactOk) {
          showToast('Contact added');
        } else if ((_lastAddContactError ?? '').isNotEmpty) {
          showToast(_lastAddContactError!);
        }
        notifyListeners();
        break;
      case 'chat_admin_state':
        _chatAdmin = ChatAdminState.fromJson(event.payload);
        _notifyPeerInfo();
        break;
      case 'chat_participants':
        final pid =
            parseUint64Id(event.payload['peerId']);
        final filter = event.payload['filter'] as String? ?? 'recent';
        final raw = event.payload['participants'] as List<dynamic>? ?? const [];
        _chatParticipants['$pid:$filter'] = raw
            .whereType<Map<String, dynamic>>()
            .map(ChatParticipantItem.fromJson)
            .toList(growable: false);
        _notifyPeerInfo();
        break;
      case 'scheduled_messages':
        final pid =
            parseUint64Id(event.payload['peerId']);
        final raw = event.payload['messages'] as List<dynamic>? ?? const [];
        _scheduledMessages[pid] = raw
            .whereType<Map<String, dynamic>>()
            .map(ScheduledMessageItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'stories_sources':
        final raw = event.payload['sources'] as List<dynamic>? ?? const [];
        _storySources = raw
            .whereType<Map<String, dynamic>>()
            .map(StorySourceItem.fromJson)
            .toList(growable: false);
        _notifyDialogs();
        break;
      case 'peer_stories':
        final pid =
            parseUint64Id(event.payload['peerId']);
        final raw = event.payload['stories'] as List<dynamic>? ?? const [];
        _peerStories[pid] = raw
            .whereType<Map<String, dynamic>>()
            .map(StoryItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'group_call_state':
        _groupCallState = GroupCallStateInfo.fromJson(event.payload);
        if (!_groupCallState.active || _groupCallState.state == 'ended') {
          _clearStreamFramesByPrefix('gcall:');
        }
        _notifyShell();
        break;
      case 'media_devices_state':
        _mediaDevices = MediaDevicesState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'wave4_action_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        break;
      case 'premium_stars_state':
        _premiumStars = PremiumStarsState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'star_gifts':
        final pid = parseUint64Id(event.payload['peerId']);
        final raw = event.payload['gifts'] as List<dynamic>? ?? const [];
        final parsedGifts = raw
            .whereType<Map<String, dynamic>>()
            .map(StarGiftItem.fromJson)
            .toList(growable: false);
        final wasAppendPending = _starGiftsAppendPending.remove(pid);
        _starGiftsLoadingMore.remove(pid);
        final append = event.payload['append'] as bool? ?? wasAppendPending;
        final nextOffset = event.payload['nextOffset'] as String? ?? '';
        final err = event.payload['error'] as String? ?? '';
        final count = (event.payload['count'] as num?)?.toInt() ?? 0;
        if (append) {
          if (err.isEmpty || parsedGifts.isNotEmpty) {
            final existing = _starGifts[pid] ?? const <StarGiftItem>[];
            final seen = <String>{
              for (final g in existing) _starGiftDedupKey(g),
            };
            final merged = <StarGiftItem>[...existing];
            for (final g in parsedGifts) {
              if (seen.add(_starGiftDedupKey(g))) {
                merged.add(g);
              }
            }
            _starGifts[pid] = List<StarGiftItem>.unmodifiable(merged);
          }
          if (err.isEmpty) {
            _starGiftsNextOffset[pid] = nextOffset;
          }
        } else {
          _starGifts[pid] = parsedGifts;
          _starGiftsNextOffset[pid] = nextOffset;
        }
        if (count > 0 || !append) {
          _starGiftsTotalCount[pid] = count;
        }
        _notifyPeerInfo();
        break;
      case 'boosts_state':
        final bs = BoostsState.fromJson(event.payload);
        if (bs.peerId != 0) {
          _boostsByPeer[bs.peerId] = bs;
          _notifyPeerInfo();
        }
        break;
      case 'global_search_tabbed_results':
        final tab = event.payload['tab'] as String? ?? 'all';
        final query = event.payload['query'] as String? ?? '';
        final append = event.payload['append'] as bool? ?? false;
        if (tab != _globalSearchTab || query.trim() != _globalSearchQuery.trim()) {
          return;
        }
        final raw = event.payload['items'] as List<dynamic>? ?? const [];
        final parsed = raw
            .whereType<Map<String, dynamic>>()
            .map(GlobalSearchMessageItem.fromJson)
            .toList(growable: false);
        _globalSearchLoading = false;
        _globalSearchHasMore = event.payload['hasMore'] as bool? ?? false;
        _globalSearchNextRate =
            (event.payload['nextRate'] as num?)?.toInt() ?? 0;
        _globalSearchNextPeerId =
            parseUint64Id(event.payload['nextOffsetPeerId']);
        _globalSearchNextMsgId =
            parseUint64Id(event.payload['nextOffsetId']);
        _globalSearchError = event.payload['error'] as String? ?? '';
        if (append) {
          _globalSearchTabbedItems = <GlobalSearchMessageItem>[
            ..._globalSearchTabbedItems,
            ...parsed,
          ];
        } else {
          _globalSearchTabbedItems = parsed;
        }
        _notifyDialogs();
        break;
      case 'chat_export_progress':
        _exportProgress = ChatExportProgress.fromJson(event.payload);
        notifyListeners();
        break;
      case 'wave5_action_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        final action = event.payload['action'] as String? ?? '';
        final count = (event.payload['count'] as num?)?.toInt() ?? 0;
        if (ok && action == 'apply_boost') {
          showToast('Boost applied');
        } else if (ok && action == 'mark_all_read_server') {
          showToast(
            count > 0
                ? 'Marked $count ${count == 1 ? 'chat' : 'chats'} read on server'
                : 'All chats are already read',
          );
        } else if (ok && action == 'delete_own_messages') {
          showToast(
            count > 0
                ? 'Deleted $count own ${count == 1 ? 'message' : 'messages'}'
                : 'Requested deletion of your messages',
          );
        } else if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        break;
      case 'downloads_state':
        final raw = event.payload['items'] as List<dynamic>? ?? const [];
        _downloads = raw
            .whereType<Map<String, dynamic>>()
            .map(DownloadEntryItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'mic_test_level':
        micTestLevel.value =
            ((event.payload['level'] as num?)?.toDouble() ?? 0.0)
                .clamp(0.0, 1.0);
        break;
      case 'star_gift_catalog':
        final raw = event.payload['gifts'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final catalogDefaults = <String, dynamic>{
          for (final k in const <String>[
            'resaleStarsMin',
            'resaleStarsMax',
            'resaleNanoTonMin',
            'resaleNanoTonMax',
            'resaleStarsThousandths',
            'resaleNanoTonThousandths',
          ])
            if (event.payload.containsKey(k)) k: event.payload[k],
        };
        _starGiftCatalog = raw
            .whereType<Map<String, dynamic>>()
            .map(
              (item) => StarGiftCatalogItem.fromJson(
                catalogDefaults.isEmpty
                    ? item
                    : <String, dynamic>{...catalogDefaults, ...item},
              ),
            )
            .toList(growable: false);
        notifyListeners();
        break;
      case 'star_gift_sent':
      case 'star_gift_send_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final peerId = parseUint64Id(event.payload['peerId']);
        final giftId = parseUint64Id(event.payload['giftId']);
        final err = event.payload['error'] as String? ?? '';
        final res = (
          ok: ok,
          peerId: peerId,
          giftId: giftId,
          error: err,
          seq: (_lastGiftSendResult?.seq ?? 0) + 1,
        );
        _lastGiftSendResult = res;
        starGiftSendResultNotifier.value = res;
        if (ok) {
          showToast('Gift sent');
          if (peerId != 0) {
            bridge.loadStarGifts(peerId);
          }
          bridge.loadPremiumStars();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        notifyListeners();
        break;
      case 'star_gift_managed':
      case 'star_gift_manage_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final peerId = parseUint64Id(event.payload['peerId']);
        final err = event.payload['error'] as String? ?? '';
        if (ok) {
          if (peerId != 0) {
            bridge.loadStarGifts(peerId);
          }
          bridge.loadPremiumStars();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        notifyListeners();
        break;
      case 'wallet_state':
        _walletState = WalletState.fromJson(event.payload);
        if (_walletState.tonUsdRate > 0) {
          CurrencyConverterService.instance.tonUsd = _walletState.tonUsdRate;
        }
        notifyListeners();
        break;
      case 'wallet_fee_estimate':
        final ok = event.payload['ok'] as bool? ??
            (event.payload['error'] as String? ?? '').isEmpty;
        final feeNano = parseUint64Id(event.payload['feeNano']);
        final err = event.payload['error'] as String? ?? '';
        _walletFeeEstimate = (
          ok: ok,
          feeNano: feeNano,
          error: err,
          seq: (_walletFeeEstimate?.seq ?? 0) + 1,
        );
        notifyListeners();
        break;
      case 'wallet_send_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final hash = event.payload['hash'] as String? ?? '';
        final err = event.payload['error'] as String? ?? '';
        _walletSendResult = (
          ok: ok,
          hash: hash,
          error: err,
          seq: (_walletSendResult?.seq ?? 0) + 1,
        );
        if (ok) {
          showToast('TON sent');
          bridge.loadWalletState();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        notifyListeners();
        break;
      case 'wallet_wordlist':
        final rawWords = event.payload['words'] as List<dynamic>? ??
            event.payload['suggestions'] as List<dynamic>? ??
            event.payload['list'] as List<dynamic>? ??
            const [];
        _walletWordSuggestions = rawWords
            .map((e) => e.toString())
            .where((s) => s.isNotEmpty)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'wallet_phrase':
        final rawPhrase = event.payload['words'] as List<dynamic>? ??
            event.payload['phrase'] as List<dynamic>? ??
            const [];
        if (rawPhrase.isNotEmpty) {
          _walletRevealedPhrase = rawPhrase
              .map((e) => e.toString())
              .where((s) => s.isNotEmpty)
              .toList(growable: false);
        } else {
          final phraseStr = event.payload['phrase'] as String? ?? '';
          _walletRevealedPhrase = phraseStr.trim().isEmpty
              ? const <String>[]
              : phraseStr.trim().split(RegExp(r'\s+')).toList(growable: false);
        }
        notifyListeners();
        break;
      case 'wallet_staking':
        _walletStakingInfo = WalletStakingInfo.fromJson(event.payload);
        notifyListeners();
        break;
      case 'wallet_onramp_url':
        _walletOnrampUrl = event.payload['url'] as String? ?? '';
        notifyListeners();
        break;
      case 'wallet_action_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        walletActionResultNotifier.value = <String, dynamic>{
          ...event.payload,
          'seq': ++_walletActionSeq,
        };
        if (ok) {
          bridge.loadWalletState();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        notifyListeners();
        break;
      case 'resale_star_gifts':
        final rawResale = event.payload['gifts'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final parsedResale = rawResale
            .whereType<Map<String, dynamic>>()
            .map(StarGiftItem.fromJson)
            .toList(growable: false);
        final appendResale =
            event.payload['append'] as bool? ?? _resaleAppendNext;
        _resaleAppendNext = false;
        if (appendResale && _resaleStarGifts.isNotEmpty) {
          _resaleStarGifts = <StarGiftItem>[
            ..._resaleStarGifts,
            ...parsedResale,
          ];
        } else {
          _resaleStarGifts = parsedResale;
        }
        final nextOffset = event.payload['nextOffset'] as String? ?? '';
        _resaleStarGiftsNextOffset = nextOffset;
        _resaleStarGiftsHasMore =
            event.payload['hasMore'] as bool? ?? nextOffset.isNotEmpty;
        notifyListeners();
        break;
      case 'star_gift_upgrade_preview':
        _starGiftUpgradePreview =
            StarGiftUpgradePreview.fromJson(event.payload);
        notifyListeners();
        break;
      case 'star_gift_auctions':
        final rawAuctions = event.payload['auctions'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _activeStarGiftAuctions = rawAuctions
            .whereType<Map<String, dynamic>>()
            .map(StarGiftAuctionState.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'star_gift_auction_state':
        _starGiftAuctionState = StarGiftAuctionState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'star_gift_craft_eligible':
        final rawCraft = event.payload['gifts'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _craftEligibleGifts = rawCraft
            .whereType<Map<String, dynamic>>()
            .map(StarGiftItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'star_gift_collections':
        final peerId = parseUint64Id(event.payload['peerId']);
        final rawCols = event.payload['collections'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final cols = rawCols
            .whereType<Map<String, dynamic>>()
            .map(StarGiftCollectionItem.fromJson)
            .toList(growable: false);
        _starGiftCollections[peerId] = cols;
        notifyListeners();
        break;
      case 'star_gift_action_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final peerId = parseUint64Id(event.payload['peerId']);
        final err = event.payload['error'] as String? ?? '';
        starGiftActionNotifier.value = <String, dynamic>{
          ...event.payload,
          'seq': ++_starGiftActionSeq,
        };
        if (ok) {
          if (peerId != 0) {
            bridge.loadStarGifts(peerId);
          }
          bridge.loadPremiumStars();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        notifyListeners();
        break;
      case 'premium_gift_options':
        final rawPremOpts = event.payload['options'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _premiumGiftOptions = rawPremOpts
            .whereType<Map<String, dynamic>>()
            .map(PremiumGiftOptionItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'gift_code_info':
        _giftCodeInfo = GiftCodeInfo.fromJson(event.payload);
        notifyListeners();
        break;
      case 'giveaway_info':
        _giveawayInfo = GiveawayInfoData.fromJson(event.payload);
        notifyListeners();
        break;
      case 'stars_options':
        final rawTopup = event.payload['topupOptions'] as List<dynamic>? ??
            event.payload['topup'] as List<dynamic>?;
        final rawGiftOpts = event.payload['giftOptions'] as List<dynamic>? ??
            event.payload['gift'] as List<dynamic>?;
        if (rawTopup != null) {
          _starsTopupOptions = rawTopup
              .whereType<Map<String, dynamic>>()
              .map(StarsOptionItem.fromJson)
              .toList(growable: false);
        }
        if (rawGiftOpts != null) {
          _starsGiftOptions = rawGiftOpts
              .whereType<Map<String, dynamic>>()
              .map(StarsOptionItem.fromJson)
              .toList(growable: false);
        }
        final rawOpts = event.payload['options'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>?;
        if (rawOpts != null) {
          final parsed = rawOpts
              .whereType<Map<String, dynamic>>()
              .map(StarsOptionItem.fromJson)
              .toList(growable: false);
          final isGiftPayload = event.payload['isGift'] as bool? ??
              (event.payload['mode'] as String? ?? '') == 'gift';
          if (isGiftPayload) {
            _starsGiftOptions = parsed;
          } else if (rawTopup == null && rawGiftOpts == null) {
            final gifts = parsed.where((o) => o.isGift).toList(growable: false);
            final topups =
                parsed.where((o) => !o.isGift).toList(growable: false);
            if (gifts.isNotEmpty) {
              _starsGiftOptions = gifts;
            }
            if (topups.isNotEmpty || gifts.isEmpty) {
              _starsTopupOptions = topups;
            }
          }
        }
        notifyListeners();
        break;
      case 'stars_revenue_stats':
        _starsRevenueStats = StarsRevenueStatsData.fromJson(event.payload);
        notifyListeners();
        break;
      case 'stars_withdrawal_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final peerId = parseUint64Id(event.payload['peerId']);
        final isTon = event.payload['isTon'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        starsWithdrawalNotifier.value = <String, dynamic>{
          ...event.payload,
          'seq': ++_starsWithdrawalSeq,
        };
        if (ok && peerId != 0) {
          bridge.loadStarsRevenue(peerId, isTon: isTon);
        } else if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        notifyListeners();
        break;
      case 'stars_subscriptions':
        final rawSubs = event.payload['subscriptions'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _starsSubscriptions = rawSubs
            .whereType<Map<String, dynamic>>()
            .map(StarSubscriptionItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'stars_transactions_page':
        final filter = event.payload['filter'] as String? ?? '';
        if (filter.isNotEmpty &&
            _starsTransactionsFilter.isNotEmpty &&
            filter != _starsTransactionsFilter) {
          break;
        }
        if (filter.isNotEmpty) {
          _starsTransactionsFilter = filter;
        }
        final isAppend = event.payload.containsKey('offset')
            ? (event.payload['offset'] as String? ?? '').isNotEmpty
            : _starsTransactionsAppend;
        final rawTx = event.payload['transactions'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final parsed = rawTx
            .whereType<Map<String, dynamic>>()
            .map(StarsTransactionItem.fromJson)
            .toList(growable: false);
        _starsTransactionsPage = isAppend
            ? <StarsTransactionItem>[..._starsTransactionsPage, ...parsed]
            : parsed;
        final nextOffset = event.payload['nextOffset'] as String? ?? '';
        _starsTransactionsNextOffset = nextOffset;
        _starsTransactionsAllLoaded = event.payload.containsKey('allLoaded')
            ? (event.payload['allLoaded'] as bool? ?? nextOffset.isEmpty)
            : nextOffset.isEmpty;
        _starsTransactionsLoading = false;
        _starsTransactionsAppend = false;
        final txErr = event.payload['error'] as String? ?? '';
        if (txErr.isNotEmpty) {
          showToast(txErr);
        }
        notifyListeners();
        break;
      case 'stars_affiliate_programs':
        final mode = event.payload['mode'] as String? ?? '';
        if (mode.isNotEmpty &&
            _affiliateMode.isNotEmpty &&
            mode != _affiliateMode) {
          break;
        }
        if (mode.isNotEmpty) {
          _affiliateMode = mode;
        }
        final isAppend = event.payload.containsKey('offset')
            ? (event.payload['offset'] as String? ?? '').isNotEmpty
            : _affiliateAppend;
        final rawPrograms = event.payload['programs'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final parsed = rawPrograms
            .whereType<Map<String, dynamic>>()
            .map(StarsAffiliateProgramItem.fromJson)
            .toList(growable: false);
        _affiliatePrograms = isAppend
            ? <StarsAffiliateProgramItem>[..._affiliatePrograms, ...parsed]
            : parsed;
        _affiliateLoading = false;
        _affiliateAppend = false;
        final affOk = event.payload['ok'] as bool? ?? true;
        final affErr = event.payload['error'] as String? ?? '';
        if (!affOk && affErr.isNotEmpty) {
          showToast(affErr);
        }
        notifyListeners();
        break;
      case 'send_as_peers':
        final peerId = parseUint64Id(event.payload['peerId']);
        if (peerId != 0) {
          if (event.payload.containsKey('peers') ||
              event.payload.containsKey('items')) {
            final rawPeers = event.payload['peers'] as List<dynamic>? ??
                event.payload['items'] as List<dynamic>? ??
                const [];
            _sendAsPeersByPeer[peerId] = rawPeers
                .whereType<Map<String, dynamic>>()
                .map(SendAsPeerItem.fromJson)
                .toList(growable: false);
          }
          if (event.payload.containsKey('chosenPeerId') ||
              event.payload.containsKey('chosen')) {
            _sendAsChosenByPeer[peerId] = parseUint64Id(
              event.payload['chosenPeerId'] ?? event.payload['chosen'],
            );
          }
        }
        final sendAsOk = event.payload['ok'] as bool? ?? true;
        final sendAsErr = event.payload['error'] as String? ?? '';
        if (!sendAsOk && sendAsErr.isNotEmpty) {
          showToast(sendAsErr);
        }
        _notifyComposer();
        break;
      case 'save_gif_result':
        final ok = event.payload['ok'] as bool? ?? true;
        final docId = parseUint64Id(event.payload['docId']);
        final saved = event.payload['saved'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        if (!ok) {
          if (err.isNotEmpty) {
            showToast(err);
          }
        } else {
          if (!saved && docId != 0) {
            _savedGifs = _savedGifs
                .where((g) => g.docId != docId)
                .toList(growable: false);
          } else if (saved) {
            bridge.loadStickers();
          }
          showToast(saved ? 'GIF saved' : 'GIF removed');
          _notifyComposer();
        }
        break;
      case 'message_read_participants':
        final rawParticipants =
            event.payload['readers'] as List<dynamic>? ??
                event.payload['participants'] as List<dynamic>? ??
                event.payload['items'] as List<dynamic>? ??
                const [];
        _readParticipants = rawParticipants
            .whereType<Map<String, dynamic>>()
            .map(MessageReadParticipantItem.fromJson)
            .toList(growable: false);
        _readParticipantsLoading = false;
        final rpErr = event.payload['error'] as String? ?? '';
        if (rpErr.isNotEmpty) {
          showToast(rpErr);
        }
        _notifyMessages();
        break;
      case 'payment_form':
        _paymentForm = PaymentFormData.fromJson(event.payload);
        notifyListeners();
        break;
      case 'payment_receipt':
        _paymentReceipt = PaymentReceiptData.fromJson(event.payload);
        notifyListeners();
        break;
      case 'economy_action_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        economyActionNotifier.value = <String, dynamic>{
          ...event.payload,
          'seq': ++_economyActionSeq,
        };
        if (ok) {
          bridge.loadPremiumStars();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        notifyListeners();
        break;
      case 'video_viewer_state':
        _videoViewerState = VideoViewerState.fromJson(event.payload);
        if (!_videoViewerState.active || _videoViewerState.stopped) {
          _decodingStreamFrames.remove('vview');
          final stale = _streamFrames.remove('vview');
          if (stale != null) {
            _deferImageDispose(stale);
            _streamImageNotifiers['vview']?.value++;
          }
        }
        videoViewerStateNotifier.value = _videoViewerState;
        notifyListeners();
        break;
      case 'player_state':
      case 'voice_state':
        final payload = event.kind == 'voice_state' &&
                !event.payload.containsKey('isVoice')
            ? <String, dynamic>{...event.payload, 'isVoice': true}
            : event.payload;
        _audioPlayerState = AudioPlayerState.fromJson(payload);
        final activeVnoteKey = (_audioPlayerState.active &&
                !_audioPlayerState.stopped &&
                _audioPlayerState.type == 'video_note')
            ? 'vnote:${_audioPlayerState.peerId}:${_audioPlayerState.msgId}'
            : null;
        final staleVnoteKeys = _streamFrames.keys
            .where((k) => k.startsWith('vnote:') && k != activeVnoteKey)
            .toList(growable: false);
        for (final k in staleVnoteKeys) {
          _decodingStreamFrames.remove(k);
          final stale = _streamFrames.remove(k);
          _deferImageDispose(stale);
          _streamImageNotifiers[k]?.value++;
        }
        audioPlayerStateNotifier.value = _audioPlayerState;
        notifyListeners();
        break;
      case 'transcribe_update':
        final peerId = parseUint64Id(event.payload['peerId']);
        final msgId = parseUint64Id(event.payload['msgId']);
        final text = event.payload['text'] as String? ?? '';
        final pending = event.payload['pending'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        if (err.isNotEmpty) {
          showToast(err);
        }
        if (peerId != 0 && msgId != 0) {
          var updated = false;
          _messages = _messages.map((m) {
            if (m.peerId == peerId && m.msgId == msgId) {
              updated = true;
              return m.copyWith(
                transcribedText:
                    text.isNotEmpty || !pending ? text : m.transcribedText,
                transcribePending: err.isNotEmpty ? false : pending,
              );
            }
            return m;
          }).toList(growable: false);
          if (updated) {
            _notifyMessages();
          }
        }
        break;
      case 'poll_voters':
        final msgId = parseUint64Id(event.payload['msgId']);
        final optionHex = event.payload['optionHex'] as String? ?? '';
        final rawVoters = event.payload['voters'] as List<dynamic>? ?? const [];
        if (msgId != 0) {
          _pollVoters['$msgId:$optionHex'] = rawVoters
              .whereType<Map<String, dynamic>>()
              .map(PollVoterItem.fromJson)
              .toList(growable: false);
          _notifyMessages();
        }
        break;
      case 'inline_bot_results':
        final wasAppending = _inlineBotAppending;
        _inlineBotAppending = false;
        final incoming = InlineBotResultsState.fromJson(event.payload);
        if (wasAppending &&
            incoming.error.isEmpty &&
            incoming.peerId == _inlineBotResults.peerId &&
            incoming.botUsername == _inlineBotResults.botUsername &&
            incoming.query == _inlineBotResults.query &&
            _inlineBotResults.results.isNotEmpty) {
          final seen = _inlineBotResults.results.map((r) => r.id).toSet();
          final merged = <InlineBotResultItem>[
            ..._inlineBotResults.results,
            ...incoming.results.where((r) => r.id.isEmpty || !seen.contains(r.id)),
          ];
          _inlineBotResults = InlineBotResultsState(
            peerId: incoming.peerId,
            botId: incoming.botId,
            queryId: incoming.queryId,
            botUsername: incoming.botUsername,
            query: incoming.query,
            nextOffset: incoming.nextOffset,
            isGallery: incoming.isGallery,
            switchPmText: incoming.switchPmText,
            switchPmParam: incoming.switchPmParam,
            results: merged,
            loading: false,
            error: incoming.error,
          );
        } else {
          _inlineBotResults = incoming;
        }
        if (_inlineBotResults.error.isNotEmpty) {
          showToast(_inlineBotResults.error);
        }
        _notifyComposer();
        notifyListeners();
        break;
      case 'chat_translation_state':
        final peerId = parseUint64Id(event.payload['peerId']);
        final enabled = event.payload['enabled'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        if (err.isNotEmpty) {
          showToast(err);
        }
        if (peerId != 0) {
          _chatTranslationEnabled[peerId] = enabled;
          if (!enabled) {
            final prefix = '$peerId:';
            _chatTranslatedMessages.removeWhere((k, _) => k.startsWith(prefix));
          }
        }
        if (enabled && peerId != 0) {
          final rawMap = event.payload['translations'];
          if (rawMap is Map<String, dynamic>) {
            rawMap.forEach((k, v) {
              final msgId = parseUint64Id(k);
              final txt = v?.toString() ?? '';
              if (msgId != 0 && txt.isNotEmpty) {
                _chatTranslatedMessages['$peerId:$msgId'] = txt;
              }
            });
          } else if (rawMap is List<dynamic>) {
            for (final item in rawMap.whereType<Map<String, dynamic>>()) {
              final msgId = parseUint64Id(item['msgId']);
              final txt = item['text'] as String? ?? '';
              if (msgId != 0 && txt.isNotEmpty) {
                _chatTranslatedMessages['$peerId:$msgId'] = txt;
              }
            }
          }
        }
        _notifyMessages();
        break;
      case 'paid_media_unlocked':
        final ok = event.payload['ok'] as bool? ?? false;
        final peerId = parseUint64Id(event.payload['peerId']);
        final msgId = parseUint64Id(event.payload['msgId']);
        final err = event.payload['error'] as String? ?? '';
        if (!ok) {
          if (err.isNotEmpty) {
            showToast(err);
          }
        } else if (peerId != 0 && msgId != 0) {
          var updated = false;
          _messages = _messages.map((m) {
            if (m.peerId == peerId && m.msgId == msgId && m.paidMedia != null) {
              updated = true;
              return m.copyWith(
                paidMedia: m.paidMedia!.copyWith(unlocked: true),
              );
            }
            return m;
          }).toList(growable: false);
          if (updated) {
            _notifyMessages();
          }
        }
        break;
      case 'exported_folder_link':
      case 'folder_link_exported':
        final filterId = (event.payload['filterId'] as num?)?.toInt() ?? 0;
        final link = event.payload['link'] as String? ??
            event.payload['url'] as String? ??
            '';
        final err = event.payload['error'] as String? ?? '';
        _exportedFolderLinkSeq++;
        exportedFolderLinkNotifier.value = (
          filterId: filterId,
          link: link,
          error: err,
          seq: _exportedFolderLinkSeq,
        );
        if (err.isNotEmpty) {
          showToast(err);
        }
        notifyListeners();
        break;
      case 'folder_invite_info':
      case 'folder_link_info':
        _folderInviteInfo = FolderInviteInfo.fromJson(event.payload);
        if (_folderInviteInfo!.error.isNotEmpty) {
          showToast(_folderInviteInfo!.error);
        }
        notifyListeners();
        break;
      case 'folder_link_joined':
        final slug = event.payload['slug'] as String? ?? '';
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        _folderLinkJoinSeq++;
        folderLinkJoinResultNotifier.value = (
          slug: slug,
          ok: ok,
          error: err,
          seq: _folderLinkJoinSeq,
        );
        if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        notifyListeners();
        break;
      case 'saved_sublists':
        final rawSublists = event.payload['sublists'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _savedSublists = rawSublists
            .whereType<Map<String, dynamic>>()
            .map(SavedSublistItem.fromJson)
            .toList(growable: false);
        _notifyDialogs();
        break;
      case 'privacy_settings':
        _archiveAndMute = event.payload['archiveAndMute'] as bool? ?? false;
        notifyListeners();
        break;
      case 'screen_sources':
        final raw = event.payload['sources'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _screenSources = raw
            .whereType<Map<String, dynamic>>()
            .map(ScreenSourceItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'call_history':
        final raw = event.payload['items'] as List<dynamic>? ??
            event.payload['calls'] as List<dynamic>? ??
            const [];
        final parsed = raw
            .whereType<Map<String, dynamic>>()
            .map(CallHistoryItem.fromJson)
            .toList(growable: false);
        final append = event.payload['append'] as bool? ?? false;
        if (append && _callHistory.isNotEmpty) {
          final seen = _callHistory
              .map((c) => c.msgId)
              .where((id) => id != 0)
              .toSet();
          _callHistory = <CallHistoryItem>[
            ..._callHistory,
            ...parsed.where((c) => c.msgId == 0 || !seen.contains(c.msgId)),
          ];
        } else {
          _callHistory = parsed;
        }
        _callHistoryLoading = false;
        _callHistoryHasMore = event.payload['hasMore'] as bool? ?? false;
        _callHistoryNextOffsetId =
            (event.payload['nextOffsetId'] as num?)?.toInt() ?? 0;
        notifyListeners();
        break;
      case 'story_video_state':
        _storyVideoState = StoryVideoState.fromJson(event.payload);
        if (!_storyVideoState.active || _storyVideoState.stopped) {
          _clearStreamFrame('story');
          _clearStreamFramesByPrefix('story:');
        }
        notifyListeners();
        break;
      case 'story_archive':
        final rawArchive = event.payload['archive'] as List<dynamic>?;
        final rawSaved = event.payload['savedProfile'] as List<dynamic>?;
        if (rawArchive != null || rawSaved != null) {
          if (rawArchive != null) {
            _storyArchive = rawArchive
                .whereType<Map<String, dynamic>>()
                .map(StoryItem.fromJson)
                .toList(growable: false);
          }
          if (rawSaved != null) {
            _storySavedProfile = rawSaved
                .whereType<Map<String, dynamic>>()
                .map(StoryItem.fromJson)
                .toList(growable: false);
          }
        } else {
          final albumId = (event.payload['albumId'] as num?)?.toInt() ?? -1;
          final kind = event.payload['kind'] as String? ?? '';
          final raw = event.payload['stories'] as List<dynamic>? ??
              event.payload['items'] as List<dynamic>? ??
              const [];
          final parsed = raw
              .whereType<Map<String, dynamic>>()
              .map(StoryItem.fromJson)
              .toList(growable: false);
          if (kind == 'profile' || kind == 'saved' || albumId >= 0) {
            _storySavedProfile = parsed;
          } else {
            _storyArchive = parsed;
          }
        }
        notifyListeners();
        break;
      case 'story_stealth_state':
        _storyStealthState = StoryStealthState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'story_views':
        final incoming = StoryViewsData.fromJson(event.payload);
        final append = event.payload['append'] as bool? ?? false;
        final prev = _storyViews;
        if (append &&
            prev != null &&
            prev.peerId == incoming.peerId &&
            prev.storyId == incoming.storyId) {
          final seen = prev.viewers.map((v) => v.peerId).toSet();
          _storyViews = StoryViewsData(
            peerId: incoming.peerId,
            storyId: incoming.storyId,
            viewsCount: incoming.viewsCount != 0
                ? incoming.viewsCount
                : prev.viewsCount,
            forwardsCount: incoming.forwardsCount != 0
                ? incoming.forwardsCount
                : prev.forwardsCount,
            reactionsCount: incoming.reactionsCount != 0
                ? incoming.reactionsCount
                : prev.reactionsCount,
            nextOffset: incoming.nextOffset,
            viewers: <StoryViewerItem>[
              ...prev.viewers,
              ...incoming.viewers
                  .where((v) => v.peerId == 0 || !seen.contains(v.peerId)),
            ],
            loading: incoming.loading,
            error: incoming.error,
          );
        } else {
          _storyViews = incoming;
        }
        notifyListeners();
        break;
      case 'story_send_result':
        final copy = Map<String, dynamic>.unmodifiable(event.payload);
        storySendResultNotifier.value = copy;
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        if (ok) {
          showToast('Story posted');
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        notifyListeners();
        break;
      case 'admin_log':
        final raw = event.payload['events'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final parsed = raw
            .whereType<Map<String, dynamic>>()
            .map(AdminLogEventItem.fromJson)
            .toList(growable: false);
        final append = event.payload['append'] as bool? ?? false;
        if (append && _adminLogEvents.isNotEmpty) {
          final seen = _adminLogEvents
              .map((e) => e.id)
              .where((id) => id != 0)
              .toSet();
          _adminLogEvents = <AdminLogEventItem>[
            ..._adminLogEvents,
            ...parsed.where((e) => e.id == 0 || !seen.contains(e.id)),
          ];
        } else {
          _adminLogEvents = parsed;
        }
        notifyListeners();
        break;
      case 'join_requests':
        final raw = event.payload['requests'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _joinRequests = raw
            .whereType<Map<String, dynamic>>()
            .map(JoinRequestItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'forum_default_icons':
        final raw = event.payload['docIds'] as List<dynamic>? ??
            event.payload['icons'] as List<dynamic>? ??
            const [];
        _forumDefaultIcons = raw
            .map((e) => parseUint64Id(
                  e is Map ? (e['docId'] ?? e['id']) : e,
                ))
            .where((id) => id != 0)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'similar_channels':
        final pid = parseUint64Id(event.payload['peerId']);
        final raw = event.payload['channels'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        if (pid != 0) {
          _similarChannels[pid] = raw
              .whereType<Map<String, dynamic>>()
              .map(SimilarChannelItem.fromJson)
              .toList(growable: false);
          _notifyPeerInfo();
        }
        break;
      case 'channel_stats':
        _channelStats = ChannelStatsData.fromJson(event.payload);
        notifyListeners();
        break;
      case 'webapp_event':
        _lastWebappEvent = Map<String, dynamic>.unmodifiable(event.payload);
        notifyListeners();
        break;
      case 'instant_view':
        _instantViewPage = InstantViewPage.fromJson(event.payload);
        notifyListeners();
        break;
      case 'export_progress':
        _dataExportProgress = ExportProgressState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'window_state':
        _isWindowMaximized = (event.payload['maximized'] as bool?) ??
            (event.payload['isMaximized'] as bool?) ??
            _isWindowMaximized;
        _notifyShell();
        break;
      case 'clipboard_paste_result':
        clipboardPasteNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        notifyListeners();
        break;
      case 'open_chat_target':
        openChatTargetNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        notifyListeners();
        break;
      case 'username_resolved':
        final payload = <String, dynamic>{
          ...event.payload,
          'seq': ++_resolvedUsernameSeq,
        };
        final rawPeer = event.payload['peer'];
        if (rawPeer is Map) {
          final info = PeerInfo.fromJson(Map<String, dynamic>.from(rawPeer));
          if (info.peerId != 0) {
            _profileCache[info.peerId] = info;
          }
        } else if (event.payload['peerId'] != null &&
            event.payload.containsKey('title')) {
          final info = PeerInfo.fromJson(event.payload);
          if (info.peerId != 0) {
            _profileCache[info.peerId] = info;
          }
        }
        resolvedUsernameNotifier.value =
            Map<String, dynamic>.unmodifiable(payload);
        notifyListeners();
        break;
      case 'proxy_ping':
        final rawResults = event.payload['results'];
        if (rawResults is List) {
          for (final item in rawResults) {
            if (item is Map<String, dynamic>) {
              final parsed = ProxyPingResult.fromJson(item);
              if (parsed.index >= 0) {
                _proxyPingResults[parsed.index] = parsed;
              }
            }
          }
        } else {
          final parsed = ProxyPingResult.fromJson(event.payload);
          if (parsed.index >= 0) {
            _proxyPingResults[parsed.index] = parsed;
          }
        }
        notifyListeners();
        break;
      case 'websites_state':
        final raw = event.payload['websites'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _connectedWebsites = raw
            .whereType<Map<String, dynamic>>()
            .map(ConnectedWebsiteItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'sensitive_content_state':
        _sensitiveContentState =
            SensitiveContentState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'global_privacy_state':
        _globalPrivacyState = GlobalPrivacyState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'passkeys_state':
        _passkeysState = PasskeysStateData.fromJson(event.payload);
        notifyListeners();
        break;
      case 'business_state':
        _businessState = BusinessStateData.fromJson(event.payload);
        notifyListeners();
        break;
      case 'business_action_result':
        businessActionNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        if (!(event.payload['ok'] as bool? ?? true)) {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        notifyListeners();
        break;
      case 'spellcheck_state':
        _spellcheckState = SpellcheckStateData.fromJson(event.payload);
        notifyListeners();
        break;
      case 'spellcheck_suggestions':
        spellcheckSuggestionsNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        notifyListeners();
        break;
      case 'hotkeys_state':
        final raw = event.payload['shortcuts'] as List<dynamic>? ??
            event.payload['hotkeys'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _hotkeysList = raw
            .whereType<Map<String, dynamic>>()
            .map(HotkeyItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'ayu_db_result':
        ayuDbActionNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        if (event.payload.containsKey('spyEnabled')) {
          _ayuSpyEnabled = event.payload['spyEnabled'] as bool? ?? _ayuSpyEnabled;
        }
        if (!(event.payload['ok'] as bool? ?? true)) {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        notifyListeners();
        break;
      case 'ayu_peer_overrides':
        final raw = event.payload['overrides'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _ayuPeerOverrides = raw
            .whereType<Map<String, dynamic>>()
            .map(AyuPeerOverrideItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'save_path_picked':
        savePathPickedNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        notifyListeners();
        break;
      case 'text_file_loaded':
        textFileLoadedNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        notifyListeners();
        break;
      case 'text_file_saved':
        textFileSavedNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        notifyListeners();
        break;
      case 'security_action_result':
        securityActionNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        if (!(event.payload['ok'] as bool? ?? true)) {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        notifyListeners();
        break;
      case 'media_saved_result':
        mediaSavedNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        if (event.payload['ok'] as bool? ?? false) {
          showToast('Saved to disk');
        } else {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        notifyListeners();
        break;
      case 'message_reactions_list':
        final rawParsed = MessageReactionsListState.fromJson(event.payload);
        final preserveFilter = rawParsed.reactionEmoji.isEmpty &&
            rawParsed.reactionDocId == 0 &&
            _reactionsList.peerId == rawParsed.peerId &&
            _reactionsList.msgId == rawParsed.msgId &&
            (_reactionsList.reactionEmoji.isNotEmpty ||
                _reactionsList.reactionDocId != 0);
        final parsed = preserveFilter
            ? rawParsed.copyWith(
                reactionEmoji: _reactionsList.reactionEmoji,
                reactionDocId: _reactionsList.reactionDocId,
              )
            : rawParsed;
        final shouldAppend = (_reactionsListAppend ||
                (event.payload['append'] as bool? ?? false)) &&
            _reactionsList.peerId == parsed.peerId &&
            _reactionsList.msgId == parsed.msgId &&
            _reactionsList.reactionEmoji == parsed.reactionEmoji &&
            _reactionsList.reactionDocId == parsed.reactionDocId;
        _reactionsListLoading = false;
        _reactionsListAppend = false;
        if (shouldAppend && _reactionsList.items.isNotEmpty) {
          final seen = _reactionsList.items.map((i) => i.peerId).toSet();
          _reactionsList = parsed.copyWith(
            items: <MessagePeerReactionItem>[
              ..._reactionsList.items,
              ...parsed.items.where((i) => !seen.contains(i.peerId)),
            ],
          );
        } else {
          _reactionsList = parsed;
        }
        if (parsed.error.isNotEmpty) {
          showToast(parsed.error);
        }
        _notifyMessages();
        break;
      case 'sticker_set_preview':
        final parsed = StickerSetPreviewState.fromJson(event.payload);
        _stickerSetPreviewLoading = false;
        _stickerSetPreview = parsed;
        if (parsed.error.isNotEmpty) {
          showToast(parsed.error);
        }
        _notifyComposer();
        break;
      case 'sticker_set_install_result':
        final setId =
            parseUint64Id(event.payload['setId'] ?? event.payload['id']);
        final installed = (event.payload['installed'] as bool?) ??
            (event.payload['isInstalled'] as bool?) ??
            (event.payload['ok'] as bool? ?? false);
        final ok = event.payload['ok'] as bool? ?? true;
        final err = event.payload['error'] as String? ?? '';
        if (!ok || err.isNotEmpty) {
          if (err.isNotEmpty) {
            showToast(err);
          }
        } else if (setId != 0) {
          if (_stickerSetPreview != null &&
              _stickerSetPreview!.setId == setId) {
            _stickerSetPreview =
                _stickerSetPreview!.copyWith(isInstalled: installed);
          }
          if (_stickerSearchResults.isNotEmpty) {
            _stickerSearchResults = _stickerSearchResults
                .map((s) =>
                    s.setId == setId ? s.copyWith(isInstalled: installed) : s)
                .toList(growable: false);
          }
          showToast(installed ? 'Sticker pack added' : 'Sticker pack removed');
          _notifyComposer();
        }
        break;
      case 'sticker_sets_search_result':
        final q = event.payload['query'] as String? ?? '';
        if (q == _stickerSearchQuery || q.isEmpty) {
          _stickerSearchLoading = false;
          final raw = event.payload['sets'] as List<dynamic>? ??
              event.payload['results'] as List<dynamic>? ??
              const [];
          _stickerSearchResults = raw
              .whereType<Map<String, dynamic>>()
              .map(StickerSetSearchResultItem.fromJson)
              .where((s) => s.setId != 0)
              .toList(growable: false);
          _notifyComposer();
        }
        break;
      case 'available_effects':
        final raw = event.payload['effects'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _availableEffects = raw
            .whereType<Map<String, dynamic>>()
            .map(MessageEffectItem.fromJson)
            .where((e) => e.effectId != 0)
            .toList(growable: false);
        _notifyComposer();
        break;
      case 'saved_reaction_tags':
        final sublistPeerId = parseUint64Id(event.payload['sublistPeerId']);
        final raw = event.payload['tags'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final parsed = raw
            .whereType<Map<String, dynamic>>()
            .map(SavedReactionTagItem.fromJson)
            .toList(growable: false);
        _savedReactionTags = parsed;
        _savedReactionTagsBySublist[sublistPeerId] = parsed;
        _notifyMessages();
        break;
      case 'saved_tag_search_result':
        final parsed = SavedTagSearchResult.fromJson(event.payload);
        final shouldAppend = (_savedTagSearchAppend ||
                (event.payload['append'] as bool? ?? false)) &&
            _savedTagQuerySublistPeerId == parsed.sublistPeerId &&
            _savedTagQueryEmoji == parsed.reactionEmoji &&
            _savedTagQueryDocId == parsed.reactionDocId;
        _savedTagSearchLoading = false;
        _savedTagSearchAppend = false;
        _savedTagHasMore = parsed.hasMore;
        _savedTagNextOffsetId = parsed.nextOffsetId;
        if (shouldAppend && _savedTagSearchMessages.isNotEmpty) {
          final seen = _savedTagSearchMessages.map((m) => m.msgId).toSet();
          _savedTagSearchMessages = <ChatMessage>[
            ..._savedTagSearchMessages,
            ...parsed.messages.where((m) => !seen.contains(m.msgId)),
          ];
        } else {
          _savedTagSearchMessages = parsed.messages;
        }
        if (parsed.error.isNotEmpty) {
          showToast(parsed.error);
        }
        _notifyMessages();
        break;
      case 'save_media_batch_result':
        final res = SaveMediaBatchResult.fromJson(event.payload);
        _lastBatchSaveResult = res;
        if (res.error.isNotEmpty) {
          showToast(res.error);
        } else if (res.ok) {
          showToast('Saved ${res.savedCount} items');
        } else {
          showToast(
              'Saved ${res.savedCount} of ${res.totalCount} items');
        }
        notifyListeners();
        break;
      case 'self_profile':
        final parsed = PeerInfo.fromJson(event.payload);
        _selfProfile = parsed;
        _syncSelfEmojiStatusFromPeer(parsed, event.payload);
        final selfId = parsed.peerId != 0 ? parsed.peerId : _session.selfId;
        if (selfId != 0) {
          _profileCache[selfId] = parsed;
          if (_activePeerId == selfId) {
            _peerInfo = parsed;
          }
        }
        if (event.payload.containsKey('accentColorIndex') ||
            event.payload.containsKey('backgroundEmojiId') ||
            event.payload.containsKey('profileColorIndex') ||
            event.payload.containsKey('profileBackgroundEmojiId')) {
          _peerColorsPalette = _peerColorsPalette.copyWith(
            selfAccentIndex: event.payload.containsKey('accentColorIndex')
                ? parsed.accentColorIndex
                : null,
            selfBackgroundEmojiId:
                event.payload.containsKey('backgroundEmojiId')
                    ? parsed.backgroundEmojiId
                    : null,
            selfProfileColorIndex:
                event.payload.containsKey('profileColorIndex')
                    ? parsed.profileColorIndex
                    : null,
            selfProfileBackgroundEmojiId:
                event.payload.containsKey('profileBackgroundEmojiId')
                    ? parsed.profileBackgroundEmojiId
                    : null,
          );
        }
        _notifyPeerInfo();
        _notifyShell();
        break;
      case 'change_phone_state':
        _changePhoneState = ChangePhoneState.fromJson(event.payload);
        if (_changePhoneState.error.isNotEmpty) {
          showToast(_changePhoneState.error);
        }
        _notifyShell();
        break;
      case 'usernames_list':
        final rawPid = parseUint64Id(event.payload['peerId']);
        final pid = rawPid != 0 ? rawPid : _session.selfId;
        final raw = event.payload['usernames'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _usernamesByPeer[pid] = raw
            .whereType<Map<String, dynamic>>()
            .map(UsernameItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'account_profile_result':
        accountProfileResultNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        if (!(event.payload['ok'] as bool? ?? true)) {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        notifyListeners();
        break;
      case 'peer_colors_palette':
        _peerColorsPalette = PeerColorsPaletteState.fromJson(event.payload);
        notifyListeners();
        break;
      case 'peer_notify_result':
        peerNotifyResultNotifier.value =
            Map<String, dynamic>.unmodifiable(event.payload);
        final ok = event.payload['ok'] as bool? ?? true;
        if (!ok) {
          final err = event.payload['error'] as String? ?? '';
          if (err.isNotEmpty) {
            showToast(err);
          }
        }
        _notifyPeerInfo();
        break;
      case 'saved_ringtones':
        final raw = event.payload['ringtones'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _savedRingtones = raw
            .whereType<Map<String, dynamic>>()
            .map(SavedRingtoneItem.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case 'login_email_state':
        _loginEmailState = LoginEmailState.fromJson(event.payload);
        if (_loginEmailState.error.isNotEmpty) {
          showToast(_loginEmailState.error);
        }
        notifyListeners();
        break;
      case 'group_call_invite':
        final link = event.payload['link'] as String? ??
            event.payload['inviteLink'] as String? ??
            '';
        final err = event.payload['error'] as String? ?? '';
        final ok = event.payload['ok'] as bool? ?? link.isNotEmpty;
        if (link.isNotEmpty) {
          _groupCallInviteLink = link;
          groupCallInviteNotifier.value = link;
          final pid = parseUint64Id(event.payload['peerId']);
          if (pid == 0 || pid == _groupCallState.peerId) {
            _groupCallState = _groupCallState.copyWith(inviteLink: link);
          }
        }
        if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        _notifyShell();
        break;
      case 'in_app_notification':
        final item = InAppNotificationItem.fromJson(event.payload);
        if (item.peerId != 0) {
          void enqueueBanner() {
            if (_disposed) {
              return;
            }
            if (item.msgId != 0) {
              final idx = _inAppNotifications.indexWhere(
                (n) => n.peerId == item.peerId && n.msgId == item.msgId,
              );
              if (idx >= 0) {
                final existing = _inAppNotifications.removeAt(idx);
                _inAppNotificationTimers
                    .remove(_inAppNotifKey(existing))
                    ?.cancel();
              }
            }
            while (_inAppNotifications.length >= 5) {
              final oldest = _inAppNotifications.removeAt(0);
              _inAppNotificationTimers.remove(_inAppNotifKey(oldest))?.cancel();
            }
            _inAppNotifications.add(item);
            final key = _inAppNotifKey(item);
            _inAppNotificationTimers[key] = Timer(
              const Duration(seconds: 5),
              () {
                if (!_disposed) {
                  dismissInAppNotification(
                    item.peerId,
                    msgId: item.msgId,
                    receivedAtMs: item.receivedAtMs,
                  );
                }
              },
            );
            _notifyShell();
          }

          if (_config.disableNotificationDelay) {
            enqueueBanner();
          } else {
            late final Timer delayTimer;
            delayTimer = Timer(const Duration(milliseconds: 700), () {
              _delayedInAppTimers.remove(delayTimer);
              enqueueBanner();
            });
            _delayedInAppTimers.add(delayTimer);
          }
        }
        break;
      case 'ayu_regex_filters':
        final raw = event.payload['filters'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _ayuRegexFilters = raw
            .whereType<Map<String, dynamic>>()
            .map(AyuRegexFilterItem.fromJson)
            .toList(growable: false);
        _rebuildAyuRegexFiltersCache();
        _notifyMessages();
        break;
      case 'ayu_spy_log':
        final raw = event.payload['entries'] as List<dynamic>? ??
            event.payload['logs'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _ayuSpyLog = raw
            .whereType<Map<String, dynamic>>()
            .map(AyuSpyLogItem.fromJson)
            .toList(growable: false);
        if (event.payload.containsKey('enabled')) {
          _ayuSpyEnabled =
              event.payload['enabled'] as bool? ?? _ayuSpyEnabled;
        }
        notifyListeners();
        break;
    }
  }

  void _pumpPendingRgbaDecodes() {
    if (_disposed) {
      _pendingRgbaDecodes.clear();
      return;
    }
    while (_inFlightDecodes < _maxInFlightDecodes &&
        _pendingRgbaDecodes.isNotEmpty) {
      String? nextMapKey;
      _PendingRgbaDecode? nextItem;
      for (final entry in _pendingRgbaDecodes.entries) {
        final item = entry.value;
        final busy = item.isCustomEmoji
            ? _decodingCustomEmojiFrames.contains(item.docId)
            : _decodingStreamFrames.contains(item.streamKey);
        if (!busy) {
          nextMapKey = entry.key;
          nextItem = item;
          break;
        }
      }
      if (nextMapKey == null || nextItem == null) {
        break;
      }
      _pendingRgbaDecodes.remove(nextMapKey);
      if (nextItem.isCustomEmoji) {
        final notifier = _customEmojiImageNotifiers[nextItem.docId];
        if (notifier == null || !notifier.hasListeners) {
          continue;
        }
        _decodeCustomEmojiRgba(
          nextItem.docId,
          nextItem.rgba,
          nextItem.width,
          nextItem.height,
        );
      } else {
        final notifier = _streamImageNotifiers[nextItem.streamKey];
        if ((!nextItem.isPushStream &&
                (_streamRefCounts[nextItem.streamKey] ?? 0) <= 0) ||
            notifier == null ||
            !notifier.hasListeners) {
          continue;
        }
        _decodeStreamRgba(
          nextItem.streamKey,
          nextItem.isPushStream,
          nextItem.rgba,
          nextItem.width,
          nextItem.height,
        );
      }
    }
  }

  void _decodeCustomEmojiRgba(
    int docId,
    Uint8List rgba,
    int w,
    int h,
  ) {
    _inFlightDecodes++;
    _decodingCustomEmojiFrames.add(docId);
    ui.decodeImageFromPixels(
      rgba,
      w,
      h,
      ui.PixelFormat.rgba8888,
      (ui.Image img) {
        _inFlightDecodes--;
        _decodingCustomEmojiFrames.remove(docId);
        final notifier = _customEmojiImageNotifiers[docId];
        if (_disposed || notifier == null || !notifier.hasListeners) {
          img.dispose();
          _pumpPendingRgbaDecodes();
          return;
        }
        _requestedCustomEmojiAt.remove(docId);
        _customEmojiRetryTimers.remove(docId)?.cancel();
        _customEmojiRetryCounts.remove(docId);
        final prev = _customEmojiFrames.remove(docId);
        while (_customEmojiFrames.length >= 384) {
          int? evictCandidate;
          for (final k in _customEmojiFrames.keys) {
            if ((_customEmojiRefCounts[k] ?? 0) <= 0) {
              evictCandidate = k;
              break;
            }
          }
          final evictedId = evictCandidate ?? _customEmojiFrames.keys.first;
          final evictedImg = _customEmojiFrames.remove(evictedId);
          _requestedCustomEmojiAt.remove(evictedId);
          _customEmojiColored.remove(evictedId);
          _customEmojiRetryTimers.remove(evictedId)?.cancel();
          _customEmojiRetryCounts.remove(evictedId);
          _customEmojiImageNotifiers[evictedId]?.value++;
          _deferImageDispose(evictedImg);
        }
        _customEmojiFrames[docId] = img;
        _deferImageDispose(prev);
        notifier.value++;
        _pumpPendingRgbaDecodes();
      },
      rowBytes: w * 4,
    );
  }

  void _decodeStreamRgba(
    String key,
    bool isPushStream,
    Uint8List rgba,
    int w,
    int h,
  ) {
    _inFlightDecodes++;
    _decodingStreamFrames.add(key);
    ui.decodeImageFromPixels(
      rgba,
      w,
      h,
      ui.PixelFormat.rgba8888,
      (ui.Image img) {
        _inFlightDecodes--;
        _decodingStreamFrames.remove(key);
        final notifier = _streamImageNotifiers[key];
        if (_disposed ||
            (!isPushStream && (_streamRefCounts[key] ?? 0) <= 0) ||
            notifier == null ||
            !notifier.hasListeners) {
          img.dispose();
          _pumpPendingRgbaDecodes();
          return;
        }
        final prev = _streamFrames[key];
        _streamFrames[key] = img;
        _deferImageDispose(prev);
        notifier.value++;
        _pumpPendingRgbaDecodes();
      },
      rowBytes: w * 4,
    );
  }

  void _onMediaEvent(BridgeMediaEvent event) {
    if (event.key.startsWith('avatar:')) {
      final peerId = parseUint64Id(event.key.substring(7));
      if (peerId == 0) {
        return;
      }
      _requestedAvatarAt.remove(peerId);
      _avatarBytes.remove(peerId);
      while (_avatarBytes.length >= _maxAvatarCache) {
        final evicted = _avatarBytes.keys.first;
        _avatarBytes.remove(evicted);
        _requestedAvatarAt.remove(evicted);
      }
      _avatarBytes[peerId] = event.bytes;
      _avatarNotifiers[peerId]?.value++;
    } else if (event.key.startsWith('photo:')) {
      final key = event.key.substring(6);
      _photoBytes.remove(key);
      while (_photoBytes.length >= _maxPhotoCache) {
        final evicted = _photoBytes.keys.first;
        _photoBytes.remove(evicted);
        _requestedThumbPhotos.remove(evicted);
        _requestedFullPhotos.remove(evicted);
      }
      _photoBytes[key] = event.bytes;
      _photoNotifiers[key]?.value++;
    } else if (event.key.startsWith('doc:')) {
      final key = event.key.substring(4);
      _docThumbBytes.remove(key);
      while (_docThumbBytes.length >= _maxPhotoCache) {
        final evicted = _docThumbBytes.keys.first;
        _docThumbBytes.remove(evicted);
        _requestedDocThumbs.remove(evicted);
      }
      _docThumbBytes[key] = event.bytes;
      _docThumbNotifiers[key]?.value++;
    } else if (event.key.startsWith('docid:')) {
      final docId = parseUint64Id(event.key.substring(6));
      if (docId == 0) {
        return;
      }
      _docIdThumbs.remove(docId);
      while (_docIdThumbs.length >= _maxDocIdThumbCache) {
        final evicted = _docIdThumbs.keys.first;
        _docIdThumbs.remove(evicted);
        _requestedDocIds.remove(evicted);
        _requestedDocIdAt.remove(evicted);
      }
      _requestedDocIds.remove(docId);
      _requestedDocIdAt.remove(docId);
      _docIdThumbs[docId] = event.bytes;
      _docThumbByIdNotifiers[docId]?.value++;
    } else if (event.key.startsWith('peer_photo:')) {
      final rawKey = event.key.substring(11);
      final sep = rawKey.indexOf(':');
      final key = sep > 0
          ? '${parseUint64Id(rawKey.substring(0, sep))}:${parseUint64Id(rawKey.substring(sep + 1))}'
          : rawKey;
      _peerPhotoBytes.remove(key);
      while (_peerPhotoBytes.length >= 96) {
        _peerPhotoBytes.remove(_peerPhotoBytes.keys.first);
      }
      _peerPhotoBytes[key] = event.bytes;
      _peerPhotoNotifiers[key]?.value++;
    } else if (event.key.startsWith('cemoji_frame:')) {
      final rest = event.key.substring(13);
      final colonIdx = rest.indexOf(':');
      final docIdStr = colonIdx >= 0 ? rest.substring(0, colonIdx) : rest;
      final coloredFlag = colonIdx >= 0 ? rest.substring(colonIdx + 1) : '';
      final docId = parseUint64Id(docIdStr);
      if (docId == 0 || event.bytes.lengthInBytes <= 8) {
        return;
      }
      final notifier = _customEmojiImageNotifiers[docId];
      if (notifier == null || !notifier.hasListeners) {
        return;
      }
      if (colonIdx >= 0) {
        _customEmojiColored[docId] =
            coloredFlag == '1' || coloredFlag == 'true' || coloredFlag == 'colored';
      }
      final bd = ByteData.sublistView(event.bytes, 0, 8);
      final w = bd.getUint32(0, Endian.host);
      final h = bd.getUint32(4, Endian.host);
      if (w == 0 ||
          h == 0 ||
          w > 512 ||
          h > 512 ||
          event.bytes.lengthInBytes < 8 + (w * h * 4)) {
        return;
      }
      final rgba = Uint8List.sublistView(event.bytes, 8, 8 + (w * h * 4));
      if (_decodingCustomEmojiFrames.contains(docId) ||
          _inFlightDecodes >= _maxInFlightDecodes) {
        _pendingRgbaDecodes['ce:$docId'] = _PendingRgbaDecode(
          isCustomEmoji: true,
          docId: docId,
          streamKey: '',
          isPushStream: false,
          rgba: rgba,
          width: w,
          height: h,
        );
        return;
      }
      _decodeCustomEmojiRgba(docId, rgba, w, h);
    } else if (event.key.startsWith('story:')) {
      final key = event.key.substring(6);
      if (_storyMediaBytes.length >= 24) {
        final evicted = _storyMediaBytes.keys.first;
        _storyMediaBytes.remove(evicted);
        _requestedStoryMedia.remove(evicted);
      }
      _storyMediaBytes[key] = event.bytes;
      _storyMediaNotifiers[key]?.value++;
    } else if (event.key.startsWith('frame:')) {
      final key = event.key.substring(6);
      final isPushStream = key == 'vview' ||
          key.startsWith('vnote:') ||
          key == 'call:in' ||
          key == 'call:out' ||
          key.startsWith('gcall:') ||
          key == 'story' ||
          key.startsWith('story:');
      if ((!isPushStream && (_streamRefCounts[key] ?? 0) <= 0) ||
          event.bytes.lengthInBytes <= 8) {
        return;
      }
      final notifier = _streamImageNotifiers[key];
      if (notifier == null || !notifier.hasListeners) {
        return;
      }
      final bd = ByteData.sublistView(event.bytes, 0, 8);
      final w = bd.getUint32(0, Endian.host);
      final h = bd.getUint32(4, Endian.host);
      if (w == 0 ||
          h == 0 ||
          w > 2048 ||
          h > 2048 ||
          event.bytes.lengthInBytes < 8 + (w * h * 4)) {
        return;
      }
      final rgba = Uint8List.sublistView(event.bytes, 8, 8 + (w * h * 4));
      if (_decodingStreamFrames.contains(key) ||
          _inFlightDecodes >= _maxInFlightDecodes) {
        _pendingRgbaDecodes['st:$key'] = _PendingRgbaDecode(
          isCustomEmoji: false,
          docId: 0,
          streamKey: key,
          isPushStream: isPushStream,
          rgba: rgba,
          width: w,
          height: h,
        );
        return;
      }
      _decodeStreamRgba(key, isPushStream, rgba, w, h);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _toastTimer?.cancel();
    _globalSearchTimer?.cancel();
    _saveTimer?.cancel();
    _clearInAppNotifications();
    for (final key in _streamRefCounts.keys.toList()) {
      bridge.stopMediaStream(key);
    }
    _streamRefCounts.clear();
    for (final img in _streamFrames.values) {
      img.dispose();
    }
    _streamFrames.clear();
    for (final img in _customEmojiFrames.values) {
      img.dispose();
    }
    _customEmojiFrames.clear();
    for (final t in _customEmojiRetryTimers.values) {
      t.cancel();
    }
    _customEmojiRetryTimers.clear();
    _customEmojiRetryCounts.clear();
    for (final t in _customEmojiReleaseTimers.values) {
      t.cancel();
    }
    _customEmojiReleaseTimers.clear();
    _customEmojiRefCounts.clear();
    _pendingRgbaDecodes.clear();
    _customEmojiColored.clear();
    for (final n in _peerPhotoNotifiers.values) {
      n.dispose();
    }
    _peerPhotoNotifiers.clear();
    _peerPhotoBytes.clear();
    _peerPhotos.clear();
    for (final n in _avatarNotifiers.values) {
      n.dispose();
    }
    _avatarNotifiers.clear();
    for (final n in _photoNotifiers.values) {
      n.dispose();
    }
    _photoNotifiers.clear();
    for (final n in _docThumbNotifiers.values) {
      n.dispose();
    }
    _docThumbNotifiers.clear();
    for (final n in _docThumbByIdNotifiers.values) {
      n.dispose();
    }
    _docThumbByIdNotifiers.clear();
    for (final n in _customEmojiImageNotifiers.values) {
      n.dispose();
    }
    _customEmojiImageNotifiers.clear();
    for (final n in _streamImageNotifiers.values) {
      n.dispose();
    }
    _streamImageNotifiers.clear();
    for (final n in _storyMediaNotifiers.values) {
      n.dispose();
    }
    _storyMediaNotifiers.clear();
    for (final n in _typingNotifiers.values) {
      n.dispose();
    }
    _typingNotifiers.clear();
    for (final n in _onlineNotifiers.values) {
      n.dispose();
    }
    _onlineNotifiers.clear();
    shellTick.dispose();
    dialogsTick.dispose();
    messagesTick.dispose();
    composerTick.dispose();
    peerInfoTick.dispose();
    peerPhotosTick.dispose();
    collectibleInfoTick.dispose();
    uniqueGiftValueTick.dispose();
    deeplinkEventNotifier.dispose();
    dialogsWidthNotifier.dispose();
    voiceRecordNotifier.dispose();
    voicePlaybackNotifier.dispose();
    focusDialogsSearchTick.dispose();
    clearDialogSearchTick.dispose();
    closeEmojiPickerTick.dispose();
    chatJumpTick.dispose();
    emojiPickerOpenNotifier.dispose();
    jumpReadyNotifier.dispose();
    openSearchQueryNotifier.dispose();
    botCallbackAlertNotifier.dispose();
    starGiftSendResultNotifier.dispose();
    videoViewerStateNotifier.dispose();
    audioPlayerStateNotifier.dispose();
    exportedFolderLinkNotifier.dispose();
    folderLinkJoinResultNotifier.dispose();
    storySendResultNotifier.dispose();
    walletActionResultNotifier.dispose();
    starGiftActionNotifier.dispose();
    starsWithdrawalNotifier.dispose();
    economyActionNotifier.dispose();
    openChatTargetNotifier.dispose();
    clipboardPasteNotifier.dispose();
    businessActionNotifier.dispose();
    spellcheckSuggestionsNotifier.dispose();
    ayuDbActionNotifier.dispose();
    securityActionNotifier.dispose();
    savePathPickedNotifier.dispose();
    mediaSavedNotifier.dispose();
    textFileLoadedNotifier.dispose();
    textFileSavedNotifier.dispose();
    accountProfileResultNotifier.dispose();
    peerNotifyResultNotifier.dispose();
    groupCallInviteNotifier.dispose();
    resolvedUsernameNotifier.dispose();
    emojiStatusActionNotifier.dispose();
    micTestLevel.dispose();
    exteraBadges.dispose();
    _config.saveSync();
    _jsonSub?.cancel();
    _mediaSub?.cancel();
    super.dispose();
  }

  void unpinAllMessages(int peerId, {int topMsgId = 0}) {
    if (peerId == 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'unpin_all',
      'peerId': '$peerId',
      if (topMsgId > 0) 'topMsgId': '$topMsgId',
    });
    _pinnedMessagesByKey.remove('$peerId:$topMsgId');
    _pinnedTotalCountByKey['$peerId:$topMsgId'] = 0;
    if (topMsgId == 0) {
      _pinnedMessagesByKey.remove('$peerId');
      _pinnedTotalCountByKey['$peerId'] = 0;
    }
    _notifyMessages();
    showToast('All messages unpinned');
  }

  void refreshCurrencyRates() {
    final rate = _walletState.tonUsdRate;
    CurrencyConverterService.instance.ensureFresh(
      tonUsd: rate > 0 ? rate : null,
      force: true,
    );
  }

  void setForumTopicMuted(int forumPeerId, int rootId, bool muted) {
    if (forumPeerId == 0 || rootId <= 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'topic_mute',
      'peerId': '$forumPeerId',
      'rootId': '$rootId',
      'muted': muted,
    });
  }

  void markForumTopicRead(int forumPeerId, int rootId) {
    if (forumPeerId == 0 || rootId <= 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'topic_read',
      'peerId': '$forumPeerId',
      'rootId': '$rootId',
    });
    _clearLocalTopicUnread(forumPeerId, rootId);
  }

  void _clearLocalTopicUnread(int peerId, int topicRootId) {
    final topics = _forumTopics[peerId];
    if (topics == null) {
      return;
    }
    var changed = false;
    final updated = topics.map((t) {
      if (t.rootId == topicRootId &&
          (t.unreadCount > 0 || t.unreadMentions > 0)) {
        changed = true;
        return t.copyWith(unreadCount: 0, unreadMentions: 0);
      }
      return t;
    }).toList(growable: false);
    if (changed) {
      _forumTopics[peerId] = updated;
      _notifyDialogs();
    }
  }

  void openSavedSublist(int sublistPeerId) {
    if (sublistPeerId == 0 || _session.selfId == 0) {
      return;
    }
    _activePeerId = _session.selfId;
    _activeTopicRootId = 0;
    _activeTopicTitle = '';
    _activeTopicColorId = 0;
    _activeSavedSublistPeerId = sublistPeerId;
    _messages = const <ChatMessage>[];
    _readInboxMaxId = 0;
    _inboxReadTillId = 0;
    _firstUnreadMsgId = 0;
    _hasMoreOlder = false;
    _hasMoreNewer = false;
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'load_saved_sublist_messages',
      'sublistPeerId': '$sublistPeerId',
    });
    messagesTick.value++;
    notifyListeners();
  }

  void clearSavedSublistFilter() {
    if (_activeSavedSublistPeerId == 0) {
      return;
    }
    _activeSavedSublistPeerId = 0;
    notifyListeners();
  }

  void forwardMessagesBatch(
    int fromPeerId,
    List<int> msgIds,
    int toPeerId, {
    bool hideSender = false,
    String comment = '',
  }) {
    if (fromPeerId == 0 || toPeerId == 0 || msgIds.isEmpty) {
      return;
    }
    bridge.forwardMessagesBatch(
      fromPeerId,
      msgIds,
      toPeerId,
      hideSender: hideSender,
      comment: comment,
    );
    showToast(
      msgIds.length == 1
          ? 'Forwarded message'
          : 'Forwarded ${msgIds.length} messages',
    );
  }

  void markReadUpTo(int peerId, int msgId) {
    if (peerId == 0 || msgId <= 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'mark_read_up_to',
      'peerId': formatUint64Id(peerId),
      'msgId': msgId,
    });
    showToast('Marked as read');
  }

  void markAllReadOnServer() {
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'mark_all_read_server',
    });
  }

  void deleteOwnMessages(int peerId) {
    if (peerId == 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'delete_own_messages',
      'peerId': formatUint64Id(peerId),
    });
  }

  void loadDownloads({bool clearFinished = false}) {
    bridge.messageExtraAction(<String, dynamic>{
      'action': clearFinished ? 'downloads_clear' : 'load_downloads',
    });
  }

  void setMicTestEnabled(bool enabled) {
    if (!enabled) {
      micTestLevel.value = 0.0;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'mic_test_toggle',
      'enabled': enabled,
    });
  }

  void openTelegramUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'open_telegram_url',
      'url': trimmed,
    });
  }

  void importChatInvite(String hash) {
    final clean = hash.trim();
    if (clean.isEmpty) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'import_chat_invite',
      'hash': clean,
    });
  }

  void loadTopicInfo(int peerId, int topicRootId) {
    if (peerId == 0 || topicRootId <= 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'load_topic_info',
      'peerId': _u64(peerId),
      'topicRootId': '$topicRootId',
    });
  }

  void loadTopicSharedMedia(
    int peerId,
    int topicRootId,
    String kind, {
    int offsetId = 0,
  }) {
    if (peerId == 0 || topicRootId <= 0) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'load_shared_media_topic',
      'peerId': _u64(peerId),
      'topicRootId': '$topicRootId',
      'kind': kind,
      'offsetId': offsetId,
    });
  }
}
