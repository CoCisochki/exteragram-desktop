part of '../native_bridge.dart';

mixin _NativeBridgeEconomy on _NativeBridgeBase {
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

  void loadStarsTransactions(String filter, String offset) =>
      _callTwoStringFn(_loadStarsTransactions, filter, offset);

  void loadAffiliatePrograms(String mode, String offset) =>
      _callTwoStringFn(_loadAffiliatePrograms, mode, offset);
}
