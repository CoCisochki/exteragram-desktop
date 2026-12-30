part of '../chat_store.dart';

extension ChatStoreEventsEconomy on ChatStore {
  bool _handleEconomyEvent(BridgeJsonEvent event) {
    switch (event.kind) {
      case 'premium_stars_state':
        _premiumStars = PremiumStarsState.fromJson(event.payload);
        _emitListeners();
        break;
      case 'star_gifts':
        final pid = parseUint64Id(event.payload['peerId']);
        final raw = event.payload['gifts'] as List<dynamic>? ?? const [];
        final parsedGifts = raw
            .whereType<Map<String, dynamic>>()
            .map(StarGiftItem.fromJson)
            .toList(growable: false);
        final wasAppendPending = _starGiftsAppendPending.remove(pid);
        _starGiftsLoadingMore.remove(pid);
        final append = event.payload['append'] as bool? ?? wasAppendPending;
        final nextOffset = event.payload['nextOffset'] as String? ?? '';
        final err = event.payload['error'] as String? ?? '';
        final count = (event.payload['count'] as num?)?.toInt() ?? 0;
        if (append) {
          if (err.isEmpty || parsedGifts.isNotEmpty) {
            final existing = _starGifts[pid] ?? const <StarGiftItem>[];
            final seen = <String>{
              for (final g in existing) ChatStore._starGiftDedupKey(g),
            };
            final merged = <StarGiftItem>[...existing];
            for (final g in parsedGifts) {
              if (seen.add(ChatStore._starGiftDedupKey(g))) {
                merged.add(g);
              }
            }
            _starGifts[pid] = List<StarGiftItem>.unmodifiable(merged);
          }
          if (err.isEmpty) {
            _starGiftsNextOffset[pid] = nextOffset;
          }
        } else {
          _starGifts[pid] = parsedGifts;
          _starGiftsNextOffset[pid] = nextOffset;
        }
        if (count > 0 || !append) {
          _starGiftsTotalCount[pid] = count;
        }
        _notifyPeerInfo();
        break;
      case 'boosts_state':
        final bs = BoostsState.fromJson(event.payload);
        if (bs.peerId != 0) {
          _boostsByPeer[bs.peerId] = bs;
          _notifyPeerInfo();
        }
        break;
      case 'star_gift_catalog':
        final raw = event.payload['gifts'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final catalogDefaults = <String, dynamic>{
          for (final k in const <String>[
            'resaleStarsMin',
            'resaleStarsMax',
            'resaleNanoTonMin',
            'resaleNanoTonMax',
            'resaleStarsThousandths',
            'resaleNanoTonThousandths',
          ])
            if (event.payload.containsKey(k)) k: event.payload[k],
        };
        _starGiftCatalog = raw
            .whereType<Map<String, dynamic>>()
            .map(
              (item) => StarGiftCatalogItem.fromJson(
                catalogDefaults.isEmpty
                    ? item
                    : <String, dynamic>{...catalogDefaults, ...item},
              ),
            )
            .toList(growable: false);
        _emitListeners();
        break;
      case 'star_gift_sent':
      case 'star_gift_send_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final peerId = parseUint64Id(event.payload['peerId']);
        final giftId = parseUint64Id(event.payload['giftId']);
        final err = event.payload['error'] as String? ?? '';
        final res = (
          ok: ok,
          peerId: peerId,
          giftId: giftId,
          error: err,
          seq: (_lastGiftSendResult?.seq ?? 0) + 1,
        );
        _lastGiftSendResult = res;
        starGiftSendResultNotifier.value = res;
        if (ok) {
          showToast('Gift sent');
          if (peerId != 0) {
            bridge.loadStarGifts(peerId);
          }
          bridge.loadPremiumStars();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        _emitListeners();
        break;
      case 'star_gift_managed':
      case 'star_gift_manage_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final peerId = parseUint64Id(event.payload['peerId']);
        final err = event.payload['error'] as String? ?? '';
        if (ok) {
          if (peerId != 0) {
            bridge.loadStarGifts(peerId);
          }
          bridge.loadPremiumStars();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        _emitListeners();
        break;
      case 'wallet_state':
        _walletState = WalletState.fromJson(event.payload);
        if (_walletState.fiatCurrency.toUpperCase() == 'USD' &&
            _walletState.tonUsdRate > 0) {
          CurrencyConverterService.instance.tonUsd = _walletState.tonUsdRate;
        }
        _emitListeners();
        break;
      case 'wallet_fee_estimate':
        final err = event.payload['error']?.toString() ?? '';
        final ok = event.payload['ok'] is bool
            ? event.payload['ok'] as bool
            : err.isEmpty;
        final feeNano = parseUint64Id(event.payload['feeNano']);
        _walletFeeEstimate = (
          ok: ok,
          feeNano: feeNano,
          error: err,
          seq: (_walletFeeEstimate?.seq ?? 0) + 1,
        );
        _emitListeners();
        break;
      case 'wallet_send_result':
        final ok = event.payload['ok'] == true;
        final hash = event.payload['hash']?.toString() ?? '';
        final err = event.payload['error']?.toString() ?? '';
        _walletSendResult = (
          ok: ok,
          hash: hash,
          error: err,
          seq: (_walletSendResult?.seq ?? 0) + 1,
        );
        if (ok) {
          showToast('TON sent');
          bridge.loadWalletState();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        _emitListeners();
        break;
      case 'wallet_wordlist':
        final rawWordsCandidate = event.payload['words'] ??
            event.payload['suggestions'] ??
            event.payload['list'];
        final rawWords =
            rawWordsCandidate is List ? rawWordsCandidate : const <dynamic>[];
        _walletWordSuggestions = rawWords
            .map((e) => e.toString())
            .where((s) => s.isNotEmpty)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'wallet_phrase':
        final rawPhraseCandidate =
            event.payload['words'] ?? event.payload['phrase'];
        final rawPhrase =
            rawPhraseCandidate is List ? rawPhraseCandidate : const <dynamic>[];
        if (rawPhrase.isNotEmpty) {
          _walletRevealedPhrase = rawPhrase
              .map((e) => e.toString())
              .where((s) => s.isNotEmpty)
              .toList(growable: false);
        } else {
          final phraseStr = event.payload['phrase'] as String? ?? '';
          _walletRevealedPhrase = phraseStr.trim().isEmpty
              ? const <String>[]
              : phraseStr.trim().split(RegExp(r'\s+')).toList(growable: false);
        }
        _emitListeners();
        break;
      case 'wallet_staking':
        _walletStakingInfo = WalletStakingInfo.fromJson(event.payload);
        _emitListeners();
        break;
      case 'wallet_onramp_url':
        _walletOnrampUrl = event.payload['url'] as String? ?? '';
        _emitListeners();
        break;
      case 'wallet_action_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        walletActionResultNotifier.value = <String, dynamic>{
          ...event.payload,
          'seq': ++_walletActionSeq,
        };
        if (ok) {
          bridge.loadWalletState();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        _emitListeners();
        break;
      case 'resale_star_gifts':
        final rawResale = event.payload['gifts'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final parsedResale = rawResale
            .whereType<Map<String, dynamic>>()
            .map(StarGiftItem.fromJson)
            .toList(growable: false);
        final appendResale =
            event.payload['append'] as bool? ?? _resaleAppendNext;
        _resaleAppendNext = false;
        if (appendResale && _resaleStarGifts.isNotEmpty) {
          _resaleStarGifts = <StarGiftItem>[
            ..._resaleStarGifts,
            ...parsedResale,
          ];
        } else {
          _resaleStarGifts = parsedResale;
        }
        final nextOffset = event.payload['nextOffset'] as String? ?? '';
        _resaleStarGiftsNextOffset = nextOffset;
        _resaleStarGiftsHasMore =
            event.payload['hasMore'] as bool? ?? nextOffset.isNotEmpty;
        _emitListeners();
        break;
      case 'star_gift_upgrade_preview':
        _starGiftUpgradePreview =
            StarGiftUpgradePreview.fromJson(event.payload);
        _emitListeners();
        break;
      case 'star_gift_auctions':
        final rawAuctions = event.payload['auctions'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _activeStarGiftAuctions = rawAuctions
            .whereType<Map<String, dynamic>>()
            .map(StarGiftAuctionState.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'star_gift_auction_state':
        _starGiftAuctionState = StarGiftAuctionState.fromJson(event.payload);
        _emitListeners();
        break;
      case 'star_gift_craft_eligible':
        final rawCraft = event.payload['gifts'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _craftEligibleGifts = rawCraft
            .whereType<Map<String, dynamic>>()
            .map(StarGiftItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'star_gift_collections':
        final peerId = parseUint64Id(event.payload['peerId']);
        final rawCols = event.payload['collections'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final cols = rawCols
            .whereType<Map<String, dynamic>>()
            .map(StarGiftCollectionItem.fromJson)
            .toList(growable: false);
        _starGiftCollections[peerId] = cols;
        _emitListeners();
        break;
      case 'star_gift_action_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final peerId = parseUint64Id(event.payload['peerId']);
        final err = event.payload['error'] as String? ?? '';
        starGiftActionNotifier.value = <String, dynamic>{
          ...event.payload,
          'seq': ++_starGiftActionSeq,
        };
        if (ok) {
          if (peerId != 0) {
            bridge.loadStarGifts(peerId);
          }
          bridge.loadPremiumStars();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        _emitListeners();
        break;
      case 'premium_gift_options':
        final rawPremOpts = event.payload['options'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _premiumGiftOptions = rawPremOpts
            .whereType<Map<String, dynamic>>()
            .map(PremiumGiftOptionItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'gift_code_info':
        _giftCodeInfo = GiftCodeInfo.fromJson(event.payload);
        _emitListeners();
        break;
      case 'giveaway_info':
        _giveawayInfo = GiveawayInfoData.fromJson(event.payload);
        _emitListeners();
        break;
      case 'stars_options':
        final rawTopup = event.payload['topupOptions'] as List<dynamic>? ??
            event.payload['topup'] as List<dynamic>?;
        final rawGiftOpts = event.payload['giftOptions'] as List<dynamic>? ??
            event.payload['gift'] as List<dynamic>?;
        if (rawTopup != null) {
          _starsTopupOptions = rawTopup
              .whereType<Map<String, dynamic>>()
              .map(StarsOptionItem.fromJson)
              .toList(growable: false);
        }
        if (rawGiftOpts != null) {
          _starsGiftOptions = rawGiftOpts
              .whereType<Map<String, dynamic>>()
              .map(StarsOptionItem.fromJson)
              .toList(growable: false);
        }
        final rawOpts = event.payload['options'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>?;
        if (rawOpts != null) {
          final parsed = rawOpts
              .whereType<Map<String, dynamic>>()
              .map(StarsOptionItem.fromJson)
              .toList(growable: false);
          final isGiftPayload = event.payload['isGift'] as bool? ??
              (event.payload['mode'] as String? ?? '') == 'gift';
          if (isGiftPayload) {
            _starsGiftOptions = parsed;
          } else if (rawTopup == null && rawGiftOpts == null) {
            final gifts = parsed.where((o) => o.isGift).toList(growable: false);
            final topups =
                parsed.where((o) => !o.isGift).toList(growable: false);
            if (gifts.isNotEmpty) {
              _starsGiftOptions = gifts;
            }
            if (topups.isNotEmpty || gifts.isEmpty) {
              _starsTopupOptions = topups;
            }
          }
        }
        _emitListeners();
        break;
      case 'stars_revenue_stats':
        _starsRevenueStats = StarsRevenueStatsData.fromJson(event.payload);
        _emitListeners();
        break;
      case 'stars_withdrawal_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final peerId = parseUint64Id(event.payload['peerId']);
        final isTon = event.payload['isTon'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        starsWithdrawalNotifier.value = <String, dynamic>{
          ...event.payload,
          'seq': ++_starsWithdrawalSeq,
        };
        if (ok && peerId != 0) {
          bridge.loadStarsRevenue(peerId, isTon: isTon);
        } else if (!ok && err.isNotEmpty) {
          showToast(err);
        }
        _emitListeners();
        break;
      case 'stars_subscriptions':
        final rawSubs = event.payload['subscriptions'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        _starsSubscriptions = rawSubs
            .whereType<Map<String, dynamic>>()
            .map(StarSubscriptionItem.fromJson)
            .toList(growable: false);
        _emitListeners();
        break;
      case 'stars_transactions_page':
        final filter = event.payload['filter'] as String? ?? '';
        if (filter.isNotEmpty &&
            _starsTransactionsFilter.isNotEmpty &&
            filter != _starsTransactionsFilter) {
          break;
        }
        if (filter.isNotEmpty) {
          _starsTransactionsFilter = filter;
        }
        final isAppend = event.payload.containsKey('offset')
            ? (event.payload['offset'] as String? ?? '').isNotEmpty
            : _starsTransactionsAppend;
        final rawTx = event.payload['transactions'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final parsed = rawTx
            .whereType<Map<String, dynamic>>()
            .map(StarsTransactionItem.fromJson)
            .toList(growable: false);
        _starsTransactionsPage = isAppend
            ? <StarsTransactionItem>[..._starsTransactionsPage, ...parsed]
            : parsed;
        final nextOffset = event.payload['nextOffset'] as String? ?? '';
        _starsTransactionsNextOffset = nextOffset;
        _starsTransactionsAllLoaded = event.payload.containsKey('allLoaded')
            ? (event.payload['allLoaded'] as bool? ?? nextOffset.isEmpty)
            : nextOffset.isEmpty;
        _starsTransactionsLoading = false;
        _starsTransactionsAppend = false;
        final txErr = event.payload['error'] as String? ?? '';
        if (txErr.isNotEmpty) {
          showToast(txErr);
        }
        _emitListeners();
        break;
      case 'stars_affiliate_programs':
        final mode = event.payload['mode'] as String? ?? '';
        if (mode.isNotEmpty &&
            _affiliateMode.isNotEmpty &&
            mode != _affiliateMode) {
          break;
        }
        if (mode.isNotEmpty) {
          _affiliateMode = mode;
        }
        final isAppend = event.payload.containsKey('offset')
            ? (event.payload['offset'] as String? ?? '').isNotEmpty
            : _affiliateAppend;
        final rawPrograms = event.payload['programs'] as List<dynamic>? ??
            event.payload['items'] as List<dynamic>? ??
            const [];
        final parsed = rawPrograms
            .whereType<Map<String, dynamic>>()
            .map(StarsAffiliateProgramItem.fromJson)
            .toList(growable: false);
        _affiliatePrograms = isAppend
            ? <StarsAffiliateProgramItem>[..._affiliatePrograms, ...parsed]
            : parsed;
        _affiliateLoading = false;
        _affiliateAppend = false;
        final affOk = event.payload['ok'] as bool? ?? true;
        final affErr = event.payload['error'] as String? ?? '';
        if (!affOk && affErr.isNotEmpty) {
          showToast(affErr);
        }
        _emitListeners();
        break;
      case 'payment_form':
        _paymentForm = PaymentFormData.fromJson(event.payload);
        _emitListeners();
        break;
      case 'payment_receipt':
        _paymentReceipt = PaymentReceiptData.fromJson(event.payload);
        _emitListeners();
        break;
      case 'economy_action_result':
        final ok = event.payload['ok'] as bool? ?? false;
        final err = event.payload['error'] as String? ?? '';
        economyActionNotifier.value = <String, dynamic>{
          ...event.payload,
          'seq': ++_economyActionSeq,
        };
        if (ok) {
          bridge.loadPremiumStars();
        } else if (err.isNotEmpty) {
          showToast(err);
        }
        _emitListeners();
        break;
      default:
        return false;
    }
    return true;
  }

  UniqueGiftValueInfo? uniqueGiftValueFor(String slug) =>
      _uniqueGiftValueCache[slug.trim()];

  void requestUniqueGiftValueInfo(String slug) {
    final key = slug.trim();
    if (key.isEmpty) {
      return;
    }
    bridge.messageExtraAction(<String, dynamic>{
      'action': 'get_unique_gift_value_info',
      'arg1': key,
    });
  }

  List<String> get gifTrendingEmojis => _gifTrendingEmojis;

  PremiumStarsState get premiumStars => _premiumStars;

  List<StarGiftItem> starGiftsFor(int peerId) =>
      _starGifts[peerId] ?? const <StarGiftItem>[];

  String starGiftsNextOffsetFor(int peerId) =>
      _starGiftsNextOffset[peerId] ?? '';

  bool hasMoreStarGiftsFor(int peerId) =>
      starGiftsNextOffsetFor(peerId).isNotEmpty;

  int starGiftsTotalCountFor(int peerId) =>
      _starGiftsTotalCount[peerId] ?? (_starGifts[peerId]?.length ?? 0);

  bool starGiftsLoadingMoreFor(int peerId) =>
      _starGiftsLoadingMore.contains(peerId);

  List<StarGiftCatalogItem> get starGiftCatalog => _starGiftCatalog;

  ({bool ok, int peerId, int giftId, String error, int seq})?
      get lastGiftSendResult => _lastGiftSendResult;

  WalletState get walletState => _walletState;

  ({bool ok, int feeNano, String error, int seq})? get walletFeeEstimate =>
      _walletFeeEstimate;

  ({bool ok, String hash, String error, int seq})? get walletSendResult =>
      _walletSendResult;

  List<String> get walletWordSuggestions => _walletWordSuggestions;

  List<String> get walletRevealedPhrase => _walletRevealedPhrase;

  WalletStakingInfo? get walletStakingInfo => _walletStakingInfo;

  String get walletOnrampUrl => _walletOnrampUrl;

  List<StarGiftItem> get resaleStarGifts => _resaleStarGifts;

  bool get resaleStarGiftsHasMore => _resaleStarGiftsHasMore;

  String get resaleStarGiftsNextOffset => _resaleStarGiftsNextOffset;

  StarGiftUpgradePreview? get starGiftUpgradePreview => _starGiftUpgradePreview;

  List<StarGiftAuctionState> get activeStarGiftAuctions =>
      _activeStarGiftAuctions;

  StarGiftAuctionState? get starGiftAuctionState => _starGiftAuctionState;

  List<StarGiftItem> get craftEligibleGifts => _craftEligibleGifts;

  List<StarGiftCollectionItem> starGiftCollectionsFor(int peerId) =>
      _starGiftCollections[peerId] ?? const <StarGiftCollectionItem>[];

  List<PremiumGiftOptionItem> get premiumGiftOptions => _premiumGiftOptions;

  GiftCodeInfo? get giftCodeInfo => _giftCodeInfo;

  GiveawayInfoData? get giveawayInfo => _giveawayInfo;

  List<StarsOptionItem> get starsTopupOptions => _starsTopupOptions;

  List<StarsOptionItem> get starsGiftOptions => _starsGiftOptions;

  StarsRevenueStatsData? get starsRevenueStats => _starsRevenueStats;

  List<StarSubscriptionItem> get starsSubscriptions => _starsSubscriptions;

  List<StarsTransactionItem> get starsTransactionsPage =>
      _starsTransactionsPage;

  String get starsTransactionsFilter => _starsTransactionsFilter;

  String get starsTransactionsNextOffset => _starsTransactionsNextOffset;

  bool get starsTransactionsAllLoaded => _starsTransactionsAllLoaded;

  bool get starsTransactionsLoading => _starsTransactionsLoading;

  List<StarsAffiliateProgramItem> get affiliatePrograms => _affiliatePrograms;

  String get affiliateMode => _affiliateMode;

  bool get affiliateLoading => _affiliateLoading;

  PaymentFormData? get paymentForm => _paymentForm;

  PaymentReceiptData? get paymentReceipt => _paymentReceipt;

  BoostsState? boostsFor(int peerId) => _boostsByPeer[peerId];

  void refreshCurrencyRates() {
    final isUsd = _walletState.fiatCurrency.toUpperCase() == 'USD';
    final rate = isUsd ? _walletState.tonUsdRate : 0.0;
    CurrencyConverterService.instance.ensureFresh(
      tonUsd: rate > 0 ? rate : null,
      force: true,
    );
  }
}
