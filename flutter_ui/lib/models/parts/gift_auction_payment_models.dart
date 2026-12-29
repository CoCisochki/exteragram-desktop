part of '../chat_models.dart';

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
    this.expired = false,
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
      expired: _parseBool(json['expired']),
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
  final bool expired;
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

