part of '../native_bridge.dart';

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
    Uint64, Pointer<Utf8>, Uint64, Bool, Pointer<Utf8>, Int64);
typedef _ForwardMessagesBatchDart = void Function(
    int, Pointer<Utf8>, int, bool, Pointer<Utf8>, int);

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
