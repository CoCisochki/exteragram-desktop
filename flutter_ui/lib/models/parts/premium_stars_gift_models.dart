part of '../chat_models.dart';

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
    this.costPerYear = '',
    this.amount = 0,
    this.storeProduct = '',
  });

  factory PremiumOptionItem.fromJson(Map<String, dynamic> json) {
    return PremiumOptionItem(
      months: _parseInt(json['months']),
      duration: _parseString(json['duration']),
      discount: _parseString(json['discount']),
      costPerMonth: _parseString(json['costPerMonth']),
      costNoDiscount: _parseString(json['costNoDiscount']),
      currency: _parseString(json['currency']),
      total: _parseString(json['total']),
      botUrl: _parseString(json['botUrl']),
      costPerYear: _parseString(json['costPerYear']),
      amount: _parseInt(json['amount']),
      storeProduct: _parseString(json['storeProduct']),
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
  final String costPerYear;
  final int amount;
  final String storeProduct;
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
    this.amountNano = 0,
    this.isTon = false,
    this.peerId = 0,
    this.actorId = 0,
    this.peerTitle = '',
    this.peerType = '',
    this.giftStickerDocId = 0,
    this.msgId = 0,
    this.txKind = '',
    this.uniqueGiftTitle = '',
    this.uniqueGiftNumber = 0,
    this.paidMessagesCount = 0,
    this.subscriptionUntil = 0,
  });

  factory StarsTransactionItem.fromJson(Map<String, dynamic> json) {
    return StarsTransactionItem(
      id: _parseString(json['id']),
      title: _parseString(json['title']),
      description: _parseString(json['description']),
      date: _parseInt(json['date']),
      amount: _parseInt(json['amount']),
      incoming: _parseBool(json['in']),
      refunded: _parseBool(json['refunded']),
      pending: _parseBool(json['pending']),
      failed: _parseBool(json['failed']),
      amountNano: _parseInt(json['amountNano']),
      isTon: _parseBool(json['isTon']),
      peerId: parseUint64Id(json['peerId']),
      actorId: parseUint64Id(json['actorId']),
      peerTitle: _parseString(json['peerTitle']),
      peerType: _parseString(json['peerType']),
      giftStickerDocId: parseUint64Id(json['giftStickerDocId']),
      msgId: parseUint64Id(json['msgId']),
      txKind: _parseString(json['txKind']),
      uniqueGiftTitle: _parseString(json['uniqueGiftTitle']),
      uniqueGiftNumber: _parseInt(json['uniqueGiftNumber']),
      paidMessagesCount: _parseInt(json['paidMessagesCount']),
      subscriptionUntil: _parseInt(json['subscriptionUntil']),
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
  final int amountNano;
  final bool isTon;
  final int peerId;
  final int actorId;
  final String peerTitle;
  final String peerType;
  final int giftStickerDocId;
  final int msgId;
  final String txKind;
  final String uniqueGiftTitle;
  final int uniqueGiftNumber;
  final int paidMessagesCount;
  final int subscriptionUntil;
}

class StarsAffiliateProgramItem {
  const StarsAffiliateProgramItem({
    this.botId = 0,
    this.botName = '',
    this.botUsername = '',
    this.commissionPermille = 0,
    this.durationMonths = 0,
    this.dailyRevenuePerUser = 0.0,
    this.url = '',
    this.participants = 0,
    this.revenue = 0,
  });

  factory StarsAffiliateProgramItem.fromJson(Map<String, dynamic> json) {
    return StarsAffiliateProgramItem(
      botId: parseUint64Id(json['botId']),
      botName: _parseString(json['botName']),
      botUsername: _parseString(json['botUsername']),
      commissionPermille: _parseInt(json['commissionPermille']),
      durationMonths: _parseInt(json['durationMonths']),
      dailyRevenuePerUser: _parseDouble(json['dailyRevenuePerUser']),
      url: _parseString(json['url']),
      participants: _parseInt(json['participants']),
      revenue: _parseInt(json['revenue']),
    );
  }

  final int botId;
  final String botName;
  final String botUsername;
  final int commissionPermille;
  final int durationMonths;
  final double dailyRevenuePerUser;
  final String url;
  final int participants;
  final int revenue;
}

class SendAsPeerItem {
  const SendAsPeerItem({
    this.peerId = 0,
    this.title = '',
    this.subtitle = '',
    this.isPremiumRequired = false,
  });

  factory SendAsPeerItem.fromJson(Map<String, dynamic> json) {
    return SendAsPeerItem(
      peerId: parseUint64Id(json['peerId']),
      title: _parseString(json['title']),
      subtitle: _parseString(json['subtitle']),
      isPremiumRequired: _parseBool(json['isPremiumRequired']),
    );
  }

  final int peerId;
  final String title;
  final String subtitle;
  final bool isPremiumRequired;
}

class MessageReadParticipantItem {
  const MessageReadParticipantItem({
    this.peerId = 0,
    this.name = '',
    this.date = 0,
  });

  factory MessageReadParticipantItem.fromJson(Map<String, dynamic> json) {
    return MessageReadParticipantItem(
      peerId: parseUint64Id(json['peerId']),
      name: _parseString(json['name']),
      date: _parseInt(json['date']),
    );
  }

  final int peerId;
  final String name;
  final int date;
}

class PremiumStarsState {
  const PremiumStarsState({
    this.isPremium = false,
    this.statusText = '',
    this.monthlyAmount = 0,
    this.monthlyCurrency = '',
    this.starsBalance = 0,
    this.starsBalanceNano = 0,
    this.statsEnabled = false,
    this.usdRate = 0.0,
    this.options = const <PremiumOptionItem>[],
    this.transactions = const <StarsTransactionItem>[],
    this.loaded = false,
  });

  const PremiumStarsState.empty() : this();

  factory PremiumStarsState.fromJson(Map<String, dynamic> json) {
    final rawOpts = _parseList(json['options']);
    final rawTx = _parseList(json['transactions']);
    return PremiumStarsState(
      isPremium: _parseBool(json['isPremium']),
      statusText: _parseString(json['statusText']),
      monthlyAmount: _parseInt(json['monthlyAmount']),
      monthlyCurrency: _parseString(json['monthlyCurrency']),
      starsBalance: _parseInt(json['starsBalance']),
      starsBalanceNano: _parseInt(json['starsBalanceNano']),
      statsEnabled: _parseBool(json['statsEnabled']),
      usdRate: _parseDouble(json['usdRate']),
      options: rawOpts
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(PremiumOptionItem.fromJson)
          .toList(growable: false),
      transactions: rawTx
          .map(_parseMap)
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
  final bool statsEnabled;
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
    this.wornInStatus = false,
    this.convertStars = 0,
    this.upgradeStars = 0,
    this.modelDocId = 0,
    this.patternDocId = 0,
    this.backdropRarity = 0,
    this.modelRarityLabel = '',
    this.patternRarityLabel = '',
    this.backdropRarityLabel = '',
    this.ownerAddress = '',
    this.giftAddress = '',
    this.canExportAt = 0,
    this.starsMinOffer = 0,
    this.nanoTonMinOffer = 0,
    this.valueCurrency = '',
    this.valueAmount = 0,
    this.valueFloorAmount = 0,
    this.valueAverageAmount = 0,
    this.fromPeerId = 0,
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
      resaleTonOnly: _parseBool(json['resellTonOnly'] ?? json['resaleTonOnly']),
      canResellAt: _parseInt(json['canResellAt']),
      canTransferAt: _parseInt(json['canTransferAt']),
      craftChancePermille: _parseInt(json['craftChancePermille']),
      crafted: json['crafted'] as bool? ?? false,
      burned: json['burned'] as bool? ?? false,
      worn: json['worn'] as bool? ?? false,
      wornInStatus: _parseBool(json['wornInStatus']),
      convertStars: _parseInt(json['convertStars']),
      upgradeStars: _parseInt(json['upgradeStars']),
      modelDocId: parseUint64Id(json['modelDocId']),
      patternDocId: parseUint64Id(json['patternDocId']),
      backdropRarity: _parseInt(json['backdropRarity']),
      modelRarityLabel: _parseString(json['modelRarityLabel']),
      patternRarityLabel: _parseString(json['patternRarityLabel']),
      backdropRarityLabel: _parseString(json['backdropRarityLabel']),
      ownerAddress: _parseString(json['ownerAddress']),
      giftAddress: _parseString(json['giftAddress']),
      canExportAt: _parseInt(json['canExportAt']),
      starsMinOffer: _parseInt(json['starsMinOffer']),
      nanoTonMinOffer: parseUint64Id(json['nanoTonMinOffer']),
      valueCurrency: _parseString(json['valueCurrency']),
      valueAmount: parseUint64Id(json['valueAmount']),
      valueFloorAmount: parseUint64Id(json['valueFloorAmount']),
      valueAverageAmount: parseUint64Id(json['valueAverageAmount']),
      fromPeerId: parseUint64Id(json['fromPeerId']),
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
  final bool wornInStatus;
  final int convertStars;
  final int upgradeStars;
  final int modelDocId;
  final int patternDocId;
  final int backdropRarity;
  final String modelRarityLabel;
  final String patternRarityLabel;
  final String backdropRarityLabel;
  final String ownerAddress;
  final String giftAddress;
  final int canExportAt;
  final int starsMinOffer;
  final int nanoTonMinOffer;
  final String valueCurrency;
  final int valueAmount;
  final int valueFloorAmount;
  final int valueAverageAmount;
  final int fromPeerId;

  bool get resellTonOnly => resaleTonOnly;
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

class ChannelBoosterItem {
  const ChannelBoosterItem({
    required this.userId,
    required this.name,
    required this.date,
    required this.expires,
    this.multiplier = 0,
    this.isGift = false,
    this.isGiveaway = false,
    this.stars = 0,
  });

  factory ChannelBoosterItem.fromJson(Map<String, dynamic> json) {
    return ChannelBoosterItem(
      userId: parseUint64Id(json['userId']),
      name: _parseString(json['name']),
      date: _parseInt(json['date']),
      expires: _parseInt(json['expires']),
      multiplier: _parseInt(json['multiplier']),
      isGift: _parseBool(json['isGift']),
      isGiveaway: _parseBool(json['isGiveaway']),
      stars: _parseInt(json['stars']),
    );
  }

  final int userId;
  final String name;
  final int date;
  final int expires;
  final int multiplier;
  final bool isGift;
  final bool isGiveaway;
  final int stars;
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
    this.boosters = const <ChannelBoosterItem>[],
    this.error = '',
  });

  factory BoostsState.fromJson(Map<String, dynamic> json) {
    final rawSlots = json['slots'] as List<dynamic>? ?? const [];
    final rawBoosters = json['boosters'] as List<dynamic>? ?? const [];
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
      boosters: rawBoosters
          .whereType<Map<String, dynamic>>()
          .map(ChannelBoosterItem.fromJson)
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
  final List<ChannelBoosterItem> boosters;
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
    this.isForum = false,
    this.isSelf = false,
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
      isForum: _parseBool(json['isForum']),
      isSelf: _parseBool(json['isSelf']),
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
  final bool isForum;
  final bool isSelf;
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
      emoji: _parseString(json['emoji']),
      customId: parseUint64Id(json['customId']),
      title: _parseString(json['title']),
      isPremium: _parseBool(json['isPremium']),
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
    this.loaded = false,
    this.allowedType = '',
    this.paidEnabled = false,
    this.customAllowed = false,
    this.defaultReaction = '',
    this.defaultReactionCustomId = 0,
    this.recent = const <ReactionOptionItem>[],
    this.top = const <ReactionOptionItem>[],
    this.all = const <ReactionOptionItem>[],
  });

  const AvailableReactionsState.empty() : this();

  factory AvailableReactionsState.fromJson(Map<String, dynamic> json) {
    List<ReactionOptionItem> parseList(String key) {
      return _parseList(json[key])
          .map(_parseMap)
          .whereType<Map<String, dynamic>>()
          .map(ReactionOptionItem.fromJson)
          .toList(growable: false);
    }

    final rawDefault = json['defaultReaction'];
    var defaultReaction = '';
    var defaultReactionCustomId = 0;
    if (rawDefault is String) {
      defaultReaction = rawDefault;
    } else if (rawDefault is Map) {
      defaultReaction = _parseString(rawDefault['emoji']);
      defaultReactionCustomId = parseUint64Id(rawDefault['customId']);
    }
    if (defaultReactionCustomId == 0) {
      defaultReactionCustomId = parseUint64Id(json['defaultReactionCustomId']);
    }
    final peerId = parseUint64Id(json['peerId']);

    return AvailableReactionsState(
      peerId: peerId,
      loaded: peerId != 0,
      allowedType: _parseString(json['allowedType']),
      paidEnabled: _parseBool(json['paidEnabled']),
      customAllowed: _parseBool(json['customAllowed']),
      defaultReaction: defaultReaction,
      defaultReactionCustomId: defaultReactionCustomId,
      recent: parseList('recent'),
      top: parseList('top'),
      all: parseList('all'),
    );
  }

  final int peerId;
  final bool loaded;
  final String allowedType;
  final bool paidEnabled;
  final bool customAllowed;
  final String defaultReaction;
  final int defaultReactionCustomId;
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
    this.resaleStarsMin = 125,
    this.resaleStarsMax = 100000,
    this.resaleNanoTonMin = 1000000000,
    this.resaleNanoTonMax = 1000000000000,
    this.resaleStarsThousandths = 800,
    this.resaleNanoTonThousandths = 900,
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
      resaleStarsMin: _parseInt(json['resaleStarsMin'], 125),
      resaleStarsMax: _parseInt(json['resaleStarsMax'], 100000),
      resaleNanoTonMin: _parseInt(json['resaleNanoTonMin'], 1000000000),
      resaleNanoTonMax: _parseInt(json['resaleNanoTonMax'], 1000000000000),
      resaleStarsThousandths: _parseInt(json['resaleStarsThousandths'], 800),
      resaleNanoTonThousandths:
          _parseInt(json['resaleNanoTonThousandths'], 900),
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
  final int resaleStarsMin;
  final int resaleStarsMax;
  final int resaleNanoTonMin;
  final int resaleNanoTonMax;
  final int resaleStarsThousandths;
  final int resaleNanoTonThousandths;
}

typedef StarGiftCatalog = StarGiftCatalogItem;

