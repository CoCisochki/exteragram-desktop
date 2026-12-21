import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

const int _kEventPong = 1;
const int _kEventJson = 2;
const int _kEventMediaBytes = 3;

class BridgePong {
  const BridgePong({
    required this.seq,
    required this.clientTsUs,
    required this.qtTsUs,
    required this.receivedTsUs,
    required this.onMainThread,
    required this.qtVersion,
    required this.platformName,
  });

  final int seq;
  final int clientTsUs;
  final int qtTsUs;
  final int receivedTsUs;
  final bool onMainThread;
  final String qtVersion;
  final String platformName;
}

class BridgeJsonEvent {
  const BridgeJsonEvent(this.kind, this.payload);

  final String kind;
  final Map<String, dynamic> payload;
}

class BridgeMediaEvent {
  const BridgeMediaEvent(this.key, this.bytes);

  final String key;
  final Uint8List bytes;
}

typedef _InitDartApiDLNative = IntPtr Function(Pointer<Void>);
typedef _InitDartApiDLDart = int Function(Pointer<Void>);

typedef _RegisterPortNative = Void Function(Int64);
typedef _RegisterPortDart = void Function(int);

typedef _VoidCallNative = Void Function();
typedef _VoidCallDart = void Function();

typedef _PingNative = Void Function(Uint64, Int64);
typedef _PingDart = void Function(int, int);

typedef _Int32CallNative = Void Function(Int32);
typedef _Int32CallDart = void Function(int);

typedef _SelectFolderNative = Void Function(Int32, Int32);
typedef _SelectFolderDart = void Function(int, int);

typedef _SetSearchNative = Void Function(Pointer<Utf8>);
typedef _SetSearchDart = void Function(Pointer<Utf8>);

typedef _SetSearchInt32Native = Void Function(Pointer<Utf8>, Int32);
typedef _SetSearchInt32Dart = void Function(Pointer<Utf8>, int);

typedef _Int64CallNative = Void Function(Int64);
typedef _Int64CallDart = void Function(int);

typedef _Uint64CallNative = Void Function(Uint64);
typedef _Uint64CallDart = void Function(int);

typedef _SendTextNative = Void Function(Int64, Pointer<Utf8>, Int64);
typedef _SendTextDart = void Function(int, Pointer<Utf8>, int);

typedef _DeleteMsgNative = Void Function(Int64, Int64, Int32);
typedef _DeleteMsgDart = void Function(int, int, int);

typedef _ReqAvatarNative = Void Function(Int64, Int32);
typedef _ReqAvatarDart = void Function(int, int);

typedef _ReqPhotoNative = Void Function(Int64, Int64, Int32);
typedef _ReqPhotoDart = void Function(int, int, int);

typedef _SetCoreSettingNative = Void Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _SetCoreSettingDart = void Function(Pointer<Utf8>, Pointer<Utf8>);

typedef _EditMessageNative = Void Function(Int64, Int64, Pointer<Utf8>);
typedef _EditMessageDart = void Function(int, int, Pointer<Utf8>);

typedef _ForwardMessageNative = Void Function(Int64, Int64, Int64);
typedef _ForwardMessageDart = void Function(int, int, int);

typedef _PinMessageNative = Void Function(Int64, Int64, Int32, Int32);
typedef _PinMessageDart = void Function(int, int, int, int);

typedef _Int64Int32Native = Void Function(Int64, Int32);
typedef _Int64Int32Dart = void Function(int, int);

typedef _SendFileNative = Void Function(
    Int64, Pointer<Utf8>, Pointer<Utf8>, Int32, Int64);
typedef _SendFileDart = void Function(
    int, Pointer<Utf8>, Pointer<Utf8>, int, int);

typedef _PairInt64Native = Void Function(Int64, Int64);
typedef _PairInt64Dart = void Function(int, int);

typedef _LoadStarGiftsPagedNative = Void Function(
    Uint64, Pointer<Utf8>, Int32, Int32);
typedef _LoadStarGiftsPagedDart = void Function(
    int, Pointer<Utf8>, int, int);

typedef _VoiceSeekNative = Void Function(Int64, Int64, Double);
typedef _VoiceSeekDart = void Function(int, int, double);

typedef _SearchChatNative = Void Function(Int64, Pointer<Utf8>, Int64);
typedef _SearchChatDart = void Function(int, Pointer<Utf8>, int);

typedef _VoidCall2Native = Void Function();
typedef _VoidCall2Dart = void Function();

typedef _StartMediaStreamNative = Void Function(
    Pointer<Utf8>, Int64, Int64, Int64, Int32, Int32);
typedef _StartMediaStreamDart = void Function(
    Pointer<Utf8>, int, int, int, int, int);

typedef _VoiceRecordStopNative = Void Function(Int64, Int64, Int32);
typedef _VoiceRecordStopDart = void Function(int, int, int);

typedef _PairInt32Native = Void Function(Int32, Int32);
typedef _PairInt32Dart = void Function(int, int);

typedef _CreateTopicNative = Void Function(Int64, Pointer<Utf8>, Int32, Int64);
typedef _CreateTopicDart = void Function(int, Pointer<Utf8>, int, int);

typedef _EditTopicNative = Void Function(Int64, Int64, Pointer<Utf8>);
typedef _EditTopicDart = void Function(int, int, Pointer<Utf8>);

typedef _PinTopicNative = Void Function(Int64, Int64, Int32);
typedef _PinTopicDart = void Function(int, int, int);

typedef _LoadParticipantsNative = Void Function(
    Int64, Pointer<Utf8>, Pointer<Utf8>);
typedef _LoadParticipantsDart = void Function(
    int, Pointer<Utf8>, Pointer<Utf8>);

typedef _VotePollNative = Void Function(Int64, Int64, Pointer<Utf8>);
typedef _VotePollDart = void Function(int, int, Pointer<Utf8>);

typedef _SendScheduledTextNative = Void Function(
    Int64, Pointer<Utf8>, Int64, Int64);
typedef _SendScheduledTextDart = void Function(
    int, Pointer<Utf8>, int, int);

typedef _SaveDraftNative = Void Function(Int64, Pointer<Utf8>, Int64, Int64);
typedef _SaveDraftDart = void Function(int, Pointer<Utf8>, int, int);

typedef _ReactStoryNative = Void Function(Int64, Int32, Pointer<Utf8>);
typedef _ReactStoryDart = void Function(int, int, Pointer<Utf8>);

typedef _GlobalSearchTabbedNative = Void Function(
    Pointer<Utf8>, Pointer<Utf8>, Int32, Int64, Int64);
typedef _GlobalSearchTabbedDart = void Function(
    Pointer<Utf8>, Pointer<Utf8>, int, int, int);

typedef _ExportChatNative = Void Function(Int64, Pointer<Utf8>, Int32);
typedef _ExportChatDart = void Function(int, Pointer<Utf8>, int);

typedef _OpenWebAppNative = Void Function(
    Int64, Int64, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>);
typedef _OpenWebAppDart = void Function(
    int, int, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>);

typedef _OpenMainWebAppNative = Void Function(
    Int64, Int64, Pointer<Utf8>, Pointer<Utf8>);
typedef _OpenMainWebAppDart = void Function(
    int, int, Pointer<Utf8>, Pointer<Utf8>);

typedef _ApplyBoostNative = Void Function(Int64, Pointer<Utf8>);
typedef _ApplyBoostDart = void Function(int, Pointer<Utf8>);

typedef _SendTextEntitiesNative = Void Function(
    Int64, Pointer<Utf8>, Pointer<Utf8>, Int64);
typedef _SendTextEntitiesDart = void Function(
    int, Pointer<Utf8>, Pointer<Utf8>, int);

typedef _SearchGifsNative = Void Function(
    Pointer<Utf8>, Pointer<Utf8>, Int64);
typedef _SearchGifsDart = void Function(
    Pointer<Utf8>, Pointer<Utf8>, int);

typedef _SendInlineGifNative = Void Function(
    Int64, Pointer<Utf8>, Pointer<Utf8>, Int64);
typedef _SendInlineGifDart = void Function(
    int, Pointer<Utf8>, Pointer<Utf8>, int);

typedef _ForwardMessagesBatchNative = Void Function(
    Uint64, Pointer<Utf8>, Uint64, Bool, Pointer<Utf8>);
typedef _ForwardMessagesBatchDart = void Function(
    int, Pointer<Utf8>, int, bool, Pointer<Utf8>);

typedef _SendStarGiftNative = Void Function(
    Uint64, Uint64, Pointer<Utf8>, Bool, Bool);
typedef _SendStarGiftDart = void Function(
    int, int, Pointer<Utf8>, bool, bool);

typedef _ManageStarGiftNative = Void Function(
    Uint64, Pointer<Utf8>, Pointer<Utf8>);
typedef _ManageStarGiftDart = void Function(
    int, Pointer<Utf8>, Pointer<Utf8>);

typedef _WalletTxNative = Void Function(
    Pointer<Utf8>, Int64, Pointer<Utf8>);
typedef _WalletTxDart = void Function(
    Pointer<Utf8>, int, Pointer<Utf8>);

typedef _VideoViewerOpenNative = Void Function(Uint64, Int64, Uint64);
typedef _VideoViewerOpenDart = void Function(int, int, int);

typedef _VideoViewerControlNative = Void Function(Pointer<Utf8>, Double);
typedef _VideoViewerControlDart = void Function(Pointer<Utf8>, double);

typedef _DoubleCallNative = Void Function(Double);
typedef _DoubleCallDart = void Function(double);

typedef _Uint64Int64Native = Void Function(Uint64, Int64);
typedef _Uint64Int64Dart = void Function(int, int);

typedef _SendMediaAdvancedNative = Void Function(
  Uint64,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Bool,
  Bool,
  Int32,
  Bool,
  Bool,
  Int32,
  Int64,
  Int64,
);
typedef _SendMediaAdvancedDart = void Function(
  int,
  Pointer<Utf8>,
  Pointer<Utf8>,
  bool,
  bool,
  int,
  bool,
  bool,
  int,
  int,
  int,
);

typedef _SendMessageExNative = Void Function(
  Uint64,
  Pointer<Utf8>,
  Int64,
  Int64,
  Pointer<Utf8>,
  Int32,
  Bool,
  Int32,
  Bool,
  Bool,
);
typedef _SendMessageExDart = void Function(
  int,
  Pointer<Utf8>,
  int,
  int,
  Pointer<Utf8>,
  int,
  bool,
  int,
  bool,
  bool,
);

typedef _ToggleTodoItemNative = Void Function(Uint64, Int64, Int32, Bool);
typedef _ToggleTodoItemDart = void Function(int, int, int, bool);

typedef _LoadPollVotersNative = Void Function(Uint64, Int64, Pointer<Utf8>);
typedef _LoadPollVotersDart = void Function(int, int, Pointer<Utf8>);

typedef _QueryInlineBotNative = Void Function(
  Uint64,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
);
typedef _QueryInlineBotDart = void Function(
  int,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
);

typedef _SendInlineResultNative = Void Function(
  Uint64,
  Uint64,
  Uint64,
  Pointer<Utf8>,
  Int64,
  Int64,
);
typedef _SendInlineResultDart = void Function(
  int,
  int,
  int,
  Pointer<Utf8>,
  int,
  int,
);

typedef _SearchChatMessagesExNative = Void Function(
  Uint64,
  Pointer<Utf8>,
  Uint64,
  Int32,
  Int32,
);
typedef _SearchChatMessagesExDart = void Function(
  int,
  Pointer<Utf8>,
  int,
  int,
  int,
);

typedef _TranslateChatNative = Void Function(Uint64, Pointer<Utf8>, Bool);
typedef _TranslateChatDart = void Function(int, Pointer<Utf8>, bool);

typedef _PinDialogInFolderNative = Void Function(Uint64, Int32, Bool);
typedef _PinDialogInFolderDart = void Function(int, int, bool);

typedef _ExportFolderLinkNative = Void Function(Int32, Pointer<Utf8>);
typedef _ExportFolderLinkDart = void Function(int, Pointer<Utf8>);

typedef _BoolCallNative = Void Function(Bool);
typedef _BoolCallDart = void Function(bool);

typedef _Int32PtrUtf8Native = Void Function(Int32, Pointer<Utf8>);
typedef _Int32PtrUtf8Dart = void Function(int, Pointer<Utf8>);

typedef _StoryVideoControlNative = Void Function(
    Int64, Int32, Pointer<Utf8>, Int32);
typedef _StoryVideoControlDart = void Function(int, int, Pointer<Utf8>, int);

typedef _LoadAdminLogNative = Void Function(
    Int64, Pointer<Utf8>, Int32, Int64);
typedef _LoadAdminLogDart = void Function(int, Pointer<Utf8>, int, int);

typedef _ProcessJoinRequestNative = Void Function(
    Int64, Int64, Pointer<Utf8>, Int32, Int32);
typedef _ProcessJoinRequestDart = void Function(
    int, int, Pointer<Utf8>, int, int);

typedef _LoadResaleStarGiftsNative = Void Function(
    Uint64, Pointer<Utf8>, Int32, Int32, Pointer<Utf8>);
typedef _LoadResaleStarGiftsDart = void Function(
    int, Pointer<Utf8>, int, int, Pointer<Utf8>);

typedef _BuyResaleStarGiftNative = Void Function(
    Pointer<Utf8>, Int64, Int32, Pointer<Utf8>, Int32);
typedef _BuyResaleStarGiftDart = void Function(
    Pointer<Utf8>, int, int, Pointer<Utf8>, int);

typedef _UpdateStarGiftPriceNative = Void Function(
    Pointer<Utf8>, Int64, Int32);
typedef _UpdateStarGiftPriceDart = void Function(
    Pointer<Utf8>, int, int);

typedef _UpgradeStarGiftNative = Void Function(Pointer<Utf8>, Int32, Int32);
typedef _UpgradeStarGiftDart = void Function(Pointer<Utf8>, int, int);

typedef _TransferStarGiftNative = Void Function(
    Pointer<Utf8>, Int64, Int32);
typedef _TransferStarGiftDart = void Function(Pointer<Utf8>, int, int);

typedef _WearStarGiftNative = Void Function(Uint64, Pointer<Utf8>);
typedef _WearStarGiftDart = void Function(int, Pointer<Utf8>);

typedef _GiftPremiumStarsNative = Void Function(
    Int64, Int32, Pointer<Utf8>);
typedef _GiftPremiumStarsDart = void Function(int, int, Pointer<Utf8>);

typedef _WithdrawStarsRevenueNative = Void Function(
    Int64, Int32, Int64, Pointer<Utf8>);
typedef _WithdrawStarsRevenueDart = void Function(
    int, int, int, Pointer<Utf8>);

typedef _PtrUtf8Int64Native = Void Function(Pointer<Utf8>, Int64);
typedef _PtrUtf8Int64Dart = void Function(Pointer<Utf8>, int);

typedef _Uint64Int32Native = Void Function(Uint64, Int32);
typedef _Uint64Int32Dart = void Function(int, int);

typedef _Int64PtrUtf8Native = Void Function(Int64, Pointer<Utf8>);
typedef _Int64PtrUtf8Dart = void Function(int, Pointer<Utf8>);

typedef _Int64TwoPtrUtf8Native = Void Function(
    Int64, Pointer<Utf8>, Pointer<Utf8>);
typedef _Int64TwoPtrUtf8Dart = void Function(
    int, Pointer<Utf8>, Pointer<Utf8>);

typedef _LoadMessageReactionsListNative = Void Function(
    Uint64, Int64, Pointer<Utf8>, Uint64, Pointer<Utf8>);
typedef _LoadMessageReactionsListDart = void Function(
    int, int, Pointer<Utf8>, int, Pointer<Utf8>);

typedef _LoadStickerSetPreviewNative = Void Function(
    Uint64, Uint64, Pointer<Utf8>);
typedef _LoadStickerSetPreviewDart = void Function(
    int, int, Pointer<Utf8>);

typedef _ToggleStickerSetInstalledNative = Void Function(
    Uint64, Uint64, Int32);
typedef _ToggleStickerSetInstalledDart = void Function(
    int, int, int);

typedef _SendMessageWithEffectNative = Void Function(
    Uint64, Pointer<Utf8>, Int64, Uint64);
typedef _SendMessageWithEffectDart = void Function(
    int, Pointer<Utf8>, int, int);

typedef _SearchSavedByTagNative = Void Function(
    Uint64, Pointer<Utf8>, Uint64, Int64, Int32);
typedef _SearchSavedByTagDart = void Function(
    int, Pointer<Utf8>, int, int, int);

typedef _SaveMediaBatchNative = Void Function(
    Uint64, Pointer<Utf8>, Pointer<Utf8>);
typedef _SaveMediaBatchDart = void Function(
    int, Pointer<Utf8>, Pointer<Utf8>);

typedef _RepostStoryNative = Void Function(
    Uint64, Int32, Pointer<Utf8>, Pointer<Utf8>, Int32, Int32);
typedef _RepostStoryDart = void Function(
    int, int, Pointer<Utf8>, Pointer<Utf8>, int, int);

typedef _TwoPtrUtf8Native = Void Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _TwoPtrUtf8Dart = void Function(Pointer<Utf8>, Pointer<Utf8>);

class NativeBridge {
  NativeBridge() {
    _bind();
  }

  final Stopwatch _clock = Stopwatch()..start();
  final StreamController<BridgePong> _pongController =
      StreamController<BridgePong>.broadcast();
  final StreamController<BridgeJsonEvent> _jsonController =
      StreamController<BridgeJsonEvent>.broadcast();
  final StreamController<BridgeMediaEvent> _mediaController =
      StreamController<BridgeMediaEvent>.broadcast();

  ReceivePort? _receivePort;
  StreamSubscription<dynamic>? _receiveSub;
  int _nextSeq = 1;

  bool _connected = false;
  bool get isConnected => _connected;

  Stream<BridgePong> get pongStream => _pongController.stream;
  Stream<BridgeJsonEvent> get jsonStream => _jsonController.stream;
  Stream<BridgeMediaEvent> get mediaStream => _mediaController.stream;

  _VoidCallDart? _unregisterPort;
  _PingDart? _ping;
  _VoidCallDart? _windowStartDrag;
  _Int32CallDart? _windowStartResize;
  _VoidCallDart? _windowMinimize;
  _VoidCallDart? _windowToggleMaximize;
  _VoidCallDart? _windowClose;

  _VoidCallDart? _requestInitialState;
  _SelectFolderDart? _selectFolder;
  _VoidCallDart? _loadMoreDialogs;
  _SetSearchDart? _setDialogSearch;
  _Int64CallDart? _openChat;
  _Int64CallDart? _loadOlderMessages;
  _Int64CallDart? _markChatRead;
  _SendTextDart? _sendText;
  _DeleteMsgDart? _deleteMessage;
  _ReqAvatarDart? _requestAvatar;
  _ReqPhotoDart? _requestPhoto;
  _SetCoreSettingDart? _setCoreSetting;

  _EditMessageDart? _editMessage;
  _ForwardMessageDart? _forwardMessage;
  _PinMessageDart? _pinMessage;
  _EditMessageDart? _toggleReaction;
  _Int64Int32Dart? _setPeerMuted;
  _Int64Int32Dart? _pickFile;
  _Int64CallDart? _pasteClipboardImage;
  _SendFileDart? _sendFile;
  _PairInt64Dart? _requestSticker;
  _PairInt64Dart? _downloadMedia;
  _PairInt64Dart? _saveMediaToDownloads;
  _PairInt64Dart? _voicePlayPause;
  _VoiceSeekDart? _voiceSeek;
  _SetSearchDart? _globalSearch;
  _SearchChatDart? _searchChatMessages;
  _SearchChatDart? _loadSharedMedia;

  _SetSearchDart? _setAyuSettings;
  _PairInt64Dart? _getEditHistory;
  _VoidCall2Dart? _getAyuStats;
  _VoidCall2Dart? _clearAyuMediaCache;
  _Int64CallDart? _markPeerReadExplicit;
  _Int64CallDart? _sendTyping;

  _VoidCall2Dart? _loadStickers;
  _Int64CallDart? _requestDocThumb;
  _ForwardMessageDart? _sendSticker;
  _ForwardMessageDart? _sendGif;
  _SendTextDart? _sendDice;
  _StartMediaStreamDart? _startMediaStream;
  _SetSearchDart? _stopMediaStream;
  _Int64Int32Dart? _requestCustomEmoji;
  _Int64CallDart? _voiceRecordStart;
  _VoiceRecordStopDart? _voiceRecordStop;
  _SendTextEntitiesDart? _sendTextEntities;
  _SearchGifsDart? _searchGifs;
  _SendInlineGifDart? _sendInlineGif;

  _VoidCall2Dart? _loadFolders;
  _SetSearchDart? _saveFolder;
  _Int32CallDart? _deleteFolder;
  _SetSearchDart? _updateProfile;
  _VoidCall2Dart? _loadContacts;
  _SetSearchDart? _createGroup;
  _SetSearchDart? _createChannel;
  _VoidCall2Dart? _loadPrivacy;
  _SetSearchDart? _terminateSession;
  _Int64Int32Dart? _setPeerBlocked;
  _PairInt32Dart? _setGlobalTtl;
  _VoidCall2Dart? _loadProxies;
  _SetSearchDart? _saveProxy;
  _Int32CallDart? _deleteProxy;
  _EditMessageDart? _translateMessage;
  _VoidCall2Dart? _loadAccounts;
  _Int32CallDart? _switchAccount;
  _Int64Int32Dart? _startCall;
  _SetSearchDart? _callAction;
  _VoidCall2Dart? _loadStorage;
  _VoidCall2Dart? _clearStorage;
  _VoidCall2Dart? _loadLanguages;
  _SetSearchDart? _setLanguage;
  _Int64CallDart? _loadForumTopics;
  _PairInt64Dart? _openForumTopic;
  _VoidCall2Dart? _logout;
  _SetSearchDart? _uploadProfilePhoto;
  _VoidCall2Dart? _clearProfilePhoto;
  _VoidCall2Dart? _loadNotifications;
  _SetSearchDart? _setNotificationSetting;
  _VoidCall2Dart? _loadExperimental;
  _SetSearchInt32Dart? _setExperimental;
  _VoidCall2Dart? _loadPrivacyRules;
  _SetSearchDart? _setPrivacyRule;
  _VoidCall2Dart? _loadCloudPassword;
  _SetSearchDart? _setCloudPassword;
  _SetSearchDart? _confirmCloudEmail;
  _VoidCall2Dart? _resendCloudEmail;
  _Int32CallDart? _resetCloudPassword;
  _VoidCall2Dart? _loadPasscodeState;
  _SetCoreSettingDart? _setLocalPasscode;
  _VoidCall2Dart? _lockPasscode;
  _SetSearchDart? _unlockPasscode;
  _VoidCall2Dart? _authStartQr;
  _SetSearchDart? _authSendPhone;
  _SetSearchDart? _authSendCode;
  _VoidCall2Dart? _authResendCode;
  _SetSearchDart? _authSendPassword;
  _VoidCall2Dart? _authCancel;
  _VoidCall2Dart? _loadStickerManager;
  _SetSearchDart? _stickerSetAction;
  _SetSearchDart? _addContact;
  _CreateTopicDart? _createForumTopic;
  _EditTopicDart? _editForumTopic;
  _PinTopicDart? _pinForumTopic;
  _PairInt64Dart? _deleteForumTopic;
  _Int64CallDart? _loadChatAdmin;
  _SetSearchDart? _updateChatAdmin;
  _LoadParticipantsDart? _loadChatParticipants;
  _VoidCall2Dart? _loadPremiumStars;
  _Int64CallDart? _loadStarGifts;
  _Int64CallDart? _loadBoosts;
  _ApplyBoostDart? _applyBoost;
  _GlobalSearchTabbedDart? _globalSearchTabbed;
  _ExportChatDart? _exportChat;
  _VoidCall2Dart? _cancelExportChat;
  _OpenWebAppDart? _openWebApp;
  _OpenMainWebAppDart? _openMainWebApp;
  _SetSearchDart? _createPoll;
  _VotePollDart? _votePoll;
  _PairInt64Dart? _closePoll;
  _PairInt64Dart? _reloadPoll;
  _Int64CallDart? _loadScheduled;
  _PairInt64Dart? _sendScheduledNow;
  _PairInt64Dart? _deleteScheduled;
  _SendScheduledTextDart? _sendScheduledText;
  _SaveDraftDart? _saveDraft;
  _PairInt64Dart? _openDiscussion;
  _SendFileDart? _sendAlbum;
  _PairInt64Dart? _jumpToMessage;
  _Int64CallDart? _loadNewerMessages;
  _Int64CallDart? _loadPinnedMessages;
  _Int64Int32Dart? _pinDialog;
  _Int64Int32Dart? _archiveDialog;
  _Int64Int32Dart? _markDialogUnread;
  _Int64Int32Dart? _clearChatHistory;
  _Int64Int32Dart? _deleteOrLeaveChat;
  _Int64CallDart? _joinPeer;
  _SetSearchDart? _resolveUsername;
  _EditMessageDart? _pressCallbackButton;
  _Int32CallDart? _loadStories;
  _Int64CallDart? _openPeerStories;
  _Int64Int32Dart? _markStoryRead;
  _ReactStoryDart? _reactStory;
  _Int64Int32Dart? _requestStoryMedia;
  _VoidCall2Dart? _loadMediaDevices;
  _SetCoreSettingDart? _setMediaDevice;
  _Int32CallDart? _callToggleCamera;
  _Int32CallDart? _callSetVolume;
  _Int64CallDart? _joinGroupCall;
  _SetSearchDart? _groupCallAction;
  _Uint64CallDart? _loadPeerInfo;
  _Uint64CallDart? _loadCommonGroups;
  _SetSearchDart? _encodeQr;
  _Uint64CallDart? _loadAvailableReactions;
  _ForwardMessagesBatchDart? _forwardMessagesBatch;
  _VoidCall2Dart? _loadStarGiftCatalog;
  _SendStarGiftDart? _sendStarGift;
  _ManageStarGiftDart? _manageStarGift;
  _VoidCall2Dart? _loadWalletState;
  _WalletTxDart? _walletEstimateFee;
  _WalletTxDart? _walletSend;
  _VoidCall2Dart? _openNativeWallet;
  _VideoViewerOpenDart? _videoViewerOpen;
  _VideoViewerControlDart? _videoViewerControl;
  _DoubleCallDart? _playerSetSpeed;
  _Int32CallDart? _playerNextPrev;
  _Uint64Int64Dart? _transcribeVoice;
  _SendMediaAdvancedDart? _sendMediaAdvanced;
  _SendMessageExDart? _sendMessageEx;
  _ToggleTodoItemDart? _toggleTodoItem;
  _LoadPollVotersDart? _loadPollVoters;
  _Uint64Int64Dart? _unlockPaidMedia;
  _QueryInlineBotDart? _queryInlineBot;
  _SendInlineResultDart? _sendInlineResult;
  _SearchChatMessagesExDart? _searchChatMessagesEx;
  _TranslateChatDart? _translateChat;
  _PinDialogInFolderDart? _pinDialogInFolder;
  _SetSearchDart? _reorderFolders;
  _ExportFolderLinkDart? _exportFolderLink;
  _SetSearchDart? _checkFolderLink;
  _SetSearchDart? _joinFolderLink;
  _VoidCall2Dart? _loadSavedSublists;
  _BoolCallDart? _setArchiveAndMute;
  _VoidCall2Dart? _loadScreenSources;
  _Int32PtrUtf8Dart? _callToggleScreenShare;
  _PairInt32Dart? _loadCallHistory;
  _PairInt32Dart? _setCallAudioPrefs;
  _StoryVideoControlDart? _storyVideoControl;
  _Int64Int32Dart? _loadStoryArchive;
  _VoidCall2Dart? _activateStoryStealth;
  _ReactStoryDart? _loadStoryViews;
  _ReactStoryDart? _replyStory;
  _SetSearchDart? _sendStory;
  _ReactStoryDart? _storyAction;
  _LoadAdminLogDart? _loadAdminLog;
  _LoadParticipantsDart? _loadJoinRequests;
  _ProcessJoinRequestDart? _processJoinRequest;
  _VoidCall2Dart? _loadForumDefaultIcons;
  _Int64CallDart? _loadSimilarChannels;
  _Int64CallDart? _loadChannelStats;
  _LoadParticipantsDart? _sendWebAppData;
  _SetSearchDart? _openWebAppInvoice;
  _SetSearchDart? _walletAction;
  _LoadResaleStarGiftsDart? _loadResaleStarGifts;
  _BuyResaleStarGiftDart? _buyResaleStarGift;
  _UpdateStarGiftPriceDart? _updateStarGiftPrice;
  _Uint64CallDart? _loadStarGiftUpgradePreview;
  _UpgradeStarGiftDart? _upgradeStarGift;
  _TransferStarGiftDart? _transferStarGift;
  _SetSearchDart? _starGiftAuction;
  _SetSearchDart? _starGiftOffer;
  _SetSearchDart? _starGiftCraft;
  _SetSearchDart? _starGiftCollections;
  _WearStarGiftDart? _wearStarGift;
  _Int64CallDart? _loadPremiumGiftOptions;
  _GiftPremiumStarsDart? _giftPremiumStars;
  _SetSearchInt32Dart? _giftCodeAction;
  _PairInt64Dart? _loadGiveawayInfo;
  _Int64CallDart? _loadStarsOptions;
  _Int64Int32Dart? _loadStarsRevenue;
  _WithdrawStarsRevenueDart? _withdrawStarsRevenue;
  _SetSearchDart? _starsSubscriptions;
  _SetSearchDart? _paymentAction;
  _SetSearchDart? _paidReactionAction;

  // Wave D exports
  _PtrUtf8Int64Dart? _loadInstantView;
  _SetSearchDart? _exportAction;
  _VoidCall2Dart? _pasteClipboardRich;
  _SetSearchDart? _storageAction;
  _SetSearchDart? _proxyAction;
  _Int32CallDart? _setAutoLock;
  _SetSearchDart? _cloudPasswordExtra;
  _VoidCall2Dart? _loadWebsites;
  _Uint64Int32Dart? _terminateWebsite;
  _PairInt32Dart? _sensitiveContentAction;
  _SetSearchDart? _globalPrivacyAction;
  _SetSearchDart? _passkeysAction;
  _SetSearchDart? _businessAction;
  _SetSearchDart? _spellcheckAction;
  _SetSearchDart? _hotkeysAction;
  _SetSearchDart? _ayuDbAction;
  _Int32CallDart? _setDownloadBoost;
  _Int64PtrUtf8Dart? _pickSavePath;
  _EditMessageDart? _saveMediaToPath;
  _Int64PtrUtf8Dart? _readTextFile;
  _Int64TwoPtrUtf8Dart? _writeTextFile;

  // Phase 2 exports
  _LoadMessageReactionsListDart? _loadMessageReactionsList;
  _LoadStickerSetPreviewDart? _loadStickerSetPreview;
  _ToggleStickerSetInstalledDart? _toggleStickerSetInstalled;
  _SetSearchDart? _searchStickerSets;
  _VoidCall2Dart? _loadAvailableEffects;
  _SendMessageWithEffectDart? _sendMessageWithEffect;
  _Uint64CallDart? _loadSavedReactionTags;
  _SearchSavedByTagDart? _searchSavedByTag;
  _Uint64Int32Dart? _toggleFavedSticker;
  _SaveMediaBatchDart? _saveMediaBatch;

  // Phase 3 exports
  _SetSearchDart? _accountProfileAction;
  _SetSearchDart? _peerNotifyAction;
  _SetSearchDart? _ringtonesAction;
  _SetSearchDart? _sessionSettingsAction;
  _RepostStoryDart? _repostStory;

  // Overhaul exports
  _TwoPtrUtf8Dart? _loadStarsTransactions;
  _TwoPtrUtf8Dart? _loadAffiliatePrograms;
  _SetSearchDart? _sendAsAction;
  _SetSearchDart? _messageExtraAction;
  _LoadStarGiftsPagedDart? _loadStarGiftsPaged;
  _SetSearchDart? _resolveUsernameInfo;

  void _bind() {
    try {
      final lib = DynamicLibrary.process();
      final initApi = lib.lookupFunction<_InitDartApiDLNative, _InitDartApiDLDart>(
        'tg_bridge_init_dart_api_dl',
      );
      final registerPort =
          lib.lookupFunction<_RegisterPortNative, _RegisterPortDart>(
        'tg_bridge_register_port',
      );
      _unregisterPort = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_unregister_port',
      );
      _ping = lib.lookupFunction<_PingNative, _PingDart>('tg_bridge_ping');
      _windowStartDrag = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_window_start_drag',
      );
      _windowStartResize =
          lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_window_start_resize',
      );
      _windowMinimize = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_window_minimize',
      );
      _windowToggleMaximize =
          lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_window_toggle_maximize',
      );
      _windowClose = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_window_close',
      );

      _requestInitialState = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_request_initial_state',
      );
      _selectFolder =
          lib.lookupFunction<_SelectFolderNative, _SelectFolderDart>(
        'tg_bridge_select_folder',
      );
      _loadMoreDialogs = lib.lookupFunction<_VoidCallNative, _VoidCallDart>(
        'tg_bridge_load_more_dialogs',
      );
      _setDialogSearch =
          lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_dialog_search',
      );
      _openChat = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_open_chat',
      );
      _loadOlderMessages = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_older_messages',
      );
      _markChatRead = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_mark_chat_read',
      );
      _sendText = lib.lookupFunction<_SendTextNative, _SendTextDart>(
        'tg_bridge_send_text',
      );
      _deleteMessage = lib.lookupFunction<_DeleteMsgNative, _DeleteMsgDart>(
        'tg_bridge_delete_message',
      );
      _requestAvatar = lib.lookupFunction<_ReqAvatarNative, _ReqAvatarDart>(
        'tg_bridge_request_avatar',
      );
      _requestPhoto = lib.lookupFunction<_ReqPhotoNative, _ReqPhotoDart>(
        'tg_bridge_request_photo',
      );
      _setCoreSetting =
          lib.lookupFunction<_SetCoreSettingNative, _SetCoreSettingDart>(
        'tg_bridge_set_core_setting',
      );

      _editMessage =
          lib.lookupFunction<_EditMessageNative, _EditMessageDart>(
        'tg_bridge_edit_message',
      );
      _forwardMessage =
          lib.lookupFunction<_ForwardMessageNative, _ForwardMessageDart>(
        'tg_bridge_forward_message',
      );
      _pinMessage = lib.lookupFunction<_PinMessageNative, _PinMessageDart>(
        'tg_bridge_pin_message',
      );
      _toggleReaction =
          lib.lookupFunction<_EditMessageNative, _EditMessageDart>(
        'tg_bridge_toggle_reaction',
      );
      _setPeerMuted =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_set_peer_muted',
      );
      _pickFile = lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_pick_file',
      );
      _pasteClipboardImage =
          lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_paste_clipboard_image',
      );
      _sendFile = lib.lookupFunction<_SendFileNative, _SendFileDart>(
        'tg_bridge_send_file',
      );
      _requestSticker = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_request_sticker',
      );
      _downloadMedia = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_download_media',
      );
      _saveMediaToDownloads =
          lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_save_media_to_downloads',
      );
      _voicePlayPause = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_voice_play_pause',
      );
      _voiceSeek = lib.lookupFunction<_VoiceSeekNative, _VoiceSeekDart>(
        'tg_bridge_voice_seek',
      );
      _globalSearch = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_global_search',
      );
      _searchChatMessages =
          lib.lookupFunction<_SearchChatNative, _SearchChatDart>(
        'tg_bridge_search_chat_messages',
      );
      _loadSharedMedia =
          lib.lookupFunction<_SearchChatNative, _SearchChatDart>(
        'tg_bridge_load_shared_media',
      );

      _setAyuSettings = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_ayu_settings',
      );
      _getEditHistory = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_get_edit_history',
      );
      _getAyuStats = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_get_ayu_stats',
      );
      _clearAyuMediaCache =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_clear_ayu_media_cache',
      );
      _markPeerReadExplicit =
          lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_mark_peer_read_explicit',
      );
      _sendTyping = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_send_typing',
      );
      _loadStickers = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_stickers',
      );
      _requestDocThumb = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_request_doc_thumb',
      );
      _sendSticker =
          lib.lookupFunction<_ForwardMessageNative, _ForwardMessageDart>(
        'tg_bridge_send_sticker',
      );
      _sendGif =
          lib.lookupFunction<_ForwardMessageNative, _ForwardMessageDart>(
        'tg_bridge_send_gif',
      );
      _sendDice = lib.lookupFunction<_SendTextNative, _SendTextDart>(
        'tg_bridge_send_dice',
      );
      _startMediaStream =
          lib.lookupFunction<_StartMediaStreamNative, _StartMediaStreamDart>(
        'tg_bridge_start_media_stream',
      );
      _stopMediaStream = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_stop_media_stream',
      );
      _requestCustomEmoji =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_request_custom_emoji',
      );
      _voiceRecordStart = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_voice_record_start',
      );
      _voiceRecordStop =
          lib.lookupFunction<_VoiceRecordStopNative, _VoiceRecordStopDart>(
        'tg_bridge_voice_record_stop',
      );
      _sendTextEntities =
          lib.lookupFunction<_SendTextEntitiesNative, _SendTextEntitiesDart>(
        'tg_bridge_send_text_entities',
      );
      _searchGifs = lib.lookupFunction<_SearchGifsNative, _SearchGifsDart>(
        'tg_bridge_search_gifs',
      );
      _sendInlineGif =
          lib.lookupFunction<_SendInlineGifNative, _SendInlineGifDart>(
        'tg_bridge_send_inline_gif',
      );

      _loadFolders = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_folders',
      );
      _saveFolder = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_save_folder',
      );
      _deleteFolder = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_delete_folder',
      );
      _updateProfile = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_update_profile',
      );
      _loadContacts = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_contacts',
      );
      _createGroup = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_create_group',
      );
      _createChannel = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_create_channel',
      );
      _loadPrivacy = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_privacy',
      );
      _terminateSession = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_terminate_session',
      );
      _setPeerBlocked =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_set_peer_blocked',
      );
      _setGlobalTtl = lib.lookupFunction<_PairInt32Native, _PairInt32Dart>(
        'tg_bridge_set_global_ttl',
      );
      _loadProxies = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_proxies',
      );
      _saveProxy = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_save_proxy',
      );
      _deleteProxy = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_delete_proxy',
      );
      _translateMessage =
          lib.lookupFunction<_EditMessageNative, _EditMessageDart>(
        'tg_bridge_translate_message',
      );
      _loadAccounts = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_accounts',
      );
      _switchAccount = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_switch_account',
      );
      _startCall = lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_start_call',
      );
      _callAction = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_call_action',
      );
      _loadStorage = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_storage',
      );
      _clearStorage = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_clear_storage',
      );
      _loadLanguages = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_languages',
      );
      _setLanguage = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_language',
      );
      _loadForumTopics =
          lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_forum_topics',
      );
      _openForumTopic = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_open_forum_topic',
      );
      _logout = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_logout',
      );
      _uploadProfilePhoto =
          lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_upload_profile_photo',
      );
      _clearProfilePhoto =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_clear_profile_photo',
      );
      _loadNotifications =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_notifications',
      );
      _setNotificationSetting =
          lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_notification_setting',
      );
      _loadExperimental =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_experimental',
      );
      _setExperimental = lib.lookupFunction<_SetSearchInt32Native,
          _SetSearchInt32Dart>(
        'tg_bridge_set_experimental',
      );
      _loadPrivacyRules =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_privacy_rules',
      );
      _setPrivacyRule = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_privacy_rule',
      );
      _loadCloudPassword =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_cloud_password',
      );
      _setCloudPassword = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_set_cloud_password',
      );
      _confirmCloudEmail =
          lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_confirm_cloud_email',
      );
      _resendCloudEmail =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_resend_cloud_email',
      );
      _resetCloudPassword =
          lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_reset_cloud_password',
      );
      _loadPasscodeState =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_passcode_state',
      );
      _setLocalPasscode =
          lib.lookupFunction<_SetCoreSettingNative, _SetCoreSettingDart>(
        'tg_bridge_set_local_passcode',
      );
      _lockPasscode = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_lock_passcode',
      );
      _unlockPasscode = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_unlock_passcode',
      );
      _authStartQr = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_auth_start_qr',
      );
      _authSendPhone = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_auth_send_phone',
      );
      _authSendCode = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_auth_send_code',
      );
      _authResendCode = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_auth_resend_code',
      );
      _authSendPassword = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_auth_send_password',
      );
      _authCancel = lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_auth_cancel',
      );
      _loadStickerManager =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_sticker_manager',
      );
      _stickerSetAction = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_sticker_set_action',
      );
      _addContact = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_add_contact',
      );
      _createForumTopic =
          lib.lookupFunction<_CreateTopicNative, _CreateTopicDart>(
        'tg_bridge_create_forum_topic',
      );
      _editForumTopic = lib.lookupFunction<_EditTopicNative, _EditTopicDart>(
        'tg_bridge_edit_forum_topic',
      );
      _pinForumTopic = lib.lookupFunction<_PinTopicNative, _PinTopicDart>(
        'tg_bridge_pin_forum_topic',
      );
      _deleteForumTopic = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_delete_forum_topic',
      );
      _loadChatAdmin = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_chat_admin',
      );
      _updateChatAdmin = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_update_chat_admin',
      );
      _loadChatParticipants = lib.lookupFunction<_LoadParticipantsNative,
          _LoadParticipantsDart>(
        'tg_bridge_load_chat_participants',
      );
      _createPoll = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_create_poll',
      );
      _votePoll = lib.lookupFunction<_VotePollNative, _VotePollDart>(
        'tg_bridge_vote_poll',
      );
      _closePoll = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_close_poll',
      );
      _reloadPoll = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_reload_poll',
      );
      _loadScheduled = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_scheduled',
      );
      _sendScheduledNow = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_send_scheduled_now',
      );
      _deleteScheduled = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_delete_scheduled',
      );
      _sendScheduledText =
          lib.lookupFunction<_SendScheduledTextNative, _SendScheduledTextDart>(
        'tg_bridge_send_scheduled_text',
      );
      _saveDraft = lib.lookupFunction<_SaveDraftNative, _SaveDraftDart>(
        'tg_bridge_save_draft',
      );
      _loadStories = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_load_stories',
      );
      _openPeerStories = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_open_peer_stories',
      );
      _markStoryRead = lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_mark_story_read',
      );
      _reactStory = lib.lookupFunction<_ReactStoryNative, _ReactStoryDart>(
        'tg_bridge_react_story',
      );
      _requestStoryMedia =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_request_story_media',
      );
      _loadMediaDevices =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_media_devices',
      );
      _setMediaDevice =
          lib.lookupFunction<_SetCoreSettingNative, _SetCoreSettingDart>(
        'tg_bridge_set_media_device',
      );
      _callToggleCamera = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_call_toggle_camera',
      );
      _callSetVolume = lib.lookupFunction<_Int32CallNative, _Int32CallDart>(
        'tg_bridge_call_set_volume',
      );
      _joinGroupCall = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_join_group_call',
      );
      _groupCallAction = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_group_call_action',
      );
      _loadPremiumStars =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_load_premium_stars',
      );
      _loadStarGifts = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_star_gifts',
      );
      _loadBoosts = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_boosts',
      );
      _applyBoost = lib.lookupFunction<_ApplyBoostNative, _ApplyBoostDart>(
        'tg_bridge_apply_boost',
      );
      _globalSearchTabbed = lib.lookupFunction<
          _GlobalSearchTabbedNative, _GlobalSearchTabbedDart>(
        'tg_bridge_global_search_tabbed',
      );
      _exportChat = lib.lookupFunction<_ExportChatNative, _ExportChatDart>(
        'tg_bridge_export_chat',
      );
      _cancelExportChat =
          lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(
        'tg_bridge_cancel_export_chat',
      );
      _openWebApp = lib.lookupFunction<_OpenWebAppNative, _OpenWebAppDart>(
        'tg_bridge_open_webapp',
      );
      _openMainWebApp =
          lib.lookupFunction<_OpenMainWebAppNative, _OpenMainWebAppDart>(
        'tg_bridge_open_main_webapp',
      );
      _jumpToMessage = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_jump_to_message',
      );
      _loadNewerMessages =
          lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_newer_messages',
      );
      _loadPinnedMessages =
          lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_load_pinned_messages',
      );
      _pinDialog = lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_pin_dialog',
      );
      _archiveDialog = lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_archive_dialog',
      );
      _markDialogUnread =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_mark_dialog_unread',
      );
      _clearChatHistory =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_clear_chat_history',
      );
      _deleteOrLeaveChat =
          lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(
        'tg_bridge_delete_or_leave_chat',
      );
      _joinPeer = lib.lookupFunction<_Int64CallNative, _Int64CallDart>(
        'tg_bridge_join_peer',
      );
      _resolveUsername = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
        'tg_bridge_resolve_username',
      );
      _pressCallbackButton =
          lib.lookupFunction<_EditMessageNative, _EditMessageDart>(
        'tg_bridge_press_callback_button',
      );
      _openDiscussion = lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(
        'tg_bridge_open_discussion',
      );
      _sendAlbum = lib.lookupFunction<_SendFileNative, _SendFileDart>(
        'tg_bridge_send_album',
      );
      try {
        _loadPeerInfo = lib.lookupFunction<_Uint64CallNative, _Uint64CallDart>(
          'tg_bridge_load_peer_info',
        );
        _loadCommonGroups =
            lib.lookupFunction<_Uint64CallNative, _Uint64CallDart>(
          'tg_bridge_load_common_groups',
        );
        _encodeQr = lib.lookupFunction<_SetSearchNative, _SetSearchDart>(
          'tg_bridge_encode_qr',
        );
      } on Object {
        // Optional until native bridge binary is rebuilt with these symbols.
      }
      _bindOptionalSymbols(lib);

      final initResult = initApi(NativeApi.initializeApiDLData);
      if (initResult != 0) {
        return;
      }

      _receivePort = ReceivePort();
      _receiveSub = _receivePort!.listen(_handleMessage);
      registerPort(_receivePort!.sendPort.nativePort);
      _connected = true;
    } on Object {
      _connected = false;
    }
  }

  void _handleMessage(dynamic message) {
    if (message is! List<dynamic> || message.isEmpty) {
      return;
    }
    final eventType = message[0];
    if (eventType == _kEventPong && message.length >= 7) {
      final receivedUs = _clock.elapsedMicroseconds;
      _pongController.add(
        BridgePong(
          seq: message[1] as int,
          clientTsUs: message[2] as int,
          qtTsUs: message[3] as int,
          receivedTsUs: receivedUs,
          onMainThread: message[4] as bool,
          qtVersion: message[5] as String,
          platformName: message[6] as String,
        ),
      );
    } else if (eventType == _kEventJson && message.length >= 3) {
      final kind = message[1] as String;
      final raw = message[2] as String;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _jsonController.add(BridgeJsonEvent(kind, decoded));
      }
    } else if (eventType == _kEventMediaBytes && message.length >= 3) {
      final key = message[1] as String;
      final bytes = message[2] as Uint8List;
      _mediaController.add(BridgeMediaEvent(key, bytes));
    }
  }

  void sendPing() {
    if (_connected) {
      _ping?.call(_nextSeq++, _clock.elapsedMicroseconds);
    }
  }

  void startWindowDrag() {
    if (_connected) {
      _windowStartDrag?.call();
    }
  }

  void startWindowResize(int edge) {
    if (_connected) {
      _windowStartResize?.call(edge);
    }
  }

  void minimizeWindow() {
    if (_connected) {
      _windowMinimize?.call();
    }
  }

  void toggleMaximizeWindow() {
    if (_connected) {
      _windowToggleMaximize?.call();
    }
  }

  void closeWindow() {
    if (_connected) {
      _windowClose?.call();
    }
  }

  void requestInitialState() {
    if (_connected) {
      _requestInitialState?.call();
    }
  }

  void selectFolder(int kind, int filterId) {
    if (_connected) {
      _selectFolder?.call(kind, filterId);
    }
  }

  void loadMoreDialogs() {
    if (_connected) {
      _loadMoreDialogs?.call();
    }
  }

  void setDialogSearch(String query) {
    final fn = _setDialogSearch;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = query.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void openChat(int peerId) {
    if (_connected) {
      _openChat?.call(peerId);
    }
  }

  void loadOlderMessages(int peerId) {
    if (_connected) {
      _loadOlderMessages?.call(peerId);
    }
  }

  void markChatRead(int peerId) {
    if (_connected) {
      _markChatRead?.call(peerId);
    }
  }

  void sendText(int peerId, String text, {int replyToMsgId = 0}) {
    final fn = _sendText;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = text.toNativeUtf8();
    try {
      fn(peerId, ptr, replyToMsgId);
    } finally {
      calloc.free(ptr);
    }
  }

  void deleteMessage(int peerId, int msgId, {bool revoke = false}) {
    if (_connected) {
      _deleteMessage?.call(peerId, msgId, revoke ? 1 : 0);
    }
  }

  void requestAvatar(int peerId, {int sizePx = 88}) {
    if (_connected) {
      _requestAvatar?.call(peerId, sizePx);
    }
  }

  void requestPhoto(int peerId, int msgId, {bool fullSize = false}) {
    if (_connected) {
      _requestPhoto?.call(peerId, msgId, fullSize ? 1 : 0);
    }
  }

  void setCoreSetting(String key, String value) {
    final fn = _setCoreSetting;
    if (!_connected || fn == null) {
      return;
    }
    final keyPtr = key.toNativeUtf8();
    final valPtr = value.toNativeUtf8();
    try {
      fn(keyPtr, valPtr);
    } finally {
      calloc.free(keyPtr);
      calloc.free(valPtr);
    }
  }

  void editMessage(int peerId, int msgId, String text) {
    final fn = _editMessage;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = text.toNativeUtf8();
    try {
      fn(peerId, msgId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void forwardMessage(int fromPeerId, int msgId, int toPeerId) {
    if (_connected) {
      _forwardMessage?.call(fromPeerId, msgId, toPeerId);
    }
  }

  void pinMessage(int peerId, int msgId, {bool unpin = false, bool silent = false}) {
    if (_connected) {
      _pinMessage?.call(peerId, msgId, unpin ? 1 : 0, silent ? 1 : 0);
    }
  }

  void toggleReaction(int peerId, int msgId, String emoji) {
    final fn = _toggleReaction;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = emoji.toNativeUtf8();
    try {
      fn(peerId, msgId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void setPeerMuted(int peerId, bool muted) {
    if (_connected) {
      _setPeerMuted?.call(peerId, muted ? 1 : 0);
    }
  }

  void pickFile(int requestId, {bool mediaOnly = false}) {
    if (_connected) {
      _pickFile?.call(requestId, mediaOnly ? 1 : 0);
    }
  }

  void pasteClipboardImage(int requestId) {
    if (_connected) {
      _pasteClipboardImage?.call(requestId);
    }
  }

  void sendFile(
    int peerId,
    String path, {
    String caption = '',
    bool asPhoto = false,
    int replyToMsgId = 0,
  }) {
    final fn = _sendFile;
    if (!_connected || fn == null) {
      return;
    }
    final pathPtr = path.toNativeUtf8();
    final capPtr = caption.toNativeUtf8();
    try {
      fn(peerId, pathPtr, capPtr, asPhoto ? 1 : 0, replyToMsgId);
    } finally {
      calloc.free(pathPtr);
      calloc.free(capPtr);
    }
  }

  void requestSticker(int peerId, int msgId) {
    if (_connected) {
      _requestSticker?.call(peerId, msgId);
    }
  }

  void downloadMedia(int peerId, int msgId) {
    if (_connected) {
      _downloadMedia?.call(peerId, msgId);
    }
  }

  void saveMediaToDownloads(int peerId, int msgId) {
    if (_connected) {
      _saveMediaToDownloads?.call(peerId, msgId);
    }
  }

  void voicePlayPause(int peerId, int msgId) {
    if (_connected) {
      _voicePlayPause?.call(peerId, msgId);
    }
  }

  void voiceSeek(int peerId, int msgId, double progress01) {
    if (_connected) {
      _voiceSeek?.call(peerId, msgId, progress01);
    }
  }

  void globalSearch(String query) {
    final fn = _globalSearch;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = query.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void searchChatMessages(int peerId, String query, {int offsetId = 0}) {
    final fn = _searchChatMessages;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = query.toNativeUtf8();
    try {
      fn(peerId, ptr, offsetId);
    } finally {
      calloc.free(ptr);
    }
  }

  void loadSharedMedia(int peerId, String kind, {int offsetId = 0}) {
    final fn = _loadSharedMedia;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = kind.toNativeUtf8();
    try {
      fn(peerId, ptr, offsetId);
    } finally {
      calloc.free(ptr);
    }
  }

  void setAyuSettings(Map<String, dynamic> payload) {
    final fn = _setAyuSettings;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = jsonEncode(payload).toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void getEditHistory(int peerId, int msgId) {
    if (_connected) {
      _getEditHistory?.call(peerId, msgId);
    }
  }

  void getAyuStats() {
    if (_connected) {
      _getAyuStats?.call();
    }
  }

  void clearAyuMediaCache() {
    if (_connected) {
      _clearAyuMediaCache?.call();
    }
  }

  void markPeerReadExplicit(int peerId) {
    if (_connected) {
      _markPeerReadExplicit?.call(peerId);
    }
  }

  void sendTyping(int peerId) {
    if (_connected && peerId != 0) {
      _sendTyping?.call(peerId);
    }
  }

  void loadStickers() {
    if (_connected) {
      _loadStickers?.call();
    }
  }

  void requestDocThumb(int docId) {
    if (_connected && docId != 0) {
      _requestDocThumb?.call(docId);
    }
  }

  void sendSticker(int peerId, int docId, {int replyToMsgId = 0}) {
    if (_connected && peerId != 0 && docId != 0) {
      _sendSticker?.call(peerId, docId, replyToMsgId);
    }
  }

  void sendGif(int peerId, int docId, {int replyToMsgId = 0}) {
    if (_connected && peerId != 0 && docId != 0) {
      _sendGif?.call(peerId, docId, replyToMsgId);
    }
  }

  void sendDice(int peerId, String emoji, {int replyToMsgId = 0}) {
    final fn = _sendDice;
    if (!_connected || fn == null || peerId == 0 || emoji.isEmpty) {
      return;
    }
    final ptr = emoji.toNativeUtf8();
    try {
      fn(peerId, ptr, replyToMsgId);
    } finally {
      calloc.free(ptr);
    }
  }

  void startMediaStream(
    String streamKey, {
    int peerId = 0,
    int msgId = 0,
    int docId = 0,
    int targetSize = 240,
    bool loop = true,
  }) {
    final fn = _startMediaStream;
    if (!_connected || fn == null || streamKey.isEmpty) {
      return;
    }
    final ptr = streamKey.toNativeUtf8();
    try {
      fn(ptr, peerId, msgId, docId, targetSize, loop ? 1 : 0);
    } finally {
      calloc.free(ptr);
    }
  }

  void stopMediaStream(String streamKey) {
    final fn = _stopMediaStream;
    if (!_connected || fn == null || streamKey.isEmpty) {
      return;
    }
    final ptr = streamKey.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void requestCustomEmoji(int docId, {int sizePx = 28}) {
    if (_connected && docId != 0) {
      _requestCustomEmoji?.call(docId, sizePx);
    }
  }

  void voiceRecordStart(int peerId) {
    if (_connected && peerId != 0) {
      _voiceRecordStart?.call(peerId);
    }
  }

  void voiceRecordStop(
    int peerId, {
    int replyToMsgId = 0,
    bool sendNow = true,
  }) {
    if (_connected) {
      _voiceRecordStop?.call(peerId, replyToMsgId, sendNow ? 1 : 0);
    }
  }

  void _callJsonFn(_SetSearchDart? fn, Map<String, dynamic> payload) {
    if (!_connected || fn == null) {
      return;
    }
    final ptr = jsonEncode(payload).toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void _callStringFn(_SetSearchDart? fn, String value) {
    if (!_connected || fn == null) {
      return;
    }
    final ptr = value.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void _callTwoStringFn(_TwoPtrUtf8Dart? fn, String first, String second) {
    if (!_connected || fn == null) {
      return;
    }
    final firstPtr = first.toNativeUtf8();
    final secondPtr = second.toNativeUtf8();
    try {
      fn(firstPtr, secondPtr);
    } finally {
      calloc.free(firstPtr);
      calloc.free(secondPtr);
    }
  }

  void loadFolders() => _loadFolders?.call();
  void saveFolder(Map<String, dynamic> json) => _callJsonFn(_saveFolder, json);
  void deleteFolder(int filterId) {
    if (_connected && filterId > 0) _deleteFolder?.call(filterId);
  }

  void updateProfile(Map<String, dynamic> json) =>
      _callJsonFn(_updateProfile, json);

  void loadContacts() => _loadContacts?.call();
  void createGroup(Map<String, dynamic> json) =>
      _callJsonFn(_createGroup, json);
  void createChannel(Map<String, dynamic> json) =>
      _callJsonFn(_createChannel, json);

  void loadPrivacy() => _loadPrivacy?.call();
  void terminateSession(String hashStr) =>
      _callStringFn(_terminateSession, hashStr);
  void setPeerBlocked(int peerId, bool blocked) {
    if (_connected && peerId != 0) _setPeerBlocked?.call(peerId, blocked ? 1 : 0);
  }

  void setGlobalTtl(int historyTtlSec, int accountTtlDays) {
    if (_connected) _setGlobalTtl?.call(historyTtlSec, accountTtlDays);
  }

  void loadProxies() => _loadProxies?.call();
  void saveProxy(Map<String, dynamic> json) => _callJsonFn(_saveProxy, json);
  void deleteProxy(int index) {
    if (_connected && index >= 0) _deleteProxy?.call(index);
  }

  void translateMessage(int peerId, int msgId, {String toLang = ''}) {
    final fn = _translateMessage;
    if (!_connected || fn == null || peerId == 0 || msgId <= 0) {
      return;
    }
    final ptr = toLang.toNativeUtf8();
    try {
      fn(peerId, msgId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void loadAccounts() => _loadAccounts?.call();
  void switchAccount(int index) {
    if (_connected) _switchAccount?.call(index);
  }

  void startCall(int peerId, {bool video = false}) {
    if (_connected && peerId != 0) _startCall?.call(peerId, video ? 1 : 0);
  }

  void callAction(String action) => _callStringFn(_callAction, action);

  void loadStorage() => _loadStorage?.call();
  void clearStorage() => _clearStorage?.call();
  void loadLanguages() => _loadLanguages?.call();
  void setLanguage(String langId) => _callStringFn(_setLanguage, langId);

  void loadForumTopics(int peerId) {
    if (_connected) {
      _loadForumTopics?.call(peerId);
    }
  }

  void openForumTopic(int peerId, int topicRootId) {
    if (_connected) {
      _openForumTopic?.call(peerId, topicRootId);
    }
  }

  void logout() {
    if (_connected) {
      _logout?.call();
    }
  }

  void uploadProfilePhoto(String path) =>
      _callStringFn(_uploadProfilePhoto, path);

  void clearProfilePhoto() {
    if (_connected) {
      _clearProfilePhoto?.call();
    }
  }

  void loadNotifications() {
    if (_connected) {
      _loadNotifications?.call();
    }
  }

  void setNotificationSetting(Map<String, dynamic> json) =>
      _callJsonFn(_setNotificationSetting, json);

  void loadExperimental() {
    if (_connected) {
      _loadExperimental?.call();
    }
  }

  void setExperimental(String id, bool value) {
    final fn = _setExperimental;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = id.toNativeUtf8();
    try {
      fn(ptr, value ? 1 : 0);
    } finally {
      calloc.free(ptr);
    }
  }

  void resetExperimental() {
    final fn = _setExperimental;
    if (!_connected || fn == null) {
      return;
    }
    final ptr = '__reset__'.toNativeUtf8();
    try {
      fn(ptr, 0);
    } finally {
      calloc.free(ptr);
    }
  }

  void loadPrivacyRules() => _loadPrivacyRules?.call();
  void setPrivacyRule(Map<String, dynamic> json) =>
      _callJsonFn(_setPrivacyRule, json);

  void loadCloudPassword() => _loadCloudPassword?.call();
  void setCloudPassword(Map<String, dynamic> json) =>
      _callJsonFn(_setCloudPassword, json);
  void confirmCloudEmail(String code) => _callStringFn(_confirmCloudEmail, code);
  void resendCloudEmail() => _resendCloudEmail?.call();
  void resetCloudPassword({bool cancel = false}) {
    if (_connected) {
      _resetCloudPassword?.call(cancel ? 1 : 0);
    }
  }

  void loadPasscodeState() => _loadPasscodeState?.call();
  void setLocalPasscode(String oldCode, String newCode) {
    final fn = _setLocalPasscode;
    if (!_connected || fn == null) {
      return;
    }
    final oldPtr = oldCode.toNativeUtf8();
    final newPtr = newCode.toNativeUtf8();
    try {
      fn(oldPtr, newPtr);
    } finally {
      calloc.free(oldPtr);
      calloc.free(newPtr);
    }
  }

  void lockPasscode() => _lockPasscode?.call();
  void unlockPasscode(String code) => _callStringFn(_unlockPasscode, code);

  void authStartQr() => _authStartQr?.call();
  void authSendPhone(String phone) => _callStringFn(_authSendPhone, phone);
  void authSendCode(String code) => _callStringFn(_authSendCode, code);
  void authResendCode() => _authResendCode?.call();
  void authSendPassword(String password) =>
      _callStringFn(_authSendPassword, password);
  void authCancel() => _authCancel?.call();

  void loadStickerManager() => _loadStickerManager?.call();
  void stickerSetAction(Map<String, dynamic> json) =>
      _callJsonFn(_stickerSetAction, json);

  void addContact(Map<String, dynamic> json) => _callJsonFn(_addContact, json);

  void createForumTopic(int peerId, String title, int colorId,
      {int iconEmojiId = 0}) {
    final fn = _createForumTopic;
    if (!_connected || fn == null || peerId == 0) return;
    final ptr = title.toNativeUtf8();
    try {
      fn(peerId, ptr, colorId, iconEmojiId);
    } finally {
      calloc.free(ptr);
    }
  }

  void editForumTopic(int peerId, int rootId, Map<String, dynamic> json) {
    final fn = _editForumTopic;
    if (!_connected || fn == null || peerId == 0 || rootId <= 0) return;
    final ptr = jsonEncode(json).toNativeUtf8();
    try {
      fn(peerId, rootId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void pinForumTopic(int peerId, int rootId, bool pinned) {
    if (_connected && peerId != 0 && rootId > 0) {
      _pinForumTopic?.call(peerId, rootId, pinned ? 1 : 0);
    }
  }

  void deleteForumTopic(int peerId, int rootId) {
    if (_connected && peerId != 0 && rootId > 0) {
      _deleteForumTopic?.call(peerId, rootId);
    }
  }

  void loadChatAdmin(int peerId) {
    if (_connected && peerId != 0) _loadChatAdmin?.call(peerId);
  }

  void updateChatAdmin(Map<String, dynamic> json) =>
      _callJsonFn(_updateChatAdmin, json);

  void loadChatParticipants(int peerId, String filter, {String query = ''}) {
    final fn = _loadChatParticipants;
    if (!_connected || fn == null || peerId == 0) return;
    final fPtr = filter.toNativeUtf8();
    final qPtr = query.toNativeUtf8();
    try {
      fn(peerId, fPtr, qPtr);
    } finally {
      calloc.free(fPtr);
      calloc.free(qPtr);
    }
  }

  void createPoll(Map<String, dynamic> json) => _callJsonFn(_createPoll, json);

  void votePoll(int peerId, int msgId, List<String> optionsHex) {
    final fn = _votePoll;
    if (!_connected || fn == null || peerId == 0 || msgId <= 0) return;
    final ptr = jsonEncode(optionsHex).toNativeUtf8();
    try {
      fn(peerId, msgId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void closePoll(int peerId, int msgId) {
    if (_connected && peerId != 0 && msgId > 0) {
      _closePoll?.call(peerId, msgId);
    }
  }

  void reloadPoll(int peerId, int msgId) {
    if (_connected && peerId != 0 && msgId > 0) {
      _reloadPoll?.call(peerId, msgId);
    }
  }

  void loadScheduled(int peerId) {
    if (_connected && peerId != 0) _loadScheduled?.call(peerId);
  }

  void sendScheduledNow(int peerId, int remoteMsgId) {
    if (_connected && peerId != 0 && remoteMsgId > 0) {
      _sendScheduledNow?.call(peerId, remoteMsgId);
    }
  }

  void deleteScheduled(int peerId, int remoteMsgId) {
    if (_connected && peerId != 0 && remoteMsgId > 0) {
      _deleteScheduled?.call(peerId, remoteMsgId);
    }
  }

  void sendScheduledText(int peerId, String text, int scheduleDate,
      {int replyToMsgId = 0}) {
    final fn = _sendScheduledText;
    if (!_connected || fn == null || peerId == 0) return;
    final ptr = text.toNativeUtf8();
    try {
      fn(peerId, ptr, scheduleDate, replyToMsgId);
    } finally {
      calloc.free(ptr);
    }
  }

  void saveDraft(int peerId, String text,
      {int replyToMsgId = 0, int topicRootId = 0}) {
    final fn = _saveDraft;
    if (!_connected || fn == null || peerId == 0) return;
    final ptr = text.toNativeUtf8();
    try {
      fn(peerId, ptr, replyToMsgId, topicRootId);
    } finally {
      calloc.free(ptr);
    }
  }

  void loadStories({bool hidden = false}) {
    if (_connected) _loadStories?.call(hidden ? 1 : 0);
  }

  void openPeerStories(int peerId) {
    if (_connected && peerId != 0) _openPeerStories?.call(peerId);
  }

  void markStoryRead(int peerId, int storyId) {
    if (_connected && peerId != 0 && storyId > 0) {
      _markStoryRead?.call(peerId, storyId);
    }
  }

  void reactStory(int peerId, int storyId, String emoji) {
    final fn = _reactStory;
    if (!_connected || fn == null || peerId == 0 || storyId <= 0) return;
    final ptr = emoji.toNativeUtf8();
    try {
      fn(peerId, storyId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void requestStoryMedia(int peerId, int storyId) {
    if (_connected && peerId != 0 && storyId > 0) {
      _requestStoryMedia?.call(peerId, storyId);
    }
  }

  void loadMediaDevices() => _loadMediaDevices?.call();

  void setMediaDevice(String kind, String deviceId) {
    final fn = _setMediaDevice;
    if (!_connected || fn == null) return;
    final kPtr = kind.toNativeUtf8();
    final dPtr = deviceId.toNativeUtf8();
    try {
      fn(kPtr, dPtr);
    } finally {
      calloc.free(kPtr);
      calloc.free(dPtr);
    }
  }

  void callToggleCamera(bool enabled) {
    if (_connected) _callToggleCamera?.call(enabled ? 1 : 0);
  }

  void callSetVolume(int percent) {
    if (_connected) _callSetVolume?.call(percent);
  }

  void joinGroupCall(int peerId) {
    if (_connected && peerId != 0) _joinGroupCall?.call(peerId);
  }

  void groupCallAction(Map<String, dynamic> json) =>
      _callJsonFn(_groupCallAction, json);

  void loadPremiumStars() => _loadPremiumStars?.call();

  void loadStarGifts(int peerId) {
    if (_connected) _loadStarGifts?.call(peerId);
  }

  void loadBoosts(int peerId) {
    if (_connected && peerId != 0) _loadBoosts?.call(peerId);
  }

  void applyBoost(int peerId, List<int> slots) {
    final fn = _applyBoost;
    if (!_connected || fn == null || peerId == 0) return;
    final ptr = jsonEncode(slots).toNativeUtf8();
    try {
      fn(peerId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void globalSearchTabbed(
    String tab,
    String query, {
    int offsetRate = 0,
    int offsetPeerId = 0,
    int offsetId = 0,
  }) {
    final fn = _globalSearchTabbed;
    if (!_connected || fn == null) return;
    final tPtr = tab.toNativeUtf8();
    final qPtr = query.toNativeUtf8();
    try {
      fn(tPtr, qPtr, offsetRate, offsetPeerId, offsetId);
    } finally {
      calloc.free(tPtr);
      calloc.free(qPtr);
    }
  }

  void exportChat(int peerId, String format, int limit) {
    final fn = _exportChat;
    if (!_connected || fn == null || peerId == 0) return;
    final fPtr = format.toNativeUtf8();
    try {
      fn(peerId, fPtr, limit);
    } finally {
      calloc.free(fPtr);
    }
  }

  void cancelExportChat() {
    if (_connected) _cancelExportChat?.call();
  }

  void openWebApp(
    int botPeerId,
    int chatPeerId,
    String url,
    String startParam,
    String themeParamsJson,
  ) {
    final fn = _openWebApp;
    if (!_connected || fn == null || botPeerId == 0) return;
    final uPtr = url.toNativeUtf8();
    final sPtr = startParam.toNativeUtf8();
    final tPtr = themeParamsJson.toNativeUtf8();
    try {
      fn(botPeerId, chatPeerId, uPtr, sPtr, tPtr);
    } finally {
      calloc.free(uPtr);
      calloc.free(sPtr);
      calloc.free(tPtr);
    }
  }

  void openMainWebApp(
    int botPeerId,
    int chatPeerId,
    String startParam,
    String themeParamsJson,
  ) {
    final fn = _openMainWebApp;
    if (!_connected || fn == null || botPeerId == 0) return;
    final sPtr = startParam.toNativeUtf8();
    final tPtr = themeParamsJson.toNativeUtf8();
    try {
      fn(botPeerId, chatPeerId, sPtr, tPtr);
    } finally {
      calloc.free(sPtr);
      calloc.free(tPtr);
    }
  }

  void sendTextWithEntities(
    int peerId,
    String text,
    String entitiesJson, {
    int replyToMsgId = 0,
  }) {
    final fn = _sendTextEntities;
    if (!_connected || fn == null || peerId == 0) return;
    final tPtr = text.toNativeUtf8();
    final ePtr = entitiesJson.toNativeUtf8();
    try {
      fn(peerId, tPtr, ePtr, replyToMsgId);
    } finally {
      calloc.free(tPtr);
      calloc.free(ePtr);
    }
  }

  void searchGifs(String query, {String offset = '', int peerId = 0}) {
    final fn = _searchGifs;
    if (!_connected || fn == null) return;
    final qPtr = query.toNativeUtf8();
    final oPtr = offset.toNativeUtf8();
    try {
      fn(qPtr, oPtr, peerId);
    } finally {
      calloc.free(qPtr);
      calloc.free(oPtr);
    }
  }

  void sendInlineGif(
    int peerId,
    String queryId,
    String resultId, {
    int replyToMsgId = 0,
  }) {
    final fn = _sendInlineGif;
    if (!_connected || fn == null || peerId == 0) return;
    final qPtr = queryId.toNativeUtf8();
    final rPtr = resultId.toNativeUtf8();
    try {
      fn(peerId, qPtr, rPtr, replyToMsgId);
    } finally {
      calloc.free(qPtr);
      calloc.free(rPtr);
    }
  }

  void jumpToMessage(int peerId, int msgId) {
    if (_connected && peerId != 0 && msgId > 0) {
      _jumpToMessage?.call(peerId, msgId);
    }
  }

  void loadNewerMessages(int peerId) {
    if (_connected && peerId != 0) {
      _loadNewerMessages?.call(peerId);
    }
  }

  void loadPinnedMessages(int peerId) {
    if (_connected && peerId != 0) {
      _loadPinnedMessages?.call(peerId);
    }
  }

  void pinDialog(int peerId, bool pinned) {
    if (_connected && peerId != 0) {
      _pinDialog?.call(peerId, pinned ? 1 : 0);
    }
  }

  void archiveDialog(int peerId, bool archived) {
    if (_connected && peerId != 0) {
      _archiveDialog?.call(peerId, archived ? 1 : 0);
    }
  }

  void markDialogUnread(int peerId, bool unread) {
    if (_connected && peerId != 0) {
      _markDialogUnread?.call(peerId, unread ? 1 : 0);
    }
  }

  void clearChatHistory(int peerId, {bool revoke = false}) {
    if (_connected && peerId != 0) {
      _clearChatHistory?.call(peerId, revoke ? 1 : 0);
    }
  }

  void deleteOrLeaveChat(int peerId, {bool revoke = false}) {
    if (_connected && peerId != 0) {
      _deleteOrLeaveChat?.call(peerId, revoke ? 1 : 0);
    }
  }

  void joinPeer(int peerId) {
    if (_connected && peerId != 0) {
      _joinPeer?.call(peerId);
    }
  }

  void resolveUsername(String username) {
    final fn = _resolveUsername;
    if (!_connected || fn == null || username.trim().isEmpty) return;
    final ptr = username.trim().toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void pressCallbackButton(int peerId, int msgId, String dataB64) {
    final fn = _pressCallbackButton;
    if (!_connected || fn == null || peerId == 0 || msgId <= 0) return;
    final ptr = dataB64.toNativeUtf8();
    try {
      fn(peerId, msgId, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void openDiscussion(int channelPeerId, int postMsgId) {
    if (_connected && channelPeerId != 0 && postMsgId > 0) {
      _openDiscussion?.call(channelPeerId, postMsgId);
    }
  }

  void sendAlbum(
    int peerId,
    List<String> paths, {
    String caption = '',
    bool asPhoto = true,
    int replyToMsgId = 0,
  }) {
    final fn = _sendAlbum;
    if (!_connected || fn == null || peerId == 0 || paths.isEmpty) return;
    final pathsPtr = jsonEncode(paths).toNativeUtf8();
    final capPtr = caption.toNativeUtf8();
    try {
      fn(peerId, pathsPtr, capPtr, asPhoto ? 1 : 0, replyToMsgId);
    } finally {
      calloc.free(pathsPtr);
      calloc.free(capPtr);
    }
  }

  void loadPeerInfo(int peerId) {
    if (_connected && peerId != 0) {
      _loadPeerInfo?.call(peerId);
    }
  }

  void loadCommonGroups(int peerId) {
    if (_connected && peerId != 0) {
      _loadCommonGroups?.call(peerId);
    }
  }

  void encodeQr(String text) {
    final fn = _encodeQr;
    if (!_connected || fn == null || text.isEmpty) return;
    final ptr = text.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void _bindOptionalSymbols(DynamicLibrary lib) {
    T? tryLookup<T extends Function>(
      T Function(String) lookup,
      String name,
    ) {
      try {
        return lookup(name);
      } on Object {
        return null;
      }
    }

    _loadAvailableReactions = tryLookup(
      (n) => lib.lookupFunction<_Uint64CallNative, _Uint64CallDart>(n),
      'tg_bridge_load_available_reactions',
    );
    _forwardMessagesBatch = tryLookup(
      (n) => lib.lookupFunction<_ForwardMessagesBatchNative,
          _ForwardMessagesBatchDart>(n),
      'tg_bridge_forward_messages_batch',
    );
    _loadStarGiftCatalog = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_star_gift_catalog',
    );
    _sendStarGift = tryLookup(
      (n) => lib.lookupFunction<_SendStarGiftNative, _SendStarGiftDart>(n),
      'tg_bridge_send_star_gift',
    );
    _manageStarGift = tryLookup(
      (n) => lib.lookupFunction<_ManageStarGiftNative, _ManageStarGiftDart>(n),
      'tg_bridge_manage_star_gift',
    );
    _loadWalletState = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_wallet_state',
    );
    _walletEstimateFee = tryLookup(
      (n) => lib.lookupFunction<_WalletTxNative, _WalletTxDart>(n),
      'tg_bridge_wallet_estimate_fee',
    );
    _walletSend = tryLookup(
      (n) => lib.lookupFunction<_WalletTxNative, _WalletTxDart>(n),
      'tg_bridge_wallet_send',
    );
    _openNativeWallet = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_open_native_wallet',
    );
    _videoViewerOpen = tryLookup(
      (n) => lib.lookupFunction<_VideoViewerOpenNative, _VideoViewerOpenDart>(n),
      'tg_bridge_video_viewer_open',
    );
    _videoViewerControl = tryLookup(
      (n) => lib
          .lookupFunction<_VideoViewerControlNative, _VideoViewerControlDart>(
              n),
      'tg_bridge_video_viewer_control',
    );
    _playerSetSpeed = tryLookup(
      (n) => lib.lookupFunction<_DoubleCallNative, _DoubleCallDart>(n),
      'tg_bridge_player_set_speed',
    );
    _playerNextPrev = tryLookup(
      (n) => lib.lookupFunction<_Int32CallNative, _Int32CallDart>(n),
      'tg_bridge_player_next_prev',
    );
    _transcribeVoice = tryLookup(
      (n) => lib.lookupFunction<_Uint64Int64Native, _Uint64Int64Dart>(n),
      'tg_bridge_transcribe_voice',
    );
    _sendMediaAdvanced = tryLookup(
      (n) =>
          lib.lookupFunction<_SendMediaAdvancedNative, _SendMediaAdvancedDart>(
              n),
      'tg_bridge_send_media_advanced',
    );
    _sendMessageEx = tryLookup(
      (n) => lib.lookupFunction<_SendMessageExNative, _SendMessageExDart>(n),
      'tg_bridge_send_message_ex',
    );
    _toggleTodoItem = tryLookup(
      (n) => lib.lookupFunction<_ToggleTodoItemNative, _ToggleTodoItemDart>(n),
      'tg_bridge_toggle_todo_item',
    );
    _loadPollVoters = tryLookup(
      (n) => lib.lookupFunction<_LoadPollVotersNative, _LoadPollVotersDart>(n),
      'tg_bridge_load_poll_voters',
    );
    _unlockPaidMedia = tryLookup(
      (n) => lib.lookupFunction<_Uint64Int64Native, _Uint64Int64Dart>(n),
      'tg_bridge_unlock_paid_media',
    );
    _queryInlineBot = tryLookup(
      (n) => lib.lookupFunction<_QueryInlineBotNative, _QueryInlineBotDart>(n),
      'tg_bridge_query_inline_bot',
    );
    _sendInlineResult = tryLookup(
      (n) =>
          lib.lookupFunction<_SendInlineResultNative, _SendInlineResultDart>(n),
      'tg_bridge_send_inline_result',
    );
    _searchChatMessagesEx = tryLookup(
      (n) => lib.lookupFunction<_SearchChatMessagesExNative,
          _SearchChatMessagesExDart>(n),
      'tg_bridge_search_chat_messages_ex',
    );
    _translateChat = tryLookup(
      (n) => lib.lookupFunction<_TranslateChatNative, _TranslateChatDart>(n),
      'tg_bridge_translate_chat',
    );
    _pinDialogInFolder = tryLookup(
      (n) =>
          lib.lookupFunction<_PinDialogInFolderNative, _PinDialogInFolderDart>(
              n),
      'tg_bridge_pin_dialog_in_folder',
    );
    _reorderFolders = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_reorder_folders',
    );
    _exportFolderLink = tryLookup(
      (n) =>
          lib.lookupFunction<_ExportFolderLinkNative, _ExportFolderLinkDart>(n),
      'tg_bridge_export_folder_link',
    );
    _checkFolderLink = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_check_folder_link',
    );
    _joinFolderLink = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_join_folder_link',
    );
    _loadSavedSublists = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_saved_sublists',
    );
    _setArchiveAndMute = tryLookup(
      (n) => lib.lookupFunction<_BoolCallNative, _BoolCallDart>(n),
      'tg_bridge_set_archive_and_mute',
    );
    _loadScreenSources = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_screen_sources',
    );
    _callToggleScreenShare = tryLookup(
      (n) => lib.lookupFunction<_Int32PtrUtf8Native, _Int32PtrUtf8Dart>(n),
      'tg_bridge_call_toggle_screen_share',
    );
    _loadCallHistory = tryLookup(
      (n) => lib.lookupFunction<_PairInt32Native, _PairInt32Dart>(n),
      'tg_bridge_load_call_history',
    );
    _setCallAudioPrefs = tryLookup(
      (n) => lib.lookupFunction<_PairInt32Native, _PairInt32Dart>(n),
      'tg_bridge_set_call_audio_prefs',
    );
    _storyVideoControl = tryLookup(
      (n) => lib
          .lookupFunction<_StoryVideoControlNative, _StoryVideoControlDart>(n),
      'tg_bridge_story_video_control',
    );
    _loadStoryArchive = tryLookup(
      (n) => lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(n),
      'tg_bridge_load_story_archive',
    );
    _activateStoryStealth = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_activate_story_stealth',
    );
    _loadStoryViews = tryLookup(
      (n) => lib.lookupFunction<_ReactStoryNative, _ReactStoryDart>(n),
      'tg_bridge_load_story_views',
    );
    _replyStory = tryLookup(
      (n) => lib.lookupFunction<_ReactStoryNative, _ReactStoryDart>(n),
      'tg_bridge_reply_story',
    );
    _sendStory = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_send_story',
    );
    _storyAction = tryLookup(
      (n) => lib.lookupFunction<_ReactStoryNative, _ReactStoryDart>(n),
      'tg_bridge_story_action',
    );
    _loadAdminLog = tryLookup(
      (n) => lib.lookupFunction<_LoadAdminLogNative, _LoadAdminLogDart>(n),
      'tg_bridge_load_admin_log',
    );
    _loadJoinRequests = tryLookup(
      (n) =>
          lib.lookupFunction<_LoadParticipantsNative, _LoadParticipantsDart>(n),
      'tg_bridge_load_join_requests',
    );
    _processJoinRequest = tryLookup(
      (n) => lib.lookupFunction<_ProcessJoinRequestNative,
          _ProcessJoinRequestDart>(n),
      'tg_bridge_process_join_request',
    );
    _loadForumDefaultIcons = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_forum_default_icons',
    );
    _loadSimilarChannels = tryLookup(
      (n) => lib.lookupFunction<_Int64CallNative, _Int64CallDart>(n),
      'tg_bridge_load_similar_channels',
    );
    _loadChannelStats = tryLookup(
      (n) => lib.lookupFunction<_Int64CallNative, _Int64CallDart>(n),
      'tg_bridge_load_channel_stats',
    );
    _sendWebAppData = tryLookup(
      (n) =>
          lib.lookupFunction<_LoadParticipantsNative, _LoadParticipantsDart>(n),
      'tg_bridge_send_webapp_data',
    );
    _openWebAppInvoice = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_open_webapp_invoice',
    );
    _walletAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_wallet_action',
    );
    _loadResaleStarGifts = tryLookup(
      (n) => lib.lookupFunction<_LoadResaleStarGiftsNative,
          _LoadResaleStarGiftsDart>(n),
      'tg_bridge_load_resale_star_gifts',
    );
    _buyResaleStarGift = tryLookup(
      (n) =>
          lib.lookupFunction<_BuyResaleStarGiftNative, _BuyResaleStarGiftDart>(
              n),
      'tg_bridge_buy_resale_star_gift',
    );
    _updateStarGiftPrice = tryLookup(
      (n) => lib.lookupFunction<_UpdateStarGiftPriceNative,
          _UpdateStarGiftPriceDart>(n),
      'tg_bridge_update_star_gift_price',
    );
    _loadStarGiftUpgradePreview = tryLookup(
      (n) => lib.lookupFunction<_Uint64CallNative, _Uint64CallDart>(n),
      'tg_bridge_load_star_gift_upgrade_preview',
    );
    _upgradeStarGift = tryLookup(
      (n) =>
          lib.lookupFunction<_UpgradeStarGiftNative, _UpgradeStarGiftDart>(n),
      'tg_bridge_upgrade_star_gift',
    );
    _transferStarGift = tryLookup(
      (n) =>
          lib.lookupFunction<_TransferStarGiftNative, _TransferStarGiftDart>(n),
      'tg_bridge_transfer_star_gift',
    );
    _starGiftAuction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_star_gift_auction',
    );
    _starGiftOffer = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_star_gift_offer',
    );
    _starGiftCraft = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_star_gift_craft',
    );
    _starGiftCollections = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_star_gift_collections',
    );
    _wearStarGift = tryLookup(
      (n) => lib.lookupFunction<_WearStarGiftNative, _WearStarGiftDart>(n),
      'tg_bridge_wear_star_gift',
    );
    _loadPremiumGiftOptions = tryLookup(
      (n) => lib.lookupFunction<_Int64CallNative, _Int64CallDart>(n),
      'tg_bridge_load_premium_gift_options',
    );
    _giftPremiumStars = tryLookup(
      (n) =>
          lib.lookupFunction<_GiftPremiumStarsNative, _GiftPremiumStarsDart>(n),
      'tg_bridge_gift_premium_stars',
    );
    _giftCodeAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchInt32Native, _SetSearchInt32Dart>(n),
      'tg_bridge_gift_code_action',
    );
    _loadGiveawayInfo = tryLookup(
      (n) => lib.lookupFunction<_PairInt64Native, _PairInt64Dart>(n),
      'tg_bridge_load_giveaway_info',
    );
    _loadStarsOptions = tryLookup(
      (n) => lib.lookupFunction<_Int64CallNative, _Int64CallDart>(n),
      'tg_bridge_load_stars_options',
    );
    _loadStarsRevenue = tryLookup(
      (n) => lib.lookupFunction<_Int64Int32Native, _Int64Int32Dart>(n),
      'tg_bridge_load_stars_revenue',
    );
    _withdrawStarsRevenue = tryLookup(
      (n) => lib.lookupFunction<_WithdrawStarsRevenueNative,
          _WithdrawStarsRevenueDart>(n),
      'tg_bridge_withdraw_stars_revenue',
    );
    _starsSubscriptions = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_stars_subscriptions',
    );
    _paymentAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_payment_action',
    );
    _paidReactionAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_paid_reaction_action',
    );

    // Wave D bindings
    _loadInstantView = tryLookup(
      (n) => lib.lookupFunction<_PtrUtf8Int64Native, _PtrUtf8Int64Dart>(n),
      'tg_bridge_load_instant_view',
    );
    _exportAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_export_action',
    );
    _pasteClipboardRich = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_paste_clipboard_rich',
    );
    _storageAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_storage_action',
    );
    _proxyAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_proxy_action',
    );
    _setAutoLock = tryLookup(
      (n) => lib.lookupFunction<_Int32CallNative, _Int32CallDart>(n),
      'tg_bridge_set_auto_lock',
    );
    _cloudPasswordExtra = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_cloud_password_extra',
    );
    _loadWebsites = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_websites',
    );
    _terminateWebsite = tryLookup(
      (n) => lib.lookupFunction<_Uint64Int32Native, _Uint64Int32Dart>(n),
      'tg_bridge_terminate_website',
    );
    _sensitiveContentAction = tryLookup(
      (n) => lib.lookupFunction<_PairInt32Native, _PairInt32Dart>(n),
      'tg_bridge_sensitive_content',
    );
    _globalPrivacyAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_global_privacy_action',
    );
    _passkeysAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_passkeys_action',
    );
    _businessAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_business_action',
    );
    _spellcheckAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_spellcheck_action',
    );
    _hotkeysAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_hotkeys_action',
    );
    _ayuDbAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_ayu_db_action',
    );
    _setDownloadBoost = tryLookup(
      (n) => lib.lookupFunction<_Int32CallNative, _Int32CallDart>(n),
      'tg_bridge_set_download_boost',
    );
    _pickSavePath = tryLookup(
      (n) => lib.lookupFunction<_Int64PtrUtf8Native, _Int64PtrUtf8Dart>(n),
      'tg_bridge_pick_save_path',
    );
    _saveMediaToPath = tryLookup(
      (n) => lib.lookupFunction<_EditMessageNative, _EditMessageDart>(n),
      'tg_bridge_save_media_to_path',
    );
    _readTextFile = tryLookup(
      (n) => lib.lookupFunction<_Int64PtrUtf8Native, _Int64PtrUtf8Dart>(n),
      'tg_bridge_read_text_file',
    );
    _writeTextFile = tryLookup(
      (n) =>
          lib.lookupFunction<_Int64TwoPtrUtf8Native, _Int64TwoPtrUtf8Dart>(n),
      'tg_bridge_write_text_file',
    );

    // Phase 2 bindings
    _loadMessageReactionsList = tryLookup(
      (n) => lib.lookupFunction<_LoadMessageReactionsListNative,
          _LoadMessageReactionsListDart>(n),
      'tg_bridge_load_message_reactions_list',
    );
    _loadStickerSetPreview = tryLookup(
      (n) => lib.lookupFunction<_LoadStickerSetPreviewNative,
          _LoadStickerSetPreviewDart>(n),
      'tg_bridge_load_sticker_set_preview',
    );
    _toggleStickerSetInstalled = tryLookup(
      (n) => lib.lookupFunction<_ToggleStickerSetInstalledNative,
          _ToggleStickerSetInstalledDart>(n),
      'tg_bridge_toggle_sticker_set_installed',
    );
    _searchStickerSets = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_search_sticker_sets',
    );
    _loadAvailableEffects = tryLookup(
      (n) => lib.lookupFunction<_VoidCall2Native, _VoidCall2Dart>(n),
      'tg_bridge_load_available_effects',
    );
    _sendMessageWithEffect = tryLookup(
      (n) => lib.lookupFunction<_SendMessageWithEffectNative,
          _SendMessageWithEffectDart>(n),
      'tg_bridge_send_message_with_effect',
    );
    _loadSavedReactionTags = tryLookup(
      (n) => lib.lookupFunction<_Uint64CallNative, _Uint64CallDart>(n),
      'tg_bridge_load_saved_reaction_tags',
    );
    _searchSavedByTag = tryLookup(
      (n) =>
          lib.lookupFunction<_SearchSavedByTagNative, _SearchSavedByTagDart>(n),
      'tg_bridge_search_saved_by_tag',
    );
    _toggleFavedSticker = tryLookup(
      (n) => lib.lookupFunction<_Uint64Int32Native, _Uint64Int32Dart>(n),
      'tg_bridge_toggle_faved_sticker',
    );
    _saveMediaBatch = tryLookup(
      (n) => lib.lookupFunction<_SaveMediaBatchNative, _SaveMediaBatchDart>(n),
      'tg_bridge_save_media_batch',
    );

    // Phase 3 bindings
    _accountProfileAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_account_profile_action',
    );
    _peerNotifyAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_peer_notify_action',
    );
    _ringtonesAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_ringtones_action',
    );
    _sessionSettingsAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_session_settings_action',
    );
    _repostStory = tryLookup(
      (n) => lib.lookupFunction<_RepostStoryNative, _RepostStoryDart>(n),
      'tg_bridge_repost_story',
    );

    // Overhaul bindings
    _loadStarsTransactions = tryLookup(
      (n) => lib.lookupFunction<_TwoPtrUtf8Native, _TwoPtrUtf8Dart>(n),
      'tg_bridge_load_stars_transactions',
    );
    _loadAffiliatePrograms = tryLookup(
      (n) => lib.lookupFunction<_TwoPtrUtf8Native, _TwoPtrUtf8Dart>(n),
      'tg_bridge_load_affiliate_programs',
    );
    _sendAsAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_send_as_action',
    );
    _messageExtraAction = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_message_extra_action',
    );
    _loadStarGiftsPaged = tryLookup(
      (n) => lib.lookupFunction<_LoadStarGiftsPagedNative,
          _LoadStarGiftsPagedDart>(n),
      'tg_bridge_load_star_gifts_paged',
    );
    _resolveUsernameInfo = tryLookup(
      (n) => lib.lookupFunction<_SetSearchNative, _SetSearchDart>(n),
      'tg_bridge_resolve_username_info',
    );
  }

  void loadStarGiftsPaged(
    int peerId, {
    String offset = '',
    int collectionId = 0,
    int sortFlags = 0,
  }) {
    final fn = _loadStarGiftsPaged;
    if (!_connected || peerId == 0) {
      return;
    }
    if (fn == null) {
      if (offset.isEmpty) {
        loadStarGifts(peerId);
      }
      return;
    }
    final offsetPtr = offset.toNativeUtf8();
    try {
      fn(peerId, offsetPtr, collectionId, sortFlags);
    } finally {
      calloc.free(offsetPtr);
    }
  }

  void resolveUsernameInfo(String username) {
    final fn = _resolveUsernameInfo;
    final cleaned = username.trim();
    if (!_connected || fn == null || cleaned.isEmpty) {
      return;
    }
    final ptr = cleaned.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void loadAvailableReactions(int peerId) {
    if (_connected && peerId != 0) {
      _loadAvailableReactions?.call(peerId);
    }
  }

  void forwardMessagesBatch(
    int fromPeerId,
    List<int> msgIds,
    int toPeerId, {
    bool hideSender = false,
    String comment = '',
  }) {
    final fn = _forwardMessagesBatch;
    if (!_connected ||
        fn == null ||
        fromPeerId == 0 ||
        toPeerId == 0 ||
        msgIds.isEmpty) {
      return;
    }
    final csv = msgIds.where((id) => id != 0).join(',');
    if (csv.isEmpty) {
      return;
    }
    final csvPtr = csv.toNativeUtf8();
    final commentPtr = comment.toNativeUtf8();
    try {
      fn(fromPeerId, csvPtr, toPeerId, hideSender, commentPtr);
    } finally {
      calloc.free(csvPtr);
      calloc.free(commentPtr);
    }
  }

  void loadStarGiftCatalog() {
    if (_connected) {
      _loadStarGiftCatalog?.call();
    }
  }

  void sendStarGift(
    int peerId,
    int giftId, {
    String message = '',
    bool hideName = false,
    bool includeUpgrade = false,
  }) {
    final fn = _sendStarGift;
    if (!_connected || fn == null || peerId == 0 || giftId == 0) {
      return;
    }
    final msgPtr = message.toNativeUtf8();
    try {
      fn(peerId, giftId, msgPtr, hideName, includeUpgrade);
    } finally {
      calloc.free(msgPtr);
    }
  }

  void manageStarGift(int peerId, String savedId, String action) {
    final fn = _manageStarGift;
    if (!_connected ||
        fn == null ||
        peerId == 0 ||
        savedId.isEmpty ||
        action.isEmpty) {
      return;
    }
    final savedPtr = savedId.toNativeUtf8();
    final actionPtr = action.toNativeUtf8();
    try {
      fn(peerId, savedPtr, actionPtr);
    } finally {
      calloc.free(savedPtr);
      calloc.free(actionPtr);
    }
  }

  void loadWalletState() {
    if (_connected) {
      _loadWalletState?.call();
    }
  }

  void walletEstimateFee(String destination, int amountNano, String comment) {
    final fn = _walletEstimateFee;
    if (!_connected || fn == null || destination.trim().isEmpty) {
      return;
    }
    final destPtr = destination.trim().toNativeUtf8();
    final commentPtr = comment.toNativeUtf8();
    try {
      fn(destPtr, amountNano, commentPtr);
    } finally {
      calloc.free(destPtr);
      calloc.free(commentPtr);
    }
  }

  void walletSend(String destination, int amountNano, String comment) {
    final fn = _walletSend;
    if (!_connected ||
        fn == null ||
        destination.trim().isEmpty ||
        amountNano <= 0) {
      return;
    }
    final destPtr = destination.trim().toNativeUtf8();
    final commentPtr = comment.toNativeUtf8();
    try {
      fn(destPtr, amountNano, commentPtr);
    } finally {
      calloc.free(destPtr);
      calloc.free(commentPtr);
    }
  }

  void openNativeWallet() {
    if (_connected) {
      _openNativeWallet?.call();
    }
  }

  void videoViewerOpen(int peerId, int msgId, int docId) {
    if (_connected && (peerId != 0 || docId != 0)) {
      _videoViewerOpen?.call(peerId, msgId, docId);
    }
  }

  void videoViewerControl(String action, [double value = 0.0]) {
    final fn = _videoViewerControl;
    if (!_connected || fn == null || action.isEmpty) {
      return;
    }
    final actionPtr = action.toNativeUtf8();
    try {
      fn(actionPtr, value);
    } finally {
      calloc.free(actionPtr);
    }
  }

  void playerSetSpeed(double speed) {
    if (_connected && speed > 0) {
      _playerSetSpeed?.call(speed);
    }
  }

  void playerNextPrev(int delta) {
    if (_connected && delta != 0) {
      _playerNextPrev?.call(delta);
    }
  }

  void transcribeVoice(int peerId, int msgId) {
    if (_connected && peerId != 0 && msgId != 0) {
      _transcribeVoice?.call(peerId, msgId);
    }
  }

  void sendMediaAdvanced(
    int peerId,
    String pathsCsv, {
    String caption = '',
    bool asDocument = false,
    bool spoiler = false,
    int ttlSeconds = 0,
    bool hdPhoto = false,
    bool silent = false,
    int scheduleDate = 0,
    int replyToMsgId = 0,
    int topicRootId = 0,
  }) {
    final fn = _sendMediaAdvanced;
    if (!_connected || fn == null || peerId == 0 || pathsCsv.isEmpty) {
      return;
    }
    final pathsPtr = pathsCsv.toNativeUtf8();
    final capPtr = caption.toNativeUtf8();
    try {
      fn(
        peerId,
        pathsPtr,
        capPtr,
        asDocument,
        spoiler,
        ttlSeconds,
        hdPhoto,
        silent,
        scheduleDate,
        replyToMsgId,
        topicRootId,
      );
    } finally {
      calloc.free(pathsPtr);
      calloc.free(capPtr);
    }
  }

  void sendMessageEx(
    int peerId,
    String text, {
    int replyToMsgId = 0,
    int topicRootId = 0,
    String quoteText = '',
    int quoteOffset = 0,
    bool silent = false,
    int scheduleDate = 0,
    bool disableWebPagePreview = false,
    bool invertMedia = false,
  }) {
    final fn = _sendMessageEx;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final textPtr = text.toNativeUtf8();
    final quotePtr = quoteText.toNativeUtf8();
    try {
      fn(
        peerId,
        textPtr,
        replyToMsgId,
        topicRootId,
        quotePtr,
        quoteOffset,
        silent,
        scheduleDate,
        disableWebPagePreview,
        invertMedia,
      );
    } finally {
      calloc.free(textPtr);
      calloc.free(quotePtr);
    }
  }

  void toggleTodoItem(int peerId, int msgId, int todoId, bool completed) {
    if (_connected && peerId != 0 && msgId != 0) {
      _toggleTodoItem?.call(peerId, msgId, todoId, completed);
    }
  }

  void loadPollVoters(int peerId, int msgId, String optionHex) {
    final fn = _loadPollVoters;
    if (!_connected || fn == null || peerId == 0 || msgId == 0) {
      return;
    }
    final optPtr = optionHex.toNativeUtf8();
    try {
      fn(peerId, msgId, optPtr);
    } finally {
      calloc.free(optPtr);
    }
  }

  void unlockPaidMedia(int peerId, int msgId) {
    if (_connected && peerId != 0 && msgId != 0) {
      _unlockPaidMedia?.call(peerId, msgId);
    }
  }

  void queryInlineBot(
    int peerId,
    String botUsername,
    String query, [
    String offset = '',
  ]) {
    final fn = _queryInlineBot;
    if (!_connected || fn == null || peerId == 0 || botUsername.isEmpty) {
      return;
    }
    final botPtr = botUsername.toNativeUtf8();
    final queryPtr = query.toNativeUtf8();
    final offsetPtr = offset.toNativeUtf8();
    try {
      fn(peerId, botPtr, queryPtr, offsetPtr);
    } finally {
      calloc.free(botPtr);
      calloc.free(queryPtr);
      calloc.free(offsetPtr);
    }
  }

  void sendInlineResult(
    int peerId,
    int botId,
    int queryId,
    String resultId, [
    int replyToMsgId = 0,
    int topicRootId = 0,
  ]) {
    final fn = _sendInlineResult;
    if (!_connected ||
        fn == null ||
        peerId == 0 ||
        botId == 0 ||
        queryId == 0 ||
        resultId.isEmpty) {
      return;
    }
    final resPtr = resultId.toNativeUtf8();
    try {
      fn(peerId, botId, queryId, resPtr, replyToMsgId, topicRootId);
    } finally {
      calloc.free(resPtr);
    }
  }

  void searchChatMessagesEx(
    int peerId,
    String query, [
    int fromPeerId = 0,
    int minDate = 0,
    int maxDate = 0,
  ]) {
    final fn = _searchChatMessagesEx;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final queryPtr = query.toNativeUtf8();
    try {
      fn(peerId, queryPtr, fromPeerId, minDate, maxDate);
    } finally {
      calloc.free(queryPtr);
    }
  }

  void translateChat(int peerId, String toLang, bool enabled) {
    final fn = _translateChat;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final langPtr = toLang.toNativeUtf8();
    try {
      fn(peerId, langPtr, enabled);
    } finally {
      calloc.free(langPtr);
    }
  }

  void pinDialogInFolder(int peerId, int filterId, bool pinned) {
    if (_connected && peerId != 0) {
      _pinDialogInFolder?.call(peerId, filterId, pinned);
    }
  }

  void reorderFolders(List<int> ids) {
    final fn = _reorderFolders;
    if (!_connected || fn == null || ids.isEmpty) {
      return;
    }
    final idsPtr = ids.join(',').toNativeUtf8();
    try {
      fn(idsPtr);
    } finally {
      calloc.free(idsPtr);
    }
  }

  void exportFolderLink(int filterId, String title) {
    final fn = _exportFolderLink;
    if (!_connected || fn == null || filterId == 0) {
      return;
    }
    final titlePtr = title.toNativeUtf8();
    try {
      fn(filterId, titlePtr);
    } finally {
      calloc.free(titlePtr);
    }
  }

  void checkFolderLink(String slug) {
    final fn = _checkFolderLink;
    if (!_connected || fn == null || slug.isEmpty) {
      return;
    }
    final slugPtr = slug.toNativeUtf8();
    try {
      fn(slugPtr);
    } finally {
      calloc.free(slugPtr);
    }
  }

  void joinFolderLink(String slug) {
    final fn = _joinFolderLink;
    if (!_connected || fn == null || slug.isEmpty) {
      return;
    }
    final slugPtr = slug.toNativeUtf8();
    try {
      fn(slugPtr);
    } finally {
      calloc.free(slugPtr);
    }
  }

  void loadSavedSublists() {
    if (_connected) {
      _loadSavedSublists?.call();
    }
  }

  void setArchiveAndMute(bool enabled) {
    if (_connected) {
      _setArchiveAndMute?.call(enabled);
    }
  }

  void loadScreenSources() {
    if (_connected) {
      _loadScreenSources?.call();
    }
  }

  void callToggleScreenShare(bool enabled, String sourceId) {
    final fn = _callToggleScreenShare;
    if (!_connected || fn == null) {
      return;
    }
    final srcPtr = sourceId.toNativeUtf8();
    try {
      fn(enabled ? 1 : 0, srcPtr);
    } finally {
      calloc.free(srcPtr);
    }
  }

  void loadCallHistory({int offsetId = 0, int limit = 40}) {
    if (_connected) {
      _loadCallHistory?.call(offsetId, limit);
    }
  }

  void setCallAudioPrefs(bool noiseSuppression, bool audioDucking) {
    if (_connected) {
      _setCallAudioPrefs?.call(
        noiseSuppression ? 1 : 0,
        audioDucking ? 1 : 0,
      );
    }
  }

  void storyVideoControl(
    int peerId,
    int storyId,
    String action, {
    int argMs = 0,
  }) {
    final fn = _storyVideoControl;
    if (!_connected || fn == null || action.isEmpty) {
      return;
    }
    final actionPtr = action.toNativeUtf8();
    try {
      fn(peerId, storyId, actionPtr, argMs);
    } finally {
      calloc.free(actionPtr);
    }
  }

  void loadStoryArchive(int peerId, int albumId) {
    if (_connected && peerId != 0) {
      _loadStoryArchive?.call(peerId, albumId);
    }
  }

  void activateStoryStealth() {
    if (_connected) {
      _activateStoryStealth?.call();
    }
  }

  void loadStoryViews(int peerId, int storyId, {String offset = ''}) {
    final fn = _loadStoryViews;
    if (!_connected || fn == null || peerId == 0 || storyId == 0) {
      return;
    }
    final offsetPtr = offset.toNativeUtf8();
    try {
      fn(peerId, storyId, offsetPtr);
    } finally {
      calloc.free(offsetPtr);
    }
  }

  void replyStory(int peerId, int storyId, String text) {
    final fn = _replyStory;
    if (!_connected ||
        fn == null ||
        peerId == 0 ||
        storyId == 0 ||
        text.isEmpty) {
      return;
    }
    final textPtr = text.toNativeUtf8();
    try {
      fn(peerId, storyId, textPtr);
    } finally {
      calloc.free(textPtr);
    }
  }

  void sendStory(String jsonPayload) => _callStringFn(_sendStory, jsonPayload);

  void storyAction(int peerId, int storyId, String action) {
    final fn = _storyAction;
    if (!_connected ||
        fn == null ||
        peerId == 0 ||
        storyId == 0 ||
        action.isEmpty) {
      return;
    }
    final actionPtr = action.toNativeUtf8();
    try {
      fn(peerId, storyId, actionPtr);
    } finally {
      calloc.free(actionPtr);
    }
  }

  void loadAdminLog(
    int peerId, {
    String query = '',
    int filterMask = 0,
    int maxId = 0,
  }) {
    final fn = _loadAdminLog;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final queryPtr = query.toNativeUtf8();
    try {
      fn(peerId, queryPtr, filterMask, maxId);
    } finally {
      calloc.free(queryPtr);
    }
  }

  void loadJoinRequests(
    int peerId, {
    String link = '',
    String query = '',
  }) {
    final fn = _loadJoinRequests;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final linkPtr = link.toNativeUtf8();
    final queryPtr = query.toNativeUtf8();
    try {
      fn(peerId, linkPtr, queryPtr);
    } finally {
      calloc.free(linkPtr);
      calloc.free(queryPtr);
    }
  }

  void processJoinRequest(
    int peerId,
    int userId, {
    String link = '',
    required bool approve,
    bool all = false,
  }) {
    final fn = _processJoinRequest;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final linkPtr = link.toNativeUtf8();
    try {
      fn(peerId, userId, linkPtr, approve ? 1 : 0, all ? 1 : 0);
    } finally {
      calloc.free(linkPtr);
    }
  }

  void loadForumDefaultIcons() {
    if (_connected) {
      _loadForumDefaultIcons?.call();
    }
  }

  void loadSimilarChannels(int peerId) {
    if (_connected && peerId != 0) {
      _loadSimilarChannels?.call(peerId);
    }
  }

  void loadChannelStats(int peerId) {
    if (_connected && peerId != 0) {
      _loadChannelStats?.call(peerId);
    }
  }

  void sendWebAppData(int botPeerId, String buttonText, String data) {
    final fn = _sendWebAppData;
    if (!_connected || fn == null || botPeerId == 0) {
      return;
    }
    final btnPtr = buttonText.toNativeUtf8();
    final dataPtr = data.toNativeUtf8();
    try {
      fn(botPeerId, btnPtr, dataPtr);
    } finally {
      calloc.free(btnPtr);
      calloc.free(dataPtr);
    }
  }

  void openWebAppInvoice(String slug) {
    final fn = _openWebAppInvoice;
    if (!_connected || fn == null || slug.isEmpty) {
      return;
    }
    _callStringFn(fn, slug);
  }

  void walletAction(String jsonPayload) =>
      _callStringFn(_walletAction, jsonPayload);

  void loadResaleStarGifts(
    int giftId,
    String sortMode, {
    bool starsOnly = false,
    bool tonOnly = false,
    String offset = '',
  }) {
    final fn = _loadResaleStarGifts;
    if (!_connected || fn == null || giftId == 0) {
      return;
    }
    final sortPtr = sortMode.toNativeUtf8();
    final offsetPtr = offset.toNativeUtf8();
    try {
      fn(giftId, sortPtr, starsOnly ? 1 : 0, tonOnly ? 1 : 0, offsetPtr);
    } finally {
      calloc.free(sortPtr);
      calloc.free(offsetPtr);
    }
  }

  void buyResaleStarGift(
    String slug, {
    int toPeerId = 0,
    bool payTon = false,
    String message = '',
    bool showName = true,
  }) {
    final fn = _buyResaleStarGift;
    if (!_connected || fn == null || slug.isEmpty) {
      return;
    }
    final slugPtr = slug.toNativeUtf8();
    final msgPtr = message.toNativeUtf8();
    try {
      fn(slugPtr, toPeerId, payTon ? 1 : 0, msgPtr, showName ? 1 : 0);
    } finally {
      calloc.free(slugPtr);
      calloc.free(msgPtr);
    }
  }

  void updateStarGiftPrice(
    String savedId,
    int amount, {
    bool isTon = false,
  }) {
    final fn = _updateStarGiftPrice;
    if (!_connected || fn == null || savedId.isEmpty) {
      return;
    }
    final savedPtr = savedId.toNativeUtf8();
    try {
      fn(savedPtr, amount, isTon ? 1 : 0);
    } finally {
      calloc.free(savedPtr);
    }
  }

  void loadStarGiftUpgradePreview(int giftId) {
    if (_connected && giftId != 0) {
      _loadStarGiftUpgradePreview?.call(giftId);
    }
  }

  void upgradeStarGift(
    String savedId, {
    bool keepOriginalDetails = true,
    bool payStars = true,
  }) {
    final fn = _upgradeStarGift;
    if (!_connected || fn == null || savedId.isEmpty) {
      return;
    }
    final savedPtr = savedId.toNativeUtf8();
    try {
      fn(savedPtr, keepOriginalDetails ? 1 : 0, payStars ? 1 : 0);
    } finally {
      calloc.free(savedPtr);
    }
  }

  void transferStarGift(
    String savedId,
    int toPeerId, {
    bool payStars = true,
  }) {
    final fn = _transferStarGift;
    if (!_connected || fn == null || savedId.isEmpty || toPeerId == 0) {
      return;
    }
    final savedPtr = savedId.toNativeUtf8();
    try {
      fn(savedPtr, toPeerId, payStars ? 1 : 0);
    } finally {
      calloc.free(savedPtr);
    }
  }

  void starGiftAuction(String jsonPayload) =>
      _callStringFn(_starGiftAuction, jsonPayload);

  void starGiftOffer(String jsonPayload) =>
      _callStringFn(_starGiftOffer, jsonPayload);

  void starGiftCraft(String jsonPayload) =>
      _callStringFn(_starGiftCraft, jsonPayload);

  void starGiftCollections(String jsonPayload) =>
      _callStringFn(_starGiftCollections, jsonPayload);

  void wearStarGift(int collectibleId, String mode) {
    final fn = _wearStarGift;
    if (!_connected || fn == null) {
      return;
    }
    final modePtr = mode.toNativeUtf8();
    try {
      fn(collectibleId, modePtr);
    } finally {
      calloc.free(modePtr);
    }
  }

  void loadPremiumGiftOptions({int peerId = 0}) {
    if (_connected) {
      _loadPremiumGiftOptions?.call(peerId);
    }
  }

  void giftPremiumStars(int userId, int months, {String message = ''}) {
    final fn = _giftPremiumStars;
    if (!_connected || fn == null || userId == 0 || months <= 0) {
      return;
    }
    final msgPtr = message.toNativeUtf8();
    try {
      fn(userId, months, msgPtr);
    } finally {
      calloc.free(msgPtr);
    }
  }

  void giftCodeAction(String slug, {bool apply = false}) {
    final fn = _giftCodeAction;
    if (!_connected || fn == null || slug.isEmpty) {
      return;
    }
    final slugPtr = slug.toNativeUtf8();
    try {
      fn(slugPtr, apply ? 1 : 0);
    } finally {
      calloc.free(slugPtr);
    }
  }

  void loadGiveawayInfo(int peerId, int msgId) {
    if (_connected && peerId != 0 && msgId != 0) {
      _loadGiveawayInfo?.call(peerId, msgId);
    }
  }

  void loadStarsOptions({int userId = 0}) {
    if (_connected) {
      _loadStarsOptions?.call(userId);
    }
  }

  void loadStarsRevenue(int peerId, {bool isTon = false}) {
    if (_connected && peerId != 0) {
      _loadStarsRevenue?.call(peerId, isTon ? 1 : 0);
    }
  }

  void withdrawStarsRevenue(
    int peerId, {
    bool isTon = false,
    int amount = 0,
    String cloudPassword = '',
  }) {
    final fn = _withdrawStarsRevenue;
    if (!_connected || fn == null || peerId == 0) {
      return;
    }
    final pwdPtr = cloudPassword.toNativeUtf8();
    try {
      fn(peerId, isTon ? 1 : 0, amount, pwdPtr);
    } finally {
      calloc.free(pwdPtr);
    }
  }

  void starsSubscriptions(String jsonPayload) =>
      _callStringFn(_starsSubscriptions, jsonPayload);

  void paymentAction(String jsonPayload) =>
      _callStringFn(_paymentAction, jsonPayload);

  void paidReactionAction(String jsonPayload) =>
      _callStringFn(_paidReactionAction, jsonPayload);

  // Wave D API
  void loadInstantView(String url, {int hash = 0}) {
    final fn = _loadInstantView;
    if (!_connected || fn == null || url.isEmpty) {
      return;
    }
    final urlPtr = url.toNativeUtf8();
    try {
      fn(urlPtr, hash);
    } finally {
      calloc.free(urlPtr);
    }
  }

  void exportAction(String jsonPayload) =>
      _callStringFn(_exportAction, jsonPayload);

  void pasteClipboardRich() {
    if (_connected) {
      _pasteClipboardRich?.call();
    }
  }

  void storageAction(String jsonPayload) =>
      _callStringFn(_storageAction, jsonPayload);

  void proxyAction(String jsonPayload) =>
      _callStringFn(_proxyAction, jsonPayload);

  void setAutoLock(int seconds) {
    if (_connected) {
      _setAutoLock?.call(seconds);
    }
  }

  void cloudPasswordExtra(String jsonPayload) =>
      _callStringFn(_cloudPasswordExtra, jsonPayload);

  void loadWebsites() {
    if (_connected) {
      _loadWebsites?.call();
    }
  }

  void terminateWebsite(int hash, {bool blockBot = false}) {
    if (_connected && hash != 0) {
      _terminateWebsite?.call(hash, blockBot ? 1 : 0);
    }
  }

  void sensitiveContentAction(int action, {bool enabled = false}) {
    if (_connected) {
      _sensitiveContentAction?.call(action, enabled ? 1 : 0);
    }
  }

  void globalPrivacyAction(String jsonPayload) =>
      _callStringFn(_globalPrivacyAction, jsonPayload);

  void passkeysAction(String jsonPayload) =>
      _callStringFn(_passkeysAction, jsonPayload);

  void businessAction(String jsonPayload) =>
      _callStringFn(_businessAction, jsonPayload);

  void spellcheckAction(String jsonPayload) =>
      _callStringFn(_spellcheckAction, jsonPayload);

  void hotkeysAction(String jsonPayload) =>
      _callStringFn(_hotkeysAction, jsonPayload);

  void ayuDbAction(String jsonPayload) =>
      _callStringFn(_ayuDbAction, jsonPayload);

  void setDownloadBoost(int level) {
    if (_connected) {
      _setDownloadBoost?.call(level.clamp(0, 2));
    }
  }

  void pickSavePath(int requestId, {String suggestedName = ''}) {
    final fn = _pickSavePath;
    if (!_connected || fn == null) {
      return;
    }
    final namePtr = suggestedName.toNativeUtf8();
    try {
      fn(requestId, namePtr);
    } finally {
      calloc.free(namePtr);
    }
  }

  void saveMediaToPath(int peerId, int msgId, String destPath) {
    final fn = _saveMediaToPath;
    if (!_connected ||
        fn == null ||
        peerId == 0 ||
        msgId == 0 ||
        destPath.isEmpty) {
      return;
    }
    final pathPtr = destPath.toNativeUtf8();
    try {
      fn(peerId, msgId, pathPtr);
    } finally {
      calloc.free(pathPtr);
    }
  }

  void readTextFile(int requestId, String path) {
    final fn = _readTextFile;
    if (!_connected || fn == null || path.isEmpty) {
      return;
    }
    final pathPtr = path.toNativeUtf8();
    try {
      fn(requestId, pathPtr);
    } finally {
      calloc.free(pathPtr);
    }
  }

  void writeTextFile(int requestId, String path, String content) {
    final fn = _writeTextFile;
    if (!_connected || fn == null || path.isEmpty) {
      return;
    }
    final pathPtr = path.toNativeUtf8();
    final contentPtr = content.toNativeUtf8();
    try {
      fn(requestId, pathPtr, contentPtr);
    } finally {
      calloc.free(pathPtr);
      calloc.free(contentPtr);
    }
  }

  void loadMessageReactionsList(
    int peerId,
    int msgId, {
    String reactionEmoji = '',
    int reactionDocId = 0,
    String offset = '',
  }) {
    final fn = _loadMessageReactionsList;
    if (!_connected || fn == null || peerId == 0 || msgId == 0) {
      return;
    }
    final emojiPtr = reactionEmoji.toNativeUtf8();
    final offsetPtr = offset.toNativeUtf8();
    try {
      fn(peerId, msgId, emojiPtr, reactionDocId, offsetPtr);
    } finally {
      calloc.free(emojiPtr);
      calloc.free(offsetPtr);
    }
  }

  void loadStickerSetPreview({
    int setId = 0,
    int accessHash = 0,
    String shortName = '',
  }) {
    final fn = _loadStickerSetPreview;
    final cleanShort = shortName.trim();
    if (!_connected || fn == null || (setId == 0 && cleanShort.isEmpty)) {
      return;
    }
    final shortPtr = cleanShort.toNativeUtf8();
    try {
      fn(setId, accessHash, shortPtr);
    } finally {
      calloc.free(shortPtr);
    }
  }

  void toggleStickerSetInstalled(int setId, int accessHash, bool install) {
    final fn = _toggleStickerSetInstalled;
    if (!_connected || fn == null || setId == 0) {
      return;
    }
    fn(setId, accessHash, install ? 1 : 0);
  }

  void searchStickerSets(String query) {
    final fn = _searchStickerSets;
    if (!_connected || fn == null) {
      return;
    }
    final qPtr = query.trim().toNativeUtf8();
    try {
      fn(qPtr);
    } finally {
      calloc.free(qPtr);
    }
  }

  void loadAvailableEffects() {
    if (_connected) {
      _loadAvailableEffects?.call();
    }
  }

  void sendMessageWithEffect(
    int peerId,
    String text, {
    int replyToMsgId = 0,
    required int effectId,
  }) {
    final fn = _sendMessageWithEffect;
    if (!_connected || fn == null || peerId == 0 || text.trim().isEmpty) {
      return;
    }
    final textPtr = text.toNativeUtf8();
    try {
      fn(peerId, textPtr, replyToMsgId, effectId);
    } finally {
      calloc.free(textPtr);
    }
  }

  void loadSavedReactionTags({int sublistPeerId = 0}) {
    if (_connected) {
      _loadSavedReactionTags?.call(sublistPeerId);
    }
  }

  void searchSavedByTag({
    int sublistPeerId = 0,
    String reactionEmoji = '',
    int reactionDocId = 0,
    int offsetId = 0,
    int limit = 40,
  }) {
    final fn = _searchSavedByTag;
    if (!_connected || fn == null) {
      return;
    }
    final emojiPtr = reactionEmoji.toNativeUtf8();
    try {
      fn(sublistPeerId, emojiPtr, reactionDocId, offsetId, limit);
    } finally {
      calloc.free(emojiPtr);
    }
  }

  void toggleFavedSticker(int docId, bool fave) {
    if (_connected && docId != 0) {
      _toggleFavedSticker?.call(docId, fave ? 1 : 0);
    }
  }

  void saveMediaBatch(int peerId, List<int> msgIds, String destDir) {
    final fn = _saveMediaBatch;
    final cleanDir = destDir.trim();
    if (!_connected ||
        fn == null ||
        peerId == 0 ||
        msgIds.isEmpty ||
        cleanDir.isEmpty) {
      return;
    }
    final csv = msgIds.where((id) => id != 0).join(',');
    if (csv.isEmpty) {
      return;
    }
    final csvPtr = csv.toNativeUtf8();
    final dirPtr = cleanDir.toNativeUtf8();
    try {
      fn(peerId, csvPtr, dirPtr);
    } finally {
      calloc.free(csvPtr);
      calloc.free(dirPtr);
    }
  }

  void accountProfileAction(Map<String, dynamic> payload) =>
      _callJsonFn(_accountProfileAction, payload);

  void peerNotifyAction(Map<String, dynamic> payload) =>
      _callJsonFn(_peerNotifyAction, payload);

  void ringtonesAction(Map<String, dynamic> payload) =>
      _callJsonFn(_ringtonesAction, payload);

  void sessionSettingsAction(Map<String, dynamic> payload) =>
      _callJsonFn(_sessionSettingsAction, payload);

  void loadStarsTransactions(String filter, String offset) =>
      _callTwoStringFn(_loadStarsTransactions, filter, offset);

  void loadAffiliatePrograms(String mode, String offset) =>
      _callTwoStringFn(_loadAffiliatePrograms, mode, offset);

  void sendAsAction(Map<String, dynamic> payload) =>
      _callJsonFn(_sendAsAction, payload);

  void messageExtraAction(Map<String, dynamic> payload) =>
      _callJsonFn(_messageExtraAction, payload);

  void repostStory(
    int fromPeerId,
    int storyId, {
    String caption = '',
    String privacyJson = '{}',
    int periodSec = 86400,
    bool pinned = false,
  }) {
    final fn = _repostStory;
    if (!_connected || fn == null || fromPeerId == 0 || storyId == 0) {
      return;
    }
    final captionPtr = caption.toNativeUtf8();
    final privacyPtr = privacyJson.toNativeUtf8();
    try {
      fn(
        fromPeerId,
        storyId,
        captionPtr,
        privacyPtr,
        periodSec,
        pinned ? 1 : 0,
      );
    } finally {
      calloc.free(captionPtr);
      calloc.free(privacyPtr);
    }
  }

  void dispose() {
    if (_connected) {
      _unregisterPort?.call();
    }
    _receiveSub?.cancel();
    _receivePort?.close();
    _pongController.close();
    _jsonController.close();
    _mediaController.close();
  }
}
