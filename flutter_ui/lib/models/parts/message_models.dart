part of '../chat_models.dart';

class ChatMessage {
  const ChatMessage({
    required this.msgId,
    required this.peerId,
    required this.fromId,
    this.viaBotId = 0,
    required this.fromName,
    required this.fromColorIndex,
    required this.fromHasAvatar,
    required this.date,
    required this.editDate,
    required this.isOut,
    required this.isRead,
    required this.isService,
    required this.text,
    required this.entities,
    required this.replyToMsgId,
    required this.replyToAuthor,
    required this.replyToPreview,
    required this.replyHasPhoto,
    required this.reactions,
    required this.mediaType,
    required this.mediaWidth,
    required this.mediaHeight,
    required this.mediaLabel,
    this.groupedId = 0,
    this.fileName = '',
    this.fileSize = 0,
    this.mimeType = '',
    this.durationMs = 0,
    this.waveform = const <int>[],
    this.downloadProgress = 0.0,
    this.isDownloading = false,
    this.localFilePath = '',
    this.webpageUrl = '',
    this.webpageTitle = '',
    this.webpageSite = '',
    this.webpageDescription = '',
    this.isDeletedLocally = false,
    this.deletedAt = 0,
    this.editHistoryCount = 0,
    this.topicRootId = 0,
    this.topicTitle = '',
    this.topicColorId = 0,
    this.poll,
    this.inlineButtons = const <List<InlineMessageButton>>[],
    this.fwdFromName = '',
    this.fwdFromPeerId = 0,
    this.fwdFromDate = 0,
    this.viewsCount = 0,
    this.forwardsCount = 0,
    this.postAuthor = '',
    this.repliesCount = 0,
    this.hasComments = false,
    this.contactName = '',
    this.contactPhone = '',
    this.venueTitle = '',
    this.venueAddress = '',
    this.callDuration = 0,
    this.callIsVideo = false,
    this.callReason = '',
    this.diceEmoji = '',
    this.diceValue = 0,
    this.diceDocId = '',
    this.diceDocIds = const <String>[],
    this.gift,
    this.audioTitle = '',
    this.audioPerformer = '',
    this.mediaSpoiler = false,
    this.replyQuote = '',
    this.webPageThumbDocId = 0,
    this.todoList,
    this.factcheckText = '',
    this.factcheckCountry = '',
    this.paidMedia,
    this.transcribedText = '',
    this.transcribePending = false,
    this.invoiceTitle = '',
    this.invoiceDescription = '',
    this.invoiceCurrency = '',
    this.invoiceTotalAmount = 0,
    this.invoiceIsTest = false,
    this.invoiceReceiptMsgId = 0,
    this.invoiceStartParam = '',
    this.invoiceIsStars = false,
    this.isGiveaway = false,
    this.giveawayQuantity = 0,
    this.giveawayMonths = 0,
    this.giveawayStars = 0,
    this.giveawayUntilDate = 0,
    this.giveawayWinnersCount = 0,
    this.giveawayUnclaimedCount = 0,
    this.giveawayIsResults = false,
    this.giveawayPrizeDescription = '',
    this.giveawayChannelIds = const <int>[],
    this.giveawayCountries = const <String>[],
    this.isGiftOffer = false,
    this.giftOfferStars = 0,
    this.giftOfferNanoTon = 0,
    this.giftOfferDuration = 0,
    this.giftOfferExpiresAt = 0,
    this.giftOfferAccepted = false,
    this.giftOfferDeclined = false,
    this.giftOfferCanceled = false,
    this.giftOfferSlug = '',
    this.giftOfferTitle = '',
    this.giftOfferPrice = 0,
    this.giftOfferIsTon = false,
    this.paidReactionsCount = 0,
    this.myPaidReactions = 0,
    this.paidReactionsAnonymous = false,
    this.topPaidReactors = const <PaidReactionReactorItem>[],
    this.webPageHasIv = false,
    this.effectId = 0,
    this.dcId = 0,
    this.contactUserId = 0,
    this.locationLat,
    this.locationLon,
    this.stickerSetId = 0,
    this.stickerSetAccessHash = 0,
    this.stickerSetShortName = '',
    this.docId = 0,
    this.ayuFiltered = false,
    this.senderAccentColorIndex = -1,
    this.senderBackgroundEmojiId = 0,
    this.senderAdminTitle = '',
    this.senderEmojiStatusDocId = 0,
    this.replyToAccentColorIndex = -1,
    this.replyToBackgroundEmojiId = 0,
    this.starsPaid = 0,
    this.replyToEntities = const <MessageEntity>[],
    this.giftPatternDocId = 0,
    this.giftUniqueId = 0,
    this.giftModelRarityLabel = '',
    this.giftPatternRarityLabel = '',
    this.giftBackdropRarityLabel = '',
    this.giftOwnerPeerId = 0,
    this.giftOwnerAddress = '',
    this.giftSavedId = '',
    this.giftCanSave = false,
    this.giftCanConvert = false,
    this.giftCanUpgrade = false,
    this.canViewReactions = true,
    this.canEdit = false,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final rawEntities = _parseList(json['entities']);
    final rawReplyEntities = _parseList(json['replyToEntities']);
    final rawReactions = _parseList(json['reactions']);
    final rawWaveform = _parseList(json['waveform']);
    final rawPoll = _parseMap(json['poll']);
    final rawGift = _parseMap(json['gift']);
    final rawTodo = _parseMap(json['todoList']);
    final rawPaid = _parseMap(json['paidMedia']);
    final rawInvoice = _parseMap(json['invoice']);
    final rawGiveaway = _parseMap(json['giveaway']);
    final rawGiftOffer = _parseMap(json['giftOffer']);
    final rawGiveawayChannels =
        _parseList(json['giveawayChannelIds'] ?? rawGiveaway?['channelIds']);
    final rawGiveawayCountries =
        _parseList(json['giveawayCountries'] ?? rawGiveaway?['countries']);
    final rawTopPaidReactors = _parseList(json['topPaidReactors']);
    final invoiceCurrency = _parseString(
        json['invoiceCurrency'] ?? rawInvoice?['currency']);
    final giftOfferIsTon = _parseBool(
        json['giftOfferIsTon'] ?? rawGiftOffer?['isTon']);
    final giftOfferPrice = parseUint64Id(
        json['giftOfferPrice'] ?? rawGiftOffer?['price']);
    final giftOfferStars = _parseInt(
        json['giftOfferStars'] ?? rawGiftOffer?['stars'],
        !giftOfferIsTon ? giftOfferPrice : 0);
    final giftOfferNanoTon = parseUint64Id(json['giftOfferNanoTon'] ??
        rawGiftOffer?['nanoTon'] ??
        (giftOfferIsTon ? giftOfferPrice : 0));
    final giftOfferSlug = _parseString(
        json['giftOfferSlug'] ?? rawGiftOffer?['slug']);
    final rawDiceDocIds = _parseList(json['diceDocIds']);
    final rawInlineRows = _parseList(json['inlineButtons']);
    final inlineButtons = rawInlineRows
        .whereType<List<dynamic>>()
        .map((row) => row
            .map(_parseMap)
            .whereType<Map<String, dynamic>>()
            .map(InlineMessageButton.fromJson)
            .toList(growable: false))
        .where((row) => row.isNotEmpty)
        .toList(growable: false);
    final isOutVal = _parseBool(json['isOut']);
    return ChatMessage(
      msgId: parseUint64Id(json['msgId']),
      peerId: parseUint64Id(json['peerId']),
      groupedId: parseUint64Id(json['groupedId']),
      fromId: parseUint64Id(json['fromId']),
      viaBotId: parseUint64Id(json['viaBotId']),
      fromName: _parseString(json['fromName']),
      fromColorIndex: _parseInt(json['fromColorIndex']),
      fromHasAvatar: _parseBool(json['fromHasAvatar']),
      date: _parseInt(json['date']),
      editDate: _parseInt(json['editDate']),
      isOut: isOutVal,
      canEdit: json['canEdit'] != null
          ? _parseBool(json['canEdit'], isOutVal)
          : isOutVal,
      isRead: _parseBool(json['isRead'], true),
      isService: _parseBool(json['isService']),
      text: _parseString(json['text']),
      entities: rawEntities
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(MessageEntity.fromJson)
          .toList(growable: false),
      replyToMsgId: parseUint64Id(json['replyToMsgId']),
      replyToAuthor: _parseString(json['replyToAuthor']),
      replyToPreview: _parseString(json['replyToPreview']),
      replyHasPhoto: _parseBool(json['replyHasPhoto']),
      reactions: rawReactions
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(MessageReaction.fromJson)
          .toList(growable: false),
      mediaType: _parseString(json['mediaType'], 'none'),
      mediaWidth: _parseInt(json['mediaWidth']),
      mediaHeight: _parseInt(json['mediaHeight']),
      mediaLabel: _parseString(json['mediaLabel']),
      fileName: _parseString(json['fileName']),
      fileSize: _parseInt(json['fileSize']),
      mimeType: _parseString(json['mimeType']),
      durationMs: _parseInt(json['durationMs']),
      waveform: rawWaveform
          .map((w) => _parseInt(w).clamp(0, 31))
          .toList(growable: false),
      downloadProgress: _parseDouble(json['downloadProgress']),
      isDownloading: _parseBool(json['isDownloading']),
      localFilePath: _parseString(json['localFilePath']),
      webpageUrl: _parseString(json['webpageUrl']),
      webpageTitle: _parseString(json['webpageTitle']),
      webpageSite: _parseString(json['webpageSite']),
      webpageDescription: _parseString(json['webpageDescription']),
      isDeletedLocally: _parseBool(json['isDeletedLocally']),
      deletedAt: _parseInt(json['deletedAt']),
      editHistoryCount: _parseInt(json['editHistoryCount']),
      topicRootId: parseUint64Id(json['topicRootId']),
      topicTitle: _parseString(json['topicTitle']),
      topicColorId: _parseInt(json['topicColorId']),
      poll: rawPoll != null ? PollInfo.fromJson(rawPoll) : null,
      inlineButtons: inlineButtons,
      fwdFromName: _parseString(json['fwdFromName']),
      fwdFromPeerId: parseUint64Id(json['fwdFromPeerId']),
      fwdFromDate: _parseInt(json['fwdFromDate']),
      viewsCount: _parseInt(json['viewsCount']),
      forwardsCount: _parseInt(json['forwardsCount']),
      postAuthor: _parseString(json['postAuthor']),
      repliesCount: _parseInt(json['repliesCount']),
      hasComments: _parseBool(json['hasComments']),
      contactName: _parseString(json['contactName']),
      contactPhone: _parseString(json['contactPhone']),
      venueTitle: _parseString(json['venueTitle']),
      venueAddress: _parseString(json['venueAddress']),
      callDuration: _parseInt(json['callDuration']),
      callIsVideo: _parseBool(json['callIsVideo']),
      callReason: _parseString(json['callReason']),
      diceEmoji: _parseString(json['diceEmoji']),
      diceValue: _parseInt(json['diceValue']),
      diceDocId: _parseString(json['diceDocId']),
      diceDocIds: rawDiceDocIds
          .map((e) => _parseString(e))
          .where((s) => s.isNotEmpty)
          .toList(growable: false),
      gift: rawGift != null ? MessageGiftData.fromJson(rawGift) : null,
      audioTitle: _parseString(json['audioTitle']),
      audioPerformer: _parseString(json['audioPerformer']),
      mediaSpoiler: _parseBool(json['mediaSpoiler'] ?? json['hasSpoiler']),
      replyQuote: _parseString(json['replyQuote']),
      webPageThumbDocId: parseUint64Id(
          json['webPageThumbDocId'] ?? json['webpageThumbDocId']),
      webPageHasIv: _parseBool(
          json['webPageHasIv'] ?? json['webpageHasIv']),
      todoList: rawTodo != null ? TodoListData.fromJson(rawTodo) : null,
      factcheckText: _parseString(json['factcheckText']),
      factcheckCountry: _parseString(json['factcheckCountry']),
      paidMedia: rawPaid != null ? PaidMediaData.fromJson(rawPaid) : null,
      transcribedText: _parseString(json['transcribedText']),
      transcribePending: _parseBool(json['transcribePending']),
      invoiceTitle: _parseString(
          json['invoiceTitle'] ?? rawInvoice?['title']),
      invoiceDescription: _parseString(
          json['invoiceDescription'] ?? rawInvoice?['description']),
      invoiceCurrency: invoiceCurrency,
      invoiceTotalAmount: _parseInt(
          json['invoiceTotalAmount'] ?? rawInvoice?['totalAmount']),
      invoiceIsTest: _parseBool(
          json['invoiceIsTest'] ?? rawInvoice?['isTest']),
      invoiceReceiptMsgId: parseUint64Id(
          json['invoiceReceiptMsgId'] ?? rawInvoice?['receiptMsgId']),
      invoiceStartParam: _parseString(
          json['invoiceStartParam'] ?? rawInvoice?['startParam']),
      invoiceIsStars: _parseBool(
          json['invoiceIsStars'] ?? rawInvoice?['isStars'],
          invoiceCurrency == 'XTR'),
      isGiveaway: _parseBool(json['isGiveaway'], rawGiveaway != null),
      giveawayQuantity: _parseInt(
          json['giveawayQuantity'] ?? rawGiveaway?['quantity']),
      giveawayMonths: _parseInt(
          json['giveawayMonths'] ?? rawGiveaway?['months']),
      giveawayStars: _parseInt(
          json['giveawayStars'] ?? rawGiveaway?['stars']),
      giveawayUntilDate: _parseInt(
          json['giveawayUntilDate'] ?? rawGiveaway?['untilDate']),
      giveawayWinnersCount: _parseInt(
          json['giveawayWinnersCount'] ?? rawGiveaway?['winnersCount']),
      giveawayUnclaimedCount: _parseInt(
          json['giveawayUnclaimedCount'] ?? rawGiveaway?['unclaimedCount']),
      giveawayIsResults: _parseBool(
          json['giveawayIsResults'] ?? rawGiveaway?['isResults']),
      giveawayPrizeDescription: _parseString(
          json['giveawayPrizeDescription'] ?? rawGiveaway?['prizeDescription']),
      giveawayChannelIds: rawGiveawayChannels
          .map(parseUint64Id)
          .where((id) => id != 0)
          .toList(growable: false),
      giveawayCountries: rawGiveawayCountries
          .map((e) => _parseString(e))
          .where((s) => s.isNotEmpty)
          .toList(growable: false),
      isGiftOffer: _parseBool(
          json['isGiftOffer'],
          rawGiftOffer != null ||
              giftOfferStars != 0 ||
              giftOfferNanoTon != 0 ||
              giftOfferSlug.isNotEmpty),
      giftOfferStars: giftOfferStars,
      giftOfferNanoTon: giftOfferNanoTon,
      giftOfferDuration: _parseInt(
          json['giftOfferDuration'] ?? rawGiftOffer?['duration']),
      giftOfferExpiresAt: _parseInt(
          json['giftOfferExpiresAt'] ?? rawGiftOffer?['expiresAt']),
      giftOfferAccepted: _parseBool(
          json['giftOfferAccepted'] ?? rawGiftOffer?['accepted']),
      giftOfferDeclined: _parseBool(
          json['giftOfferDeclined'] ?? rawGiftOffer?['declined']),
      giftOfferCanceled: _parseBool(
          json['giftOfferCanceled'] ?? rawGiftOffer?['canceled']),
      giftOfferSlug: giftOfferSlug,
      giftOfferTitle: _parseString(
          json['giftOfferTitle'] ?? rawGiftOffer?['title']),
      giftOfferPrice: giftOfferPrice != 0
          ? giftOfferPrice
          : (giftOfferIsTon ? giftOfferNanoTon : giftOfferStars),
      giftOfferIsTon: giftOfferIsTon || giftOfferNanoTon != 0,
      paidReactionsCount: _parseInt(json['paidReactionsCount']),
      myPaidReactions: _parseInt(json['myPaidReactions']),
      paidReactionsAnonymous: _parseBool(json['paidReactionsAnonymous']),
      topPaidReactors: rawTopPaidReactors
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(PaidReactionReactorItem.fromJson)
          .toList(growable: false),
      effectId: parseUint64Id(json['effectId']),
      dcId: _parseInt(json['dcId']),
      contactUserId: parseUint64Id(json['contactUserId']),
      locationLat: json['locationLat'] != null
          ? _parseDouble(json['locationLat'])
          : null,
      locationLon: json['locationLon'] != null
          ? _parseDouble(json['locationLon'])
          : null,
      stickerSetId: parseUint64Id(json['stickerSetId']),
      stickerSetAccessHash: parseUint64Id(json['stickerSetAccessHash']),
      stickerSetShortName: _parseString(json['stickerSetShortName']),
      docId: parseUint64Id(json['docId']),
      ayuFiltered: _parseBool(json['ayuFiltered']),
      senderAccentColorIndex: _parseInt(json['senderAccentColorIndex'], -1),
      senderBackgroundEmojiId: parseUint64Id(json['senderBackgroundEmojiId']),
      senderAdminTitle: _parseString(json['senderAdminTitle']),
      senderEmojiStatusDocId: parseUint64Id(json['senderEmojiStatusDocId']),
      replyToAccentColorIndex: _parseInt(json['replyToAccentColorIndex'], -1),
      replyToBackgroundEmojiId: parseUint64Id(json['replyToBackgroundEmojiId']),
      starsPaid: _parseInt(json['starsPaid']),
      replyToEntities: rawReplyEntities
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(MessageEntity.fromJson)
          .toList(growable: false),
      giftPatternDocId: parseUint64Id(json['giftPatternDocId'] ??
          rawGift?['patternDocId'] ??
          rawGift?['giftPatternDocId']),
      giftUniqueId: parseUint64Id(json['giftUniqueId'] ??
          rawGift?['uniqueId'] ??
          rawGift?['giftUniqueId']),
      giftModelRarityLabel: _parseString(
          json['giftModelRarityLabel'] ?? rawGift?['modelRarityLabel']),
      giftPatternRarityLabel: _parseString(
          json['giftPatternRarityLabel'] ?? rawGift?['patternRarityLabel']),
      giftBackdropRarityLabel: _parseString(
          json['giftBackdropRarityLabel'] ?? rawGift?['backdropRarityLabel']),
      giftOwnerPeerId:
          parseUint64Id(json['giftOwnerPeerId'] ?? rawGift?['ownerPeerId']),
      giftOwnerAddress:
          _parseString(json['giftOwnerAddress'] ?? rawGift?['ownerAddress']),
      giftSavedId: _parseString(json['giftSavedId'] ?? rawGift?['savedId']),
      giftCanSave: _parseBool(json['giftCanSave'] ?? rawGift?['canSave']),
      giftCanConvert:
          _parseBool(json['giftCanConvert'] ?? rawGift?['canConvert']),
      giftCanUpgrade:
          _parseBool(json['giftCanUpgrade'] ?? rawGift?['canUpgrade']),
      canViewReactions: json['canViewReactions'] is bool
          ? json['canViewReactions'] as bool
          : _parseBool(json['canViewReactions'], true),
    );
  }

  final int msgId;
  final int peerId;
  final int groupedId;
  final int fromId;
  final int viaBotId;
  final String fromName;
  final int fromColorIndex;
  final bool fromHasAvatar;
  final int date;
  final int editDate;
  final bool isOut;
  final bool isRead;
  final bool isService;
  final String text;
  final List<MessageEntity> entities;
  final int replyToMsgId;
  final String replyToAuthor;
  final String replyToPreview;
  final bool replyHasPhoto;
  final List<MessageReaction> reactions;
  final String mediaType;
  final int mediaWidth;
  final int mediaHeight;
  final String mediaLabel;
  final String fileName;
  final int fileSize;
  final String mimeType;
  final int durationMs;
  final List<int> waveform;
  final double downloadProgress;
  final bool isDownloading;
  final String localFilePath;
  final String webpageUrl;
  final String webpageTitle;
  final String webpageSite;
  final String webpageDescription;
  final bool isDeletedLocally;
  final int deletedAt;
  final int editHistoryCount;
  final int topicRootId;
  final String topicTitle;
  final int topicColorId;
  final PollInfo? poll;
  final List<List<InlineMessageButton>> inlineButtons;
  final String fwdFromName;
  final int fwdFromPeerId;
  final int fwdFromDate;
  final int viewsCount;
  final int forwardsCount;
  final String postAuthor;
  final int repliesCount;
  final bool hasComments;
  final String contactName;
  final String contactPhone;
  final String venueTitle;
  final String venueAddress;
  final int callDuration;
  final bool callIsVideo;
  final String callReason;
  final String diceEmoji;
  final int diceValue;
  final String diceDocId;
  final List<String> diceDocIds;
  final MessageGiftData? gift;
  final String audioTitle;
  final String audioPerformer;
  final bool mediaSpoiler;
  final String replyQuote;
  final int webPageThumbDocId;
  final TodoListData? todoList;
  final String factcheckText;
  final String factcheckCountry;
  final PaidMediaData? paidMedia;
  final String transcribedText;
  final bool transcribePending;
  final String invoiceTitle;
  final String invoiceDescription;
  final String invoiceCurrency;
  final int invoiceTotalAmount;
  final bool invoiceIsTest;
  final int invoiceReceiptMsgId;
  final String invoiceStartParam;
  final bool invoiceIsStars;
  final bool isGiveaway;
  final int giveawayQuantity;
  final int giveawayMonths;
  final int giveawayStars;
  final int giveawayUntilDate;
  final int giveawayWinnersCount;
  final int giveawayUnclaimedCount;
  final bool giveawayIsResults;
  final String giveawayPrizeDescription;
  final List<int> giveawayChannelIds;
  final List<String> giveawayCountries;
  final bool isGiftOffer;
  final int giftOfferStars;
  final int giftOfferNanoTon;
  final int giftOfferDuration;
  final int giftOfferExpiresAt;
  final bool giftOfferAccepted;
  final bool giftOfferDeclined;
  final bool giftOfferCanceled;
  final String giftOfferSlug;
  final String giftOfferTitle;
  final int giftOfferPrice;
  final bool giftOfferIsTon;
  final int paidReactionsCount;
  final int myPaidReactions;
  final bool paidReactionsAnonymous;
  final List<PaidReactionReactorItem> topPaidReactors;
  final bool webPageHasIv;
  final int effectId;
  final int dcId;
  final int contactUserId;
  final double? locationLat;
  final double? locationLon;
  final int stickerSetId;
  final int stickerSetAccessHash;
  final String stickerSetShortName;
  final int docId;
  final bool ayuFiltered;
  final int senderAccentColorIndex;
  final int senderBackgroundEmojiId;
  final String senderAdminTitle;
  final int senderEmojiStatusDocId;
  final int replyToAccentColorIndex;
  final int replyToBackgroundEmojiId;
  final int starsPaid;
  final List<MessageEntity> replyToEntities;
  final int giftPatternDocId;
  final int giftUniqueId;
  final String giftModelRarityLabel;
  final String giftPatternRarityLabel;
  final String giftBackdropRarityLabel;
  final int giftOwnerPeerId;
  final String giftOwnerAddress;
  final String giftSavedId;
  final bool giftCanSave;
  final bool giftCanConvert;
  final bool giftCanUpgrade;
  final bool canViewReactions;
  final bool canEdit;

  bool get hasSpoiler => mediaSpoiler;

  ChatMessage copyWith({
    String? transcribedText,
    bool? transcribePending,
    TodoListData? todoList,
    PaidMediaData? paidMedia,
    int? invoiceReceiptMsgId,
    bool? giftOfferAccepted,
    bool? giftOfferDeclined,
    bool? giftOfferCanceled,
    int? paidReactionsCount,
    int? myPaidReactions,
    bool? paidReactionsAnonymous,
    List<PaidReactionReactorItem>? topPaidReactors,
    bool? webPageHasIv,
    int? effectId,
    int? dcId,
    int? contactUserId,
    double? locationLat,
    double? locationLon,
    int? stickerSetId,
    int? stickerSetAccessHash,
    String? stickerSetShortName,
    int? docId,
    bool? ayuFiltered,
    int? senderAccentColorIndex,
    int? senderBackgroundEmojiId,
    String? senderAdminTitle,
    int? senderEmojiStatusDocId,
    int? replyToAccentColorIndex,
    int? replyToBackgroundEmojiId,
    int? starsPaid,
    List<MessageEntity>? replyToEntities,
    int? giftPatternDocId,
    int? giftUniqueId,
    String? giftModelRarityLabel,
    String? giftPatternRarityLabel,
    String? giftBackdropRarityLabel,
    int? giftOwnerPeerId,
    String? giftOwnerAddress,
    String? giftSavedId,
    bool? giftCanSave,
    bool? giftCanConvert,
    bool? giftCanUpgrade,
    bool? canViewReactions,
    bool? canEdit,
  }) {
    return ChatMessage(
      msgId: msgId,
      peerId: peerId,
      groupedId: groupedId,
      fromId: fromId,
      viaBotId: viaBotId,
      fromName: fromName,
      fromColorIndex: fromColorIndex,
      fromHasAvatar: fromHasAvatar,
      date: date,
      editDate: editDate,
      isOut: isOut,
      canEdit: canEdit ?? this.canEdit,
      isRead: isRead,
      isService: isService,
      text: text,
      entities: entities,
      replyToMsgId: replyToMsgId,
      replyToAuthor: replyToAuthor,
      replyToPreview: replyToPreview,
      replyHasPhoto: replyHasPhoto,
      reactions: reactions,
      mediaType: mediaType,
      mediaWidth: mediaWidth,
      mediaHeight: mediaHeight,
      mediaLabel: mediaLabel,
      fileName: fileName,
      fileSize: fileSize,
      mimeType: mimeType,
      durationMs: durationMs,
      waveform: waveform,
      downloadProgress: downloadProgress,
      isDownloading: isDownloading,
      localFilePath: localFilePath,
      webpageUrl: webpageUrl,
      webpageTitle: webpageTitle,
      webpageSite: webpageSite,
      webpageDescription: webpageDescription,
      isDeletedLocally: isDeletedLocally,
      deletedAt: deletedAt,
      editHistoryCount: editHistoryCount,
      topicRootId: topicRootId,
      topicTitle: topicTitle,
      topicColorId: topicColorId,
      poll: poll,
      inlineButtons: inlineButtons,
      fwdFromName: fwdFromName,
      fwdFromPeerId: fwdFromPeerId,
      fwdFromDate: fwdFromDate,
      viewsCount: viewsCount,
      forwardsCount: forwardsCount,
      postAuthor: postAuthor,
      repliesCount: repliesCount,
      hasComments: hasComments,
      contactName: contactName,
      contactPhone: contactPhone,
      venueTitle: venueTitle,
      venueAddress: venueAddress,
      callDuration: callDuration,
      callIsVideo: callIsVideo,
      callReason: callReason,
      diceEmoji: diceEmoji,
      diceValue: diceValue,
      diceDocId: diceDocId,
      diceDocIds: diceDocIds,
      gift: gift,
      audioTitle: audioTitle,
      audioPerformer: audioPerformer,
      mediaSpoiler: mediaSpoiler,
      replyQuote: replyQuote,
      webPageThumbDocId: webPageThumbDocId,
      todoList: todoList ?? this.todoList,
      factcheckText: factcheckText,
      factcheckCountry: factcheckCountry,
      paidMedia: paidMedia ?? this.paidMedia,
      transcribedText: transcribedText ?? this.transcribedText,
      transcribePending: transcribePending ?? this.transcribePending,
      invoiceTitle: invoiceTitle,
      invoiceDescription: invoiceDescription,
      invoiceCurrency: invoiceCurrency,
      invoiceTotalAmount: invoiceTotalAmount,
      invoiceIsTest: invoiceIsTest,
      invoiceReceiptMsgId: invoiceReceiptMsgId ?? this.invoiceReceiptMsgId,
      invoiceStartParam: invoiceStartParam,
      invoiceIsStars: invoiceIsStars,
      isGiveaway: isGiveaway,
      giveawayQuantity: giveawayQuantity,
      giveawayMonths: giveawayMonths,
      giveawayStars: giveawayStars,
      giveawayUntilDate: giveawayUntilDate,
      giveawayWinnersCount: giveawayWinnersCount,
      giveawayUnclaimedCount: giveawayUnclaimedCount,
      giveawayIsResults: giveawayIsResults,
      giveawayPrizeDescription: giveawayPrizeDescription,
      giveawayChannelIds: giveawayChannelIds,
      giveawayCountries: giveawayCountries,
      isGiftOffer: isGiftOffer,
      giftOfferStars: giftOfferStars,
      giftOfferNanoTon: giftOfferNanoTon,
      giftOfferDuration: giftOfferDuration,
      giftOfferExpiresAt: giftOfferExpiresAt,
      giftOfferAccepted: giftOfferAccepted ?? this.giftOfferAccepted,
      giftOfferDeclined: giftOfferDeclined ?? this.giftOfferDeclined,
      giftOfferCanceled: giftOfferCanceled ?? this.giftOfferCanceled,
      giftOfferSlug: giftOfferSlug,
      giftOfferTitle: giftOfferTitle,
      giftOfferPrice: giftOfferPrice,
      giftOfferIsTon: giftOfferIsTon,
      paidReactionsCount: paidReactionsCount ?? this.paidReactionsCount,
      myPaidReactions: myPaidReactions ?? this.myPaidReactions,
      paidReactionsAnonymous:
          paidReactionsAnonymous ?? this.paidReactionsAnonymous,
      topPaidReactors: topPaidReactors ?? this.topPaidReactors,
      webPageHasIv: webPageHasIv ?? this.webPageHasIv,
      effectId: effectId ?? this.effectId,
      dcId: dcId ?? this.dcId,
      contactUserId: contactUserId ?? this.contactUserId,
      locationLat: locationLat ?? this.locationLat,
      locationLon: locationLon ?? this.locationLon,
      stickerSetId: stickerSetId ?? this.stickerSetId,
      stickerSetAccessHash: stickerSetAccessHash ?? this.stickerSetAccessHash,
      stickerSetShortName: stickerSetShortName ?? this.stickerSetShortName,
      docId: docId ?? this.docId,
      ayuFiltered: ayuFiltered ?? this.ayuFiltered,
      senderAccentColorIndex:
          senderAccentColorIndex ?? this.senderAccentColorIndex,
      senderBackgroundEmojiId:
          senderBackgroundEmojiId ?? this.senderBackgroundEmojiId,
      senderAdminTitle: senderAdminTitle ?? this.senderAdminTitle,
      senderEmojiStatusDocId:
          senderEmojiStatusDocId ?? this.senderEmojiStatusDocId,
      replyToAccentColorIndex:
          replyToAccentColorIndex ?? this.replyToAccentColorIndex,
      replyToBackgroundEmojiId:
          replyToBackgroundEmojiId ?? this.replyToBackgroundEmojiId,
      starsPaid: starsPaid ?? this.starsPaid,
      replyToEntities: replyToEntities ?? this.replyToEntities,
      giftPatternDocId: giftPatternDocId ?? this.giftPatternDocId,
      giftUniqueId: giftUniqueId ?? this.giftUniqueId,
      giftModelRarityLabel: giftModelRarityLabel ?? this.giftModelRarityLabel,
      giftPatternRarityLabel:
          giftPatternRarityLabel ?? this.giftPatternRarityLabel,
      giftBackdropRarityLabel:
          giftBackdropRarityLabel ?? this.giftBackdropRarityLabel,
      giftOwnerPeerId: giftOwnerPeerId ?? this.giftOwnerPeerId,
      giftOwnerAddress: giftOwnerAddress ?? this.giftOwnerAddress,
      giftSavedId: giftSavedId ?? this.giftSavedId,
      giftCanSave: giftCanSave ?? this.giftCanSave,
      giftCanConvert: giftCanConvert ?? this.giftCanConvert,
      giftCanUpgrade: giftCanUpgrade ?? this.giftCanUpgrade,
      canViewReactions: canViewReactions ?? this.canViewReactions,
    );
  }

  bool get isSticker =>
      mediaType == 'sticker' ||
      mediaType == 'sticker_webp' ||
      mediaType == 'sticker_tgs' ||
      mediaType == 'sticker_webm';
}

