int parseUint64Id(dynamic raw) {
  if (raw is int) return raw;
  if (raw is String) {
    return BigInt.tryParse(raw.trim())?.toSigned(64).toInt() ?? 0;
  }
  if (raw is num) return raw.toInt();
  return 0;
}

int _parseInt(dynamic raw, [int fallback = 0]) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim()) ?? fallback;
  return fallback;
}

String formatUint64Id(int id) => BigInt.from(id).toUnsigned(64).toString();

List<String> _parseStringList(dynamic raw) {
  if (raw is List) {
    return raw
        .map((e) => e.toString())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }
  if (raw is String && raw.trim().isNotEmpty) {
    return raw
        .trim()
        .split(RegExp(r'[\s,]+'))
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }
  return const <String>[];
}

class SessionState {
  const SessionState({
    required this.authorized,
    required this.connectionState,
    required this.selfId,
    required this.selfName,
    this.selfFirstName = '',
    this.selfLastName = '',
    required this.selfUsername,
    required this.selfPhone,
    this.selfBio = '',
    required this.selfColorIndex,
    this.selfIsPremium = false,
    this.bioLimit = 70,
  });

  const SessionState.initial()
      : authorized = false,
        connectionState = 'unauthorized',
        selfId = 0,
        selfName = '',
        selfFirstName = '',
        selfLastName = '',
        selfUsername = '',
        selfPhone = '',
        selfBio = '',
        selfColorIndex = 0,
        selfIsPremium = false,
        bioLimit = 70;

  factory SessionState.fromJson(Map<String, dynamic> json) {
    final isPrem = json['selfIsPremium'] as bool? ?? false;
    return SessionState(
      authorized: json['authorized'] as bool? ?? false,
      connectionState: json['connectionState'] as String? ?? 'unauthorized',
      selfId: parseUint64Id(json['selfId']),
      selfName: json['selfName'] as String? ?? '',
      selfFirstName: json['selfFirstName'] as String? ?? '',
      selfLastName: json['selfLastName'] as String? ?? '',
      selfUsername: json['selfUsername'] as String? ?? '',
      selfPhone: json['selfPhone'] as String? ?? '',
      selfBio: json['selfBio'] as String? ?? '',
      selfColorIndex: json['selfColorIndex'] as int? ?? 0,
      selfIsPremium: isPrem,
      bioLimit: json['bioLimit'] as int? ?? (isPrem ? 140 : 70),
    );
  }

  final bool authorized;
  final String connectionState;
  final int selfId;
  final String selfName;
  final String selfFirstName;
  final String selfLastName;
  final String selfUsername;
  final String selfPhone;
  final String selfBio;
  final int selfColorIndex;
  final bool selfIsPremium;
  final int bioLimit;
}

class FolderItem {
  const FolderItem({
    required this.kind,
    required this.filterId,
    required this.title,
    required this.icon,
    required this.unreadCount,
    required this.unmutedUnreadCount,
    required this.mutedUnreadCount,
    this.colorIndex = -1,
  });

  factory FolderItem.fromJson(Map<String, dynamic> json) {
    return FolderItem(
      kind: json['kind'] as int? ?? 0,
      filterId: json['filterId'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      icon: json['icon'] as String? ?? 'folder',
      unreadCount: json['unreadCount'] as int? ?? 0,
      unmutedUnreadCount: json['unmutedUnreadCount'] as int? ?? 0,
      mutedUnreadCount: json['mutedUnreadCount'] as int? ?? 0,
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? -1,
    );
  }

  final int kind;
  final int filterId;
  final String title;
  final String icon;
  final int unreadCount;
  final int unmutedUnreadCount;
  final int mutedUnreadCount;
  final int colorIndex;
}

class DialogItem {
  const DialogItem({
    required this.peerId,
    required this.title,
    required this.peerKind,
    required this.isVerified,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    required this.isPinned,
    required this.isMuted,
    required this.unreadCount,
    required this.unreadMentions,
    required this.lastDate,
    required this.lastOut,
    required this.lastRead,
    required this.lastPreview,
    required this.lastSenderId,
    required this.lastSenderName,
    required this.lastSenderColorIndex,
    required this.lastSenderHasAvatar,
    this.isOnline = false,
    this.typingText = '',
    this.isForum = false,
    this.emojiStatusDocId = 0,
    this.isArchived = false,
    this.draftText = '',
  });

  factory DialogItem.fromJson(Map<String, dynamic> json) {
    return DialogItem(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      peerKind: json['peerKind'] as String? ?? 'user',
      isVerified: json['isVerified'] as bool? ?? false,
      colorIndex: json['colorIndex'] as int? ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      isPinned: json['isPinned'] as bool? ?? false,
      isMuted: json['isMuted'] as bool? ?? false,
      unreadCount: json['unreadCount'] as int? ?? 0,
      unreadMentions: json['unreadMentions'] as int? ?? 0,
      lastDate: json['lastDate'] as int? ?? 0,
      lastOut: json['lastOut'] as bool? ?? false,
      lastRead: json['lastRead'] as bool? ?? true,
      lastPreview: json['lastPreview'] as String? ?? '',
      lastSenderId: parseUint64Id(json['lastSenderId']),
      lastSenderName: json['lastSenderName'] as String? ?? '',
      lastSenderColorIndex: json['lastSenderColorIndex'] as int? ?? 0,
      lastSenderHasAvatar: json['lastSenderHasAvatar'] as bool? ?? false,
      isOnline: json['isOnline'] as bool? ?? false,
      typingText: json['typingText'] as String? ?? '',
      isForum: json['isForum'] as bool? ?? false,
      emojiStatusDocId:
          parseUint64Id(json['emojiStatusDocId']),
      isArchived: json['isArchived'] as bool? ?? false,
      draftText: json['draftText'] as String? ?? '',
    );
  }

  final int peerId;
  final String title;
  final String peerKind;
  final bool isVerified;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isPinned;
  final bool isMuted;
  final int unreadCount;
  final int unreadMentions;
  final int lastDate;
  final bool lastOut;
  final bool lastRead;
  final String lastPreview;
  final int lastSenderId;
  final String lastSenderName;
  final int lastSenderColorIndex;
  final bool lastSenderHasAvatar;
  final bool isOnline;
  final String typingText;
  final bool isForum;
  final int emojiStatusDocId;
  final bool isArchived;
  final String draftText;
}

class MessageEntity {
  const MessageEntity({
    required this.type,
    required this.offset,
    required this.length,
    required this.data,
  });

  factory MessageEntity.fromJson(Map<String, dynamic> json) {
    return MessageEntity(
      type: json['type'] as String? ?? '',
      offset: json['offset'] as int? ?? 0,
      length: json['length'] as int? ?? 0,
      data: json['data'] as String? ?? '',
    );
  }

  final String type;
  final int offset;
  final int length;
  final String data;
}

class MessageReaction {
  const MessageReaction({
    required this.emoji,
    required this.customId,
    required this.count,
    required this.chosen,
  });

  factory MessageReaction.fromJson(Map<String, dynamic> json) {
    return MessageReaction(
      emoji: json['emoji'] as String? ?? '',
      customId: parseUint64Id(json['customId']),
      count: json['count'] as int? ?? 0,
      chosen: json['chosen'] as bool? ?? false,
    );
  }

  final String emoji;
  final int customId;
  final int count;
  final bool chosen;
}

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
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final rawEntities = json['entities'] as List<dynamic>? ?? const [];
    final rawReactions = json['reactions'] as List<dynamic>? ?? const [];
    final rawWaveform = json['waveform'] as List<dynamic>? ?? const [];
    final rawPoll = json['poll'] as Map<String, dynamic>?;
    final rawGift = json['gift'] as Map<String, dynamic>?;
    final rawTodo = json['todoList'] as Map<String, dynamic>?;
    final rawPaid = json['paidMedia'] as Map<String, dynamic>?;
    final rawInvoice = json['invoice'] as Map<String, dynamic>?;
    final rawGiveaway = json['giveaway'] as Map<String, dynamic>?;
    final rawGiftOffer = json['giftOffer'] as Map<String, dynamic>?;
    final rawGiveawayChannels =
        (json['giveawayChannelIds'] ?? rawGiveaway?['channelIds'])
                as List<dynamic>? ??
            const [];
    final rawGiveawayCountries =
        (json['giveawayCountries'] ?? rawGiveaway?['countries'])
                as List<dynamic>? ??
            const [];
    final rawTopPaidReactors =
        json['topPaidReactors'] as List<dynamic>? ?? const [];
    final invoiceCurrency = (json['invoiceCurrency'] as String?) ??
        (rawInvoice?['currency'] as String?) ??
        '';
    final giftOfferIsTon = (json['giftOfferIsTon'] as bool?) ??
        (rawGiftOffer?['isTon'] as bool?) ??
        false;
    final giftOfferPrice = parseUint64Id(
        json['giftOfferPrice'] ?? rawGiftOffer?['price']);
    final giftOfferStars = (json['giftOfferStars'] as num?)?.toInt() ??
        (rawGiftOffer?['stars'] as num?)?.toInt() ??
        (!giftOfferIsTon ? giftOfferPrice : 0);
    final giftOfferNanoTon = parseUint64Id(json['giftOfferNanoTon'] ??
        rawGiftOffer?['nanoTon'] ??
        (giftOfferIsTon ? giftOfferPrice : 0));
    final giftOfferSlug = (json['giftOfferSlug'] as String?) ??
        (rawGiftOffer?['slug'] as String?) ??
        '';
    final rawDiceDocIds = json['diceDocIds'] as List<dynamic>? ?? const [];
    final rawInlineRows = json['inlineButtons'] as List<dynamic>? ?? const [];
    final inlineButtons = rawInlineRows
        .whereType<List<dynamic>>()
        .map((row) => row
            .whereType<Map<String, dynamic>>()
            .map(InlineMessageButton.fromJson)
            .toList(growable: false))
        .where((row) => row.isNotEmpty)
        .toList(growable: false);
    return ChatMessage(
      msgId: parseUint64Id(json['msgId']),
      peerId: parseUint64Id(json['peerId']),
      groupedId: parseUint64Id(json['groupedId']),
      fromId: parseUint64Id(json['fromId']),
      viaBotId: parseUint64Id(json['viaBotId']),
      fromName: json['fromName'] as String? ?? '',
      fromColorIndex: json['fromColorIndex'] as int? ?? 0,
      fromHasAvatar: json['fromHasAvatar'] as bool? ?? false,
      date: json['date'] as int? ?? 0,
      editDate: json['editDate'] as int? ?? 0,
      isOut: json['isOut'] as bool? ?? false,
      isRead: json['isRead'] as bool? ?? true,
      isService: json['isService'] as bool? ?? false,
      text: json['text'] as String? ?? '',
      entities: rawEntities
          .map((e) => MessageEntity.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      replyToMsgId: parseUint64Id(json['replyToMsgId']),
      replyToAuthor: json['replyToAuthor'] as String? ?? '',
      replyToPreview: json['replyToPreview'] as String? ?? '',
      replyHasPhoto: json['replyHasPhoto'] as bool? ?? false,
      reactions: rawReactions
          .map((r) => MessageReaction.fromJson(r as Map<String, dynamic>))
          .toList(growable: false),
      mediaType: json['mediaType'] as String? ?? 'none',
      mediaWidth: json['mediaWidth'] as int? ?? 0,
      mediaHeight: json['mediaHeight'] as int? ?? 0,
      mediaLabel: json['mediaLabel'] as String? ?? '',
      fileName: json['fileName'] as String? ?? '',
      fileSize: (json['fileSize'] as num?)?.toInt() ?? 0,
      mimeType: json['mimeType'] as String? ?? '',
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      waveform: rawWaveform
          .map((w) => (w as num).toInt().clamp(0, 31))
          .toList(growable: false),
      downloadProgress: (json['downloadProgress'] as num?)?.toDouble() ?? 0.0,
      isDownloading: json['isDownloading'] as bool? ?? false,
      localFilePath: json['localFilePath'] as String? ?? '',
      webpageUrl: json['webpageUrl'] as String? ?? '',
      webpageTitle: json['webpageTitle'] as String? ?? '',
      webpageSite: json['webpageSite'] as String? ?? '',
      webpageDescription: json['webpageDescription'] as String? ?? '',
      isDeletedLocally: json['isDeletedLocally'] as bool? ?? false,
      deletedAt: (json['deletedAt'] as num?)?.toInt() ?? 0,
      editHistoryCount: (json['editHistoryCount'] as num?)?.toInt() ?? 0,
      topicRootId: parseUint64Id(json['topicRootId']),
      topicTitle: json['topicTitle'] as String? ?? '',
      topicColorId: json['topicColorId'] as int? ?? 0,
      poll: rawPoll != null ? PollInfo.fromJson(rawPoll) : null,
      inlineButtons: inlineButtons,
      fwdFromName: json['fwdFromName'] as String? ?? '',
      fwdFromPeerId:
          parseUint64Id(json['fwdFromPeerId']),
      fwdFromDate: (json['fwdFromDate'] as num?)?.toInt() ?? 0,
      viewsCount: (json['viewsCount'] as num?)?.toInt() ?? 0,
      forwardsCount: (json['forwardsCount'] as num?)?.toInt() ?? 0,
      postAuthor: json['postAuthor'] as String? ?? '',
      repliesCount: (json['repliesCount'] as num?)?.toInt() ?? 0,
      hasComments: json['hasComments'] as bool? ?? false,
      contactName: json['contactName'] as String? ?? '',
      contactPhone: json['contactPhone'] as String? ?? '',
      venueTitle: json['venueTitle'] as String? ?? '',
      venueAddress: json['venueAddress'] as String? ?? '',
      callDuration: (json['callDuration'] as num?)?.toInt() ?? 0,
      callIsVideo: json['callIsVideo'] as bool? ?? false,
      callReason: json['callReason'] as String? ?? '',
      diceEmoji: json['diceEmoji'] as String? ?? '',
      diceValue: (json['diceValue'] as num?)?.toInt() ?? 0,
      diceDocId: json['diceDocId']?.toString() ?? '',
      diceDocIds: rawDiceDocIds
          .map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList(growable: false),
      gift: rawGift != null ? MessageGiftData.fromJson(rawGift) : null,
      audioTitle: json['audioTitle'] as String? ?? '',
      audioPerformer: json['audioPerformer'] as String? ?? '',
      mediaSpoiler: json['mediaSpoiler'] as bool? ?? false,
      replyQuote: json['replyQuote'] as String? ?? '',
      webPageThumbDocId: parseUint64Id(
          json['webPageThumbDocId'] ?? json['webpageThumbDocId']),
      webPageHasIv: (json['webPageHasIv'] as bool?) ??
          (json['webpageHasIv'] as bool?) ??
          false,
      todoList: rawTodo != null ? TodoListData.fromJson(rawTodo) : null,
      factcheckText: json['factcheckText'] as String? ?? '',
      factcheckCountry: json['factcheckCountry'] as String? ?? '',
      paidMedia: rawPaid != null ? PaidMediaData.fromJson(rawPaid) : null,
      transcribedText: json['transcribedText'] as String? ?? '',
      transcribePending: json['transcribePending'] as bool? ?? false,
      invoiceTitle: (json['invoiceTitle'] as String?) ??
          (rawInvoice?['title'] as String?) ??
          '',
      invoiceDescription: (json['invoiceDescription'] as String?) ??
          (rawInvoice?['description'] as String?) ??
          '',
      invoiceCurrency: invoiceCurrency,
      invoiceTotalAmount:
          (json['invoiceTotalAmount'] as num?)?.toInt() ??
              (rawInvoice?['totalAmount'] as num?)?.toInt() ??
              0,
      invoiceIsTest: (json['invoiceIsTest'] as bool?) ??
          (rawInvoice?['isTest'] as bool?) ??
          false,
      invoiceReceiptMsgId: parseUint64Id(
          json['invoiceReceiptMsgId'] ?? rawInvoice?['receiptMsgId']),
      invoiceStartParam: (json['invoiceStartParam'] as String?) ??
          (rawInvoice?['startParam'] as String?) ??
          '',
      invoiceIsStars: (json['invoiceIsStars'] as bool?) ??
          (rawInvoice?['isStars'] as bool?) ??
          (invoiceCurrency == 'XTR'),
      isGiveaway: (json['isGiveaway'] as bool?) ?? (rawGiveaway != null),
      giveawayQuantity: (json['giveawayQuantity'] as num?)?.toInt() ??
          (rawGiveaway?['quantity'] as num?)?.toInt() ??
          0,
      giveawayMonths: (json['giveawayMonths'] as num?)?.toInt() ??
          (rawGiveaway?['months'] as num?)?.toInt() ??
          0,
      giveawayStars: (json['giveawayStars'] as num?)?.toInt() ??
          (rawGiveaway?['stars'] as num?)?.toInt() ??
          0,
      giveawayUntilDate: (json['giveawayUntilDate'] as num?)?.toInt() ??
          (rawGiveaway?['untilDate'] as num?)?.toInt() ??
          0,
      giveawayWinnersCount:
          (json['giveawayWinnersCount'] as num?)?.toInt() ??
              (rawGiveaway?['winnersCount'] as num?)?.toInt() ??
              0,
      giveawayUnclaimedCount:
          (json['giveawayUnclaimedCount'] as num?)?.toInt() ??
              (rawGiveaway?['unclaimedCount'] as num?)?.toInt() ??
              0,
      giveawayIsResults: (json['giveawayIsResults'] as bool?) ??
          (rawGiveaway?['isResults'] as bool?) ??
          false,
      giveawayPrizeDescription:
          (json['giveawayPrizeDescription'] as String?) ??
              (rawGiveaway?['prizeDescription'] as String?) ??
              '',
      giveawayChannelIds: rawGiveawayChannels
          .map(parseUint64Id)
          .where((id) => id != 0)
          .toList(growable: false),
      giveawayCountries: rawGiveawayCountries
          .map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList(growable: false),
      isGiftOffer: (json['isGiftOffer'] as bool?) ??
          (rawGiftOffer != null ||
              giftOfferStars != 0 ||
              giftOfferNanoTon != 0 ||
              giftOfferSlug.isNotEmpty),
      giftOfferStars: giftOfferStars,
      giftOfferNanoTon: giftOfferNanoTon,
      giftOfferDuration: (json['giftOfferDuration'] as num?)?.toInt() ??
          (rawGiftOffer?['duration'] as num?)?.toInt() ??
          0,
      giftOfferExpiresAt: (json['giftOfferExpiresAt'] as num?)?.toInt() ??
          (rawGiftOffer?['expiresAt'] as num?)?.toInt() ??
          0,
      giftOfferAccepted: (json['giftOfferAccepted'] as bool?) ??
          (rawGiftOffer?['accepted'] as bool?) ??
          false,
      giftOfferDeclined: (json['giftOfferDeclined'] as bool?) ??
          (rawGiftOffer?['declined'] as bool?) ??
          false,
      giftOfferCanceled: (json['giftOfferCanceled'] as bool?) ??
          (rawGiftOffer?['canceled'] as bool?) ??
          false,
      giftOfferSlug: giftOfferSlug,
      giftOfferTitle: (json['giftOfferTitle'] as String?) ??
          (rawGiftOffer?['title'] as String?) ??
          '',
      giftOfferPrice: giftOfferPrice != 0
          ? giftOfferPrice
          : (giftOfferIsTon ? giftOfferNanoTon : giftOfferStars),
      giftOfferIsTon: giftOfferIsTon || giftOfferNanoTon != 0,
      paidReactionsCount:
          (json['paidReactionsCount'] as num?)?.toInt() ?? 0,
      myPaidReactions: (json['myPaidReactions'] as num?)?.toInt() ?? 0,
      paidReactionsAnonymous:
          json['paidReactionsAnonymous'] as bool? ?? false,
      topPaidReactors: rawTopPaidReactors
          .whereType<Map<String, dynamic>>()
          .map(PaidReactionReactorItem.fromJson)
          .toList(growable: false),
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
    );
  }

  bool get isSticker =>
      mediaType == 'sticker' ||
      mediaType == 'sticker_webp' ||
      mediaType == 'sticker_tgs' ||
      mediaType == 'sticker_webm';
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
    this.canJoin = false,
    this.isArchived = false,
    this.botCommands = const <({String command, String description})>[],
    this.isSelf = false,
    this.membersCount = 0,
    this.phone = '',
    this.isPremium = false,
    this.commonChatsCount = 0,
    this.giftsCount = 0,
    this.birthday = '',
    this.slowmodeSeconds = 0,
    this.slowmodeSecondsLeft = 0,
  });

  factory PeerInfo.fromJson(Map<String, dynamic> json) {
    final peerIdStr = json['peerId'] as String? ?? '0';
    final rawBotCmds = json['botCommands'] as List<dynamic>? ?? const [];
    final botCommands = rawBotCmds
        .whereType<Map<String, dynamic>>()
        .map((c) => (
              command: c['command'] as String? ?? '',
              description: c['description'] as String? ?? '',
            ))
        .where((c) => c.command.isNotEmpty)
        .toList(growable: false);
    return PeerInfo(
      peerId: parseUint64Id(json['peerId']),
      bareId: json['bareId'] as String? ?? peerIdStr,
      botApiId: json['botApiId'] as String? ?? peerIdStr,
      title: json['title'] as String? ?? '',
      username: json['username'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      about: json['about'] as String? ?? '',
      peerKind: json['peerKind'] as String? ?? 'user',
      isMuted: json['isMuted'] as bool? ?? false,
      isVerified: json['isVerified'] as bool? ?? false,
      colorIndex: json['colorIndex'] as int? ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      isOnline: json['isOnline'] as bool? ?? false,
      isForum: json['isForum'] as bool? ?? false,
      hasMainApp: json['hasMainApp'] as bool? ?? false,
      botMenuButtonText: json['botMenuButtonText'] as String? ?? '',
      botMenuButtonUrl: json['botMenuButtonUrl'] as String? ?? '',
      emojiStatusDocId:
          parseUint64Id(json['emojiStatusDocId']),
      canJoin: json['canJoin'] as bool? ?? false,
      isArchived: json['isArchived'] as bool? ?? false,
      botCommands: botCommands,
      isSelf: json['isSelf'] as bool? ?? false,
      membersCount: (json['membersCount'] as num?)?.toInt() ?? 0,
      phone: json['phone'] as String? ?? '',
      isPremium: json['isPremium'] as bool? ?? false,
      commonChatsCount: (json['commonChatsCount'] as num?)?.toInt() ?? 0,
      giftsCount: (json['giftsCount'] as num?)?.toInt() ?? 0,
      birthday: json['birthday'] as String? ?? '',
      slowmodeSeconds: (json['slowmodeSeconds'] as num?)?.toInt() ?? 0,
      slowmodeSecondsLeft:
          (json['slowmodeSecondsLeft'] as num?)?.toInt() ?? 0,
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
  final bool canJoin;
  final bool isArchived;
  final List<({String command, String description})> botCommands;
  final bool isSelf;
  final int membersCount;
  final String phone;
  final bool isPremium;
  final int commonChatsCount;
  final int giftsCount;
  final String birthday;
  final int slowmodeSeconds;
  final int slowmodeSecondsLeft;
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
  });

  factory GlobalSearchPeer.fromJson(Map<String, dynamic> json) {
    return GlobalSearchPeer(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      username: json['username'] as String? ?? '',
      peerKind: json['peerKind'] as String? ?? 'user',
      isVerified: json['isVerified'] as bool? ?? false,
      colorIndex: json['colorIndex'] as int? ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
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
        powerSavingFlags = 0;

  factory CoreSettingsState.fromJson(Map<String, dynamic> json) {
    return CoreSettingsState(
      desktopNotify: json['desktopNotify'] as bool? ?? true,
      flashBounceNotify: json['flashBounceNotify'] as bool? ?? true,
      soundNotify: json['soundNotify'] as bool? ?? true,
      notificationsVolume: json['notificationsVolume'] as int? ?? 100,
      notifyView: json['notifyView'] as int? ?? 0,
      notifyAboutPinned: json['notifyAboutPinned'] as bool? ?? true,
      includeMutedCounter: json['includeMutedCounter'] as bool? ?? true,
      includeMutedCounterFolders:
          json['includeMutedCounterFolders'] as bool? ?? true,
      countUnreadMessages: json['countUnreadMessages'] as bool? ?? true,
      nativeNotifications: json['nativeNotifications'] as bool? ?? false,
      sendWithCtrlEnter: json['sendWithCtrlEnter'] as bool? ?? false,
      sendSilentByDefault: json['sendSilentByDefault'] as bool? ?? false,
      loopAnimatedStickers: json['loopAnimatedStickers'] as bool? ?? true,
      largeEmoji: json['largeEmoji'] as bool? ?? true,
      replaceEmoji: json['replaceEmoji'] as bool? ?? true,
      suggestEmoji: json['suggestEmoji'] as bool? ?? true,
      adaptiveForWide: json['adaptiveForWide'] as bool? ?? true,
      askDownloadPath: json['askDownloadPath'] as bool? ?? false,
      spellcheckerEnabled: json['spellcheckerEnabled'] as bool? ?? true,
      hardwareAcceleratedVideo:
          json['hardwareAcceleratedVideo'] as bool? ?? true,
      translateButtonEnabled: json['translateButtonEnabled'] as bool? ?? false,
      translateChatEnabled: json['translateChatEnabled'] as bool? ?? true,
      powerSavingFlags: json['powerSavingFlags'] as int? ?? 0,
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

  bool isAnimationEnabled(int bit) => (powerSavingFlags & bit) == 0;
}

class StickerEntry {
  const StickerEntry({
    required this.docId,
    required this.emoji,
    required this.width,
    required this.height,
    required this.isLottie,
    required this.isWebm,
  });

  factory StickerEntry.fromJson(Map<String, dynamic> json) {
    return StickerEntry(
      docId: parseUint64Id(json['docId']),
      emoji: json['emoji'] as String? ?? '',
      width: json['w'] as int? ?? 512,
      height: json['h'] as int? ?? 512,
      isLottie: json['isLottie'] as bool? ?? false,
      isWebm: json['isWebm'] as bool? ?? false,
    );
  }

  final int docId;
  final String emoji;
  final int width;
  final int height;
  final bool isLottie;
  final bool isWebm;
}

class StickerSetItem {
  const StickerSetItem({
    required this.id,
    required this.title,
    required this.shortName,
    required this.thumbDocId,
    required this.stickers,
  });

  factory StickerSetItem.fromJson(Map<String, dynamic> json) {
    final raw = json['stickers'] as List<dynamic>? ?? const [];
    return StickerSetItem(
      id: parseUint64Id(json['id']),
      title: json['title'] as String? ?? '',
      shortName: json['shortName'] as String? ?? '',
      thumbDocId: parseUint64Id(json['thumbDocId']),
      stickers: raw
          .whereType<Map<String, dynamic>>()
          .map(StickerEntry.fromJson)
          .toList(growable: false),
    );
  }

  final int id;
  final String title;
  final String shortName;
  final int thumbDocId;
  final List<StickerEntry> stickers;
}

class SavedGifItem {
  const SavedGifItem({
    required this.docId,
    required this.width,
    required this.height,
    required this.mimeType,
  });

  factory SavedGifItem.fromJson(Map<String, dynamic> json) {
    return SavedGifItem(
      docId: parseUint64Id(json['docId']),
      width: json['w'] as int? ?? 320,
      height: json['h'] as int? ?? 240,
      mimeType: json['mimeType'] as String? ?? 'video/mp4',
    );
  }

  final int docId;
  final int width;
  final int height;
  final String mimeType;
}

class CustomEmojiEntryItem {
  const CustomEmojiEntryItem({
    required this.docId,
    required this.emoji,
  });

  factory CustomEmojiEntryItem.fromJson(Map<String, dynamic> json) {
    return CustomEmojiEntryItem(
      docId: parseUint64Id(json['docId']),
      emoji: json['emoji'] as String? ?? '',
    );
  }

  final int docId;
  final String emoji;
}

class CustomEmojiSetItem {
  const CustomEmojiSetItem({
    required this.id,
    required this.title,
    required this.shortName,
    required this.thumbDocId,
    required this.items,
  });

  factory CustomEmojiSetItem.fromJson(Map<String, dynamic> json) {
    final raw = json['items'] as List<dynamic>? ?? const [];
    return CustomEmojiSetItem(
      id: parseUint64Id(json['id']),
      title: json['title'] as String? ?? '',
      shortName: json['shortName'] as String? ?? '',
      thumbDocId: parseUint64Id(json['thumbDocId']),
      items: raw
          .whereType<Map<String, dynamic>>()
          .map(CustomEmojiEntryItem.fromJson)
          .toList(growable: false),
    );
  }

  final int id;
  final String title;
  final String shortName;
  final int thumbDocId;
  final List<CustomEmojiEntryItem> items;
}

class InlineGifResultItem {
  const InlineGifResultItem({
    required this.id,
    required this.queryId,
    required this.docId,
    required this.width,
    required this.height,
    required this.mimeType,
  });

  factory InlineGifResultItem.fromJson(Map<String, dynamic> json) {
    return InlineGifResultItem(
      id: json['id'] as String? ?? '',
      queryId: json['queryId'] as String? ?? '',
      docId: parseUint64Id(json['docId']),
      width: json['w'] as int? ?? 320,
      height: json['h'] as int? ?? 240,
      mimeType: json['mimeType'] as String? ?? 'video/mp4',
    );
  }

  final String id;
  final String queryId;
  final int docId;
  final int width;
  final int height;
  final String mimeType;
}

class VoiceRecordState {
  const VoiceRecordState({
    required this.recording,
    required this.level,
    required this.durationMs,
    this.error = '',
  });

  const VoiceRecordState.idle()
      : recording = false,
        level = 0.0,
        durationMs = 0,
        error = '';

  factory VoiceRecordState.fromJson(Map<String, dynamic> json) {
    return VoiceRecordState(
      recording: json['recording'] as bool? ?? false,
      level: (json['level'] as num?)?.toDouble() ?? 0.0,
      durationMs: json['durationMs'] as int? ?? 0,
      error: json['error'] as String? ?? '',
    );
  }

  final bool recording;
  final double level;
  final int durationMs;
  final String error;
}

class ChatFolderDetail {
  const ChatFolderDetail({
    required this.id,
    required this.title,
    required this.icon,
    this.iconEmoji = '',
    required this.contacts,
    required this.nonContacts,
    required this.groups,
    required this.channels,
    required this.bots,
    required this.excludeMuted,
    required this.excludeRead,
    required this.excludeArchived,
    required this.includeCount,
    required this.excludeCount,
    this.includePeerIds = const <int>[],
    this.excludePeerIds = const <int>[],
    this.colorIndex = -1,
  });

  factory ChatFolderDetail.fromJson(Map<String, dynamic> json) {
    final incRaw = json['includePeerIds'] as List<dynamic>? ?? const [];
    final excRaw = json['excludePeerIds'] as List<dynamic>? ?? const [];
    return ChatFolderDetail(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      icon: json['icon'] as String? ?? '',
      iconEmoji: json['iconEmoji'] as String? ?? '',
      contacts: json['contacts'] as bool? ?? false,
      nonContacts: json['nonContacts'] as bool? ?? false,
      groups: json['groups'] as bool? ?? false,
      channels: json['channels'] as bool? ?? false,
      bots: json['bots'] as bool? ?? false,
      excludeMuted: json['excludeMuted'] as bool? ?? false,
      excludeRead: json['excludeRead'] as bool? ?? false,
      excludeArchived: json['excludeArchived'] as bool? ?? false,
      includeCount: json['includeCount'] as int? ?? 0,
      excludeCount: json['excludeCount'] as int? ?? 0,
      includePeerIds: incRaw
          .map(parseUint64Id)
          .where((id) => id != 0)
          .toList(growable: false),
      excludePeerIds: excRaw
          .map(parseUint64Id)
          .where((id) => id != 0)
          .toList(growable: false),
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? -1,
    );
  }

  final int id;
  final String title;
  final String icon;
  final String iconEmoji;
  final bool contacts;
  final bool nonContacts;
  final bool groups;
  final bool channels;
  final bool bots;
  final bool excludeMuted;
  final bool excludeRead;
  final bool excludeArchived;
  final int includeCount;
  final int excludeCount;
  final List<int> includePeerIds;
  final List<int> excludePeerIds;
  final int colorIndex;
}

class ContactPeerItem {
  const ContactPeerItem({
    required this.peerId,
    required this.name,
    required this.username,
    required this.isOnline,
    required this.onlineText,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
  });

  factory ContactPeerItem.fromJson(Map<String, dynamic> json) {
    return ContactPeerItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      isOnline: json['isOnline'] as bool? ?? false,
      onlineText: json['onlineText'] as String? ?? '',
      colorIndex: json['colorIndex'] as int? ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
    );
  }

  final int peerId;
  final String name;
  final String username;
  final bool isOnline;
  final String onlineText;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
}

class SessionEntryItem {
  const SessionEntryItem({
    required this.hash,
    required this.isCurrent,
    required this.name,
    this.info = '',
    required this.platform,
    required this.system,
    required this.ip,
    required this.location,
    required this.active,
    required this.activeTime,
  });

  factory SessionEntryItem.fromJson(Map<String, dynamic> json) {
    return SessionEntryItem(
      hash: json['hash'] as String? ?? '0',
      isCurrent: json['isCurrent'] as bool? ?? false,
      name: json['name'] as String? ?? '',
      info: json['info'] as String? ?? '',
      platform: json['platform'] as String? ?? '',
      system: json['system'] as String? ?? '',
      ip: json['ip'] as String? ?? '',
      location: json['location'] as String? ?? '',
      active: json['active'] as String? ?? '',
      activeTime: json['activeTime'] as int? ?? 0,
    );
  }

  final String hash;
  final bool isCurrent;
  final String name;
  final String info;
  final String platform;
  final String system;
  final String ip;
  final String location;
  final String active;
  final int activeTime;
}

class BlockedPeerItem {
  const BlockedPeerItem({
    required this.peerId,
    required this.title,
    required this.username,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
  });

  factory BlockedPeerItem.fromJson(Map<String, dynamic> json) {
    return BlockedPeerItem(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      username: json['username'] as String? ?? '',
      colorIndex: json['colorIndex'] as int? ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
    );
  }

  final int peerId;
  final String title;
  final String username;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
}

class PrivacyTtlState {
  const PrivacyTtlState({
    required this.historyTtlSec,
    required this.accountTtlDays,
  });

  const PrivacyTtlState.defaults()
      : historyTtlSec = 0,
        accountTtlDays = 180;

  factory PrivacyTtlState.fromJson(Map<String, dynamic> json) {
    return PrivacyTtlState(
      historyTtlSec: json['historyTtlSec'] as int? ?? 0,
      accountTtlDays: json['accountTtlDays'] as int? ?? 180,
    );
  }

  final int historyTtlSec;
  final int accountTtlDays;
}

class ProxyEntryItem {
  const ProxyEntryItem({
    required this.type,
    required this.host,
    required this.port,
    required this.user,
  });

  factory ProxyEntryItem.fromJson(Map<String, dynamic> json) {
    return ProxyEntryItem(
      type: json['type'] as String? ?? 'socks5',
      host: json['host'] as String? ?? '',
      port: json['port'] as int? ?? 1080,
      user: json['user'] as String? ?? '',
    );
  }

  final String type;
  final String host;
  final int port;
  final String user;
}

class ProxiesState {
  const ProxiesState({
    required this.mode,
    required this.selectedIdx,
    required this.proxies,
    this.tryIPv6 = false,
    this.useForCalls = false,
    this.rotationEnabled = false,
    this.rotationTimeout = 0,
  });

  const ProxiesState.initial()
      : mode = 'system',
        selectedIdx = -1,
        proxies = const <ProxyEntryItem>[],
        tryIPv6 = false,
        useForCalls = false,
        rotationEnabled = false,
        rotationTimeout = 0;

  factory ProxiesState.fromJson(Map<String, dynamic> json) {
    final raw = json['proxies'] as List<dynamic>? ?? const [];
    return ProxiesState(
      mode: json['mode'] as String? ?? 'system',
      selectedIdx: (json['selectedIdx'] as num?)?.toInt() ?? -1,
      proxies: raw
          .whereType<Map<String, dynamic>>()
          .map(ProxyEntryItem.fromJson)
          .toList(growable: false),
      tryIPv6: json['tryIPv6'] as bool? ?? false,
      useForCalls: (json['useForCalls'] as bool?) ??
          (json['useProxyForCalls'] as bool?) ??
          false,
      rotationEnabled: (json['rotationEnabled'] as bool?) ??
          (json['proxyRotationEnabled'] as bool?) ??
          false,
      rotationTimeout: (json['rotationTimeout'] as num?)?.toInt() ??
          (json['proxyRotationTimeout'] as num?)?.toInt() ??
          0,
    );
  }

  final String mode;
  final int selectedIdx;
  final List<ProxyEntryItem> proxies;
  final bool tryIPv6;
  final bool useForCalls;
  final bool rotationEnabled;
  final int rotationTimeout;
}

class AccountEntryItem {
  const AccountEntryItem({
    required this.index,
    required this.isActive,
    required this.userId,
    required this.name,
    required this.username,
    required this.phone,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    this.unreadCount = 0,
  });

  factory AccountEntryItem.fromJson(Map<String, dynamic> json) {
    return AccountEntryItem(
      index: json['index'] as int? ?? 0,
      isActive: json['isActive'] as bool? ?? false,
      userId: parseUint64Id(json['userId']),
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      colorIndex: json['colorIndex'] as int? ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
    );
  }

  final int index;
  final bool isActive;
  final int userId;
  final String name;
  final String username;
  final String phone;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final int unreadCount;
}

typedef AccountSummary = AccountEntryItem;

class CallStateInfo {
  const CallStateInfo({
    required this.active,
    required this.peerId,
    required this.peerName,
    required this.colorIndex,
    required this.initials,
    required this.state,
    required this.muted,
    required this.isIncoming,
    this.isVideo = false,
    this.cameraSharing = false,
    this.remoteVideoActive = false,
    this.playbackVolume = 100,
    this.durationMs = 0,
    this.emojiFingerprint = const <String>[],
    this.signalBars = 0,
    this.screenSharing = false,
    this.noiseSuppression = false,
    this.audioDucking = false,
  });

  const CallStateInfo.inactive()
      : active = false,
        peerId = 0,
        peerName = '',
        colorIndex = 0,
        initials = '?',
        state = 'ended',
        muted = false,
        isIncoming = false,
        isVideo = false,
        cameraSharing = false,
        remoteVideoActive = false,
        playbackVolume = 100,
        durationMs = 0,
        emojiFingerprint = const <String>[],
        signalBars = 0,
        screenSharing = false,
        noiseSuppression = false,
        audioDucking = false;

  factory CallStateInfo.fromJson(Map<String, dynamic> json) {
    return CallStateInfo(
      active: json['active'] as bool? ?? false,
      peerId: parseUint64Id(json['peerId']),
      peerName: json['peerName'] as String? ?? '',
      colorIndex: json['colorIndex'] as int? ?? 0,
      initials: json['initials'] as String? ?? '?',
      state: json['state'] as String? ?? 'connecting',
      muted: json['muted'] as bool? ?? false,
      isIncoming: json['isIncoming'] as bool? ?? false,
      isVideo: json['isVideo'] as bool? ?? false,
      cameraSharing: json['cameraSharing'] as bool? ?? false,
      remoteVideoActive: json['remoteVideoActive'] as bool? ?? false,
      playbackVolume: (json['playbackVolume'] as num?)?.toInt() ?? 100,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      emojiFingerprint: _parseStringList(json['emojiFingerprint']),
      signalBars: (json['signalBars'] as num?)?.toInt() ?? 0,
      screenSharing: json['screenSharing'] as bool? ?? false,
      noiseSuppression: json['noiseSuppression'] as bool? ?? false,
      audioDucking: json['audioDucking'] as bool? ?? false,
    );
  }

  final bool active;
  final int peerId;
  final String peerName;
  final int colorIndex;
  final String initials;
  final String state;
  final bool muted;
  final bool isIncoming;
  final bool isVideo;
  final bool cameraSharing;
  final bool remoteVideoActive;
  final int playbackVolume;
  final int durationMs;
  final List<String> emojiFingerprint;
  final int signalBars;
  final bool screenSharing;
  final bool noiseSuppression;
  final bool audioDucking;
}

class StorageStatsInfo {
  const StorageStatsInfo({
    required this.dbBytes,
    required this.mediaBytes,
    required this.totalBytes,
    required this.itemCount,
  });

  const StorageStatsInfo.zero()
      : dbBytes = 0,
        mediaBytes = 0,
        totalBytes = 0,
        itemCount = 0;

  factory StorageStatsInfo.fromJson(Map<String, dynamic> json) {
    return StorageStatsInfo(
      dbBytes: json['dbBytes'] as int? ?? 0,
      mediaBytes: json['mediaBytes'] as int? ?? 0,
      totalBytes: json['totalBytes'] as int? ?? 0,
      itemCount: json['itemCount'] as int? ?? 0,
    );
  }

  final int dbBytes;
  final int mediaBytes;
  final int totalBytes;
  final int itemCount;
}

class LanguageItem {
  const LanguageItem({
    required this.id,
    required this.name,
    required this.nativeName,
    required this.isCurrent,
  });

  factory LanguageItem.fromJson(Map<String, dynamic> json) {
    return LanguageItem(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      nativeName: json['nativeName'] as String? ?? '',
      isCurrent: json['isCurrent'] as bool? ?? false,
    );
  }

  final String id;
  final String name;
  final String nativeName;
  final bool isCurrent;
}

class ForumTopicItem {
  const ForumTopicItem({
    required this.rootId,
    required this.title,
    required this.colorId,
    required this.iconId,
    required this.isGeneral,
    required this.closed,
    required this.isPinned,
    required this.unreadCount,
    required this.isMuted,
    required this.lastPreview,
    required this.lastDate,
    required this.lastFromName,
    this.lastMsgOut = false,
    this.lastMsgRead = true,
    this.lastMsgSenderIsSelf = false,
    this.unreadMentions = 0,
    this.unreadReactions = 0,
    this.hidden = false,
  });

  factory ForumTopicItem.fromJson(Map<String, dynamic> json) {
    return ForumTopicItem(
      rootId: parseUint64Id(json['rootId']),
      title: json['title'] as String? ?? '',
      colorId: json['colorId'] as int? ?? 0,
      iconId: parseUint64Id(json['iconId']),
      isGeneral: json['isGeneral'] as bool? ?? false,
      closed: json['closed'] as bool? ?? false,
      isPinned: json['isPinned'] as bool? ?? false,
      unreadCount: json['unreadCount'] as int? ?? 0,
      isMuted: json['isMuted'] as bool? ?? false,
      lastPreview: json['lastPreview'] as String? ?? '',
      lastDate: json['lastDate'] as int? ?? 0,
      lastFromName: json['lastFromName'] as String? ?? '',
      lastMsgOut: json['lastMsgOut'] as bool? ?? false,
      lastMsgRead: json['lastMsgRead'] as bool? ?? true,
      lastMsgSenderIsSelf: json['lastMsgSenderIsSelf'] as bool? ?? false,
      unreadMentions: (json['unreadMentions'] as num?)?.toInt() ?? 0,
      unreadReactions: (json['unreadReactions'] as num?)?.toInt() ?? 0,
      hidden: json['hidden'] as bool? ?? false,
    );
  }

  final int rootId;
  final String title;
  final int colorId;
  final int iconId;
  final bool isGeneral;
  final bool closed;
  final bool isPinned;
  final int unreadCount;
  final bool isMuted;
  final String lastPreview;
  final int lastDate;
  final String lastFromName;
  final bool lastMsgOut;
  final bool lastMsgRead;
  final bool lastMsgSenderIsSelf;
  final int unreadMentions;
  final int unreadReactions;
  final bool hidden;
}

class NotifyExceptionItem {
  const NotifyExceptionItem({
    required this.peerId,
    required this.title,
    required this.muted,
  });

  factory NotifyExceptionItem.fromJson(Map<String, dynamic> json) {
    return NotifyExceptionItem(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      muted: json['muted'] as bool? ?? false,
    );
  }

  final int peerId;
  final String title;
  final bool muted;
}

class NotifyScopeState {
  const NotifyScopeState({
    required this.scope,
    required this.enabled,
    required this.exceptionsCount,
    required this.exceptions,
  });

  const NotifyScopeState.defaults(this.scope)
      : enabled = true,
        exceptionsCount = 0,
        exceptions = const <NotifyExceptionItem>[];

  factory NotifyScopeState.fromJson(String scope, Map<String, dynamic>? json) {
    if (json == null) {
      return NotifyScopeState.defaults(scope);
    }
    final raw = json['exceptions'] as List<dynamic>? ?? const [];
    return NotifyScopeState(
      scope: scope,
      enabled: json['enabled'] as bool? ?? true,
      exceptionsCount: json['exceptionsCount'] as int? ?? 0,
      exceptions: raw
          .whereType<Map<String, dynamic>>()
          .map(NotifyExceptionItem.fromJson)
          .toList(growable: false),
    );
  }

  final String scope;
  final bool enabled;
  final int exceptionsCount;
  final List<NotifyExceptionItem> exceptions;
}

class NotificationsState {
  const NotificationsState({
    required this.user,
    required this.group,
    required this.broadcast,
  });

  const NotificationsState.defaults()
      : user = const NotifyScopeState.defaults('user'),
        group = const NotifyScopeState.defaults('group'),
        broadcast = const NotifyScopeState.defaults('broadcast');

  factory NotificationsState.fromJson(Map<String, dynamic> json) {
    return NotificationsState(
      user: NotifyScopeState.fromJson(
        'user',
        json['user'] as Map<String, dynamic>?,
      ),
      group: NotifyScopeState.fromJson(
        'group',
        json['group'] as Map<String, dynamic>?,
      ),
      broadcast: NotifyScopeState.fromJson(
        'broadcast',
        json['broadcast'] as Map<String, dynamic>?,
      ),
    );
  }

  final NotifyScopeState user;
  final NotifyScopeState group;
  final NotifyScopeState broadcast;

  NotifyScopeState scopeFor(String scope) {
    switch (scope) {
      case 'group':
        return group;
      case 'broadcast':
        return broadcast;
      default:
        return user;
    }
  }
}

class ExperimentalOptionItem {
  const ExperimentalOptionItem({
    required this.id,
    required this.category,
    required this.name,
    required this.description,
    required this.value,
    required this.defaultValue,
    required this.restartRequired,
  });

  factory ExperimentalOptionItem.fromJson(Map<String, dynamic> json) {
    return ExperimentalOptionItem(
      id: json['id'] as String? ?? '',
      category: json['category'] as String? ?? 'Other',
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      value: json['value'] as bool? ?? false,
      defaultValue: json['defaultValue'] as bool? ?? false,
      restartRequired: json['restartRequired'] as bool? ?? false,
    );
  }

  final String id;
  final String category;
  final String name;
  final String description;
  final bool value;
  final bool defaultValue;
  final bool restartRequired;
}

class PrivacyRuleState {
  const PrivacyRuleState({
    required this.key,
    required this.option,
    this.alwaysPeerIds = const <int>[],
    this.alwaysNames = const <String>[],
    this.neverPeerIds = const <int>[],
    this.neverNames = const <String>[],
    this.alwaysPremiums = false,
    this.alwaysMiniapps = false,
    this.neverMiniapps = false,
  });

  factory PrivacyRuleState.defaultFor(String key) => PrivacyRuleState(
        key: key,
        option: key == 'phone_number' ? 'contacts' : 'everyone',
      );

  factory PrivacyRuleState.fromJson(Map<String, dynamic> json) {
    final alwaysIdsRaw = json['alwaysPeerIds'] as List<dynamic>? ?? const [];
    final alwaysNamesRaw = json['alwaysNames'] as List<dynamic>? ?? const [];
    final neverIdsRaw = json['neverPeerIds'] as List<dynamic>? ?? const [];
    final neverNamesRaw = json['neverNames'] as List<dynamic>? ?? const [];

    final alwaysPeerIds = <int>[];
    final alwaysNames = <String>[];
    for (var i = 0; i < alwaysIdsRaw.length; i++) {
      final id = parseUint64Id(alwaysIdsRaw[i]);
      if (id == 0) continue;
      alwaysPeerIds.add(id);
      alwaysNames.add(i < alwaysNamesRaw.length ? '${alwaysNamesRaw[i]}' : '$id');
    }

    final neverPeerIds = <int>[];
    final neverNames = <String>[];
    for (var i = 0; i < neverIdsRaw.length; i++) {
      final id = parseUint64Id(neverIdsRaw[i]);
      if (id == 0) continue;
      neverPeerIds.add(id);
      neverNames.add(i < neverNamesRaw.length ? '${neverNamesRaw[i]}' : '$id');
    }

    return PrivacyRuleState(
      key: json['key'] as String? ?? '',
      option: json['option'] as String? ?? 'everyone',
      alwaysPeerIds: List<int>.unmodifiable(alwaysPeerIds),
      alwaysNames: List<String>.unmodifiable(alwaysNames),
      neverPeerIds: List<int>.unmodifiable(neverPeerIds),
      neverNames: List<String>.unmodifiable(neverNames),
      alwaysPremiums: json['alwaysPremiums'] as bool? ?? false,
      alwaysMiniapps: json['alwaysMiniapps'] as bool? ?? false,
      neverMiniapps: json['neverMiniapps'] as bool? ?? false,
    );
  }

  final String key;
  final String option; // 'everyone', 'contacts', 'close_friends', 'nobody'
  final List<int> alwaysPeerIds;
  final List<String> alwaysNames;
  final List<int> neverPeerIds;
  final List<String> neverNames;
  final bool alwaysPremiums;
  final bool alwaysMiniapps;
  final bool neverMiniapps;

  String get displayOption {
    switch (option) {
      case 'contacts':
        return 'My Contacts';
      case 'close_friends':
        return 'Close Friends';
      case 'nobody':
        return 'Nobody';
      default:
        return 'Everybody';
    }
  }

  String get summaryLabel {
    final parts = <String>[displayOption];
    final inc = alwaysPeerIds.length +
        (alwaysPremiums ? 1 : 0) +
        (alwaysMiniapps ? 1 : 0);
    final exc = neverPeerIds.length + (neverMiniapps ? 1 : 0);
    if (inc > 0 && exc > 0) {
      parts.add('(+$inc, -$exc)');
    } else if (inc > 0) {
      parts.add('(+$inc)');
    } else if (exc > 0) {
      parts.add('(-$exc)');
    }
    return parts.join(' ');
  }

  PrivacyRuleState copyWith({
    String? option,
    List<int>? alwaysPeerIds,
    List<String>? alwaysNames,
    List<int>? neverPeerIds,
    List<String>? neverNames,
    bool? alwaysPremiums,
    bool? alwaysMiniapps,
    bool? neverMiniapps,
  }) {
    return PrivacyRuleState(
      key: key,
      option: option ?? this.option,
      alwaysPeerIds: alwaysPeerIds ?? this.alwaysPeerIds,
      alwaysNames: alwaysNames ?? this.alwaysNames,
      neverPeerIds: neverPeerIds ?? this.neverPeerIds,
      neverNames: neverNames ?? this.neverNames,
      alwaysPremiums: alwaysPremiums ?? this.alwaysPremiums,
      alwaysMiniapps: alwaysMiniapps ?? this.alwaysMiniapps,
      neverMiniapps: neverMiniapps ?? this.neverMiniapps,
    );
  }
}

class CloudPasswordInfo {
  const CloudPasswordInfo({
    this.loaded = false,
    this.hasPassword = false,
    this.hasRecovery = false,
    this.hint = '',
    this.unconfirmedPattern = '',
    this.loginEmailPattern = '',
    this.pendingResetDate = 0,
    this.unknownAlgorithm = false,
  });

  const CloudPasswordInfo.initial() : this();

  factory CloudPasswordInfo.fromJson(Map<String, dynamic> json) {
    return CloudPasswordInfo(
      loaded: true,
      hasPassword: json['hasPassword'] as bool? ?? false,
      hasRecovery: json['hasRecovery'] as bool? ?? false,
      hint: json['hint'] as String? ?? '',
      unconfirmedPattern: json['unconfirmedPattern'] as String? ?? '',
      loginEmailPattern: json['loginEmailPattern'] as String? ?? '',
      pendingResetDate: (json['pendingResetDate'] as num?)?.toInt() ?? 0,
      unknownAlgorithm: json['unknownAlgorithm'] as bool? ?? false,
    );
  }

  final bool loaded;
  final bool hasPassword;
  final bool hasRecovery;
  final String hint;
  final String unconfirmedPattern;
  final String loginEmailPattern;
  final int pendingResetDate;
  final bool unknownAlgorithm;
}

class CloudPasswordResult {
  const CloudPasswordResult({
    required this.ok,
    required this.action,
    this.error = '',
    this.unconfirmedEmailLengthCode = 0,
    this.retryDate = 0,
    this.seq = 0,
  });

  factory CloudPasswordResult.fromJson(Map<String, dynamic> json, int seq) {
    return CloudPasswordResult(
      ok: json['ok'] as bool? ?? false,
      action: json['action'] as String? ?? '',
      error: json['error'] as String? ?? '',
      unconfirmedEmailLengthCode:
          (json['unconfirmedEmailLengthCode'] as num?)?.toInt() ?? 0,
      retryDate: (json['retryDate'] as num?)?.toInt() ?? 0,
      seq: seq,
    );
  }

  final bool ok;
  final String action;
  final String error;
  final int unconfirmedEmailLengthCode;
  final int retryDate;
  final int seq;
}

typedef PasscodeState = LocalPasscodeState;

class LocalPasscodeState {
  const LocalPasscodeState({
    this.hasPasscode = false,
    this.locked = false,
    this.autoLockSeconds = 0,
  });

  const LocalPasscodeState.initial() : this();

  factory LocalPasscodeState.fromJson(Map<String, dynamic> json) {
    return LocalPasscodeState(
      hasPasscode: json['hasPasscode'] as bool? ?? false,
      locked: json['locked'] as bool? ?? false,
      autoLockSeconds: (json['autoLockSeconds'] as num?)?.toInt() ??
          (json['autoLock'] as num?)?.toInt() ??
          0,
    );
  }

  final bool hasPasscode;
  final bool locked;
  final int autoLockSeconds;
}

class PasscodeResult {
  const PasscodeResult({
    required this.ok,
    this.action = '',
    this.error = '',
    this.seq = 0,
  });

  factory PasscodeResult.fromJson(Map<String, dynamic> json, int seq) {
    return PasscodeResult(
      ok: json['ok'] as bool? ?? false,
      action: json['action'] as String? ?? '',
      error: json['error'] as String? ?? '',
      seq: seq,
    );
  }

  final bool ok;
  final String action;
  final String error;
  final int seq;
}

class NativeAuthState {
  const NativeAuthState({
    this.step = 'idle',
    this.url = '',
    this.qrSize = 0,
    this.qrBits = '',
    this.expiresIn = 0,
    this.phone = '',
    this.codeLength = 5,
    this.hint = '',
    this.info = '',
    this.error = '',
  });

  const NativeAuthState.initial() : this();

  factory NativeAuthState.fromJson(Map<String, dynamic> json) {
    return NativeAuthState(
      step: json['step'] as String? ?? 'idle',
      url: json['url'] as String? ?? '',
      qrSize: (json['qrSize'] as num?)?.toInt() ?? 0,
      qrBits: json['qrBits'] as String? ?? '',
      expiresIn: (json['expiresIn'] as num?)?.toInt() ?? 0,
      phone: json['phone'] as String? ?? '',
      codeLength: (json['codeLength'] as num?)?.toInt() ?? 5,
      hint: json['hint'] as String? ?? '',
      info: json['info'] as String? ?? '',
      error: json['error'] as String? ?? '',
    );
  }

  final String step; // 'idle', 'qr', 'phone', 'code', 'password', 'authorized', 'error'
  final String url;
  final int qrSize;
  final String qrBits;
  final int expiresIn;
  final String phone;
  final int codeLength;
  final String hint;
  final String info;
  final String error;
}

class ManagedStickerSet {
  const ManagedStickerSet({
    required this.id,
    required this.accessHash,
    required this.title,
    required this.shortName,
    required this.count,
    required this.isEmoji,
    required this.isArchived,
    required this.isInstalled,
    required this.thumbDocId,
  });

  factory ManagedStickerSet.fromJson(Map<String, dynamic> json) {
    return ManagedStickerSet(
      id: json['id'] as String? ?? '0',
      accessHash: json['accessHash'] as String? ?? '0',
      title: json['title'] as String? ?? '',
      shortName: json['shortName'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
      isEmoji: json['isEmoji'] as bool? ?? false,
      isArchived: json['isArchived'] as bool? ?? false,
      isInstalled: json['isInstalled'] as bool? ?? false,
      thumbDocId: parseUint64Id(json['thumbDocId']),
    );
  }

  final String id;
  final String accessHash;
  final String title;
  final String shortName;
  final int count;
  final bool isEmoji;
  final bool isArchived;
  final bool isInstalled;
  final int thumbDocId;
}

class StickerManagerState {
  const StickerManagerState({
    this.installedStickers = const <ManagedStickerSet>[],
    this.installedEmoji = const <ManagedStickerSet>[],
    this.archivedStickers = const <ManagedStickerSet>[],
    this.featuredStickers = const <ManagedStickerSet>[],
  });

  const StickerManagerState.empty() : this();

  factory StickerManagerState.fromJson(Map<String, dynamic> json) {
    List<ManagedStickerSet> parseList(String key) {
      final raw = json[key] as List<dynamic>? ?? const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(ManagedStickerSet.fromJson)
          .toList(growable: false);
    }

    return StickerManagerState(
      installedStickers: parseList('installedStickers'),
      installedEmoji: parseList('installedEmoji'),
      archivedStickers: parseList('archivedStickers'),
      featuredStickers: parseList('featuredStickers'),
    );
  }

  final List<ManagedStickerSet> installedStickers;
  final List<ManagedStickerSet> installedEmoji;
  final List<ManagedStickerSet> archivedStickers;
  final List<ManagedStickerSet> featuredStickers;
}

class PollAnswerInfo {
  const PollAnswerInfo({
    required this.text,
    required this.optionHex,
    this.votes = 0,
    this.chosen = false,
    this.correct = false,
  });

  factory PollAnswerInfo.fromJson(Map<String, dynamic> json) {
    return PollAnswerInfo(
      text: json['text'] as String? ?? '',
      optionHex: json['optionHex'] as String? ?? '',
      votes: (json['votes'] as num?)?.toInt() ?? 0,
      chosen: json['chosen'] as bool? ?? false,
      correct: json['correct'] as bool? ?? false,
    );
  }

  final String text;
  final String optionHex;
  final int votes;
  final bool chosen;
  final bool correct;
}

class PollInfo {
  const PollInfo({
    required this.id,
    required this.question,
    this.closed = false,
    this.quiz = false,
    this.multiChoice = false,
    this.publicVotes = false,
    this.totalVoters = 0,
    this.solution = '',
    this.closeDate = 0,
    this.answers = const <PollAnswerInfo>[],
  });

  factory PollInfo.fromJson(Map<String, dynamic> json) {
    final raw = json['answers'] as List<dynamic>? ?? const [];
    return PollInfo(
      id: json['id'] as String? ?? '0',
      question: json['question'] as String? ?? '',
      closed: json['closed'] as bool? ?? false,
      quiz: json['quiz'] as bool? ?? false,
      multiChoice: json['multiChoice'] as bool? ?? false,
      publicVotes: json['publicVotes'] as bool? ?? false,
      totalVoters: (json['totalVoters'] as num?)?.toInt() ?? 0,
      solution: json['solution'] as String? ?? '',
      closeDate: (json['closeDate'] as num?)?.toInt() ?? 0,
      answers: raw
          .whereType<Map<String, dynamic>>()
          .map(PollAnswerInfo.fromJson)
          .toList(growable: false),
    );
  }

  final String id;
  final String question;
  final bool closed;
  final bool quiz;
  final bool multiChoice;
  final bool publicVotes;
  final int totalVoters;
  final String solution;
  final int closeDate;
  final List<PollAnswerInfo> answers;

  bool get hasVoted => answers.any((a) => a.chosen);
}

class ChatParticipantItem {
  const ChatParticipantItem({
    required this.peerId,
    required this.name,
    this.username = '',
    this.role = 'member',
    this.rank = '',
    this.canBeEdited = false,
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
  });

  factory ChatParticipantItem.fromJson(Map<String, dynamic> json) {
    return ChatParticipantItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      role: json['role'] as String? ?? 'member',
      rank: json['rank'] as String? ?? '',
      canBeEdited: json['canBeEdited'] as bool? ?? false,
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
    );
  }

  final int peerId;
  final String name;
  final String username;
  final String role;
  final String rank;
  final bool canBeEdited;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
}

class InviteLinkItem {
  const InviteLinkItem({
    required this.link,
    this.label = '',
    this.usage = 0,
    this.usageLimit = 0,
    this.expireDate = 0,
    this.date = 0,
    this.permanent = false,
    this.revoked = false,
    this.requestApproval = false,
    this.requested = 0,
  });

  factory InviteLinkItem.fromJson(Map<String, dynamic> json) {
    return InviteLinkItem(
      link: json['link'] as String? ?? '',
      label: json['label'] as String? ?? '',
      usage: (json['usage'] as num?)?.toInt() ?? 0,
      usageLimit: (json['usageLimit'] as num?)?.toInt() ?? 0,
      expireDate: (json['expireDate'] as num?)?.toInt() ?? 0,
      date: (json['date'] as num?)?.toInt() ?? 0,
      permanent: json['permanent'] as bool? ?? false,
      revoked: json['revoked'] as bool? ?? false,
      requestApproval: json['requestApproval'] as bool? ?? false,
      requested: (json['requested'] as num?)?.toInt() ?? 0,
    );
  }

  final String link;
  final String label;
  final int usage;
  final int usageLimit;
  final int expireDate;
  final int date;
  final bool permanent;
  final bool revoked;
  final bool requestApproval;
  final int requested;
}

class ChatAdminState {
  const ChatAdminState({
    required this.peerId,
    required this.title,
    this.about = '',
    this.username = '',
    this.isChannel = false,
    this.isMegagroup = false,
    this.isBasicGroup = false,
    this.isForum = false,
    this.forumTabs = false,
    this.slowMode = 0,
    this.historyTtl = 0,
    this.membersCount = 0,
    this.canEditInfo = false,
    this.canManageAdmins = false,
    this.canBanUsers = false,
    this.canInvite = false,
    this.signatures = false,
    this.signatureProfiles = false,
    this.antiSpam = false,
    this.participantsHidden = false,
    this.discussionPeerId = 0,
    this.discussionTitle = '',
    this.pendingRequestsCount = 0,
    this.canGetStatistics = false,
    this.reactionsMode = '',
    this.reactionsLimit = 0,
    this.paidReactionsEnabled = false,
    this.allowedReactionEmojis = const <String>[],
    this.defaultRightsMask = 0,
    this.inviteLinks = const <InviteLinkItem>[],
  });

  factory ChatAdminState.fromJson(Map<String, dynamic> json) {
    final rawLinks = json['inviteLinks'] as List<dynamic>? ?? const [];
    return ChatAdminState(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      about: json['about'] as String? ?? '',
      username: json['username'] as String? ?? '',
      isChannel: json['isChannel'] as bool? ?? false,
      isMegagroup: json['isMegagroup'] as bool? ?? false,
      isBasicGroup: json['isBasicGroup'] as bool? ?? false,
      isForum: json['isForum'] as bool? ?? false,
      forumTabs: json['forumTabs'] as bool? ?? false,
      slowMode: (json['slowMode'] as num?)?.toInt() ?? 0,
      historyTtl: (json['historyTtl'] as num?)?.toInt() ?? 0,
      membersCount: (json['membersCount'] as num?)?.toInt() ?? 0,
      canEditInfo: json['canEditInfo'] as bool? ?? false,
      canManageAdmins: json['canManageAdmins'] as bool? ?? false,
      canBanUsers: json['canBanUsers'] as bool? ?? false,
      canInvite: json['canInvite'] as bool? ?? false,
      signatures: json['signatures'] as bool? ?? false,
      signatureProfiles: json['signatureProfiles'] as bool? ?? false,
      antiSpam: json['antiSpam'] as bool? ?? false,
      participantsHidden: json['participantsHidden'] as bool? ?? false,
      discussionPeerId: parseUint64Id(json['discussionPeerId']),
      discussionTitle: json['discussionTitle'] as String? ?? '',
      pendingRequestsCount:
          (json['pendingRequestsCount'] as num?)?.toInt() ?? 0,
      canGetStatistics: json['canGetStatistics'] as bool? ?? false,
      reactionsMode: json['reactionsMode'] as String? ?? '',
      reactionsLimit: (json['reactionsLimit'] as num?)?.toInt() ?? 0,
      paidReactionsEnabled: json['paidReactionsEnabled'] as bool? ?? false,
      allowedReactionEmojis: _parseStringList(json['allowedReactionEmojis']),
      defaultRightsMask: (json['defaultRightsMask'] as num?)?.toInt() ?? 0,
      inviteLinks: rawLinks
          .whereType<Map<String, dynamic>>()
          .map(InviteLinkItem.fromJson)
          .toList(growable: false),
    );
  }

  final int peerId;
  final String title;
  final String about;
  final String username;
  final bool isChannel;
  final bool isMegagroup;
  final bool isBasicGroup;
  final bool isForum;
  final bool forumTabs;
  final int slowMode;
  final int historyTtl;
  final int membersCount;
  final bool canEditInfo;
  final bool canManageAdmins;
  final bool canBanUsers;
  final bool canInvite;
  final bool signatures;
  final bool signatureProfiles;
  final bool antiSpam;
  final bool participantsHidden;
  final int discussionPeerId;
  final String discussionTitle;
  final int pendingRequestsCount;
  final bool canGetStatistics;
  final String reactionsMode;
  final int reactionsLimit;
  final bool paidReactionsEnabled;
  final List<String> allowedReactionEmojis;
  final int defaultRightsMask;
  final List<InviteLinkItem> inviteLinks;
}

class ScheduledMessageItem {
  const ScheduledMessageItem({
    required this.localMsgId,
    required this.remoteMsgId,
    required this.date,
    required this.text,
    this.hasMedia = false,
  });

  factory ScheduledMessageItem.fromJson(Map<String, dynamic> json) {
    return ScheduledMessageItem(
      localMsgId: parseUint64Id(json['localMsgId']),
      remoteMsgId: parseUint64Id(json['remoteMsgId']),
      date: (json['date'] as num?)?.toInt() ?? 0,
      text: json['text'] as String? ?? '',
      hasMedia: json['hasMedia'] as bool? ?? false,
    );
  }

  final int localMsgId;
  final int remoteMsgId;
  final int date;
  final String text;
  final bool hasMedia;
}

class StorySourceItem {
  const StorySourceItem({
    required this.peerId,
    required this.name,
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
    this.count = 0,
    this.unreadCount = 0,
    this.premium = false,
  });

  factory StorySourceItem.fromJson(Map<String, dynamic> json) {
    return StorySourceItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      count: (json['count'] as num?)?.toInt() ?? 0,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      premium: json['premium'] as bool? ?? false,
    );
  }

  final int peerId;
  final String name;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final int count;
  final int unreadCount;
  final bool premium;
}

class StoryAreaItem {
  const StoryAreaItem({
    required this.type,
    this.x = 0.0,
    this.y = 0.0,
    this.w = 0.0,
    this.h = 0.0,
    this.rotation = 0.0,
    this.radius = 0.0,
    this.title = '',
    this.url = '',
    this.emoji = '',
    this.customEmojiDocId = 0,
    this.count = 0,
    this.flipped = false,
    this.dark = false,
    this.peerId = 0,
    this.msgId = 0,
    this.lat = 0.0,
    this.lon = 0.0,
    this.temperatureC = 0.0,
  });

  factory StoryAreaItem.fromJson(Map<String, dynamic> json) {
    return StoryAreaItem(
      type: json['type'] as String? ?? '',
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      w: (json['w'] as num?)?.toDouble() ??
          (json['width'] as num?)?.toDouble() ??
          0.0,
      h: (json['h'] as num?)?.toDouble() ??
          (json['height'] as num?)?.toDouble() ??
          0.0,
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
      radius: (json['radius'] as num?)?.toDouble() ?? 0.0,
      title: json['title'] as String? ?? '',
      url: json['url'] as String? ?? '',
      emoji: json['emoji'] as String? ?? '',
      customEmojiDocId: parseUint64Id(json['customEmojiDocId']),
      count: (json['count'] as num?)?.toInt() ?? 0,
      flipped: json['flipped'] as bool? ?? false,
      dark: json['dark'] as bool? ?? false,
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      lon: (json['lon'] as num?)?.toDouble() ?? 0.0,
      temperatureC: (json['temperatureC'] as num?)?.toDouble() ?? 0.0,
    );
  }

  final String type;
  final double x;
  final double y;
  final double w;
  final double h;
  final double rotation;
  final double radius;
  final String title;
  final String url;
  final String emoji;
  final int customEmojiDocId;
  final int count;
  final bool flipped;
  final bool dark;
  final int peerId;
  final int msgId;
  final double lat;
  final double lon;
  final double temperatureC;
}

class StoryItem {
  const StoryItem({
    required this.id,
    required this.date,
    required this.expires,
    this.caption = '',
    this.isVideo = false,
    this.unread = false,
    this.views = 0,
    this.reactions = 0,
    this.sentEmoji = '',
    this.canDelete = false,
    this.inProfile = false,
    this.pinned = false,
    this.forwards = 0,
    this.areas = const <StoryAreaItem>[],
  });

  factory StoryItem.fromJson(Map<String, dynamic> json) {
    final rawAreas = json['areas'] as List<dynamic>? ?? const [];
    return StoryItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      date: (json['date'] as num?)?.toInt() ?? 0,
      expires: (json['expires'] as num?)?.toInt() ?? 0,
      caption: json['caption'] as String? ?? '',
      isVideo: json['isVideo'] as bool? ?? false,
      unread: json['unread'] as bool? ?? false,
      views: (json['views'] as num?)?.toInt() ?? 0,
      reactions: (json['reactions'] as num?)?.toInt() ?? 0,
      sentEmoji: json['sentEmoji'] as String? ?? '',
      canDelete: json['canDelete'] as bool? ?? false,
      inProfile: json['inProfile'] as bool? ?? false,
      pinned: json['pinned'] as bool? ?? json['pinnedToTop'] as bool? ?? false,
      forwards: (json['forwards'] as num?)?.toInt() ?? 0,
      areas: rawAreas
          .whereType<Map<String, dynamic>>()
          .map(StoryAreaItem.fromJson)
          .toList(growable: false),
    );
  }

  final int id;
  final int date;
  final int expires;
  final String caption;
  final bool isVideo;
  final bool unread;
  final int views;
  final int reactions;
  final String sentEmoji;
  final bool canDelete;
  final bool inProfile;
  final bool pinned;
  final int forwards;
  final List<StoryAreaItem> areas;
}

class GroupCallParticipantItem {
  const GroupCallParticipantItem({
    required this.peerId,
    required this.name,
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
    this.muted = true,
    this.speaking = false,
    this.raisedHand = false,
    this.volume = 10000,
    this.canSelfUnmute = false,
    this.mutedByMe = false,
    this.videoJoined = false,
    this.videoEndpoint = '',
    this.role = '',
  });

  factory GroupCallParticipantItem.fromJson(Map<String, dynamic> json) {
    return GroupCallParticipantItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      muted: json['muted'] as bool? ?? true,
      speaking: json['speaking'] as bool? ?? false,
      raisedHand: json['raisedHand'] as bool? ?? false,
      volume: (json['volume'] as num?)?.toInt() ?? 10000,
      canSelfUnmute: json['canSelfUnmute'] as bool? ?? false,
      mutedByMe: json['mutedByMe'] as bool? ?? false,
      videoJoined: json['videoJoined'] as bool? ?? false,
      videoEndpoint: json['videoEndpoint'] as String? ?? '',
      role: json['role'] as String? ?? '',
    );
  }

  final int peerId;
  final String name;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool muted;
  final bool speaking;
  final bool raisedHand;
  final int volume;
  final bool canSelfUnmute;
  final bool mutedByMe;
  final bool videoJoined;
  final String videoEndpoint;
  final String role;
}

class GroupCallVideoEndpoint {
  const GroupCallVideoEndpoint({
    required this.peerId,
    required this.endpoint,
    this.type = 'camera',
  });

  factory GroupCallVideoEndpoint.fromJson(Map<String, dynamic> json) {
    return GroupCallVideoEndpoint(
      peerId: parseUint64Id(json['peerId']),
      endpoint: json['endpoint'] as String? ?? '',
      type: json['type'] as String? ?? 'camera',
    );
  }

  final int peerId;
  final String endpoint;
  final String type;
}

class GroupCallStateInfo {
  const GroupCallStateInfo({
    this.active = false,
    this.peerId = 0,
    this.peerName = '',
    this.title = '',
    this.state = 'ended',
    this.muteState = 'muted',
    this.cameraSharing = false,
    this.canManage = false,
    this.participantsCount = 0,
    this.participants = const <GroupCallParticipantItem>[],
    this.noiseSuppression = false,
    this.screenSharing = false,
    this.emojiFingerprint = const <String>[],
    this.activeVideoEndpoints = const <GroupCallVideoEndpoint>[],
  });

  const GroupCallStateInfo.inactive() : this();

  factory GroupCallStateInfo.fromJson(Map<String, dynamic> json) {
    final raw = json['participants'] as List<dynamic>? ?? const [];
    final groupPeerId = parseUint64Id(json['peerId']);
    final rawEndpoints =
        json['activeVideoEndpoints'] as List<dynamic>? ?? const [];
    final endpoints = <GroupCallVideoEndpoint>[];
    for (final entry in rawEndpoints) {
      if (entry is Map<String, dynamic>) {
        final parsed = GroupCallVideoEndpoint.fromJson(entry);
        if (parsed.endpoint.isNotEmpty) {
          endpoints.add(parsed);
        }
      } else if (entry is String && entry.isNotEmpty) {
        endpoints.add(GroupCallVideoEndpoint(
          peerId: groupPeerId,
          endpoint: entry,
        ));
      }
    }
    return GroupCallStateInfo(
      active: json['active'] as bool? ?? false,
      peerId: groupPeerId,
      peerName: json['peerName'] as String? ?? '',
      title: json['title'] as String? ?? '',
      state: json['state'] as String? ?? 'ended',
      muteState: json['muteState'] as String? ?? 'muted',
      cameraSharing: json['cameraSharing'] as bool? ?? false,
      canManage: json['canManage'] as bool? ?? false,
      participantsCount: (json['participantsCount'] as num?)?.toInt() ?? 0,
      participants: raw
          .whereType<Map<String, dynamic>>()
          .map(GroupCallParticipantItem.fromJson)
          .toList(growable: false),
      noiseSuppression: json['noiseSuppression'] as bool? ?? false,
      screenSharing: json['screenSharing'] as bool? ?? false,
      emojiFingerprint: _parseStringList(json['emojiFingerprint']),
      activeVideoEndpoints: List<GroupCallVideoEndpoint>.unmodifiable(endpoints),
    );
  }

  final bool active;
  final int peerId;
  final String peerName;
  final String title;
  final String state;
  final String muteState;
  final bool cameraSharing;
  final bool canManage;
  final int participantsCount;
  final List<GroupCallParticipantItem> participants;
  final bool noiseSuppression;
  final bool screenSharing;
  final List<String> emojiFingerprint;
  final List<GroupCallVideoEndpoint> activeVideoEndpoints;
}

class MediaDeviceItem {
  const MediaDeviceItem({required this.id, required this.name});

  factory MediaDeviceItem.fromJson(Map<String, dynamic> json) {
    return MediaDeviceItem(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
    );
  }

  final String id;
  final String name;
}

class MediaDevicesState {
  const MediaDevicesState({
    this.playback = const <MediaDeviceItem>[],
    this.capture = const <MediaDeviceItem>[],
    this.camera = const <MediaDeviceItem>[],
    this.playbackId = '',
    this.captureId = '',
    this.cameraId = '',
    this.callPlaybackId = '',
    this.callCaptureId = '',
  });

  const MediaDevicesState.empty() : this();

  factory MediaDevicesState.fromJson(Map<String, dynamic> json) {
    List<MediaDeviceItem> parse(String key) {
      final raw = json[key] as List<dynamic>? ?? const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(MediaDeviceItem.fromJson)
          .toList(growable: false);
    }

    return MediaDevicesState(
      playback: parse('playback'),
      capture: parse('capture'),
      camera: parse('camera'),
      playbackId: json['playbackId'] as String? ?? '',
      captureId: json['captureId'] as String? ?? '',
      cameraId: json['cameraId'] as String? ?? '',
      callPlaybackId: json['callPlaybackId'] as String? ?? '',
      callCaptureId: json['callCaptureId'] as String? ?? '',
    );
  }

  final List<MediaDeviceItem> playback;
  final List<MediaDeviceItem> capture;
  final List<MediaDeviceItem> camera;
  final String playbackId;
  final String captureId;
  final String cameraId;
  final String callPlaybackId;
  final String callCaptureId;
}

class InlineMessageButton {
  const InlineMessageButton({
    required this.text,
    required this.type,
    this.url = '',
    this.callbackData = '',
    this.copyText = '',
    this.switchInline = '',
  });

  factory InlineMessageButton.fromJson(Map<String, dynamic> json) {
    return InlineMessageButton(
      text: json['text'] as String? ?? '',
      type: json['type'] as String? ?? 'other',
      url: json['url'] as String? ?? '',
      callbackData: json['callbackData'] as String? ?? '',
      copyText: json['copyText'] as String? ?? '',
      switchInline: json['switchInline'] as String? ?? '',
    );
  }

  final String text;
  final String type;
  final String url;
  final String callbackData;
  final String copyText;
  final String switchInline;

  bool get isWebApp => type == 'webview' || type == 'simple_webview';
}

class PremiumOptionItem {
  const PremiumOptionItem({
    required this.months,
    required this.duration,
    required this.discount,
    required this.costPerMonth,
    required this.costNoDiscount,
    required this.currency,
    required this.total,
    required this.botUrl,
  });

  factory PremiumOptionItem.fromJson(Map<String, dynamic> json) {
    return PremiumOptionItem(
      months: (json['months'] as num?)?.toInt() ?? 0,
      duration: json['duration'] as String? ?? '',
      discount: json['discount'] as String? ?? '',
      costPerMonth: json['costPerMonth'] as String? ?? '',
      costNoDiscount: json['costNoDiscount'] as String? ?? '',
      currency: json['currency'] as String? ?? '',
      total: json['total'] as String? ?? '',
      botUrl: json['botUrl'] as String? ?? '',
    );
  }

  final int months;
  final String duration;
  final String discount;
  final String costPerMonth;
  final String costNoDiscount;
  final String currency;
  final String total;
  final String botUrl;
}

class StarsTransactionItem {
  const StarsTransactionItem({
    required this.id,
    required this.title,
    required this.description,
    required this.date,
    required this.amount,
    required this.incoming,
    required this.refunded,
    required this.pending,
    required this.failed,
  });

  factory StarsTransactionItem.fromJson(Map<String, dynamic> json) {
    return StarsTransactionItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      date: (json['date'] as num?)?.toInt() ?? 0,
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      incoming: json['in'] as bool? ?? false,
      refunded: json['refunded'] as bool? ?? false,
      pending: json['pending'] as bool? ?? false,
      failed: json['failed'] as bool? ?? false,
    );
  }

  final String id;
  final String title;
  final String description;
  final int date;
  final int amount;
  final bool incoming;
  final bool refunded;
  final bool pending;
  final bool failed;
}

class PremiumStarsState {
  const PremiumStarsState({
    this.isPremium = false,
    this.statusText = '',
    this.monthlyAmount = 0,
    this.monthlyCurrency = '',
    this.starsBalance = 0,
    this.starsBalanceNano = 0,
    this.usdRate = 0.0,
    this.options = const <PremiumOptionItem>[],
    this.transactions = const <StarsTransactionItem>[],
    this.loaded = false,
  });

  const PremiumStarsState.empty() : this();

  factory PremiumStarsState.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['options'] as List<dynamic>? ?? const [];
    final rawTx = json['transactions'] as List<dynamic>? ?? const [];
    return PremiumStarsState(
      isPremium: json['isPremium'] as bool? ?? false,
      statusText: json['statusText'] as String? ?? '',
      monthlyAmount: (json['monthlyAmount'] as num?)?.toInt() ?? 0,
      monthlyCurrency: json['monthlyCurrency'] as String? ?? '',
      starsBalance: (json['starsBalance'] as num?)?.toInt() ?? 0,
      starsBalanceNano: (json['starsBalanceNano'] as num?)?.toInt() ?? 0,
      usdRate: (json['usdRate'] as num?)?.toDouble() ?? 0.0,
      options: rawOpts
          .whereType<Map<String, dynamic>>()
          .map(PremiumOptionItem.fromJson)
          .toList(growable: false),
      transactions: rawTx
          .whereType<Map<String, dynamic>>()
          .map(StarsTransactionItem.fromJson)
          .toList(growable: false),
      loaded: true,
    );
  }

  final bool isPremium;
  final String statusText;
  final int monthlyAmount;
  final String monthlyCurrency;
  final int starsBalance;
  final int starsBalanceNano;
  final double usdRate;
  final List<PremiumOptionItem> options;
  final List<StarsTransactionItem> transactions;
  final bool loaded;
}

class StarGiftItem {
  const StarGiftItem({
    required this.id,
    required this.docId,
    required this.stars,
    required this.message,
    required this.date,
    required this.anonymous,
    required this.pinned,
    required this.upgradable,
    required this.limitedCount,
    required this.limitedLeft,
    required this.title,
    required this.number,
    required this.slug,
    required this.fromName,
    this.isUnique = false,
    this.backdropCenter = 0,
    this.backdropEdge = 0,
    this.backdropPattern = 0,
    this.backdropText = 0,
    this.hidden = false,
    this.refunded = false,
    this.converted = false,
    this.saved = true,
    this.savedId = '',
    this.canConvert = false,
    this.canSave = false,
    this.canUpgrade = false,
    this.uniqueId = 0,
    this.num = 0,
    this.availabilityIssued = 0,
    this.availabilityTotal = 0,
    this.modelName = '',
    this.modelRarity = 0,
    this.patternName = '',
    this.patternRarity = 0,
    this.backdropName = '',
    this.backdropCenterColor = 0,
    this.backdropEdgeColor = 0,
    this.resaleStars = 0,
    this.resaleNanoTon = 0,
    this.transferStars = 0,
    this.canCraftAt = 0,
    this.collectionIds = const <int>[],
    this.ownerName = '',
    this.ownerPeerId = 0,
    this.resaleTonOnly = false,
    this.canResellAt = 0,
    this.canTransferAt = 0,
    this.craftChancePermille = 0,
    this.crafted = false,
    this.burned = false,
    this.worn = false,
    this.convertStars = 0,
    this.upgradeStars = 0,
  });

  factory StarGiftItem.fromJson(Map<String, dynamic> json) {
    final giftNum = _parseInt(
      json['num'],
      _parseInt(json['number']),
    );
    final giftNumber = _parseInt(
      json['number'],
      _parseInt(json['num']),
    );
    final centerColor = _parseInt(
      json['backdropCenterColor'],
      _parseInt(json['backdropCenter']),
    );
    final edgeColor = _parseInt(
      json['backdropEdgeColor'],
      _parseInt(json['backdropEdge']),
    );
    final rawCols = json['collectionIds'] as List<dynamic>? ?? const [];
    return StarGiftItem(
      id: parseUint64Id(json['id']),
      docId: parseUint64Id(json['docId']),
      stars: _parseInt(json['stars']),
      message: json['message'] as String? ?? '',
      date: _parseInt(json['date']),
      anonymous: json['anonymous'] as bool? ?? false,
      pinned: json['pinned'] as bool? ?? false,
      upgradable: json['upgradable'] as bool? ?? false,
      limitedCount: _parseInt(json['limitedCount']),
      limitedLeft: _parseInt(json['limitedLeft']),
      title: json['title'] as String? ?? 'Star Gift',
      number: giftNumber,
      slug: json['slug'] as String? ?? '',
      fromName: json['fromName'] as String? ?? 'Anonymous',
      isUnique: json['isUnique'] as bool? ?? false,
      backdropCenter: _parseInt(json['backdropCenter'], centerColor),
      backdropEdge: _parseInt(json['backdropEdge'], edgeColor),
      backdropPattern: _parseInt(json['backdropPattern']),
      backdropText: _parseInt(json['backdropText']),
      hidden: json['hidden'] as bool? ?? false,
      refunded: json['refunded'] as bool? ?? false,
      converted: json['converted'] as bool? ?? false,
      saved: json['saved'] as bool? ?? true,
      savedId: json['savedId']?.toString() ?? '',
      canConvert: json['canConvert'] as bool? ?? false,
      canSave: json['canSave'] as bool? ?? false,
      canUpgrade: json['canUpgrade'] as bool? ?? false,
      uniqueId: parseUint64Id(json['uniqueId']),
      num: giftNum,
      availabilityIssued: _parseInt(json['availabilityIssued']),
      availabilityTotal: _parseInt(
        json['availabilityTotal'],
        _parseInt(json['limitedCount']),
      ),
      modelName: json['modelName'] as String? ?? '',
      modelRarity: _parseInt(json['modelRarity']),
      patternName: json['patternName'] as String? ?? '',
      patternRarity: _parseInt(json['patternRarity']),
      backdropName: json['backdropName'] as String? ?? '',
      backdropCenterColor: centerColor,
      backdropEdgeColor: edgeColor,
      resaleStars: _parseInt(json['resaleStars']),
      resaleNanoTon: parseUint64Id(json['resaleNanoTon']),
      transferStars: _parseInt(json['transferStars']),
      canCraftAt: _parseInt(json['canCraftAt']),
      collectionIds: rawCols
          .map((e) => _parseInt(e))
          .where((id) => id != 0)
          .toList(growable: false),
      ownerName: json['ownerName'] as String? ?? '',
      ownerPeerId: parseUint64Id(json['ownerPeerId']),
      resaleTonOnly: json['resaleTonOnly'] as bool? ?? false,
      canResellAt: _parseInt(json['canResellAt']),
      canTransferAt: _parseInt(json['canTransferAt']),
      craftChancePermille: _parseInt(json['craftChancePermille']),
      crafted: json['crafted'] as bool? ?? false,
      burned: json['burned'] as bool? ?? false,
      worn: json['worn'] as bool? ?? false,
      convertStars: _parseInt(json['convertStars']),
      upgradeStars: _parseInt(json['upgradeStars']),
    );
  }

  final int id;
  final int docId;
  final int stars;
  final String message;
  final int date;
  final bool anonymous;
  final bool pinned;
  final bool upgradable;
  final int limitedCount;
  final int limitedLeft;
  final String title;
  final int number;
  final String slug;
  final String fromName;
  final bool isUnique;
  final int backdropCenter;
  final int backdropEdge;
  final int backdropPattern;
  final int backdropText;
  final bool hidden;
  final bool refunded;
  final bool converted;
  final bool saved;
  final String savedId;
  final bool canConvert;
  final bool canSave;
  final bool canUpgrade;
  final int uniqueId;
  final int num;
  final int availabilityIssued;
  final int availabilityTotal;
  final String modelName;
  final int modelRarity;
  final String patternName;
  final int patternRarity;
  final String backdropName;
  final int backdropCenterColor;
  final int backdropEdgeColor;
  final int resaleStars;
  final int resaleNanoTon;
  final int transferStars;
  final int canCraftAt;
  final List<int> collectionIds;
  final String ownerName;
  final int ownerPeerId;
  final bool resaleTonOnly;
  final int canResellAt;
  final int canTransferAt;
  final int craftChancePermille;
  final bool crafted;
  final bool burned;
  final bool worn;
  final int convertStars;
  final int upgradeStars;
}

class BoostSlotItem {
  const BoostSlotItem({
    required this.slot,
    required this.peerId,
    required this.peerName,
    required this.isHere,
    required this.isFree,
    required this.expires,
    required this.cooldownUntil,
  });

  factory BoostSlotItem.fromJson(Map<String, dynamic> json) {
    return BoostSlotItem(
      slot: (json['slot'] as num?)?.toInt() ?? 0,
      peerId: parseUint64Id(json['peerId']),
      peerName: json['peerName'] as String? ?? '',
      isHere: json['isHere'] as bool? ?? false,
      isFree: json['isFree'] as bool? ?? false,
      expires: (json['expires'] as num?)?.toInt() ?? 0,
      cooldownUntil: (json['cooldownUntil'] as num?)?.toInt() ?? 0,
    );
  }

  final int slot;
  final int peerId;
  final String peerName;
  final bool isHere;
  final bool isFree;
  final int expires;
  final int cooldownUntil;
}

class BoostsState {
  const BoostsState({
    required this.peerId,
    this.peerTitle = '',
    this.level = 0,
    this.boosts = 0,
    this.currentLevelBoosts = 0,
    this.nextLevelBoosts = 0,
    this.myBoostsHere = 0,
    this.boostUrl = '',
    this.slots = const <BoostSlotItem>[],
    this.error = '',
  });

  factory BoostsState.fromJson(Map<String, dynamic> json) {
    final rawSlots = json['slots'] as List<dynamic>? ?? const [];
    return BoostsState(
      peerId: parseUint64Id(json['peerId']),
      peerTitle: json['peerTitle'] as String? ?? '',
      level: (json['level'] as num?)?.toInt() ?? 0,
      boosts: (json['boosts'] as num?)?.toInt() ?? 0,
      currentLevelBoosts: (json['currentLevelBoosts'] as num?)?.toInt() ?? 0,
      nextLevelBoosts: (json['nextLevelBoosts'] as num?)?.toInt() ?? 0,
      myBoostsHere: (json['myBoostsHere'] as num?)?.toInt() ?? 0,
      boostUrl: json['boostUrl'] as String? ?? '',
      slots: rawSlots
          .whereType<Map<String, dynamic>>()
          .map(BoostSlotItem.fromJson)
          .toList(growable: false),
      error: json['error'] as String? ?? '',
    );
  }

  final int peerId;
  final String peerTitle;
  final int level;
  final int boosts;
  final int currentLevelBoosts;
  final int nextLevelBoosts;
  final int myBoostsHere;
  final String boostUrl;
  final List<BoostSlotItem> slots;
  final String error;
}

class GlobalSearchMessageItem {
  const GlobalSearchMessageItem({
    required this.peerId,
    required this.peerTitle,
    required this.senderName,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    required this.msgId,
    required this.date,
    required this.text,
    required this.mediaType,
  });

  factory GlobalSearchMessageItem.fromJson(Map<String, dynamic> json) {
    return GlobalSearchMessageItem(
      peerId: parseUint64Id(json['peerId']),
      peerTitle: json['peerTitle'] as String? ?? '',
      senderName: json['senderName'] as String? ?? '',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      msgId: parseUint64Id(json['msgId']),
      date: (json['date'] as num?)?.toInt() ?? 0,
      text: json['text'] as String? ?? '',
      mediaType: json['mediaType'] as String? ?? '',
    );
  }

  final int peerId;
  final String peerTitle;
  final String senderName;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final int msgId;
  final int date;
  final String text;
  final String mediaType;
}

class ChatExportProgress {
  const ChatExportProgress({
    this.peerId = 0,
    this.state = 'idle',
    this.fetched = 0,
    this.total = 0,
    this.path = '',
    this.error = '',
  });

  const ChatExportProgress.idle() : this();

  factory ChatExportProgress.fromJson(Map<String, dynamic> json) {
    return ChatExportProgress(
      peerId: parseUint64Id(json['peerId']),
      state: json['state'] as String? ?? 'idle',
      fetched: (json['fetched'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      path: json['path'] as String? ?? '',
      error: json['error'] as String? ?? '',
    );
  }

  final int peerId;
  final String state;
  final int fetched;
  final int total;
  final String path;
  final String error;

  bool get isRunning => state == 'running';
  bool get isDone => state == 'done';
  bool get isError => state == 'error';
  double get progress =>
      total > 0 ? (fetched / total).clamp(0.0, 1.0) : 0.0;
}

class MessageGiftData {
  const MessageGiftData({
    this.giftType = '',
    this.isUnique = false,
    this.count = 0,
    this.stars = 0,
    this.starsConverted = 0,
    this.starsToUpgrade = 0,
    this.giftId = 0,
    this.title = '',
    this.slug = '',
    this.number = 0,
    this.limitedCount = 0,
    this.limitedLeft = 0,
    this.anonymous = false,
    this.converted = false,
    this.upgraded = false,
    this.saved = false,
    this.refunded = false,
    this.upgradable = false,
    this.message = '',
    this.summaryText = '',
    this.fromName = '',
    this.fromPeerId = 0,
    this.stickerDocId = 0,
    this.backdropCenter = 0,
    this.backdropEdge = 0,
    this.backdropPattern = 0,
    this.backdropText = 0,
    this.modelName = '',
    this.patternName = '',
    this.backdropName = '',
    this.ownerName = '',
    this.savedId = '',
    this.canConvert = false,
    this.canSave = false,
    this.canUpgrade = false,
  });

  factory MessageGiftData.fromJson(Map<String, dynamic> json) {
    return MessageGiftData(
      giftType: json['giftType'] as String? ?? '',
      isUnique: json['isUnique'] as bool? ?? false,
      count: (json['count'] as num?)?.toInt() ?? 0,
      stars: (json['stars'] as num?)?.toInt() ?? 0,
      starsConverted: (json['starsConverted'] as num?)?.toInt() ?? 0,
      starsToUpgrade: (json['starsToUpgrade'] as num?)?.toInt() ?? 0,
      giftId: parseUint64Id(json['giftId']),
      title: json['title'] as String? ?? '',
      slug: json['slug'] as String? ?? '',
      number: (json['number'] as num?)?.toInt() ?? 0,
      limitedCount: (json['limitedCount'] as num?)?.toInt() ?? 0,
      limitedLeft: (json['limitedLeft'] as num?)?.toInt() ?? 0,
      anonymous: json['anonymous'] as bool? ?? false,
      converted: json['converted'] as bool? ?? false,
      upgraded: json['upgraded'] as bool? ?? false,
      saved: json['saved'] as bool? ?? false,
      refunded: json['refunded'] as bool? ?? false,
      upgradable: json['upgradable'] as bool? ?? false,
      message: json['message'] as String? ?? '',
      summaryText: json['summaryText'] as String? ?? '',
      fromName: json['fromName'] as String? ?? '',
      fromPeerId: parseUint64Id(json['fromPeerId']),
      stickerDocId: parseUint64Id(json['stickerDocId']),
      backdropCenter: (json['backdropCenter'] as num?)?.toInt() ?? 0,
      backdropEdge: (json['backdropEdge'] as num?)?.toInt() ?? 0,
      backdropPattern: (json['backdropPattern'] as num?)?.toInt() ?? 0,
      backdropText: (json['backdropText'] as num?)?.toInt() ?? 0,
      modelName: json['modelName'] as String? ?? '',
      patternName: json['patternName'] as String? ?? '',
      backdropName: json['backdropName'] as String? ?? '',
      ownerName: json['ownerName'] as String? ?? '',
      savedId: json['savedId']?.toString() ?? '',
      canConvert: json['canConvert'] as bool? ?? false,
      canSave: json['canSave'] as bool? ?? false,
      canUpgrade: json['canUpgrade'] as bool? ?? false,
    );
  }

  final String giftType;
  final bool isUnique;
  final int count;
  final int stars;
  final int starsConverted;
  final int starsToUpgrade;
  final int giftId;
  final String title;
  final String slug;
  final int number;
  final int limitedCount;
  final int limitedLeft;
  final bool anonymous;
  final bool converted;
  final bool upgraded;
  final bool saved;
  final bool refunded;
  final bool upgradable;
  final String message;
  final String summaryText;
  final String fromName;
  final int fromPeerId;
  final int stickerDocId;
  final int backdropCenter;
  final int backdropEdge;
  final int backdropPattern;
  final int backdropText;
  final String modelName;
  final String patternName;
  final String backdropName;
  final String ownerName;
  final String savedId;
  final bool canConvert;
  final bool canSave;
  final bool canUpgrade;
}

class CommonGroupItem {
  const CommonGroupItem({
    required this.peerId,
    required this.title,
    required this.membersCount,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
  });

  factory CommonGroupItem.fromJson(Map<String, dynamic> json) {
    return CommonGroupItem(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      membersCount: (json['membersCount'] as num?)?.toInt() ?? 0,
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
    );
  }

  final int peerId;
  final String title;
  final int membersCount;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
}

class EncodedQrData {
  const EncodedQrData({
    required this.text,
    required this.size,
    required this.bits,
  });

  factory EncodedQrData.fromJson(Map<String, dynamic> json) {
    return EncodedQrData(
      text: json['text'] as String? ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      bits: json['bits'] as String? ?? '',
    );
  }

  final String text;
  final int size;
  final String bits;
}

class ReactionOptionItem {
  const ReactionOptionItem({
    this.emoji = '',
    this.customId = 0,
    this.title = '',
    this.isPremium = false,
  });

  factory ReactionOptionItem.fromJson(Map<String, dynamic> json) {
    return ReactionOptionItem(
      emoji: json['emoji'] as String? ?? '',
      customId: parseUint64Id(json['customId']),
      title: json['title'] as String? ?? '',
      isPremium: json['isPremium'] as bool? ?? false,
    );
  }

  final String emoji;
  final int customId;
  final String title;
  final bool isPremium;
}

class AvailableReactionsState {
  const AvailableReactionsState({
    this.peerId = 0,
    this.defaultReaction = '',
    this.recent = const <ReactionOptionItem>[],
    this.top = const <ReactionOptionItem>[],
    this.all = const <ReactionOptionItem>[],
  });

  const AvailableReactionsState.empty() : this();

  factory AvailableReactionsState.fromJson(Map<String, dynamic> json) {
    List<ReactionOptionItem> parseList(String key) {
      final raw = json[key] as List<dynamic>? ?? const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(ReactionOptionItem.fromJson)
          .toList(growable: false);
    }

    return AvailableReactionsState(
      peerId: parseUint64Id(json['peerId']),
      defaultReaction: json['defaultReaction'] as String? ?? '',
      recent: parseList('recent'),
      top: parseList('top'),
      all: parseList('all'),
    );
  }

  final int peerId;
  final String defaultReaction;
  final List<ReactionOptionItem> recent;
  final List<ReactionOptionItem> top;
  final List<ReactionOptionItem> all;
}

class StarGiftCatalogItem {
  const StarGiftCatalogItem({
    required this.id,
    required this.docId,
    required this.stars,
    this.convertStars = 0,
    this.upgradeStars = 0,
    this.limited = false,
    this.soldOut = false,
    this.birthday = false,
    this.requirePremium = false,
    this.availabilityRemains = 0,
    this.availabilityTotal = 0,
    this.title = '',
    this.resellCount = 0,
    this.resellMinStars = 0,
    this.auctionSlug = '',
    this.auctionStartDate = 0,
    this.isAuction = false,
    this.resellTonOnly = false,
    this.auctionGiftsPerRound = 0,
    this.lockedUntilDate = 0,
  });

  factory StarGiftCatalogItem.fromJson(Map<String, dynamic> json) {
    final auctionSlug = json['auctionSlug'] as String? ?? '';
    return StarGiftCatalogItem(
      id: parseUint64Id(json['id']),
      docId: parseUint64Id(json['docId']),
      stars: (json['stars'] as num?)?.toInt() ?? 0,
      convertStars: (json['convertStars'] as num?)?.toInt() ?? 0,
      upgradeStars: (json['upgradeStars'] as num?)?.toInt() ?? 0,
      limited: json['limited'] as bool? ?? false,
      soldOut: json['soldOut'] as bool? ?? false,
      birthday: json['birthday'] as bool? ?? false,
      requirePremium: json['requirePremium'] as bool? ?? false,
      availabilityRemains: (json['availabilityRemains'] as num?)?.toInt() ?? 0,
      availabilityTotal: (json['availabilityTotal'] as num?)?.toInt() ?? 0,
      title: json['title'] as String? ?? '',
      resellCount: (json['resellCount'] as num?)?.toInt() ?? 0,
      resellMinStars: (json['resellMinStars'] as num?)?.toInt() ??
          (json['starsResellMin'] as num?)?.toInt() ??
          0,
      auctionSlug: auctionSlug,
      auctionStartDate: (json['auctionStartDate'] as num?)?.toInt() ?? 0,
      isAuction: (json['isAuction'] as bool?) ?? auctionSlug.isNotEmpty,
      resellTonOnly: json['resellTonOnly'] as bool? ?? false,
      auctionGiftsPerRound:
          (json['auctionGiftsPerRound'] as num?)?.toInt() ?? 0,
      lockedUntilDate: (json['lockedUntilDate'] as num?)?.toInt() ?? 0,
    );
  }

  final int id;
  final int docId;
  final int stars;
  final int convertStars;
  final int upgradeStars;
  final bool limited;
  final bool soldOut;
  final bool birthday;
  final bool requirePremium;
  final int availabilityRemains;
  final int availabilityTotal;
  final String title;
  final int resellCount;
  final int resellMinStars;
  final String auctionSlug;
  final int auctionStartDate;
  final bool isAuction;
  final bool resellTonOnly;
  final int auctionGiftsPerRound;
  final int lockedUntilDate;
}

class WalletTransferItem {
  const WalletTransferItem({
    this.id = '',
    this.hash = '',
    this.kind = '',
    this.status = '',
    this.incoming = false,
    this.amountNano = 0,
    this.feeNano = 0,
    this.counterparty = '',
    this.counterpartyName = '',
    this.comment = '',
    this.date = 0,
    this.pending = false,
    this.failed = false,
    this.stakingKind = '',
    this.nftAddress = '',
    this.nftName = '',
  });

  factory WalletTransferItem.fromJson(Map<String, dynamic> json) {
    final status = json['status'] as String? ?? '';
    final statusLower = status.toLowerCase();
    return WalletTransferItem(
      id: json['id']?.toString() ?? '',
      hash: json['hash'] as String? ?? '',
      kind: json['kind'] as String? ?? '',
      status: status,
      incoming: json['incoming'] as bool? ?? false,
      amountNano: parseUint64Id(json['amountNano']),
      feeNano: parseUint64Id(json['feeNano']),
      counterparty: json['counterparty'] as String? ?? '',
      counterpartyName: json['counterpartyName'] as String? ?? '',
      comment: json['comment'] as String? ?? '',
      date: (json['date'] as num?)?.toInt() ?? 0,
      pending: (json['pending'] as bool?) ?? (statusLower == 'pending'),
      failed: (json['failed'] as bool?) ?? (statusLower == 'failed'),
      stakingKind: json['stakingKind'] as String? ?? '',
      nftAddress: json['nftAddress'] as String? ?? '',
      nftName: json['nftName'] as String? ?? '',
    );
  }

  final String id;
  final String hash;
  final String kind;
  final String status;
  final bool incoming;
  final int amountNano;
  final int feeNano;
  final String counterparty;
  final String counterpartyName;
  final String comment;
  final int date;
  final bool pending;
  final bool failed;
  final String stakingKind;
  final String nftAddress;
  final String nftName;
}

class WalletCollectibleItem {
  const WalletCollectibleItem({
    this.address = '',
    this.title = '',
    this.collectionTitle = '',
    this.description = '',
    this.imageUrl = '',
    this.slug = '',
    this.kind = '',
    this.docId = 0,
    this.giftId = 0,
    this.onSale = false,
    this.onCard = false,
    this.isGift = false,
  });

  factory WalletCollectibleItem.fromJson(Map<String, dynamic> json) {
    return WalletCollectibleItem(
      address: json['address'] as String? ?? '',
      title: (json['title'] as String?) ?? (json['name'] as String?) ?? '',
      collectionTitle: (json['collectionTitle'] as String?) ??
          (json['collectionName'] as String?) ??
          '',
      description: json['description'] as String? ?? '',
      imageUrl: json['imageUrl'] as String? ?? '',
      slug: json['slug'] as String? ?? '',
      kind: json['kind'] as String? ?? '',
      docId: parseUint64Id(json['docId']),
      giftId: parseUint64Id(json['giftId']),
      onSale: json['onSale'] as bool? ?? false,
      onCard: json['onCard'] as bool? ?? false,
      isGift: json['isGift'] as bool? ?? false,
    );
  }

  final String address;
  final String title;
  final String collectionTitle;
  final String description;
  final String imageUrl;
  final String slug;
  final String kind;
  final int docId;
  final int giftId;
  final bool onSale;
  final bool onCard;
  final bool isGift;

  String get name => title;
  String get collectionName => collectionTitle;
}

class TonConnectSessionItem {
  const TonConnectSessionItem({
    this.id = '',
    this.appName = '',
    this.appUrl = '',
    this.iconUrl = '',
    this.connectedAt = 0,
    this.status = '',
  });

  factory TonConnectSessionItem.fromJson(Map<String, dynamic> json) {
    return TonConnectSessionItem(
      id: json['id']?.toString() ?? '',
      appName:
          (json['appName'] as String?) ?? (json['name'] as String?) ?? '',
      appUrl: (json['appUrl'] as String?) ?? (json['url'] as String?) ?? '',
      iconUrl: json['iconUrl'] as String? ?? '',
      connectedAt: (json['connectedAt'] as num?)?.toInt() ??
          (json['date'] as num?)?.toInt() ??
          0,
      status: json['status'] as String? ?? '',
    );
  }

  final String id;
  final String appName;
  final String appUrl;
  final String iconUrl;
  final int connectedAt;
  final String status;

  String get name => appName;
  String get url => appUrl;
  int get date => connectedAt;
}

class WalletOwnCardState {
  const WalletOwnCardState({
    this.address = '',
    this.balanceNano = 0,
    this.backgroundAddress = '',
    this.stickersComplete = true,
    this.stickers = const <Map<String, dynamic>>[],
    this.stickerAddresses = const <String>[],
  });

  const WalletOwnCardState.empty() : this();

  factory WalletOwnCardState.fromJson(Map<String, dynamic> json) {
    final rawStickers = json['stickers'] as List<dynamic>? ?? const [];
    final stickers = rawStickers
        .whereType<Map<String, dynamic>>()
        .toList(growable: false);
    final rawAddrs = json['stickerAddresses'] as List<dynamic>?;
    final stickerAddresses = rawAddrs != null
        ? rawAddrs.map((e) => e.toString()).toList(growable: false)
        : stickers
            .map((s) => s['address']?.toString() ?? '')
            .where((a) => a.isNotEmpty)
            .toList(growable: false);
    return WalletOwnCardState(
      address: json['address'] as String? ?? '',
      balanceNano: parseUint64Id(json['balanceNano'] ?? json['balance']),
      backgroundAddress: json['backgroundAddress'] as String? ?? '',
      stickersComplete: json['stickersComplete'] as bool? ?? true,
      stickers: stickers,
      stickerAddresses: stickerAddresses,
    );
  }

  final String address;
  final int balanceNano;
  final String backgroundAddress;
  final bool stickersComplete;
  final List<Map<String, dynamic>> stickers;
  final List<String> stickerAddresses;
}

class WalletStakingInfo {
  const WalletStakingInfo({
    this.stakedNano = 0,
    this.availableNano = 0,
    this.pendingNano = 0,
    this.yearlyNano = 0,
    this.apr = 0.0,
    this.roundClosesAt = 0,
    this.halted = false,
    this.depositsClosed = false,
    this.error = '',
  });

  const WalletStakingInfo.empty() : this();

  factory WalletStakingInfo.fromJson(Map<String, dynamic> json) {
    return WalletStakingInfo(
      stakedNano: parseUint64Id(json['stakedNano']),
      availableNano: parseUint64Id(json['availableNano']),
      pendingNano: parseUint64Id(json['pendingNano']),
      yearlyNano: parseUint64Id(json['yearlyNano']),
      apr: (json['apr'] as num?)?.toDouble() ?? 0.0,
      roundClosesAt: (json['roundClosesAt'] as num?)?.toInt() ?? 0,
      halted: json['halted'] as bool? ?? false,
      depositsClosed: json['depositsClosed'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final int stakedNano;
  final int availableNano;
  final int pendingNano;
  final int yearlyNano;
  final double apr;
  final int roundClosesAt;
  final bool halted;
  final bool depositsClosed;
  final String error;
}

class TonConnectPendingRequest {
  const TonConnectPendingRequest({
    this.id = '',
    this.sessionId = '',
    this.kind = '',
    this.method = '',
    this.appName = '',
    this.appUrl = '',
    this.iconUrl = '',
    this.domain = '',
    this.recipient = '',
    this.amountNano = 0,
    this.feeNano = 0,
    this.comment = '',
    this.summary = '',
    this.validUntil = 0,
    this.messagesCount = 0,
    this.raw = const <String, dynamic>{},
  });

  factory TonConnectPendingRequest.fromJson(Map<String, dynamic> json) {
    return TonConnectPendingRequest(
      id: json['id']?.toString() ?? '',
      sessionId: json['sessionId']?.toString() ?? '',
      kind: json['kind'] as String? ?? '',
      method: json['method'] as String? ?? '',
      appName:
          (json['appName'] as String?) ?? (json['name'] as String?) ?? '',
      appUrl: (json['appUrl'] as String?) ?? (json['url'] as String?) ?? '',
      iconUrl:
          (json['iconUrl'] as String?) ?? (json['icon'] as String?) ?? '',
      domain: json['domain'] as String? ?? '',
      recipient: json['recipient'] as String? ?? '',
      amountNano: parseUint64Id(json['amountNano']),
      feeNano: parseUint64Id(json['feeNano']),
      comment: json['comment'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      validUntil: (json['validUntil'] as num?)?.toInt() ?? 0,
      messagesCount: (json['messagesCount'] as num?)?.toInt() ?? 0,
      raw: json,
    );
  }

  final String id;
  final String sessionId;
  final String kind;
  final String method;
  final String appName;
  final String appUrl;
  final String iconUrl;
  final String domain;
  final String recipient;
  final int amountNano;
  final int feeNano;
  final String comment;
  final String summary;
  final int validUntil;
  final int messagesCount;
  final Map<String, dynamic> raw;
}

typedef WalletStateInfo = WalletState;

class WalletState {
  const WalletState({
    this.available = false,
    this.ready = false,
    this.locked = false,
    this.status = '',
    this.custodyMode = '',
    this.signingReady = false,
    this.vaultUnlocked = false,
    this.backupEnabled = false,
    this.canExportPhrase = false,
    this.canEnableBackup = false,
    this.address = '',
    this.addressFriendly = '',
    this.balanceNano = 0,
    this.fiatCurrency = '',
    this.tonUsdRate = 0.0,
    this.transfers = const <WalletTransferItem>[],
    this.historyHasNext = false,
    this.collectibles = const <WalletCollectibleItem>[],
    this.collectiblesHasNext = false,
    this.tonConnectSessions = const <TonConnectSessionItem>[],
    this.pendingTonConnect,
    this.pendingTonConnectList = const <TonConnectPendingRequest>[],
    this.ownCard,
    this.error = '',
  });

  const WalletState.empty() : this();

  factory WalletState.fromJson(Map<String, dynamic> json) {
    final rawTransfers = json['transfers'] as List<dynamic>? ??
        json['history'] as List<dynamic>? ??
        const [];
    final rawCollectibles =
        json['collectibles'] as List<dynamic>? ?? const [];
    final rawSessions =
        json['tonConnectSessions'] as List<dynamic>? ?? const [];
    final status =
        (json['status'] as String?) ?? (json['presence'] as String?) ?? '';
    final statusLower = status.toLowerCase();
    final available = json['available'] as bool? ?? false;
    final signingReady = json['signingReady'] as bool? ?? false;
    final rawPending = json['pendingTonConnect'];
    TonConnectPendingRequest? pendingTc;
    List<TonConnectPendingRequest> pendingTcList =
        const <TonConnectPendingRequest>[];
    if (rawPending is Map<String, dynamic>) {
      pendingTc = TonConnectPendingRequest.fromJson(rawPending);
      pendingTcList = <TonConnectPendingRequest>[pendingTc];
    } else if (rawPending is List) {
      pendingTcList = rawPending
          .whereType<Map<String, dynamic>>()
          .map(TonConnectPendingRequest.fromJson)
          .toList(growable: false);
      if (pendingTcList.isNotEmpty) {
        pendingTc = pendingTcList.first;
      }
    }
    final rawOwnCard = json['ownCard'];
    return WalletState(
      available: available,
      ready: (json['ready'] as bool?) ??
          (statusLower == 'ready' ||
              statusLower == 'active' ||
              (available && signingReady)),
      locked: (json['locked'] as bool?) ??
          (statusLower == 'locked' || statusLower == 'vault_locked'),
      status: status,
      custodyMode: json['custodyMode'] as String? ?? '',
      signingReady: signingReady,
      vaultUnlocked: json['vaultUnlocked'] as bool? ?? false,
      backupEnabled: json['backupEnabled'] as bool? ?? false,
      canExportPhrase: json['canExportPhrase'] as bool? ?? false,
      canEnableBackup: json['canEnableBackup'] as bool? ?? false,
      address: json['address'] as String? ?? '',
      addressFriendly: (json['addressFriendly'] as String?) ??
          (json['address'] as String?) ??
          '',
      balanceNano: parseUint64Id(json['balanceNano']),
      fiatCurrency: json['fiatCurrency'] as String? ?? '',
      tonUsdRate: (json['tonUsdRate'] as num?)?.toDouble() ??
          (json['fiatRate'] as num?)?.toDouble() ??
          0.0,
      transfers: rawTransfers
          .whereType<Map<String, dynamic>>()
          .map(WalletTransferItem.fromJson)
          .toList(growable: false),
      historyHasNext: json['historyHasNext'] as bool? ?? false,
      collectibles: rawCollectibles
          .whereType<Map<String, dynamic>>()
          .map(WalletCollectibleItem.fromJson)
          .toList(growable: false),
      collectiblesHasNext: json['collectiblesHasNext'] as bool? ?? false,
      tonConnectSessions: rawSessions
          .whereType<Map<String, dynamic>>()
          .map(TonConnectSessionItem.fromJson)
          .toList(growable: false),
      pendingTonConnect: pendingTc,
      pendingTonConnectList: pendingTcList,
      ownCard: rawOwnCard is Map<String, dynamic>
          ? WalletOwnCardState.fromJson(rawOwnCard)
          : null,
      error: json['error'] as String? ?? '',
    );
  }

  final bool available;
  final bool ready;
  final bool locked;
  final String status;
  final String custodyMode;
  final bool signingReady;
  final bool vaultUnlocked;
  final bool backupEnabled;
  final bool canExportPhrase;
  final bool canEnableBackup;
  final String address;
  final String addressFriendly;
  final int balanceNano;
  final String fiatCurrency;
  final double tonUsdRate;
  final List<WalletTransferItem> transfers;
  final bool historyHasNext;
  final List<WalletCollectibleItem> collectibles;
  final bool collectiblesHasNext;
  final List<TonConnectSessionItem> tonConnectSessions;
  final TonConnectPendingRequest? pendingTonConnect;
  final List<TonConnectPendingRequest> pendingTonConnectList;
  final WalletOwnCardState? ownCard;
  final String error;

  String get presence => status;
  double get fiatRate => tonUsdRate;
  List<WalletTransferItem> get history => transfers;
  double get balanceTon => balanceNano / 1000000000.0;
}

class VideoViewerState {
  const VideoViewerState({
    this.active = false,
    this.peerId = 0,
    this.msgId = 0,
    this.docId = 0,
    this.fileName = '',
    this.caption = '',
    this.localPath = '',
    this.playing = false,
    this.paused = false,
    this.stopped = true,
    this.muted = false,
    this.loop = false,
    this.positionMs = 0,
    this.durationMs = 0,
    this.speed = 1.0,
    this.volume = 1.0,
    this.width = 0,
    this.height = 0,
    this.buffering = false,
    this.error = '',
  });

  const VideoViewerState.inactive() : this();

  factory VideoViewerState.fromJson(Map<String, dynamic> json) {
    return VideoViewerState(
      active: json['active'] as bool? ?? false,
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      docId: parseUint64Id(json['docId']),
      fileName: json['fileName'] as String? ?? '',
      caption: json['caption'] as String? ?? '',
      localPath: json['localPath'] as String? ?? '',
      playing: json['playing'] as bool? ?? false,
      paused: json['paused'] as bool? ?? false,
      stopped: json['stopped'] as bool? ?? true,
      muted: json['muted'] as bool? ?? false,
      loop: json['loop'] as bool? ?? false,
      positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
      volume: (json['volume'] as num?)?.toDouble() ?? 1.0,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      buffering: json['buffering'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final bool active;
  final int peerId;
  final int msgId;
  final int docId;
  final String fileName;
  final String caption;
  final String localPath;
  final bool playing;
  final bool paused;
  final bool stopped;
  final bool muted;
  final bool loop;
  final int positionMs;
  final int durationMs;
  final double speed;
  final double volume;
  final int width;
  final int height;
  final bool buffering;
  final String error;
}

class AudioPlayerState {
  const AudioPlayerState({
    this.type = '',
    this.active = false,
    this.peerId = 0,
    this.msgId = 0,
    this.docId = 0,
    this.title = '',
    this.performer = '',
    this.isVoice = false,
    this.playing = false,
    this.paused = false,
    this.stopped = true,
    this.positionMs = 0,
    this.durationMs = 0,
    this.speed = 1.0,
    this.canNext = false,
    this.canPrev = false,
  });

  const AudioPlayerState.stopped() : this();

  factory AudioPlayerState.fromJson(Map<String, dynamic> json) {
    final stopped = json['stopped'] as bool? ?? true;
    final playing = json['playing'] as bool? ?? false;
    final paused = json['paused'] as bool? ?? false;
    final isVoice = json['isVoice'] as bool? ?? false;
    return AudioPlayerState(
      type: json['type'] as String? ?? (isVoice ? 'voice' : ''),
      active: json['active'] as bool? ?? (!stopped || playing || paused),
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      docId: parseUint64Id(json['docId']),
      title: json['title'] as String? ?? '',
      performer: json['performer'] as String? ?? '',
      isVoice: isVoice,
      playing: playing,
      paused: paused,
      stopped: stopped,
      positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
      canNext: json['canNext'] as bool? ?? false,
      canPrev: json['canPrev'] as bool? ?? false,
    );
  }

  final String type;
  final bool active;
  final int peerId;
  final int msgId;
  final int docId;
  final String title;
  final String performer;
  final bool isVoice;
  final bool playing;
  final bool paused;
  final bool stopped;
  final int positionMs;
  final int durationMs;
  final double speed;
  final bool canNext;
  final bool canPrev;
}

class TodoItemData {
  const TodoItemData({
    required this.id,
    this.title = '',
    this.completed = false,
    this.completedByPeerId = 0,
    this.completedAt = 0,
  });

  factory TodoItemData.fromJson(Map<String, dynamic> json) {
    return TodoItemData(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title'] as String? ?? '',
      completed: json['completed'] as bool? ?? false,
      completedByPeerId: parseUint64Id(json['completedByPeerId']),
      completedAt: (json['completedAt'] as num?)?.toInt() ?? 0,
    );
  }

  final int id;
  final String title;
  final bool completed;
  final int completedByPeerId;
  final int completedAt;

  TodoItemData copyWith({bool? completed}) {
    return TodoItemData(
      id: id,
      title: title,
      completed: completed ?? this.completed,
      completedByPeerId: completedByPeerId,
      completedAt: completedAt,
    );
  }
}

class TodoListData {
  const TodoListData({
    this.title = '',
    this.othersCanAppend = false,
    this.othersCanComplete = false,
    this.items = const <TodoItemData>[],
  });

  factory TodoListData.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return TodoListData(
      title: json['title'] as String? ?? '',
      othersCanAppend: json['othersCanAppend'] as bool? ?? false,
      othersCanComplete: json['othersCanComplete'] as bool? ?? false,
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(TodoItemData.fromJson)
          .toList(growable: false),
    );
  }

  final String title;
  final bool othersCanAppend;
  final bool othersCanComplete;
  final List<TodoItemData> items;

  TodoListData withItemCompleted(int todoId, bool completed) {
    return TodoListData(
      title: title,
      othersCanAppend: othersCanAppend,
      othersCanComplete: othersCanComplete,
      items: items
          .map((item) =>
              item.id == todoId ? item.copyWith(completed: completed) : item)
          .toList(growable: false),
    );
  }
}

class PaidMediaData {
  const PaidMediaData({
    this.starsAmount = 0,
    this.unlocked = false,
    this.mediaCount = 1,
    this.previewWidth = 0,
    this.previewHeight = 0,
    this.docIds = const <int>[],
    this.localPaths = const <String>[],
  });

  factory PaidMediaData.fromJson(Map<String, dynamic> json) {
    final rawDocIds = json['docIds'] as List<dynamic>? ?? const [];
    final rawPaths = json['localPaths'] as List<dynamic>? ?? const [];
    return PaidMediaData(
      starsAmount: (json['starsAmount'] as num?)?.toInt() ?? 0,
      unlocked: json['unlocked'] as bool? ?? false,
      mediaCount: (json['mediaCount'] as num?)?.toInt() ?? 1,
      previewWidth: (json['previewWidth'] as num?)?.toInt() ?? 0,
      previewHeight: (json['previewHeight'] as num?)?.toInt() ?? 0,
      docIds: rawDocIds
          .map(parseUint64Id)
          .where((id) => id != 0)
          .toList(growable: false),
      localPaths: rawPaths
          .map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList(growable: false),
    );
  }

  final int starsAmount;
  final bool unlocked;
  final int mediaCount;
  final int previewWidth;
  final int previewHeight;
  final List<int> docIds;
  final List<String> localPaths;

  PaidMediaData copyWith({
    int? starsAmount,
    bool? unlocked,
    int? mediaCount,
    int? previewWidth,
    int? previewHeight,
    List<int>? docIds,
    List<String>? localPaths,
  }) {
    return PaidMediaData(
      starsAmount: starsAmount ?? this.starsAmount,
      unlocked: unlocked ?? this.unlocked,
      mediaCount: mediaCount ?? this.mediaCount,
      previewWidth: previewWidth ?? this.previewWidth,
      previewHeight: previewHeight ?? this.previewHeight,
      docIds: docIds ?? this.docIds,
      localPaths: localPaths ?? this.localPaths,
    );
  }
}

class PollVoterItem {
  const PollVoterItem({
    required this.peerId,
    this.name = '',
    this.username = '',
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
    this.date = 0,
  });

  factory PollVoterItem.fromJson(Map<String, dynamic> json) {
    return PollVoterItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      username: json['username'] as String? ?? '',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      date: (json['date'] as num?)?.toInt() ?? 0,
    );
  }

  final int peerId;
  final String name;
  final String username;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final int date;
}

class InlineBotResultItem {
  const InlineBotResultItem({
    required this.id,
    this.type = '',
    this.title = '',
    this.description = '',
    this.url = '',
    this.thumbUrl = '',
    this.sendText = '',
    this.docId = 0,
    this.width = 0,
    this.height = 0,
    this.duration = 0,
  });

  factory InlineBotResultItem.fromJson(Map<String, dynamic> json) {
    return InlineBotResultItem(
      id: json['id']?.toString() ?? '',
      type: json['type'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      url: json['url'] as String? ?? '',
      thumbUrl: json['thumbUrl'] as String? ?? '',
      sendText: json['sendText'] as String? ?? '',
      docId: parseUint64Id(json['docId']),
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      duration: (json['duration'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String type;
  final String title;
  final String description;
  final String url;
  final String thumbUrl;
  final String sendText;
  final int docId;
  final int width;
  final int height;
  final int duration;
}

class InlineBotResultsState {
  const InlineBotResultsState({
    this.peerId = 0,
    this.botId = 0,
    this.queryId = 0,
    this.botUsername = '',
    this.query = '',
    this.nextOffset = '',
    this.isGallery = false,
    this.switchPmText = '',
    this.switchPmParam = '',
    this.results = const <InlineBotResultItem>[],
    this.loading = false,
    this.error = '',
  });

  const InlineBotResultsState.empty() : this();

  factory InlineBotResultsState.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'] as List<dynamic>? ?? const [];
    return InlineBotResultsState(
      peerId: parseUint64Id(json['peerId']),
      botId: parseUint64Id(json['botId']),
      queryId: parseUint64Id(json['queryId']),
      botUsername: json['botUsername'] as String? ?? '',
      query: json['query'] as String? ?? '',
      nextOffset: json['nextOffset'] as String? ?? '',
      isGallery: json['isGallery'] as bool? ?? false,
      switchPmText: json['switchPmText'] as String? ?? '',
      switchPmParam: json['switchPmParam'] as String? ?? '',
      results: rawResults
          .whereType<Map<String, dynamic>>()
          .map(InlineBotResultItem.fromJson)
          .toList(growable: false),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final int peerId;
  final int botId;
  final int queryId;
  final String botUsername;
  final String query;
  final String nextOffset;
  final bool isGallery;
  final String switchPmText;
  final String switchPmParam;
  final List<InlineBotResultItem> results;
  final bool loading;
  final String error;
}

class FolderInviteInfo {
  const FolderInviteInfo({
    this.slug = '',
    this.title = '',
    this.filterId = 0,
    this.alreadyJoined = false,
    this.chatCount = 0,
    this.peerIds = const <int>[],
    this.peers = const <GlobalSearchPeer>[],
    this.error = '',
  });

  factory FolderInviteInfo.fromJson(Map<String, dynamic> json) {
    final rawIds = json['peerIds'] as List<dynamic>? ?? const [];
    final rawPeers = json['peers'] as List<dynamic>? ?? const [];
    return FolderInviteInfo(
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      filterId: (json['filterId'] as num?)?.toInt() ?? 0,
      alreadyJoined: json['alreadyJoined'] as bool? ?? false,
      chatCount: (json['chatCount'] as num?)?.toInt() ?? 0,
      peerIds: rawIds
          .map(parseUint64Id)
          .where((id) => id != 0)
          .toList(growable: false),
      peers: rawPeers
          .whereType<Map<String, dynamic>>()
          .map(GlobalSearchPeer.fromJson)
          .toList(growable: false),
      error: json['error'] as String? ?? '',
    );
  }

  final String slug;
  final String title;
  final int filterId;
  final bool alreadyJoined;
  final int chatCount;
  final List<int> peerIds;
  final List<GlobalSearchPeer> peers;
  final String error;
}

class SavedSublistItem {
  const SavedSublistItem({
    required this.peerId,
    this.title = '',
    this.peerKind = 'user',
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
    this.isPinned = false,
    this.lastDate = 0,
    this.lastPreview = '',
    this.count = 0,
  });

  factory SavedSublistItem.fromJson(Map<String, dynamic> json) {
    return SavedSublistItem(
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      peerKind: json['peerKind'] as String? ?? 'user',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
      isPinned: json['isPinned'] as bool? ?? false,
      lastDate: (json['lastDate'] as num?)?.toInt() ?? 0,
      lastPreview: json['lastPreview'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }

  final int peerId;
  final String title;
  final String peerKind;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isPinned;
  final int lastDate;
  final String lastPreview;
  final int count;
}

class ScreenSourceItem {
  const ScreenSourceItem({
    required this.id,
    this.title = '',
    this.isWindow = false,
    this.hasAudio = false,
    this.width = 0,
    this.height = 0,
  });

  factory ScreenSourceItem.fromJson(Map<String, dynamic> json) {
    return ScreenSourceItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? json['name'] as String? ?? '',
      isWindow: json['isWindow'] as bool? ??
          ((json['type'] as String? ?? '') == 'window'),
      hasAudio: json['hasAudio'] as bool? ?? false,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String title;
  final bool isWindow;
  final bool hasAudio;
  final int width;
  final int height;
}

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

class StarGiftAttrItem {
  const StarGiftAttrItem({
    this.name = '',
    this.rarityPermille = 0,
    this.rarityType = '',
    this.rarityText = '',
    this.docId = 0,
    this.kind = '',
  });

  factory StarGiftAttrItem.fromJson(Map<String, dynamic> json) {
    return StarGiftAttrItem(
      name: json['name'] as String? ?? '',
      rarityPermille: (json['rarityPermille'] as num?)?.toInt() ??
          (json['rarity'] as num?)?.toInt() ??
          0,
      rarityType: json['rarityType'] as String? ?? '',
      rarityText: json['rarityText'] as String? ?? '',
      docId: parseUint64Id(json['docId']),
      kind: json['kind'] as String? ?? '',
    );
  }

  final String name;
  final int rarityPermille;
  final String rarityType;
  final String rarityText;
  final int docId;
  final String kind;
}

class StarGiftBackdropItem {
  const StarGiftBackdropItem({
    this.id = 0,
    this.name = '',
    this.rarityPermille = 0,
    this.rarityType = '',
    this.centerColor = 0,
    this.edgeColor = 0,
    this.patternColor = 0,
    this.textColor = 0,
  });

  factory StarGiftBackdropItem.fromJson(Map<String, dynamic> json) {
    return StarGiftBackdropItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      rarityPermille: (json['rarityPermille'] as num?)?.toInt() ??
          (json['rarity'] as num?)?.toInt() ??
          0,
      rarityType: json['rarityType'] as String? ?? '',
      centerColor: (json['centerColor'] as num?)?.toInt() ??
          (json['center'] as num?)?.toInt() ??
          0,
      edgeColor: (json['edgeColor'] as num?)?.toInt() ??
          (json['edge'] as num?)?.toInt() ??
          0,
      patternColor: (json['patternColor'] as num?)?.toInt() ??
          (json['pattern'] as num?)?.toInt() ??
          0,
      textColor: (json['textColor'] as num?)?.toInt() ??
          (json['text'] as num?)?.toInt() ??
          0,
    );
  }

  final int id;
  final String name;
  final int rarityPermille;
  final String rarityType;
  final int centerColor;
  final int edgeColor;
  final int patternColor;
  final int textColor;
}

class StarGiftUpgradePreview {
  const StarGiftUpgradePreview({
    this.giftId = 0,
    this.models = const <StarGiftAttrItem>[],
    this.patterns = const <StarGiftAttrItem>[],
    this.backdrops = const <StarGiftBackdropItem>[],
    this.upgradeStars = 0,
    this.prices = const <Map<String, dynamic>>[],
    this.error = '',
  });

  const StarGiftUpgradePreview.empty() : this();

  factory StarGiftUpgradePreview.fromJson(Map<String, dynamic> json) {
    final rawModels = json['models'] as List<dynamic>? ?? const [];
    final rawPatterns = json['patterns'] as List<dynamic>? ?? const [];
    final rawBackdrops = json['backdrops'] as List<dynamic>? ?? const [];
    final rawPrices = json['prices'] as List<dynamic>? ?? const [];
    return StarGiftUpgradePreview(
      giftId: parseUint64Id(json['giftId']),
      models: rawModels
          .whereType<Map<String, dynamic>>()
          .map(StarGiftAttrItem.fromJson)
          .toList(growable: false),
      patterns: rawPatterns
          .whereType<Map<String, dynamic>>()
          .map(StarGiftAttrItem.fromJson)
          .toList(growable: false),
      backdrops: rawBackdrops
          .whereType<Map<String, dynamic>>()
          .map(StarGiftBackdropItem.fromJson)
          .toList(growable: false),
      upgradeStars: (json['upgradeStars'] as num?)?.toInt() ?? 0,
      prices: rawPrices
          .whereType<Map<String, dynamic>>()
          .toList(growable: false),
      error: json['error'] as String? ?? '',
    );
  }

  final int giftId;
  final List<StarGiftAttrItem> models;
  final List<StarGiftAttrItem> patterns;
  final List<StarGiftBackdropItem> backdrops;
  final int upgradeStars;
  final List<Map<String, dynamic>> prices;
  final String error;
}

class StarGiftCollectionItem {
  const StarGiftCollectionItem({
    this.collectionId = 0,
    this.title = '',
    this.giftsCount = 0,
    this.iconDocId = 0,
    this.hash = 0,
  });

  factory StarGiftCollectionItem.fromJson(Map<String, dynamic> json) {
    return StarGiftCollectionItem(
      collectionId: (json['collectionId'] as num?)?.toInt() ??
          (json['id'] as num?)?.toInt() ??
          0,
      title: json['title'] as String? ?? '',
      giftsCount: (json['giftsCount'] as num?)?.toInt() ??
          (json['count'] as num?)?.toInt() ??
          0,
      iconDocId: parseUint64Id(json['iconDocId'] ?? json['docId']),
      hash: parseUint64Id(json['hash']),
    );
  }

  final int collectionId;
  final String title;
  final int giftsCount;
  final int iconDocId;
  final int hash;

  int get id => collectionId;
}

class StarGiftAuctionBidItem {
  const StarGiftAuctionBidItem({
    this.position = 0,
    this.peerId = 0,
    this.peerName = '',
    this.amountStars = 0,
    this.date = 0,
    this.isSelf = false,
  });

  factory StarGiftAuctionBidItem.fromJson(Map<String, dynamic> json) {
    return StarGiftAuctionBidItem(
      position: (json['position'] as num?)?.toInt() ?? 0,
      peerId: parseUint64Id(json['peerId']),
      peerName: (json['peerName'] as String?) ??
          (json['name'] as String?) ??
          '',
      amountStars: (json['amountStars'] as num?)?.toInt() ??
          (json['stars'] as num?)?.toInt() ??
          (json['amount'] as num?)?.toInt() ??
          0,
      date: (json['date'] as num?)?.toInt() ?? 0,
      isSelf: (json['isSelf'] as bool?) ?? (json['isMe'] as bool?) ?? false,
    );
  }

  final int position;
  final int peerId;
  final String peerName;
  final int amountStars;
  final int date;
  final bool isSelf;
}

class StarGiftAuctionState {
  const StarGiftAuctionState({
    this.slug = '',
    this.giftId = 0,
    this.docId = 0,
    this.title = '',
    this.active = true,
    this.finished = false,
    this.round = 0,
    this.totalRounds = 0,
    this.giftsPerRound = 0,
    this.giftsLeft = 0,
    this.startDate = 0,
    this.endDate = 0,
    this.roundEndDate = 0,
    this.minBidStars = 0,
    this.myBidStars = 0,
    this.myPosition = 0,
    this.acquiredCount = 0,
    this.topBids = const <StarGiftAuctionBidItem>[],
    this.bidLevels = const <int>[],
    this.error = '',
  });

  const StarGiftAuctionState.empty() : this();

  factory StarGiftAuctionState.fromJson(Map<String, dynamic> json) {
    final rawBids = json['topBids'] as List<dynamic>? ??
        json['bids'] as List<dynamic>? ??
        const [];
    final rawLevels = json['bidLevels'] as List<dynamic>? ?? const [];
    final rawMy = json['my'];
    final myMap = rawMy is Map<String, dynamic> ? rawMy : null;
    return StarGiftAuctionState(
      slug: json['slug'] as String? ?? '',
      giftId: parseUint64Id(json['giftId']),
      docId: parseUint64Id(json['docId']),
      title: json['title'] as String? ?? '',
      active: json['active'] as bool? ?? true,
      finished: (json['finished'] as bool?) ??
          (json['isFinished'] as bool?) ??
          false,
      round: (json['round'] as num?)?.toInt() ??
          (json['currentRound'] as num?)?.toInt() ??
          0,
      totalRounds: (json['totalRounds'] as num?)?.toInt() ?? 0,
      giftsPerRound: (json['giftsPerRound'] as num?)?.toInt() ?? 0,
      giftsLeft: (json['giftsLeft'] as num?)?.toInt() ?? 0,
      startDate: (json['startDate'] as num?)?.toInt() ?? 0,
      endDate: (json['endDate'] as num?)?.toInt() ?? 0,
      roundEndDate: (json['roundEndDate'] as num?)?.toInt() ??
          (json['nextRoundAt'] as num?)?.toInt() ??
          0,
      minBidStars: (json['minBidStars'] as num?)?.toInt() ??
          (json['minBidAmount'] as num?)?.toInt() ??
          (json['minBid'] as num?)?.toInt() ??
          0,
      myBidStars: (json['myBidStars'] as num?)?.toInt() ??
          (json['myBid'] as num?)?.toInt() ??
          (myMap?['bid'] as num?)?.toInt() ??
          0,
      myPosition: (json['myPosition'] as num?)?.toInt() ?? 0,
      acquiredCount: (json['acquiredCount'] as num?)?.toInt() ??
          (json['myGotCount'] as num?)?.toInt() ??
          (myMap?['gotCount'] as num?)?.toInt() ??
          0,
      topBids: rawBids
          .whereType<Map<String, dynamic>>()
          .map(StarGiftAuctionBidItem.fromJson)
          .toList(growable: false),
      bidLevels: rawLevels
          .map((e) {
            if (e is num) {
              return e.toInt();
            }
            if (e is Map<String, dynamic>) {
              return (e['amount'] as num?)?.toInt() ??
                  (e['amountStars'] as num?)?.toInt() ??
                  (e['stars'] as num?)?.toInt() ??
                  0;
            }
            return 0;
          })
          .where((v) => v != 0)
          .toList(growable: false),
      error: json['error'] as String? ?? '',
    );
  }

  final String slug;
  final int giftId;
  final int docId;
  final String title;
  final bool active;
  final bool finished;
  final int round;
  final int totalRounds;
  final int giftsPerRound;
  final int giftsLeft;
  final int startDate;
  final int endDate;
  final int roundEndDate;
  final int minBidStars;
  final int myBidStars;
  final int myPosition;
  final int acquiredCount;
  final List<StarGiftAuctionBidItem> topBids;
  final List<int> bidLevels;
  final String error;
}

class PremiumGiftOptionItem {
  const PremiumGiftOptionItem({
    this.months = 0,
    this.currency = '',
    this.amount = 0,
    this.stars = 0,
    this.users = 1,
    this.botUrl = '',
    this.storeProduct = '',
    this.formattedPrice = '',
    this.discountPercent = 0,
  });

  factory PremiumGiftOptionItem.fromJson(Map<String, dynamic> json) {
    return PremiumGiftOptionItem(
      months: (json['months'] as num?)?.toInt() ?? 0,
      currency: json['currency'] as String? ?? '',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      stars: (json['stars'] as num?)?.toInt() ??
          (json['starsAmount'] as num?)?.toInt() ??
          0,
      users: (json['users'] as num?)?.toInt() ?? 1,
      botUrl: json['botUrl'] as String? ?? '',
      storeProduct: json['storeProduct'] as String? ?? '',
      formattedPrice: json['formattedPrice'] as String? ?? '',
      discountPercent: (json['discountPercent'] as num?)?.toInt() ?? 0,
    );
  }

  final int months;
  final String currency;
  final int amount;
  final int stars;
  final int users;
  final String botUrl;
  final String storeProduct;
  final String formattedPrice;
  final int discountPercent;
}

class GiftCodeInfo {
  const GiftCodeInfo({
    this.slug = '',
    this.months = 0,
    this.fromPeerId = 0,
    this.fromName = '',
    this.toPeerId = 0,
    this.toName = '',
    this.date = 0,
    this.usedDate = 0,
    this.isGiveaway = false,
    this.giveawayMsgId = 0,
    this.applied = false,
    this.valid = false,
    this.error = '',
  });

  const GiftCodeInfo.empty() : this();

  factory GiftCodeInfo.fromJson(Map<String, dynamic> json) {
    return GiftCodeInfo(
      slug: json['slug'] as String? ?? '',
      months: (json['months'] as num?)?.toInt() ?? 0,
      fromPeerId: parseUint64Id(json['fromPeerId']),
      fromName: json['fromName'] as String? ?? '',
      toPeerId: parseUint64Id(json['toPeerId']),
      toName: json['toName'] as String? ?? '',
      date: (json['date'] as num?)?.toInt() ?? 0,
      usedDate: (json['usedDate'] as num?)?.toInt() ?? 0,
      isGiveaway: json['isGiveaway'] as bool? ?? false,
      giveawayMsgId: parseUint64Id(json['giveawayMsgId']),
      applied: json['applied'] as bool? ?? false,
      valid: json['valid'] as bool? ?? (json['error'] as String? ?? '').isEmpty,
      error: json['error'] as String? ?? '',
    );
  }

  final String slug;
  final int months;
  final int fromPeerId;
  final String fromName;
  final int toPeerId;
  final String toName;
  final int date;
  final int usedDate;
  final bool isGiveaway;
  final int giveawayMsgId;
  final bool applied;
  final bool valid;
  final String error;
}

class GiveawayInfoData {
  const GiveawayInfoData({
    this.peerId = 0,
    this.msgId = 0,
    this.startDate = 0,
    this.untilDate = 0,
    this.months = 0,
    this.stars = 0,
    this.quantity = 0,
    this.winnersCount = 0,
    this.activatedCount = 0,
    this.participating = false,
    this.preparingResults = false,
    this.finished = false,
    this.refunded = false,
    this.isWinner = false,
    this.giftCodeSlug = '',
    this.disallowedReason = '',
    this.joinedTooEarlyDate = 0,
    this.adminDisallowedChatId = 0,
    this.disallowedCountry = '',
    this.channelIds = const <int>[],
    this.countries = const <String>[],
    this.prizeDescription = '',
    this.error = '',
  });

  const GiveawayInfoData.empty() : this();

  factory GiveawayInfoData.fromJson(Map<String, dynamic> json) {
    final rawChannels = json['channelIds'] as List<dynamic>? ?? const [];
    final rawCountries = json['countries'] as List<dynamic>? ?? const [];
    return GiveawayInfoData(
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      startDate: (json['startDate'] as num?)?.toInt() ?? 0,
      untilDate: (json['untilDate'] as num?)?.toInt() ??
          (json['finishDate'] as num?)?.toInt() ??
          0,
      months: (json['months'] as num?)?.toInt() ?? 0,
      stars: (json['stars'] as num?)?.toInt() ??
          (json['starsCount'] as num?)?.toInt() ??
          0,
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      winnersCount: (json['winnersCount'] as num?)?.toInt() ?? 0,
      activatedCount: (json['activatedCount'] as num?)?.toInt() ?? 0,
      participating: json['participating'] as bool? ?? false,
      preparingResults: json['preparingResults'] as bool? ?? false,
      finished: (json['finished'] as bool?) ??
          (json['isResults'] as bool?) ??
          false,
      refunded: json['refunded'] as bool? ?? false,
      isWinner: json['isWinner'] as bool? ?? false,
      giftCodeSlug: json['giftCodeSlug'] as String? ?? '',
      disallowedReason: json['disallowedReason'] as String? ?? '',
      joinedTooEarlyDate: (json['joinedTooEarlyDate'] as num?)?.toInt() ?? 0,
      adminDisallowedChatId: parseUint64Id(json['adminDisallowedChatId']),
      disallowedCountry: json['disallowedCountry'] as String? ?? '',
      channelIds: rawChannels
          .map(parseUint64Id)
          .where((id) => id != 0)
          .toList(growable: false),
      countries: rawCountries
          .map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList(growable: false),
      prizeDescription: json['prizeDescription'] as String? ?? '',
      error: json['error'] as String? ?? '',
    );
  }

  final int peerId;
  final int msgId;
  final int startDate;
  final int untilDate;
  final int months;
  final int stars;
  final int quantity;
  final int winnersCount;
  final int activatedCount;
  final bool participating;
  final bool preparingResults;
  final bool finished;
  final bool refunded;
  final bool isWinner;
  final String giftCodeSlug;
  final String disallowedReason;
  final int joinedTooEarlyDate;
  final int adminDisallowedChatId;
  final String disallowedCountry;
  final List<int> channelIds;
  final List<String> countries;
  final String prizeDescription;
  final String error;
}

class StarsOptionItem {
  const StarsOptionItem({
    this.stars = 0,
    this.currency = '',
    this.amount = 0,
    this.formattedPrice = '',
    this.storeProduct = '',
    this.isExtended = false,
    this.isGift = false,
    this.botUrl = '',
  });

  factory StarsOptionItem.fromJson(Map<String, dynamic> json) {
    return StarsOptionItem(
      stars: (json['stars'] as num?)?.toInt() ?? 0,
      currency: json['currency'] as String? ?? '',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      formattedPrice: json['formattedPrice'] as String? ?? '',
      storeProduct: json['storeProduct'] as String? ?? '',
      isExtended: (json['isExtended'] as bool?) ??
          (json['extended'] as bool?) ??
          false,
      isGift: json['isGift'] as bool? ?? false,
      botUrl: json['botUrl'] as String? ?? '',
    );
  }

  final int stars;
  final String currency;
  final int amount;
  final String formattedPrice;
  final String storeProduct;
  final bool isExtended;
  final bool isGift;
  final String botUrl;
}

class StarsRevenueStatsData {
  const StarsRevenueStatsData({
    this.peerId = 0,
    this.isTon = false,
    this.currentBalance = 0,
    this.availableBalance = 0,
    this.overallRevenue = 0,
    this.usdRate = 0.0,
    this.withdrawalEnabled = false,
    this.nextWithdrawalAt = 0,
    this.revenueGraph,
    this.balancesGraph,
    this.graphs = const <ChannelStatsGraph>[],
    this.transactions = const <StarsTransactionItem>[],
    this.error = '',
  });

  const StarsRevenueStatsData.empty() : this();

  factory StarsRevenueStatsData.fromJson(Map<String, dynamic> json) {
    final rawRevGraph = json['revenueGraph'];
    final rawBalGraph = json['balancesGraph'];
    final rawGraphs = json['graphs'] as List<dynamic>? ?? const [];
    final rawTx = json['transactions'] as List<dynamic>? ?? const [];
    final revGraph = rawRevGraph is Map<String, dynamic>
        ? ChannelStatsGraph.fromJson(rawRevGraph)
        : null;
    final balGraph = rawBalGraph is Map<String, dynamic>
        ? ChannelStatsGraph.fromJson(rawBalGraph)
        : null;
    var graphs = rawGraphs
        .whereType<Map<String, dynamic>>()
        .map(ChannelStatsGraph.fromJson)
        .toList(growable: false);
    if (graphs.isEmpty && (revGraph != null || balGraph != null)) {
      graphs = <ChannelStatsGraph>[
        if (revGraph != null) revGraph,
        if (balGraph != null) balGraph,
      ];
    }
    return StarsRevenueStatsData(
      peerId: parseUint64Id(json['peerId']),
      isTon: json['isTon'] as bool? ?? false,
      currentBalance: parseUint64Id(json['currentBalance']),
      availableBalance: parseUint64Id(json['availableBalance']),
      overallRevenue: parseUint64Id(json['overallRevenue']),
      usdRate: (json['usdRate'] as num?)?.toDouble() ?? 0.0,
      withdrawalEnabled: json['withdrawalEnabled'] as bool? ?? false,
      nextWithdrawalAt: (json['nextWithdrawalAt'] as num?)?.toInt() ?? 0,
      revenueGraph: revGraph ?? (graphs.isNotEmpty ? graphs.first : null),
      balancesGraph:
          balGraph ?? (graphs.length > 1 ? graphs[1] : null),
      graphs: graphs,
      transactions: rawTx
          .whereType<Map<String, dynamic>>()
          .map(StarsTransactionItem.fromJson)
          .toList(growable: false),
      error: json['error'] as String? ?? '',
    );
  }

  final int peerId;
  final bool isTon;
  final int currentBalance;
  final int availableBalance;
  final int overallRevenue;
  final double usdRate;
  final bool withdrawalEnabled;
  final int nextWithdrawalAt;
  final ChannelStatsGraph? revenueGraph;
  final ChannelStatsGraph? balancesGraph;
  final List<ChannelStatsGraph> graphs;
  final List<StarsTransactionItem> transactions;
  final String error;
}

class StarSubscriptionItem {
  const StarSubscriptionItem({
    this.id = '',
    this.peerId = 0,
    this.title = '',
    this.peerName = '',
    this.untilDate = 0,
    this.stars = 0,
    this.period = 0,
    this.canceled = false,
    this.canRefulfill = false,
    this.missingBalance = false,
    this.botCanceled = false,
    this.chatInviteHash = '',
    this.photoDocId = 0,
  });

  factory StarSubscriptionItem.fromJson(Map<String, dynamic> json) {
    return StarSubscriptionItem(
      id: json['id']?.toString() ?? '',
      peerId: parseUint64Id(json['peerId']),
      title: json['title'] as String? ?? '',
      peerName: json['peerName'] as String? ?? '',
      untilDate: (json['untilDate'] as num?)?.toInt() ?? 0,
      stars: (json['stars'] as num?)?.toInt() ??
          (json['starsAmount'] as num?)?.toInt() ??
          0,
      period: (json['period'] as num?)?.toInt() ?? 0,
      canceled: json['canceled'] as bool? ?? false,
      canRefulfill: json['canRefulfill'] as bool? ?? false,
      missingBalance: json['missingBalance'] as bool? ?? false,
      botCanceled: json['botCanceled'] as bool? ?? false,
      chatInviteHash: json['chatInviteHash'] as String? ?? '',
      photoDocId: parseUint64Id(json['photoDocId']),
    );
  }

  final String id;
  final int peerId;
  final String title;
  final String peerName;
  final int untilDate;
  final int stars;
  final int period;
  final bool canceled;
  final bool canRefulfill;
  final bool missingBalance;
  final bool botCanceled;
  final String chatInviteHash;
  final int photoDocId;
}

class PaymentPriceItem {
  const PaymentPriceItem({
    this.label = '',
    this.amount = 0,
  });

  factory PaymentPriceItem.fromJson(Map<String, dynamic> json) {
    return PaymentPriceItem(
      label: json['label'] as String? ?? '',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
    );
  }

  final String label;
  final int amount;
}

class PaymentFormData {
  const PaymentFormData({
    this.formId = 0,
    this.botId = 0,
    this.providerId = 0,
    this.peerId = 0,
    this.msgId = 0,
    this.title = '',
    this.description = '',
    this.currency = '',
    this.totalAmount = 0,
    this.prices = const <PaymentPriceItem>[],
    this.isStars = false,
    this.isTest = false,
    this.isFlexible = false,
    this.isRecurring = false,
    this.subscriptionPeriod = 0,
    this.maxTipAmount = 0,
    this.suggestedTips = const <int>[],
    this.canSaveCredentials = false,
    this.passwordMissing = false,
    this.url = '',
    this.nativeProvider = '',
    this.nativeParamsJson = '',
    this.savedInfoName = '',
    this.savedInfoPhone = '',
    this.savedInfoEmail = '',
    this.savedCredentialsTitle = '',
    this.savedCredentialsId = '',
    this.needName = false,
    this.needPhone = false,
    this.needEmail = false,
    this.needShippingAddress = false,
    this.termsUrl = '',
    this.error = '',
  });

  const PaymentFormData.empty() : this();

  factory PaymentFormData.fromJson(Map<String, dynamic> json) {
    final currency = json['currency'] as String? ?? '';
    final rawPrices = json['prices'] as List<dynamic>? ?? const [];
    final rawSavedInfo = json['savedInfo'] as Map<String, dynamic>?;
    final rawSavedCreds = json['savedCredentials'] as List<dynamic>? ?? const [];
    final firstCred = rawSavedCreds.whereType<Map<String, dynamic>>().firstOrNull;
    final rawTips = json['suggestedTips'] as List<dynamic>? ?? const [];
    return PaymentFormData(
      formId: parseUint64Id(json['formId']),
      botId: parseUint64Id(json['botId']),
      providerId: parseUint64Id(json['providerId']),
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      currency: currency,
      totalAmount: (json['totalAmount'] as num?)?.toInt() ?? 0,
      prices: rawPrices
          .whereType<Map<String, dynamic>>()
          .map(PaymentPriceItem.fromJson)
          .toList(growable: false),
      isStars: (json['isStars'] as bool?) ?? (currency == 'XTR'),
      isTest: json['isTest'] as bool? ?? false,
      isFlexible: json['isFlexible'] as bool? ?? false,
      isRecurring: json['isRecurring'] as bool? ?? false,
      subscriptionPeriod: (json['subscriptionPeriod'] as num?)?.toInt() ?? 0,
      maxTipAmount: (json['maxTipAmount'] as num?)?.toInt() ?? 0,
      suggestedTips: rawTips
          .map((e) => (e as num?)?.toInt() ?? 0)
          .where((v) => v != 0)
          .toList(growable: false),
      canSaveCredentials: json['canSaveCredentials'] as bool? ?? false,
      passwordMissing: json['passwordMissing'] as bool? ?? false,
      url: json['url'] as String? ?? '',
      nativeProvider: json['nativeProvider'] as String? ?? '',
      nativeParamsJson: json['nativeParamsJson'] as String? ?? '',
      savedInfoName: (json['savedInfoName'] as String?) ??
          (rawSavedInfo?['name'] as String?) ??
          '',
      savedInfoPhone: (json['savedInfoPhone'] as String?) ??
          (rawSavedInfo?['phone'] as String?) ??
          '',
      savedInfoEmail: (json['savedInfoEmail'] as String?) ??
          (rawSavedInfo?['email'] as String?) ??
          '',
      savedCredentialsTitle: (json['savedCredentialsTitle'] as String?) ??
          (firstCred?['title'] as String?) ??
          '',
      savedCredentialsId: json['savedCredentialsId']?.toString() ??
          firstCred?['id']?.toString() ??
          '',
      needName: (json['needName'] as bool?) ??
          (json['nameRequested'] as bool?) ??
          false,
      needPhone: (json['needPhone'] as bool?) ??
          (json['phoneRequested'] as bool?) ??
          false,
      needEmail: (json['needEmail'] as bool?) ??
          (json['emailRequested'] as bool?) ??
          false,
      needShippingAddress: (json['needShippingAddress'] as bool?) ??
          (json['shippingRequested'] as bool?) ??
          false,
      termsUrl: json['termsUrl'] as String? ?? '',
      error: json['error'] as String? ?? '',
    );
  }

  final int formId;
  final int botId;
  final int providerId;
  final int peerId;
  final int msgId;
  final String title;
  final String description;
  final String currency;
  final int totalAmount;
  final List<PaymentPriceItem> prices;
  final bool isStars;
  final bool isTest;
  final bool isFlexible;
  final bool isRecurring;
  final int subscriptionPeriod;
  final int maxTipAmount;
  final List<int> suggestedTips;
  final bool canSaveCredentials;
  final bool passwordMissing;
  final String url;
  final String nativeProvider;
  final String nativeParamsJson;
  final String savedInfoName;
  final String savedInfoPhone;
  final String savedInfoEmail;
  final String savedCredentialsTitle;
  final String savedCredentialsId;
  final bool needName;
  final bool needPhone;
  final bool needEmail;
  final bool needShippingAddress;
  final String termsUrl;
  final String error;
}

class PaymentReceiptData {
  const PaymentReceiptData({
    this.peerId = 0,
    this.msgId = 0,
    this.date = 0,
    this.botId = 0,
    this.providerId = 0,
    this.title = '',
    this.description = '',
    this.currency = '',
    this.totalAmount = 0,
    this.prices = const <PaymentPriceItem>[],
    this.isStars = false,
    this.credentialsTitle = '',
    this.shippingTitle = '',
    this.shippingAmount = 0,
    this.tipAmount = 0,
    this.infoName = '',
    this.infoPhone = '',
    this.infoEmail = '',
    this.transactionId = '',
    this.error = '',
  });

  const PaymentReceiptData.empty() : this();

  factory PaymentReceiptData.fromJson(Map<String, dynamic> json) {
    final currency = json['currency'] as String? ?? '';
    final rawPrices = json['prices'] as List<dynamic>? ?? const [];
    return PaymentReceiptData(
      peerId: parseUint64Id(json['peerId']),
      msgId: parseUint64Id(json['msgId']),
      date: (json['date'] as num?)?.toInt() ?? 0,
      botId: parseUint64Id(json['botId']),
      providerId: parseUint64Id(json['providerId']),
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      currency: currency,
      totalAmount: (json['totalAmount'] as num?)?.toInt() ?? 0,
      prices: rawPrices
          .whereType<Map<String, dynamic>>()
          .map(PaymentPriceItem.fromJson)
          .toList(growable: false),
      isStars: (json['isStars'] as bool?) ?? (currency == 'XTR'),
      credentialsTitle: json['credentialsTitle'] as String? ?? '',
      shippingTitle: json['shippingTitle'] as String? ?? '',
      shippingAmount: (json['shippingAmount'] as num?)?.toInt() ?? 0,
      tipAmount: (json['tipAmount'] as num?)?.toInt() ?? 0,
      infoName: json['infoName'] as String? ?? '',
      infoPhone: json['infoPhone'] as String? ?? '',
      infoEmail: json['infoEmail'] as String? ?? '',
      transactionId: json['transactionId']?.toString() ?? '',
      error: json['error'] as String? ?? '',
    );
  }

  final int peerId;
  final int msgId;
  final int date;
  final int botId;
  final int providerId;
  final String title;
  final String description;
  final String currency;
  final int totalAmount;
  final List<PaymentPriceItem> prices;
  final bool isStars;
  final String credentialsTitle;
  final String shippingTitle;
  final int shippingAmount;
  final int tipAmount;
  final String infoName;
  final String infoPhone;
  final String infoEmail;
  final String transactionId;
  final String error;
}

class PaidReactionReactorItem {
  const PaidReactionReactorItem({
    this.peerId = 0,
    this.name = '',
    this.count = 0,
    this.isTop = false,
    this.isMe = false,
    this.isAnonymous = false,
    this.colorIndex = 0,
    this.initials = '?',
    this.hasAvatar = false,
  });

  factory PaidReactionReactorItem.fromJson(Map<String, dynamic> json) {
    return PaidReactionReactorItem(
      peerId: parseUint64Id(json['peerId']),
      name: json['name'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
      isTop: json['isTop'] as bool? ?? false,
      isMe: json['isMe'] as bool? ?? false,
      isAnonymous: (json['isAnonymous'] as bool?) ??
          (json['anonymous'] as bool?) ??
          false,
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      initials: json['initials'] as String? ?? '?',
      hasAvatar: json['hasAvatar'] as bool? ?? false,
    );
  }

  final int peerId;
  final String name;
  final int count;
  final bool isTop;
  final bool isMe;
  final bool isAnonymous;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
}

class AyuSettings {
  const AyuSettings({
    this.saveDeletedMessages = true,
    this.saveDeletedMedia = true,
    this.mediaCacheAuto = true,
    this.mediaCacheAutoGroups = true,
    this.mediaQuotaMb = 2048,
    this.saveEditHistory = true,
    this.ghostEnabled = false,
    this.dontReadMessages = true,
    this.readOnSendReply = false,
    this.dontSendTyping = true,
    this.dontSendOnline = true,
    this.offlineAfterSend = true,
    this.dontReadStories = true,
    this.dontIncrementViews = true,
    this.streamerMode = false,
  });

  factory AyuSettings.fromJson(Map<String, dynamic> json) {
    return AyuSettings(
      saveDeletedMessages: json['saveDeletedMessages'] as bool? ?? true,
      saveDeletedMedia: json['saveDeletedMedia'] as bool? ?? true,
      mediaCacheAuto: json['mediaCacheAuto'] as bool? ?? true,
      mediaCacheAutoGroups: json['mediaCacheAutoGroups'] as bool? ?? true,
      mediaQuotaMb: (json['mediaQuotaMb'] as num?)?.toInt() ?? 2048,
      saveEditHistory: json['saveEditHistory'] as bool? ?? true,
      ghostEnabled: json['ghostEnabled'] as bool? ?? false,
      dontReadMessages: json['dontReadMessages'] as bool? ?? true,
      readOnSendReply: json['readOnSendReply'] as bool? ?? false,
      dontSendTyping: json['dontSendTyping'] as bool? ?? true,
      dontSendOnline: json['dontSendOnline'] as bool? ?? true,
      offlineAfterSend: json['offlineAfterSend'] as bool? ?? true,
      dontReadStories: json['dontReadStories'] as bool? ?? true,
      dontIncrementViews: json['dontIncrementViews'] as bool? ?? true,
      streamerMode: json['streamerMode'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'saveDeletedMessages': saveDeletedMessages,
        'saveDeletedMedia': saveDeletedMedia,
        'mediaCacheAuto': mediaCacheAuto,
        'mediaCacheAutoGroups': mediaCacheAutoGroups,
        'mediaQuotaMb': mediaQuotaMb,
        'saveEditHistory': saveEditHistory,
        'ghostEnabled': ghostEnabled,
        'dontReadMessages': dontReadMessages,
        'readOnSendReply': readOnSendReply,
        'dontSendTyping': dontSendTyping,
        'dontSendOnline': dontSendOnline,
        'offlineAfterSend': offlineAfterSend,
        'dontReadStories': dontReadStories,
        'dontIncrementViews': dontIncrementViews,
        'streamerMode': streamerMode,
      };

  final bool saveDeletedMessages;
  final bool saveDeletedMedia;
  final bool mediaCacheAuto;
  final bool mediaCacheAutoGroups;
  final int mediaQuotaMb;
  final bool saveEditHistory;
  final bool ghostEnabled;
  final bool dontReadMessages;
  final bool readOnSendReply;
  final bool dontSendTyping;
  final bool dontSendOnline;
  final bool offlineAfterSend;
  final bool dontReadStories;
  final bool dontIncrementViews;
  final bool streamerMode;
}

class InstantViewBlock {
  const InstantViewBlock({
    this.type = 'paragraph',
    this.text = '',
    this.entities = const <MessageEntity>[],
    this.url = '',
    this.caption = '',
    this.embedHtml = '',
    this.author = '',
    this.date = 0,
    this.docId = 0,
    this.photoId = 0,
    this.width = 0,
    this.height = 0,
    this.name = '',
    this.language = '',
    this.open = false,
    this.items = const <String>[],
    this.children = const <InstantViewBlock>[],
    this.rows = const <List<String>>[],
    this.channelPeerId = 0,
    this.channelTitle = '',
    this.channelUsername = '',
  });

  factory InstantViewBlock.fromJson(Map<String, dynamic> json) {
    final rawEntities = json['entities'] as List<dynamic>? ?? const [];
    final rawListSource = (json['items'] as List<dynamic>?) ??
        (json['listItems'] as List<dynamic>?) ??
        const [];
    final rawChildrenSource = (json['subBlocks'] as List<dynamic>?) ??
        (json['children'] as List<dynamic>?) ??
        (json['mediaItems'] as List<dynamic>?) ??
        (json['articles'] as List<dynamic>?) ??
        const [];
    final rawRows = json['rows'] as List<dynamic>? ?? const [];

    final parsedItems = rawListSource
        .map((e) => e is Map ? (e['text']?.toString() ?? '') : e.toString())
        .toList(growable: false);

    var parsedChildren = rawChildrenSource
        .whereType<Map<String, dynamic>>()
        .map(InstantViewBlock.fromJson)
        .toList(growable: false);
    if (parsedChildren.isEmpty && json['listItems'] is List) {
      final listMaps = (json['listItems'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
      if (listMaps.isNotEmpty) {
        parsedChildren = listMaps
            .map(
              (li) => InstantViewBlock.fromJson(<String, dynamic>{
                'kind': 'paragraph',
                ...li,
              }),
            )
            .toList(growable: false);
      }
    }

    final parsedRows = rawRows
        .whereType<List<dynamic>>()
        .map(
          (row) => row
              .map(
                (c) => c is Map ? (c['text']?.toString() ?? '') : c.toString(),
              )
              .toList(growable: false),
        )
        .toList(growable: false);

    return InstantViewBlock(
      type: (json['kind'] as String?) ??
          (json['type'] as String?) ??
          'paragraph',
      text: (json['text'] as String?) ??
          (json['title'] as String?) ??
          (json['formula'] as String?) ??
          '',
      entities: rawEntities
          .whereType<Map<String, dynamic>>()
          .map(MessageEntity.fromJson)
          .toList(growable: false),
      url: json['url'] as String? ?? '',
      caption: (json['caption'] as String?) ??
          (json['description'] as String?) ??
          '',
      embedHtml: (json['embedHtml'] as String?) ??
          (json['html'] as String?) ??
          '',
      author: json['author'] as String? ?? '',
      date: (json['date'] as num?)?.toInt() ??
          (json['publishedDate'] as num?)?.toInt() ??
          0,
      docId: parseUint64Id(json['docId']),
      photoId: parseUint64Id(json['photoId']),
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      name: (json['name'] as String?) ??
          (json['anchor'] as String?) ??
          (json['fileName'] as String?) ??
          (json['audioTitle'] as String?) ??
          '',
      language: json['language'] as String? ?? '',
      open: (json['open'] as bool?) ??
          (json['ordered'] as bool?) ??
          false,
      items: parsedItems,
      children: parsedChildren,
      rows: parsedRows,
      channelPeerId: parseUint64Id(
        json['channelId'] ?? json['channelPeerId'],
      ),
      channelTitle: json['channelTitle'] as String? ?? '',
      channelUsername: (json['channelUsername'] as String?) ??
          (json['username'] as String?) ??
          '',
    );
  }

  final String type;
  final String text;
  final List<MessageEntity> entities;
  final String url;
  final String caption;
  final String embedHtml;
  final String author;
  final int date;
  final int docId;
  final int photoId;
  final int width;
  final int height;
  final String name;
  final String language;
  final bool open;
  final List<String> items;
  final List<InstantViewBlock> children;
  final List<List<String>> rows;
  final int channelPeerId;
  final String channelTitle;
  final String channelUsername;
}

class InstantViewPage {
  const InstantViewPage({
    this.url = '',
    this.hash = 0,
    this.siteName = '',
    this.title = '',
    this.subtitle = '',
    this.author = '',
    this.publishedDate = 0,
    this.viewsCount = 0,
    this.isRtl = false,
    this.partial = false,
    this.loading = false,
    this.error = '',
    this.blocks = const <InstantViewBlock>[],
  });

  const InstantViewPage.empty() : this();

  factory InstantViewPage.fromJson(Map<String, dynamic> json) {
    final rawBlocks = json['blocks'] as List<dynamic>? ?? const [];
    return InstantViewPage(
      url: json['url'] as String? ?? '',
      hash: parseUint64Id(json['hash']),
      siteName: json['siteName'] as String? ?? '',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      author: json['author'] as String? ?? '',
      publishedDate: (json['publishedDate'] as num?)?.toInt() ?? 0,
      viewsCount: (json['viewsCount'] as num?)?.toInt() ??
          (json['views'] as num?)?.toInt() ??
          0,
      isRtl: (json['isRtl'] as bool?) ?? (json['rtl'] as bool?) ?? false,
      partial: json['partial'] as bool? ?? false,
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
      blocks: rawBlocks
          .whereType<Map<String, dynamic>>()
          .map(InstantViewBlock.fromJson)
          .toList(growable: false),
    );
  }

  final String url;
  final int hash;
  final String siteName;
  final String title;
  final String subtitle;
  final String author;
  final int publishedDate;
  final int viewsCount;
  final bool isRtl;
  final bool partial;
  final bool loading;
  final String error;
  final List<InstantViewBlock> blocks;
}

class ExportProgressState {
  const ExportProgressState({
    this.state = 'idle',
    this.step = '',
    this.entityName = '',
    this.entityIndex = 0,
    this.entityCount = 0,
    this.itemIndex = 0,
    this.itemCount = 0,
    this.bytesName = '',
    this.bytesLoaded = 0,
    this.bytesCount = 0,
    this.bytesRandomId = '',
    this.filesCount = 0,
    this.totalBytes = 0,
    this.currentItem = '',
    this.done = 0,
    this.total = 0,
    this.bytesDone = 0,
    this.bytesTotal = 0,
    this.outputPath = '',
    this.error = '',
  });

  const ExportProgressState.idle() : this();

  factory ExportProgressState.fromJson(Map<String, dynamic> json) {
    final state = json['state'] as String? ?? 'idle';
    final entityName = json['entityName'] as String? ?? '';
    final entityIndex = (json['entityIndex'] as num?)?.toInt() ?? 0;
    final entityCount = (json['entityCount'] as num?)?.toInt() ?? 0;
    final itemIndex = (json['itemIndex'] as num?)?.toInt() ?? 0;
    final itemCount = (json['itemCount'] as num?)?.toInt() ?? 0;
    final bytesName = json['bytesName'] as String? ?? '';
    final bytesLoaded = (json['bytesLoaded'] as num?)?.toInt() ?? 0;
    final bytesCount = (json['bytesCount'] as num?)?.toInt() ?? 0;
    final bytesRandomId = json['bytesRandomId']?.toString() ?? '';
    final filesCount = (json['filesCount'] as num?)?.toInt() ?? 0;
    final totalBytes = (json['totalBytes'] as num?)?.toInt() ?? bytesCount;
    final outputPath = (json['outputPath'] as String?) ??
        (json['path'] as String?) ??
        '';
    final substepsPassed = (json['substepsPassed'] as num?)?.toInt() ?? 0;
    final substepsTotal = (json['substepsTotal'] as num?)?.toInt() ?? 0;

    final currentItem = (json['currentItem'] as String?) ??
        (bytesName.isNotEmpty
            ? (entityName.isNotEmpty ? '$entityName · $bytesName' : bytesName)
            : entityName);

    final done = (json['done'] as num?)?.toInt() ??
        (itemCount > 0
            ? itemIndex
            : (entityCount > 0
                ? entityIndex
                : (filesCount > 0 ? filesCount : substepsPassed)));
    final total = (json['total'] as num?)?.toInt() ??
        (itemCount > 0
            ? itemCount
            : (entityCount > 0 ? entityCount : substepsTotal));
    final bytesDone = (json['bytesDone'] as num?)?.toInt() ??
        (bytesLoaded > 0
            ? bytesLoaded
            : (state == 'finished' || state == 'done' ? totalBytes : 0));
    final bytesTotal = (json['bytesTotal'] as num?)?.toInt() ?? totalBytes;
    final rawError = json['error'] as String? ?? '';
    final error = rawError.isNotEmpty
        ? rawError
        : (state == 'output_error' && outputPath.isNotEmpty
            ? 'Failed writing to $outputPath'
            : '');

    return ExportProgressState(
      state: state,
      step: json['step'] as String? ?? '',
      entityName: entityName,
      entityIndex: entityIndex,
      entityCount: entityCount,
      itemIndex: itemIndex,
      itemCount: itemCount,
      bytesName: bytesName,
      bytesLoaded: bytesLoaded,
      bytesCount: bytesCount,
      bytesRandomId: bytesRandomId,
      filesCount: filesCount,
      totalBytes: totalBytes,
      currentItem: currentItem,
      done: done,
      total: total,
      bytesDone: bytesDone,
      bytesTotal: bytesTotal,
      outputPath: outputPath,
      error: error,
    );
  }

  final String state;
  final String step;
  final String entityName;
  final int entityIndex;
  final int entityCount;
  final int itemIndex;
  final int itemCount;
  final String bytesName;
  final int bytesLoaded;
  final int bytesCount;
  final String bytesRandomId;
  final int filesCount;
  final int totalBytes;
  final String currentItem;
  final int done;
  final int total;
  final int bytesDone;
  final int bytesTotal;
  final String outputPath;
  final String error;

  String get path => outputPath;
  bool get isRunning =>
      state == 'running' || state == 'processing' || state == 'password_check';
  bool get isDone => state == 'done' || state == 'finished';
  bool get isError =>
      state == 'error' || state == 'api_error' || state == 'output_error';
  bool get isCancelled => state == 'cancelled';
  double get progress =>
      total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;
}

class StorageCategoryStat {
  const StorageCategoryStat({
    this.tag = 0,
    this.category = '',
    this.label = '',
    this.bytes = 0,
    this.count = 0,
  });

  factory StorageCategoryStat.fromJson(Map<String, dynamic> json) {
    final tagVal = json['tag'];
    final tagInt = tagVal is num ? tagVal.toInt() : 0;
    final category = (json['category'] as String?) ??
        (tagVal is String ? tagVal : null) ??
        (json['key'] as String?) ??
        '';
    final label = (json['label'] as String?) ??
        (json['name'] as String?) ??
        category;
    return StorageCategoryStat(
      tag: tagInt,
      category: category,
      label: label,
      bytes: (json['bytes'] as num?)?.toInt() ?? 0,
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }

  final int tag;
  final String category;
  final String label;
  final int bytes;
  final int count;

  String get name => label;
}

class StorageStatsData {
  const StorageStatsData({
    this.totalBytes = 0,
    this.cacheSizeLimitBytes = 0,
    this.timeLimitSeconds = 0,
    this.filesCount = 0,
    this.bigFilesBytes = 0,
    this.bigFilesCount = 0,
    this.ayuCacheBytes = 0,
    this.clearing = false,
    this.categories = const <StorageCategoryStat>[],
    this.loading = false,
    this.error = '',
  });

  const StorageStatsData.empty() : this();

  factory StorageStatsData.fromJson(Map<String, dynamic> json) {
    final rawCats = json['categories'];
    final parsedCats = <StorageCategoryStat>[];
    if (rawCats is List) {
      for (final entry in rawCats) {
        if (entry is Map<String, dynamic>) {
          parsedCats.add(StorageCategoryStat.fromJson(entry));
        }
      }
    } else if (rawCats is Map) {
      rawCats.forEach((k, v) {
        if (v is Map) {
          parsedCats.add(
            StorageCategoryStat.fromJson(<String, dynamic>{
              'category': '$k',
              ...v.map((ck, cv) => MapEntry('$ck', cv)),
            }),
          );
        }
      });
    }
    final limits = json['limits'] as Map<String, dynamic>?;
    final sizeLimitBytes = (json['cacheSizeLimitBytes'] as num?)?.toInt() ??
        (json['sizeLimitBytes'] as num?)?.toInt() ??
        (limits?['totalSizeLimit'] as num?)?.toInt() ??
        ((json['sizeLimitMb'] as num?) != null
            ? (json['sizeLimitMb'] as num).toInt() * 1024 * 1024
            : 0);
    final timeLimitSeconds = (json['timeLimitSeconds'] as num?)?.toInt() ??
        (limits?['timeLimitSeconds'] as num?)?.toInt() ??
        ((json['timeLimitDays'] as num?) != null
            ? (json['timeLimitDays'] as num).toInt() * 86400
            : 0);
    return StorageStatsData(
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      cacheSizeLimitBytes: sizeLimitBytes,
      timeLimitSeconds: timeLimitSeconds,
      filesCount: (json['filesCount'] as num?)?.toInt() ??
          (json['totalCount'] as num?)?.toInt() ??
          (json['itemCount'] as num?)?.toInt() ??
          0,
      bigFilesBytes: (json['bigFilesBytes'] as num?)?.toInt() ?? 0,
      bigFilesCount: (json['bigFilesCount'] as num?)?.toInt() ?? 0,
      ayuCacheBytes: (json['ayuCacheBytes'] as num?)?.toInt() ?? 0,
      clearing: json['clearing'] as bool? ?? false,
      categories: List<StorageCategoryStat>.unmodifiable(parsedCats),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final int totalBytes;
  final int cacheSizeLimitBytes;
  final int timeLimitSeconds;
  final int filesCount;
  final int bigFilesBytes;
  final int bigFilesCount;
  final int ayuCacheBytes;
  final bool clearing;
  final List<StorageCategoryStat> categories;
  final bool loading;
  final String error;

  int get totalCount => filesCount;
  int get sizeLimitBytes => cacheSizeLimitBytes;
}

class ProxyPingResult {
  const ProxyPingResult({
    this.index = -1,
    this.status = '',
    this.host = '',
    this.port = 0,
    this.pingMs = -1,
    this.available = false,
    this.checking = false,
    this.error = '',
  });

  factory ProxyPingResult.fromJson(Map<String, dynamic> json) {
    final status = json['status'] as String? ?? '';
    return ProxyPingResult(
      index: (json['index'] as num?)?.toInt() ?? -1,
      status: status,
      host: json['host'] as String? ?? '',
      port: (json['port'] as num?)?.toInt() ?? 0,
      pingMs: (json['pingMs'] as num?)?.toInt() ?? -1,
      available: (json['available'] as bool?) ?? (status == 'available'),
      checking: (json['checking'] as bool?) ?? (status == 'checking'),
      error: json['error'] as String? ?? '',
    );
  }

  final int index;
  final String status;
  final String host;
  final int port;
  final int pingMs;
  final bool available;
  final bool checking;
  final String error;
}

class ConnectedWebsiteItem {
  const ConnectedWebsiteItem({
    this.hash = 0,
    this.botId = 0,
    this.domain = '',
    this.botName = '',
    this.botUsername = '',
    this.browser = '',
    this.platform = '',
    this.ip = '',
    this.region = '',
    this.active = '',
    this.dateCreated = 0,
    this.dateActive = 0,
  });

  factory ConnectedWebsiteItem.fromJson(Map<String, dynamic> json) {
    return ConnectedWebsiteItem(
      hash: parseUint64Id(json['hash']),
      botId: parseUint64Id(json['botId']),
      domain: json['domain'] as String? ?? '',
      botName: json['botName'] as String? ?? '',
      botUsername: json['botUsername'] as String? ?? '',
      browser: json['browser'] as String? ?? '',
      platform: json['platform'] as String? ?? '',
      ip: json['ip'] as String? ?? '',
      region: (json['region'] as String?) ??
          (json['location'] as String?) ??
          '',
      active: json['active'] as String? ?? '',
      dateCreated: (json['dateCreated'] as num?)?.toInt() ?? 0,
      dateActive: (json['dateActive'] as num?)?.toInt() ??
          (json['activeTime'] as num?)?.toInt() ??
          0,
    );
  }

  final int hash;
  final int botId;
  final String domain;
  final String botName;
  final String botUsername;
  final String browser;
  final String platform;
  final String ip;
  final String region;
  final String active;
  final int dateCreated;
  final int dateActive;

  String get location => region;
  int get activeTime => dateActive;
}

class SensitiveContentState {
  const SensitiveContentState({
    this.enabled = false,
    this.canChange = false,
    this.loaded = true,
    this.loading = false,
    this.error = '',
  });

  const SensitiveContentState.initial() : this();

  factory SensitiveContentState.fromJson(Map<String, dynamic> json) {
    final loaded = json['loaded'] as bool? ?? true;
    return SensitiveContentState(
      enabled: json['enabled'] as bool? ?? false,
      canChange: json['canChange'] as bool? ?? false,
      loaded: loaded,
      loading: (json['loading'] as bool?) ?? !loaded,
      error: json['error'] as String? ?? '',
    );
  }

  final bool enabled;
  final bool canChange;
  final bool loaded;
  final bool loading;
  final String error;
}

class GlobalPrivacyState {
  const GlobalPrivacyState({
    this.archiveAndMute = false,
    this.unarchiveOnNew = 0,
    this.hideReadTime = false,
    this.requirePremium = false,
    this.chargeStars = 0,
    this.disallowedGiftsMask = 0,
    this.keepArchivedFolders = false,
    this.displayGiftsButton = false,
    this.disallowedGifts = const <String, bool>{},
    this.loading = false,
    this.error = '',
  });

  const GlobalPrivacyState.initial() : this();

  factory GlobalPrivacyState.fromJson(Map<String, dynamic> json) {
    final rawGifts = json['disallowedGifts'];
    final gifts = <String, bool>{};
    if (rawGifts is Map) {
      rawGifts.forEach((k, v) {
        if (v is bool) {
          gifts['$k'] = v;
        }
      });
    }
    var mask = (json['disallowedGiftsMask'] as num?)?.toInt() ?? 0;
    if (mask != 0 && gifts.isEmpty) {
      gifts['limited'] = (mask & 0x01) != 0;
      gifts['unlimited'] = (mask & 0x02) != 0;
      gifts['unique'] = (mask & 0x04) != 0;
      gifts['channels'] = (mask & 0x08) != 0;
      gifts['premium'] = (mask & 0x10) != 0;
    } else if (mask == 0 && gifts.isNotEmpty) {
      if (gifts['limited'] == true) mask |= 0x01;
      if (gifts['unlimited'] == true) mask |= 0x02;
      if (gifts['unique'] == true) mask |= 0x04;
      if (gifts['channels'] == true) mask |= 0x08;
      if (gifts['premium'] == true) mask |= 0x10;
    }
    final rawUnarchive = json['unarchiveOnNew'];
    final unarchiveOnNew = rawUnarchive is num
        ? rawUnarchive.toInt()
        : ((json['keepArchivedUnmuted'] as bool? ?? true) ? 0 : 2);
    return GlobalPrivacyState(
      archiveAndMute: (json['archiveAndMute'] as bool?) ??
          (json['archiveAndMuteNewNoncontactPeers'] as bool?) ??
          false,
      unarchiveOnNew: unarchiveOnNew,
      hideReadTime: (json['hideReadTime'] as bool?) ??
          (json['hideReadMarks'] as bool?) ??
          false,
      requirePremium: (json['requirePremium'] as bool?) ??
          (json['newNoncontactPeersRequirePremium'] as bool?) ??
          false,
      chargeStars: (json['chargeStars'] as num?)?.toInt() ??
          (json['noncontactPeersPaidStars'] as num?)?.toInt() ??
          0,
      disallowedGiftsMask: mask,
      keepArchivedFolders: json['keepArchivedFolders'] as bool? ?? false,
      displayGiftsButton: json['displayGiftsButton'] as bool? ?? false,
      disallowedGifts: Map<String, bool>.unmodifiable(gifts),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final bool archiveAndMute;
  final int unarchiveOnNew;
  final bool hideReadTime;
  final bool requirePremium;
  final int chargeStars;
  final int disallowedGiftsMask;
  final bool keepArchivedFolders;
  final bool displayGiftsButton;
  final Map<String, bool> disallowedGifts;
  final bool loading;
  final String error;

  bool get archiveAndMuteNewNoncontactPeers => archiveAndMute;
  bool get keepArchivedUnmuted => unarchiveOnNew == 0;
  bool get hideReadMarks => hideReadTime;
  bool get newNoncontactPeersRequirePremium => requirePremium;
  int get noncontactPeersPaidStars => chargeStars;
}

class PasskeyEntryItem {
  const PasskeyEntryItem({
    this.id = '',
    this.name = '',
    this.date = 0,
    this.lastUsageDate = 0,
    this.softwareEmojiId = 0,
  });

  factory PasskeyEntryItem.fromJson(Map<String, dynamic> json) {
    return PasskeyEntryItem(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? '',
      date: (json['date'] as num?)?.toInt() ??
          (json['dateCreated'] as num?)?.toInt() ??
          0,
      lastUsageDate: (json['lastUsageDate'] as num?)?.toInt() ?? 0,
      softwareEmojiId: parseUint64Id(
        json['softwareEmojiId'] ?? json['softwareIconId'],
      ),
    );
  }

  final String id;
  final String name;
  final int date;
  final int lastUsageDate;
  final int softwareEmojiId;

  int get dateCreated => date;
  int get softwareIconId => softwareEmojiId;
}

class PasskeysStateData {
  const PasskeysStateData({
    this.possible = false,
    this.canRegister = false,
    this.known = false,
    this.items = const <PasskeyEntryItem>[],
    this.loading = false,
    this.error = '',
  });

  const PasskeysStateData.initial() : this();

  factory PasskeysStateData.fromJson(Map<String, dynamic> json) {
    final raw = json['passkeys'] as List<dynamic>? ??
        json['items'] as List<dynamic>? ??
        const [];
    return PasskeysStateData(
      possible: (json['possible'] as bool?) ??
          (json['supported'] as bool?) ??
          false,
      canRegister: (json['canRegister'] as bool?) ??
          (json['canAdd'] as bool?) ??
          false,
      known: json['known'] as bool? ?? false,
      items: raw
          .whereType<Map<String, dynamic>>()
          .map(PasskeyEntryItem.fromJson)
          .toList(growable: false),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final bool possible;
  final bool canRegister;
  final bool known;
  final List<PasskeyEntryItem> items;
  final bool loading;
  final String error;

  bool get supported => possible;
  bool get canAdd => canRegister;
}

class BusinessStateData {
  const BusinessStateData({
    this.isPremium = false,
    this.locationAddress = '',
    this.locationHasPoint = false,
    this.locationLat = 0.0,
    this.locationLon = 0.0,
    this.hoursTimezoneId = '',
    this.hoursOpenNow = false,
    this.hoursWeekly = const <Map<String, dynamic>>[],
    this.greetingLoaded = false,
    this.greetingEnabled = false,
    this.greetingText = '',
    this.greetingNoActivityDays = 0,
    this.greetingShortcutId = 0,
    this.greetingRecipients = const <String, dynamic>{},
    this.awayLoaded = false,
    this.awayEnabled = false,
    this.awayText = '',
    this.awayScheduleType = 0,
    this.awayScheduleMode = '',
    this.awayStartDate = 0,
    this.awayEndDate = 0,
    this.awayShortcutId = 0,
    this.awayOfflineOnly = false,
    this.awayRecipients = const <String, dynamic>{},
    this.quickReplies = const <Map<String, dynamic>>[],
    this.chatbots = const <String, dynamic>{},
    this.bots = const <Map<String, dynamic>>[],
    this.chatLinks = const <Map<String, dynamic>>[],
    this.introTitle = '',
    this.introDescription = '',
    this.introStickerDocId = 0,
    this.loading = false,
    this.error = '',
  });

  const BusinessStateData.initial() : this();

  factory BusinessStateData.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> mapList(Object? raw) {
      if (raw is! List) {
        return const <Map<String, dynamic>>[];
      }
      return raw
          .whereType<Map<String, dynamic>>()
          .map((e) => Map<String, dynamic>.unmodifiable(e))
          .toList(growable: false);
    }

    Map<String, dynamic> mapObj(Object? raw) {
      if (raw is! Map) {
        return const <String, dynamic>{};
      }
      return Map<String, dynamic>.unmodifiable(
        raw.map((k, v) => MapEntry('$k', v)),
      );
    }

    final hoursObj = mapObj(json['hours']);
    final locObj = mapObj(json['location']);
    final introObj = mapObj(json['intro']);
    final awayObj = mapObj(json['away']);
    final greetObj = mapObj(json['greeting']);
    final botsObj = mapObj(json['chatbots']);

    final schedType = (awayObj['scheduleType'] as num?)?.toInt() ?? 0;
    final awayMode = (json['awayScheduleMode'] as String?) ??
        switch (schedType) {
          1 => 'always',
          2 => 'outside_hours',
          3 => 'custom',
          _ => 'never',
        };

    final legacyBots = mapList(json['bots']);
    final botIdStr = botsObj['botId']?.toString() ?? '0';
    final botUsername = botsObj['botUsername'] as String? ?? '';
    final botName = botsObj['botName'] as String? ?? '';
    final resolvedBots = legacyBots.isNotEmpty
        ? legacyBots
        : ((botIdStr != '0' && botIdStr.isNotEmpty) || botUsername.isNotEmpty)
            ? <Map<String, dynamic>>[
                Map<String, dynamic>.unmodifiable(<String, dynamic>{
                  'botId': botIdStr,
                  'username': botUsername,
                  'title': botName,
                  'permissionsMask':
                      (botsObj['permissionsMask'] as num?)?.toInt() ?? 0,
                }),
              ]
            : const <Map<String, dynamic>>[];

    return BusinessStateData(
      isPremium: json['isPremium'] as bool? ?? false,
      locationAddress: (locObj['address'] as String?) ??
          (json['locationAddress'] as String?) ??
          '',
      locationHasPoint: (locObj['hasPoint'] as bool?) ?? false,
      locationLat: (locObj['lat'] as num?)?.toDouble() ??
          (json['locationLat'] as num?)?.toDouble() ??
          0.0,
      locationLon: (locObj['lon'] as num?)?.toDouble() ??
          (json['locationLon'] as num?)?.toDouble() ??
          0.0,
      hoursTimezoneId: (hoursObj['timezoneId'] as String?) ??
          (json['hoursTimezoneId'] as String?) ??
          '',
      hoursOpenNow: json['hoursOpenNow'] as bool? ?? false,
      hoursWeekly: hoursObj.isNotEmpty
          ? mapList(hoursObj['intervals'])
          : mapList(json['hoursWeekly']),
      greetingLoaded: greetObj['loaded'] as bool? ?? false,
      greetingEnabled: (greetObj['enabled'] as bool?) ??
          (json['greetingEnabled'] as bool?) ??
          false,
      greetingText: json['greetingText'] as String? ?? '',
      greetingNoActivityDays:
          (greetObj['noActivityDays'] as num?)?.toInt() ??
              (json['greetingNoActivityDays'] as num?)?.toInt() ??
              0,
      greetingShortcutId: (greetObj['shortcutId'] as num?)?.toInt() ?? 0,
      greetingRecipients: mapObj(greetObj['recipients']),
      awayLoaded: awayObj['loaded'] as bool? ?? false,
      awayEnabled: (awayObj['enabled'] as bool?) ??
          (json['awayEnabled'] as bool?) ??
          false,
      awayText: json['awayText'] as String? ?? '',
      awayScheduleType: schedType,
      awayScheduleMode: awayMode,
      awayStartDate: (awayObj['customStart'] as num?)?.toInt() ??
          (json['awayStartDate'] as num?)?.toInt() ??
          0,
      awayEndDate: (awayObj['customEnd'] as num?)?.toInt() ??
          (json['awayEndDate'] as num?)?.toInt() ??
          0,
      awayShortcutId: (awayObj['shortcutId'] as num?)?.toInt() ?? 0,
      awayOfflineOnly: (awayObj['offlineOnly'] as bool?) ??
          (json['awayOfflineOnly'] as bool?) ??
          false,
      awayRecipients: mapObj(awayObj['recipients']),
      quickReplies: mapList(json['shortcuts'] ?? json['quickReplies']),
      chatbots: botsObj,
      bots: resolvedBots,
      chatLinks: mapList(json['chatLinks']),
      introTitle: (introObj['title'] as String?) ??
          (json['introTitle'] as String?) ??
          '',
      introDescription: (introObj['description'] as String?) ??
          (json['introDescription'] as String?) ??
          '',
      introStickerDocId: parseUint64Id(
        introObj['stickerDocId'] ?? json['introStickerDocId'],
      ),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final bool isPremium;
  final String locationAddress;
  final bool locationHasPoint;
  final double locationLat;
  final double locationLon;
  final String hoursTimezoneId;
  final bool hoursOpenNow;
  final List<Map<String, dynamic>> hoursWeekly;
  final bool greetingLoaded;
  final bool greetingEnabled;
  final String greetingText;
  final int greetingNoActivityDays;
  final int greetingShortcutId;
  final Map<String, dynamic> greetingRecipients;
  final bool awayLoaded;
  final bool awayEnabled;
  final String awayText;
  final int awayScheduleType;
  final String awayScheduleMode;
  final int awayStartDate;
  final int awayEndDate;
  final int awayShortcutId;
  final bool awayOfflineOnly;
  final Map<String, dynamic> awayRecipients;
  final List<Map<String, dynamic>> quickReplies;
  final Map<String, dynamic> chatbots;
  final List<Map<String, dynamic>> bots;
  final List<Map<String, dynamic>> chatLinks;
  final String introTitle;
  final String introDescription;
  final int introStickerDocId;
  final bool loading;
  final String error;
}

class SpellcheckDictItem {
  const SpellcheckDictItem({
    this.id = 0,
    this.locale = '',
    this.name = '',
    this.installed = false,
    this.downloaded = false,
    this.isSystem = false,
    this.downloading = false,
    this.enabled = false,
    this.sizeBytes = 0,
  });

  factory SpellcheckDictItem.fromJson(Map<String, dynamic> json) {
    final isSystem = (json['isSystem'] as bool?) ??
        (json['system'] as bool?) ??
        false;
    final downloaded = json['downloaded'] as bool? ?? false;
    final exists = json['exists'] as bool? ?? false;
    return SpellcheckDictItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      locale: json['locale'] as String? ?? '',
      name: (json['name'] as String?) ?? (json['title'] as String?) ?? '',
      installed: (json['installed'] as bool?) ??
          (exists || downloaded || isSystem),
      downloaded: downloaded,
      isSystem: isSystem,
      downloading: json['downloading'] as bool? ?? false,
      enabled: json['enabled'] as bool? ?? false,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ??
          (json['size'] as num?)?.toInt() ??
          0,
    );
  }

  final int id;
  final String locale;
  final String name;
  final bool installed;
  final bool downloaded;
  final bool isSystem;
  final bool downloading;
  final bool enabled;
  final int sizeBytes;

  String get title => name;
}

class SpellcheckStateData {
  const SpellcheckStateData({
    this.enabled = true,
    this.autoDownload = true,
    this.isSystem = false,
    this.enabledLangs = const <int>[],
    this.activeLocales = const <String>[],
    this.dicts = const <SpellcheckDictItem>[],
    this.loading = false,
    this.error = '',
  });

  const SpellcheckStateData.initial() : this();

  factory SpellcheckStateData.fromJson(Map<String, dynamic> json) {
    final rawLangs = json['enabledLangs'] as List<dynamic>? ?? const [];
    final rawActive = json['activeLocales'] as List<dynamic>? ?? const [];
    final rawDicts = json['dictionaries'] as List<dynamic>? ??
        json['dicts'] as List<dynamic>? ??
        const [];
    return SpellcheckStateData(
      enabled: json['enabled'] as bool? ?? true,
      autoDownload: json['autoDownload'] as bool? ?? true,
      isSystem: (json['isSystem'] as bool?) ??
          (json['system'] as bool?) ??
          false,
      enabledLangs: rawLangs
          .whereType<num>()
          .map((e) => e.toInt())
          .toList(growable: false),
      activeLocales:
          rawActive.map((e) => e.toString()).toList(growable: false),
      dicts: rawDicts
          .whereType<Map<String, dynamic>>()
          .map(SpellcheckDictItem.fromJson)
          .toList(growable: false),
      loading: json['loading'] as bool? ?? false,
      error: json['error'] as String? ?? '',
    );
  }

  final bool enabled;
  final bool autoDownload;
  final bool isSystem;
  final List<int> enabledLangs;
  final List<String> activeLocales;
  final List<SpellcheckDictItem> dicts;
  final bool loading;
  final String error;
}

class HotkeyItem {
  const HotkeyItem({
    this.command = '',
    this.label = '',
    this.keys = const <String>[],
    this.defaultKeys = const <String>[],
    this.isCustom = false,
  });

  factory HotkeyItem.fromJson(Map<String, dynamic> json) {
    List<String> parseKeys(Object? raw) {
      if (raw is List) {
        return raw
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList(growable: false);
      }
      if (raw is String && raw.trim().isNotEmpty) {
        return <String>[raw.trim()];
      }
      return const <String>[];
    }

    final keys = parseKeys(json['keys']);
    final defaultKeys = parseKeys(json['defaultKeys']);
    bool listsDiffer(List<String> a, List<String> b) {
      if (a.length != b.length) return true;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return true;
      }
      return false;
    }

    return HotkeyItem(
      command: json['command'] as String? ?? '',
      label: json['label'] as String? ?? '',
      keys: keys,
      defaultKeys: defaultKeys,
      isCustom: (json['isCustom'] as bool?) ?? listsDiffer(keys, defaultKeys),
    );
  }

  final String command;
  final String label;
  final List<String> keys;
  final List<String> defaultKeys;
  final bool isCustom;

  String get primaryKey => keys.isNotEmpty ? keys.first : '';
  String get keysText => keys.join(', ');
  String get defaultKeysText => defaultKeys.join(', ');
}

class AyuPeerOverrideItem {
  const AyuPeerOverrideItem({
    this.peerId = 0,
    this.peerTitle = '',
    this.customTitle = '',
    this.hidden = false,
  });

  factory AyuPeerOverrideItem.fromJson(Map<String, dynamic> json) {
    return AyuPeerOverrideItem(
      peerId: parseUint64Id(json['peerId']),
      peerTitle: (json['peerTitle'] as String?) ??
          (json['title'] as String?) ??
          '',
      customTitle: json['customTitle'] as String? ?? '',
      hidden: json['hidden'] as bool? ?? false,
    );
  }

  final int peerId;
  final String peerTitle;
  final String customTitle;
  final bool hidden;

  String get modeLabel {
    if (hidden && customTitle.isNotEmpty) {
      return 'Hidden · Renamed "$customTitle"';
    }
    if (hidden) {
      return 'Hidden';
    }
    if (customTitle.isNotEmpty) {
      return 'Renamed "$customTitle"';
    }
    return '';
  }
}
