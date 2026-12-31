import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'json_worker.dart';

part 'parts/native_bridge_typedefs.dart';
part 'parts/native_bridge_bind.dart';
part 'parts/native_bridge_bind_optional.dart';
part 'parts/native_bridge_core.dart';
part 'parts/native_bridge_messaging.dart';
part 'parts/native_bridge_media.dart';
part 'parts/native_bridge_social.dart';
part 'parts/native_bridge_settings.dart';
part 'parts/native_bridge_economy.dart';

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

abstract class _NativeBridgeBase {
  final Stopwatch _clock = Stopwatch()..start();
  final StreamController<BridgePong> _pongController =
      StreamController<BridgePong>.broadcast();
  final StreamController<BridgeJsonEvent> _jsonController =
      StreamController<BridgeJsonEvent>.broadcast();
  final StreamController<BridgeMediaEvent> _mediaController =
      StreamController<BridgeMediaEvent>.broadcast();

  ReceivePort? _receivePort;
  StreamSubscription<dynamic>? _receiveSub;
  final JsonWorker _jsonWorker = JsonWorker();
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
  _SelectFolderDart? _markFolderRead;

  void _bindOptionalSymbols(DynamicLibrary lib);

  void _handleMessage(dynamic message) {
    if (message is! List<dynamic> || message.isEmpty) {
      return;
    }
    final eventType = message[0];
    if (eventType == _kEventPong && message.length >= 7) {
      final seq = message[1];
      final clientTsUs = message[2];
      final qtTsUs = message[3];
      final onMainThread = message[4];
      final qtVersion = message[5];
      final platformName = message[6];
      if (seq is! int ||
          clientTsUs is! int ||
          qtTsUs is! int ||
          onMainThread is! bool ||
          qtVersion is! String ||
          platformName is! String ||
          _pongController.isClosed) {
        return;
      }
      final receivedUs = _clock.elapsedMicroseconds;
      _pongController.add(
        BridgePong(
          seq: seq,
          clientTsUs: clientTsUs,
          qtTsUs: qtTsUs,
          receivedTsUs: receivedUs,
          onMainThread: onMainThread,
          qtVersion: qtVersion,
          platformName: platformName,
        ),
      );
    } else if (eventType == _kEventJson && message.length >= 3) {
      final kind = message[1];
      final raw = message[2];
      if (kind is! String || raw is! String) {
        return;
      }
      _jsonWorker.decodeOrdered(
        raw,
        (decoded) {
          if (decoded is Map<String, dynamic> && !_jsonController.isClosed) {
            _jsonController.add(BridgeJsonEvent(kind, decoded));
          }
        },
      );
    } else if (eventType == _kEventMediaBytes && message.length >= 3) {
      final key = message[1];
      final bytes = message[2];
      if (key is! String || bytes is! Uint8List || _mediaController.isClosed) {
        return;
      }
      _mediaController.add(BridgeMediaEvent(key, bytes));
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
    Pointer<Utf8>? firstPtr;
    Pointer<Utf8>? secondPtr;
    try {
      firstPtr = first.toNativeUtf8();
      secondPtr = second.toNativeUtf8();
      fn(firstPtr, secondPtr);
    } finally {
      if (firstPtr != null) {
        calloc.free(firstPtr);
      }
      if (secondPtr != null) {
        calloc.free(secondPtr);
      }
    }
  }

  void dispose() {
    final wasConnected = _connected;
    _connected = false;
    if (wasConnected) {
      _unregisterPort?.call();
    }
    _receiveSub?.cancel();
    _receivePort?.close();
    _jsonWorker.dispose();
    _pongController.close();
    _jsonController.close();
    _mediaController.close();
  }
}

class NativeBridge extends _NativeBridgeBase
    with
        _NativeBridgeBind,
        _NativeBridgeBindOptional,
        _NativeBridgeCore,
        _NativeBridgeMessaging,
        _NativeBridgeMedia,
        _NativeBridgeSocial,
        _NativeBridgeSettings,
        _NativeBridgeEconomy {
  NativeBridge() {
    _bind();
  }
}
