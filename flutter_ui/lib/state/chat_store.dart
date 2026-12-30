import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../bridge/native_bridge.dart';
import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../services/currency_converter_service.dart';
import '../services/extera_badges_service.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'controllers/performance_controller.dart';
import 'controllers/startup_snapshot.dart';
import 'controllers/texture_registry.dart';
import 'extera_config.dart';

part 'store/store_dialogs.dart';
part 'store/store_messages.dart';
part 'store/store_media.dart';
part 'store/store_settings.dart';
part 'store/store_social.dart';
part 'store/store_calls_stories.dart';
part 'store/store_ecosystem.dart';
part 'store/store_media_decode.dart';
part 'store/store_events_core.dart';
part 'store/store_events_peers.dart';
part 'store/store_events_media.dart';
part 'store/store_events_economy.dart';
part 'store/store_events_social.dart';
part 'store/store_events_settings.dart';

typedef _NavEntry = ({
  int peerId,
  int topicRootId,
  String topicTitle,
  int topicColorId,
});

class ChatStore extends ChangeNotifier {
  ChatStore(this.bridge)
      : _config = ExteraConfig.loadSync(),
        dialogsWidthNotifier = ValueNotifier<double>(310.0) {
    dialogsWidthNotifier.value = _config.dialogsWidth;
    ExteraSectionHeader.separatedHeaders = _config.sectionsSeparatedHeaders;
    if (ExteraPalette.of(_config.themeMode).isDark) {
      _lastDarkTheme = _config.themeMode;
    }
    _hydrateStartupSnapshot();
    _jsonSub = bridge.jsonStream.listen(_onJsonEvent);
    _mediaSub = bridge.mediaStream.listen(_onMediaEvent);
    PerformanceController.instance.configure(tier: _config.performanceTier);
    PerformanceController.instance.addListener(_onPerformancePolicyChanged);
    _rebuildRegexCache();
    _syncAyuSettingsToBridge();
    bridge.setDownloadBoost(_config.downloadBoostLevel);
    PerformanceController.instance.applyToImageCache();
    bridge.requestInitialState();
    bridge.getAyuStats();
    exteraBadges.init();
    CurrencyConverterService.instance.ensureFresh();
  }

  static const int _maxAvatarCache = 180;
  static const int _maxPhotoCache = 24;
  static const int _maxDocIdThumbCache = 160;
  final List<ui.Image> _pendingImageDisposals = <ui.Image>[];
  bool _imageDisposeScheduled = false;
  Timer? _imageDisposeFallbackTimer;
  Timer? _blurTrimTimer;
  final ValueNotifier<bool> windowActiveNotifier = ValueNotifier<bool>(true);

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
  final NativeBridge bridge;
  StreamSubscription<BridgeJsonEvent>? _jsonSub;
  StreamSubscription<BridgeMediaEvent>? _mediaSub;
  Timer? _saveTimer;
  bool _hasLiveDialogs = false;
  ExteraConfig _config;
  ExteraThemeMode _lastDarkTheme = ExteraThemeMode.darkBlue;
  ExteraPalette? _cachedPalette;
  ExteraConfig? _cachedPaletteConfig;
  SessionState _session = const SessionState.initial();
  CoreSettingsState _coreSettings = const CoreSettingsState.defaults();
  List<FolderItem> _folders = const <FolderItem>[];
  bool _hasArchive = false;
  int _archiveUnreadCount = 0;
  int _archiveUnmutedCount = 0;
  int _activeFolderKind = 0;
  int _activeFilterId = 0;
  String _dialogSearch = '';
  List<DialogItem> _dialogs = const <DialogItem>[];
  int _activePeerId = 0;
  int _activeForumPeerId = 0;
  int _activeTopicRootId = 0;
  String _activeTopicTitle = '';
  int _activeTopicColorId = 0;
  final Map<int, List<ForumTopicItem>> _forumTopics =
      <int, List<ForumTopicItem>>{};
  int _activeForumMembersCount = 0;
  final Map<int, PeerInfo> _profileCache = <int, PeerInfo>{};
  final Map<int, List<CommonGroupItem>> _commonGroupsCache =
      <int, List<CommonGroupItem>>{};
  final Map<String, EncodedQrData> _qrCache = <String, EncodedQrData>{};
  List<ChatMessage> _messages = const <ChatMessage>[];
  bool _hasMoreOlder = false;
  bool _hasMoreNewer = false;
  List<List<String>> _replyKeyboard = const <List<String>>[];
  final Map<String, List<ChatMessage>> _pinnedMessagesByKey =
      <String, List<ChatMessage>>{};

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
  PeerInfo? _topicInfo;
  ChatMessage? _replyingTo;
  ChatMessage? _editingMessage;
  VoicePlaybackState? _voicePlayback;
  final Map<int, bool> _peerOnline = <int, bool>{};
  final Map<int, String> _peerOnlineText = <int, String>{};
  final Map<int, String> _peerTyping = <int, String>{};
  List<GlobalSearchPeer> _globalSearchResults = const <GlobalSearchPeer>[];
  List<ChatMessage> _chatSearchResults = const <ChatMessage>[];
  final Map<String, List<ChatMessage>> _sharedMedia =
      <String, List<ChatMessage>>{};
  final Map<String, List<ChatMessage>> _topicSharedMedia =
      <String, List<ChatMessage>>{};
  final Map<String, int> _topicSharedMediaCounts = <String, int>{};
  String? _toastMessage;
  Timer? _toastTimer;
  Timer? _globalSearchTimer;
  DateTime? _lastTypingSent;
  int _nextPickReqId = 1;
  final List<String> _pendingAttachments = <String>[];
  bool _dragHoverActive = false;
  bool _infoPanelOpen = false;
  bool _drawerOpen = false;
  bool _inChatSearchOpen = false;
  String _inChatSearchQuery = '';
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
  static String _u64(int id) => BigInt.from(id).toUnsigned(64).toString();
  static int _parseInt(dynamic raw, [int fallback = 0]) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim()) ?? fallback;
    return fallback;
  }

  final Map<String, ui.Image> _streamFrames = <String, ui.Image>{};
  final Map<String, int> _streamRefCounts = <String, int>{};
  final Set<String> _decodingStreamFrames = <String>{};
  List<StickerSetItem> _stickerSets = const <StickerSetItem>[];
  List<StickerEntry> _favedStickers = const <StickerEntry>[];
  List<StickerEntry> _recentStickers = const <StickerEntry>[];
  List<SavedGifItem> _savedGifs = const <SavedGifItem>[];
  List<CustomEmojiSetItem> _customEmojiSets = const <CustomEmojiSetItem>[];
  EmojiStatusesData _emojiStatuses = EmojiStatusesData.empty;
  bool _emojiStatusesLoading = false;
  String _emojiStatusSearchQuery = '';
  String _emojiStatusSearchEmoticon = '';
  List<String> _emojiStatusSearchEmoticons = const <String>[];
  List<EmojiStatusEntryItem> _emojiStatusSearchResults =
      const <EmojiStatusEntryItem>[];
  bool _emojiStatusSearchLoading = false;
  int _selfEmojiStatusCollectibleId = 0;
  int _selfEmojiStatusUntil = 0;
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
  String _gifSearchQuery = '';
  String _gifSearchQueryId = '';
  String _gifSearchNextOffset = '';
  bool _gifSearchLoading = false;
  bool _gifSearchAppending = false;
  List<InlineGifResultItem> _gifSearchResults = const <InlineGifResultItem>[];
  VoiceRecordState _voiceRecord = const VoiceRecordState.idle();
  List<ChatFolderDetail> _foldersDetail = const <ChatFolderDetail>[];
  List<ContactPeerItem> _contacts = const <ContactPeerItem>[];
  List<SessionEntryItem> _sessions = const <SessionEntryItem>[];
  List<BlockedPeerItem> _blockedPeers = const <BlockedPeerItem>[];
  int _blockedTotal = 0;
  PrivacyTtlState _privacyTtl = const PrivacyTtlState.defaults();
  ProxiesState _proxies = const ProxiesState.initial();
  List<AccountEntryItem> _accounts = const <AccountEntryItem>[];
  CallStateInfo _callState = const CallStateInfo.inactive();
  StorageStatsInfo _storageStats = const StorageStatsInfo.zero();
  List<LanguageItem> _languages = const <LanguageItem>[];
  String _currentLanguageId = 'en';
  NotificationsState _notificationsState = const NotificationsState.defaults();
  List<ExperimentalOptionItem> _experimentalOptions =
      const <ExperimentalOptionItem>[];
  bool _experimentalChanged = false;
  Map<String, PrivacyRuleState> _privacyRules =
      const <String, PrivacyRuleState>{};
  CloudPasswordInfo _cloudPassword = const CloudPasswordInfo.initial();
  CloudPasswordResult? _lastCloudPasswordResult;
  int _cloudPasswordResultSeq = 0;
  LocalPasscodeState _passcodeState = const LocalPasscodeState.initial();
  PasscodeResult? _lastPasscodeResult;
  int _passcodeResultSeq = 0;
  NativeAuthState _nativeAuth = const NativeAuthState.initial();
  bool _addingAccount = false;
  StickerManagerState _stickerManager = const StickerManagerState.empty();
  String? _lastAddContactError;
  int _addContactSeq = 0;
  bool _lastAddContactOk = false;
  String _activeDraftText = '';
  int _activeDraftReplyId = 0;
  int _draftSyncSeq = 0;
  bool _draftPendingForActiveThread = false;
  ChatAdminState? _chatAdmin;
  final Map<String, List<ChatParticipantItem>> _chatParticipants =
      <String, List<ChatParticipantItem>>{};
  final Map<int, List<ScheduledMessageItem>> _scheduledMessages =
      <int, List<ScheduledMessageItem>>{};
  List<StorySourceItem> _storySources = const <StorySourceItem>[];
  final Map<int, List<StoryItem>> _peerStories = <int, List<StoryItem>>{};
  final Map<String, Uint8List> _storyMediaBytes = <String, Uint8List>{};
  final Set<String> _requestedStoryMedia = <String>{};
  GroupCallStateInfo _groupCallState = const GroupCallStateInfo.inactive();
  MediaDevicesState _mediaDevices = const MediaDevicesState.empty();
  PremiumStarsState _premiumStars = const PremiumStarsState.empty();
  final Map<int, List<StarGiftItem>> _starGifts = <int, List<StarGiftItem>>{};
  final Map<int, String> _starGiftsNextOffset = <int, String>{};
  final Map<int, int> _starGiftsTotalCount = <int, int>{};
  final Set<int> _starGiftsLoadingMore = <int>{};
  final Set<int> _starGiftsAppendPending = <int>{};
  static String _starGiftDedupKey(StarGiftItem g) {
    if (g.savedId.isNotEmpty) return 's:${g.savedId}';
    if (g.uniqueId != 0) return 'u:${formatUint64Id(g.uniqueId)}';
    if (g.id != 0) return 'g:${formatUint64Id(g.id)}:${g.date}:${g.number}';
    return 'r:${g.slug}:${g.title}:${g.date}';
  }

  List<StarGiftCatalogItem> _starGiftCatalog = const <StarGiftCatalogItem>[];
  ({bool ok, int peerId, int giftId, String error, int seq})?
      _lastGiftSendResult;
  final Map<int, AvailableReactionsState> _availableReactionsByPeer =
      <int, AvailableReactionsState>{};
  WalletState _walletState = const WalletState.empty();
  ({bool ok, int feeNano, String error, int seq})? _walletFeeEstimate;
  ({bool ok, String hash, String error, int seq})? _walletSendResult;
  List<String> _walletWordSuggestions = const <String>[];
  List<String> _walletRevealedPhrase = const <String>[];
  WalletStakingInfo? _walletStakingInfo;
  String _walletOnrampUrl = '';
  int _walletActionSeq = 0;
  List<StarGiftItem> _resaleStarGifts = const <StarGiftItem>[];
  bool _resaleStarGiftsHasMore = false;
  String _resaleStarGiftsNextOffset = '';
  bool _resaleAppendNext = false;
  StarGiftUpgradePreview? _starGiftUpgradePreview;
  List<StarGiftAuctionState> _activeStarGiftAuctions =
      const <StarGiftAuctionState>[];
  StarGiftAuctionState? _starGiftAuctionState;
  List<StarGiftItem> _craftEligibleGifts = const <StarGiftItem>[];
  final Map<int, List<StarGiftCollectionItem>> _starGiftCollections =
      <int, List<StarGiftCollectionItem>>{};
  int _starGiftActionSeq = 0;
  List<PremiumGiftOptionItem> _premiumGiftOptions =
      const <PremiumGiftOptionItem>[];
  GiftCodeInfo? _giftCodeInfo;
  GiveawayInfoData? _giveawayInfo;
  List<StarsOptionItem> _starsTopupOptions = const <StarsOptionItem>[];
  List<StarsOptionItem> _starsGiftOptions = const <StarsOptionItem>[];
  StarsRevenueStatsData? _starsRevenueStats;
  int _starsWithdrawalSeq = 0;
  List<StarSubscriptionItem> _starsSubscriptions =
      const <StarSubscriptionItem>[];
  List<StarsTransactionItem> _starsTransactionsPage =
      const <StarsTransactionItem>[];
  String _starsTransactionsFilter = '';
  String _starsTransactionsNextOffset = '';
  bool _starsTransactionsAllLoaded = false;
  bool _starsTransactionsLoading = false;
  bool _starsTransactionsAppend = false;
  List<StarsAffiliateProgramItem> _affiliatePrograms =
      const <StarsAffiliateProgramItem>[];
  String _affiliateMode = '';
  bool _affiliateLoading = false;
  bool _affiliateAppend = false;
  final Map<int, List<SendAsPeerItem>> _sendAsPeersByPeer =
      <int, List<SendAsPeerItem>>{};
  final Map<int, int> _sendAsChosenByPeer = <int, int>{};
  List<MessageReadParticipantItem> _readParticipants =
      const <MessageReadParticipantItem>[];
  bool _readParticipantsLoading = false;
  PaymentFormData? _paymentForm;
  PaymentReceiptData? _paymentReceipt;
  int _economyActionSeq = 0;
  final Map<int, BoostsState> _boostsByPeer = <int, BoostsState>{};
  String _globalSearchTab = 'all';
  String _globalSearchQuery = '';
  List<GlobalSearchMessageItem> _globalSearchTabbedItems =
      const <GlobalSearchMessageItem>[];
  bool _globalSearchLoading = false;
  bool _globalSearchHasMore = false;
  int _globalSearchNextRate = 0;
  int _globalSearchNextPeerId = 0;
  int _globalSearchNextMsgId = 0;
  String _globalSearchError = '';
  ChatExportProgress _exportProgress = const ChatExportProgress.idle();
  final Map<String, String> _translatedMessages = <String, String>{};
  final Map<String, String> _chatTranslatedMessages = <String, String>{};
  final Map<int, bool> _chatTranslationEnabled = <int, bool>{};
  VideoViewerState _videoViewerState = const VideoViewerState.inactive();
  AudioPlayerState _audioPlayerState = const AudioPlayerState.stopped();
  int _readInboxMaxId = 0;
  int _inboxReadTillId = 0;
  int _firstUnreadMsgId = 0;
  final Map<String, List<PollVoterItem>> _pollVoters =
      <String, List<PollVoterItem>>{};
  bool _inlineBotAppending = false;
  InlineBotResultsState _inlineBotResults =
      const InlineBotResultsState.empty();
  FolderInviteInfo? _folderInviteInfo;
  int _exportedFolderLinkSeq = 0;
  int _folderLinkJoinSeq = 0;
  List<SavedSublistItem> _savedSublists = const <SavedSublistItem>[];
  int _activeSavedSublistPeerId = 0;
  bool _archiveAndMute = false;
  List<ScreenSourceItem> _screenSources = const <ScreenSourceItem>[];
  List<CallHistoryItem> _callHistory = const <CallHistoryItem>[];
  bool _callHistoryLoading = false;
  bool _callHistoryHasMore = false;
  int _callHistoryNextOffsetId = 0;
  StoryVideoState _storyVideoState = const StoryVideoState.inactive();
  List<StoryItem> _storyArchive = const <StoryItem>[];
  List<StoryItem> _storySavedProfile = const <StoryItem>[];
  StoryStealthState _storyStealthState = const StoryStealthState.inactive();
  StoryViewsData? _storyViews;
  List<AdminLogEventItem> _adminLogEvents = const <AdminLogEventItem>[];
  List<JoinRequestItem> _joinRequests = const <JoinRequestItem>[];
  List<int> _forumDefaultIcons = const <int>[];
  final Map<int, List<SimilarChannelItem>> _similarChannels =
      <int, List<SimilarChannelItem>>{};
  ChannelStatsData? _channelStats;
  Map<String, dynamic>? _lastWebappEvent;
  AyuStats _ayuStats = const AyuStats.empty();
  bool _isWindowMaximized = false;
  int _popoutPeerId = 0;
  InstantViewPage _instantViewPage = const InstantViewPage.empty();
  ExportProgressState _dataExportProgress = const ExportProgressState.idle();
  StorageStatsData _detailedStorageStats = const StorageStatsData.empty();
  final Map<int, ProxyPingResult> _proxyPingResults =
      <int, ProxyPingResult>{};
  List<ConnectedWebsiteItem> _connectedWebsites =
      const <ConnectedWebsiteItem>[];
  SensitiveContentState _sensitiveContentState =
      const SensitiveContentState.initial();
  GlobalPrivacyState _globalPrivacyState = const GlobalPrivacyState.initial();
  PasskeysStateData _passkeysState = const PasskeysStateData.initial();
  BusinessStateData _businessState = const BusinessStateData.initial();
  SpellcheckStateData _spellcheckState = const SpellcheckStateData.initial();
  List<HotkeyItem> _hotkeysList = const <HotkeyItem>[];
  List<AyuPeerOverrideItem> _ayuPeerOverrides =
      const <AyuPeerOverrideItem>[];

  // Phase 2 state

  MessageReactionsListState _reactionsList =
      const MessageReactionsListState.empty();
  bool _reactionsListLoading = false;
  bool _reactionsListAppend = false;
  StickerSetPreviewState? _stickerSetPreview;
  bool _stickerSetPreviewLoading = false;
  List<StickerSetSearchResultItem> _stickerSearchResults =
      const <StickerSetSearchResultItem>[];
  String _stickerSearchQuery = '';
  bool _stickerSearchLoading = false;
  List<MessageEffectItem> _availableEffects = const <MessageEffectItem>[];
  List<SavedReactionTagItem> _savedReactionTags =
      const <SavedReactionTagItem>[];
  final Map<int, List<SavedReactionTagItem>> _savedReactionTagsBySublist =
      <int, List<SavedReactionTagItem>>{};
  List<ChatMessage> _savedTagSearchMessages = const <ChatMessage>[];
  bool _savedTagHasMore = false;
  bool _savedTagSearchLoading = false;
  int _savedTagNextOffsetId = 0;
  bool _savedTagSearchAppend = false;
  int _savedTagQuerySublistPeerId = 0;
  String _savedTagQueryEmoji = '';
  int _savedTagQueryDocId = 0;
  ReplyKeyboardRich _replyKeyboardRich = const ReplyKeyboardRich.empty();
  SaveMediaBatchResult? _lastBatchSaveResult;

  // Phase 3 state

  ChangePhoneState _changePhoneState = const ChangePhoneState.initial();
  final Map<int, List<UsernameItem>> _usernamesByPeer =
      <int, List<UsernameItem>>{};
  PeerColorsPaletteState _peerColorsPalette =
      const PeerColorsPaletteState.empty();
  PeerInfo? _selfProfile;
  List<SavedRingtoneItem> _savedRingtones = const <SavedRingtoneItem>[];
  LoginEmailState _loginEmailState = const LoginEmailState.initial();
  String _groupCallInviteLink = '';
  final List<InAppNotificationItem> _inAppNotifications =
      <InAppNotificationItem>[];
  final Map<String, Timer> _inAppNotificationTimers = <String, Timer>{};
  final List<Timer> _delayedInAppTimers = <Timer>[];
  final ValueNotifier<double> micTestLevel = ValueNotifier<double>(0.0);
  List<DownloadEntryItem> _downloads = const <DownloadEntryItem>[];
  List<AyuRegexFilterItem> _ayuRegexFilters = const <AyuRegexFilterItem>[];
  List<({AyuRegexFilterItem item, RegExp? regex})> _compiledAyuFilters =
      const <({AyuRegexFilterItem item, RegExp? regex})>[];
  bool _ayuSpyEnabled = false;
  List<AyuSpyLogItem> _ayuSpyLog = const <AyuSpyLogItem>[];
  final Map<String, int> _pinnedTotalCountByKey = <String, int>{};
  final Map<int, List<BotCommandItem>> _botCommandsByPeer =
      <int, List<BotCommandItem>>{};
  final Map<String, List<EditHistoryEntry>> _editHistory =
      <String, List<EditHistoryEntry>>{};
  List<RegExp> _compiledFilters = const <RegExp>[];
  bool _showFilteredMessages = false;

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

  void _emitListeners() => notifyListeners();

  void _onPerformancePolicyChanged() {
    if (_disposed) {
      return;
    }
    _trimCustomEmojiCache(
      PerformanceController.instance.policy.maxCustomEmojiCache,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    PerformanceController.instance.removeListener(_onPerformancePolicyChanged);
    _toastTimer?.cancel();
    _globalSearchTimer?.cancel();
    _saveTimer?.cancel();
    StartupSnapshot.cancelPendingSave();
    _clearInAppNotifications();
    for (final key in _streamRefCounts.keys.toList()) {
      bridge.stopMediaStream(key);
    }
    _streamRefCounts.clear();
    for (final img in _streamFrames.values) {
      img.dispose();
    }
    _streamFrames.clear();
    TextureRegistry.instance.clear();
    for (final img in _customEmojiFrames.values) {
      img.dispose();
    }
    _customEmojiFrames.clear();
    _blurTrimTimer?.cancel();
    _imageDisposeFallbackTimer?.cancel();
    for (final img in _pendingImageDisposals) {
      img.dispose();
    }
    _pendingImageDisposals.clear();
    windowActiveNotifier.dispose();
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
}
