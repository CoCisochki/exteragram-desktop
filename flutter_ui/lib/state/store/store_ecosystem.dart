part of '../chat_store.dart';

extension ChatStoreEcosystem on ChatStore {
  void loadPremiumStars() => bridge.loadPremiumStars();

  void loadStarGifts({int peerId = 0}) {
    final target = peerId != 0 ? peerId : _session.selfId;
    if (target == 0) {
      return;
    }
    _starGiftsAppendPending.remove(target);
    _starGiftsLoadingMore.remove(target);
    bridge.loadStarGifts(target);
  }

  void loadStarGiftsPaged(
    int peerId, {
    String offset = '',
    int collectionId = 0,
    int sortFlags = 0,
  }) {
    final target = peerId != 0 ? peerId : _session.selfId;
    if (target == 0) {
      return;
    }
    if (offset.isNotEmpty) {
      _starGiftsAppendPending.add(target);
      _starGiftsLoadingMore.add(target);
      notifyListeners();
    } else {
      _starGiftsAppendPending.remove(target);
      _starGiftsLoadingMore.remove(target);
    }
    bridge.loadStarGiftsPaged(
      target,
      offset: offset,
      collectionId: collectionId,
      sortFlags: sortFlags,
    );
  }

  void loadMoreStarGifts(
    int peerId, {
    int collectionId = 0,
    int sortFlags = 0,
  }) {
    final target = peerId != 0 ? peerId : _session.selfId;
    if (target == 0 || _starGiftsLoadingMore.contains(target)) {
      return;
    }
    final nextOffset = starGiftsNextOffsetFor(target);
    if (nextOffset.isEmpty) {
      return;
    }
    loadStarGiftsPaged(
      target,
      offset: nextOffset,
      collectionId: collectionId,
      sortFlags: sortFlags,
    );
  }

  void loadProfileInfo(int peerId) {
    final target = peerId != 0 ? peerId : _session.selfId;
    if (target != 0) {
      bridge.loadPeerInfo(target);
    }
  }

  void loadCommonGroups(int peerId) {
    if (peerId != 0) {
      bridge.loadCommonGroups(peerId);
    }
  }

  void encodeQr(String text) {
    if (text.isEmpty) {
      return;
    }
    final cached = _qrCache[text];
    if (cached != null && cached.size > 0 && cached.bits.isNotEmpty) {
      return;
    }
    bridge.encodeQr(text);
  }

  void loadBoosts(int peerId) {
    if (peerId != 0) {
      bridge.loadBoosts(peerId);
    }
  }

  void applyBoost(int peerId, List<int> slots) {
    if (peerId != 0 && slots.isNotEmpty) {
      bridge.applyBoost(peerId, slots);
    }
  }

  void globalSearchTabbed(
    String tab,
    String query, {
    bool loadMore = false,
  }) {
    final trimmed = query.trim();
    if (tab == 'all' && trimmed.isEmpty) {
      _globalSearchTab = tab;
      _globalSearchQuery = trimmed;
      _globalSearchTabbedItems = const <GlobalSearchMessageItem>[];
      _globalSearchLoading = false;
      _globalSearchHasMore = false;
      _globalSearchError = '';
      _notify();
      return;
    }
    if (!loadMore) {
      _globalSearchTab = tab;
      _globalSearchQuery = trimmed;
      _globalSearchTabbedItems = const <GlobalSearchMessageItem>[];
      _globalSearchNextRate = 0;
      _globalSearchNextPeerId = 0;
      _globalSearchNextMsgId = 0;
      _globalSearchHasMore = false;
      _globalSearchError = '';
      _globalSearchLoading = true;
      _notify();
      bridge.globalSearchTabbed(tab, trimmed);
      return;
    }
    if (!_globalSearchHasMore || _globalSearchLoading) {
      return;
    }
    _globalSearchLoading = true;
    _notify();
    bridge.globalSearchTabbed(
      _globalSearchTab,
      _globalSearchQuery,
      offsetRate: _globalSearchNextRate,
      offsetPeerId: _globalSearchNextPeerId,
      offsetId: _globalSearchNextMsgId,
    );
  }

  void clearGlobalSearchTabbed() {
    _globalSearchTab = 'all';
    _globalSearchQuery = '';
    _globalSearchTabbedItems = const <GlobalSearchMessageItem>[];
    _globalSearchLoading = false;
    _globalSearchHasMore = false;
    _globalSearchNextRate = 0;
    _globalSearchNextPeerId = 0;
    _globalSearchNextMsgId = 0;
    _globalSearchError = '';
    _notify();
  }

  void exportChat(int peerId, String format, int limit) {
    if (peerId == 0) {
      return;
    }
    _exportProgress = ChatExportProgress(
      peerId: peerId,
      state: 'running',
      fetched: 0,
      total: limit,
    );
    _notify();
    bridge.exportChat(peerId, format, limit);
  }

  void cancelExportChat() {
    bridge.cancelExportChat();
  }

  void resetExportProgress() {
    _exportProgress = const ChatExportProgress.idle();
    _notify();
  }

  void openWebApp({
    required int botPeerId,
    required int chatPeerId,
    String url = '',
    String startParam = '',
    required String themeParamsJson,
  }) {
    bridge.openWebApp(botPeerId, chatPeerId, url, startParam, themeParamsJson);
  }

  void openMainWebApp({
    required int botPeerId,
    required int chatPeerId,
    String startParam = '',
    required String themeParamsJson,
  }) {
    bridge.openMainWebApp(botPeerId, chatPeerId, startParam, themeParamsJson);
  }

  void loadStarGiftCatalog() => bridge.loadStarGiftCatalog();

  void sendStarGift(
    int peerId,
    int giftId, {
    String message = '',
    bool hideName = false,
    bool includeUpgrade = false,
  }) {
    if (peerId == 0 || giftId == 0) {
      return;
    }
    bridge.sendStarGift(
      peerId,
      giftId,
      message: message,
      hideName: hideName,
      includeUpgrade: includeUpgrade,
    );
  }

  void manageStarGift(int peerId, String savedId, String action) {
    if (peerId == 0 || savedId.isEmpty || action.isEmpty) {
      return;
    }
    bridge.manageStarGift(peerId, savedId, action);
  }

  void loadWalletState() => bridge.loadWalletState();

  void walletEstimateFee(
    String destination,
    int amountNano, {
    String comment = '',
  }) {
    final dest = destination.trim();
    if (dest.isEmpty) {
      return;
    }
    bridge.walletEstimateFee(dest, amountNano, comment);
  }

  void walletSend(
    String destination,
    int amountNano, {
    String comment = '',
  }) {
    final dest = destination.trim();
    if (dest.isEmpty || amountNano <= 0) {
      return;
    }
    bridge.walletSend(dest, amountNano, comment);
  }

  void openNativeWallet() => bridge.openNativeWallet();

  void setArchiveAndMute(bool enabled) {
    _archiveAndMute = enabled;
    bridge.setArchiveAndMute(enabled);
    notifyListeners();
  }

  void loadSimilarChannels(int peerId) {
    if (peerId != 0) {
      bridge.loadSimilarChannels(peerId);
    }
  }

  void loadChannelStats(int peerId) {
    if (peerId != 0) {
      _channelStats = ChannelStatsData(peerId: peerId, loading: true);
      notifyListeners();
      bridge.loadChannelStats(peerId);
    }
  }

  void sendWebAppData(int botPeerId, String buttonText, String data) {
    if (botPeerId != 0) {
      bridge.sendWebAppData(botPeerId, buttonText, data);
    }
  }

  void openWebAppInvoice(String slug) {
    if (slug.isNotEmpty) {
      bridge.openWebAppInvoice(slug);
    }
  }

  void walletAction(Map<String, dynamic> payload) {
    bridge.walletAction(jsonEncode(payload));
  }

  void loadResaleStarGifts(
    int giftId, {
    String sortMode = 'price',
    bool starsOnly = false,
    bool tonOnly = false,
    String offset = '',
  }) {
    if (giftId == 0) {
      return;
    }
    _resaleAppendNext = offset.isNotEmpty;
    bridge.loadResaleStarGifts(
      giftId,
      sortMode,
      starsOnly: starsOnly,
      tonOnly: tonOnly,
      offset: offset,
    );
  }

  void buyResaleStarGift(
    String slug, {
    int toPeerId = 0,
    bool payTon = false,
    String message = '',
    bool showName = true,
  }) {
    if (slug.isEmpty) {
      return;
    }
    bridge.buyResaleStarGift(
      slug,
      toPeerId: toPeerId,
      payTon: payTon,
      message: message,
      showName: showName,
    );
  }

  void updateStarGiftPrice(
    String savedId,
    int amount, {
    bool isTon = false,
  }) {
    if (savedId.isEmpty) {
      return;
    }
    bridge.updateStarGiftPrice(savedId, amount, isTon: isTon);
  }

  void loadStarGiftUpgradePreview(int giftId) {
    if (giftId != 0) {
      bridge.loadStarGiftUpgradePreview(giftId);
    }
  }

  void upgradeStarGift(
    String savedId, {
    bool keepOriginalDetails = true,
    bool payStars = true,
  }) {
    if (savedId.isEmpty) {
      return;
    }
    bridge.upgradeStarGift(
      savedId,
      keepOriginalDetails: keepOriginalDetails,
      payStars: payStars,
    );
  }

  void transferStarGift(
    String savedId,
    int toPeerId, {
    bool payStars = true,
  }) {
    if (savedId.isEmpty || toPeerId == 0) {
      return;
    }
    bridge.transferStarGift(savedId, toPeerId, payStars: payStars);
  }

  void starGiftAuctionAction(Map<String, dynamic> payload) {
    bridge.starGiftAuction(jsonEncode(payload));
  }

  void starGiftOfferAction(Map<String, dynamic> payload) {
    bridge.starGiftOffer(jsonEncode(payload));
  }

  void starGiftCraftAction(Map<String, dynamic> payload) {
    bridge.starGiftCraft(jsonEncode(payload));
  }

  void starGiftCollectionsAction(Map<String, dynamic> payload) {
    bridge.starGiftCollections(jsonEncode(payload));
  }

  void wearStarGift(int collectibleId, String mode) {
    bridge.wearStarGift(collectibleId, mode);
  }

  void loadPremiumGiftOptions({int peerId = 0}) {
    bridge.loadPremiumGiftOptions(peerId: peerId);
  }

  void giftPremiumStars(
    int userId,
    int months, {
    String message = '',
  }) {
    if (userId == 0 || months <= 0) {
      return;
    }
    bridge.giftPremiumStars(userId, months, message: message);
  }

  void giftCodeAction(String slug, {bool apply = false}) {
    if (slug.isEmpty) {
      return;
    }
    bridge.giftCodeAction(slug, apply: apply);
  }

  void loadGiveawayInfo(int peerId, int msgId) {
    if (peerId != 0 && msgId != 0) {
      bridge.loadGiveawayInfo(peerId, msgId);
    }
  }

  void loadStarsOptions({int userId = 0}) {
    bridge.loadStarsOptions(userId: userId);
  }

  void loadStarsRevenue(int peerId, {bool isTon = false}) {
    if (peerId != 0) {
      bridge.loadStarsRevenue(peerId, isTon: isTon);
    }
  }

  void withdrawStarsRevenue(
    int peerId, {
    bool isTon = false,
    int amount = 0,
    String cloudPassword = '',
  }) {
    if (peerId == 0) {
      return;
    }
    bridge.withdrawStarsRevenue(
      peerId,
      isTon: isTon,
      amount: amount,
      cloudPassword: cloudPassword,
    );
  }

  void starsSubscriptionsAction(Map<String, dynamic> payload) {
    bridge.starsSubscriptions(jsonEncode(payload));
  }

  void loadStarsTransactions(String filter, {String offset = ''}) {
    final isAppend = offset.isNotEmpty;
    if (!isAppend) {
      _starsTransactionsFilter = filter;
      _starsTransactionsPage = const <StarsTransactionItem>[];
      _starsTransactionsNextOffset = '';
      _starsTransactionsAllLoaded = false;
    }
    _starsTransactionsAppend = isAppend;
    _starsTransactionsLoading = true;
    notifyListeners();
    bridge.loadStarsTransactions(filter, offset);
  }

  void loadAffiliatePrograms(String mode, {String offset = ''}) {
    final isAppend = offset.isNotEmpty;
    if (!isAppend) {
      _affiliateMode = mode;
      _affiliatePrograms = const <StarsAffiliateProgramItem>[];
    }
    _affiliateAppend = isAppend;
    _affiliateLoading = true;
    notifyListeners();
    bridge.loadAffiliatePrograms(mode, offset);
  }

  void paymentAction(Map<String, dynamic> payload) {
    bridge.paymentAction(jsonEncode(payload));
  }

  void paidReactionAction(Map<String, dynamic> payload) {
    bridge.paidReactionAction(jsonEncode(payload));
  }

  // Wave D ecosystem, navigation, privacy, and desktop controls

  void openPopoutChat(int peerId) {
    if (peerId == 0 || _popoutPeerId == peerId) {
      return;
    }
    _popoutPeerId = peerId;
    _notifyShell();
  }

  void closePopoutChat() {
    if (_popoutPeerId == 0) {
      return;
    }
    _popoutPeerId = 0;
    _notifyShell();
  }

  void loadInstantView(String url, {int hash = 0}) {
    if (url.isEmpty) {
      return;
    }
    _instantViewPage = InstantViewPage(url: url, hash: hash, loading: true);
    notifyListeners();
    bridge.loadInstantView(url, hash: hash);
  }

  void exportAction(Map<String, dynamic> payload) {
    bridge.exportAction(jsonEncode(payload));
  }

  void pasteClipboardRich() => bridge.pasteClipboardRich();

  void storageAction(Map<String, dynamic> payload) {
    bridge.storageAction(jsonEncode(payload));
  }

  void proxyAction(Map<String, dynamic> payload) {
    bridge.proxyAction(jsonEncode(payload));
  }

  void setAutoLock(int seconds) {
    bridge.setAutoLock(seconds);
  }

  void cloudPasswordExtra(Map<String, dynamic> payload) {
    bridge.cloudPasswordExtra(jsonEncode(payload));
  }

  void loadWebsites() => bridge.loadWebsites();

  void terminateWebsite(int hash, {bool blockBot = false}) {
    if (hash != 0) {
      bridge.terminateWebsite(hash, blockBot: blockBot);
    }
  }

  void sensitiveContentAction(int action, {bool enabled = false}) {
    bridge.sensitiveContentAction(action, enabled: enabled);
  }

  void globalPrivacyAction(Map<String, dynamic> payload) {
    bridge.globalPrivacyAction(jsonEncode(payload));
  }

  void passkeysAction(Map<String, dynamic> payload) {
    bridge.passkeysAction(jsonEncode(payload));
  }

  void businessAction(Map<String, dynamic> payload) {
    bridge.businessAction(jsonEncode(payload));
  }

  void toggleBusinessFolderTags(bool enabled) {
    businessAction(<String, dynamic>{
      'action': 'toggle_folder_tags',
      'enabled': enabled,
    });
  }

  void spellcheckAction(Map<String, dynamic> payload) {
    bridge.spellcheckAction(jsonEncode(payload));
  }

  void hotkeysAction(Map<String, dynamic> payload) {
    bridge.hotkeysAction(jsonEncode(payload));
  }

  void ayuDbAction(Map<String, dynamic> payload) {
    bridge.ayuDbAction(jsonEncode(payload));
  }

  void setDownloadBoost(int level) {
    bridge.setDownloadBoost(level.clamp(0, 2));
  }

  void pickSavePath(int requestId, {String suggestedName = ''}) {
    bridge.pickSavePath(requestId, suggestedName: suggestedName);
  }

  void saveMediaToPath(int peerId, int msgId, String destPath) {
    if (peerId != 0 && msgId != 0 && destPath.isNotEmpty) {
      bridge.saveMediaToPath(peerId, msgId, destPath);
    }
  }

  void readTextFile(int requestId, String path) {
    if (path.isNotEmpty) {
      bridge.readTextFile(requestId, path);
    }
  }

  void writeTextFile(int requestId, String path, String content) {
    if (path.isNotEmpty) {
      bridge.writeTextFile(requestId, path, content);
    }
  }
}
