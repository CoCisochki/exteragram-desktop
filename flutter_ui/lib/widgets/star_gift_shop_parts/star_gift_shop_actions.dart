part of '../star_gift_shop_modal.dart';

extension _StarGiftShopActions on _StarGiftShopModalState {
  void _onShopBridgeEvent(BridgeJsonEvent event) {
    if (!mounted) {
      return;
    }
    switch (event.kind) {
      case 'star_gifts':
        final pid = parseUint64Id(event.payload['peerId']);
        if (pid == widget.store.session.selfId && _myGiftsFetching) {
          _myGiftsFetchTimer?.cancel();
          _setState(() => _myGiftsFetching = false);
        }
        break;
      case 'resale_star_gifts':
        if (_resaleFetching) {
          _resaleFetchTimer?.cancel();
          _setState(() => _resaleFetching = false);
        }
        break;
      case 'star_gift_auctions':
        if (_auctionsFetching) {
          _auctionsFetchTimer?.cancel();
          _setState(() => _auctionsFetching = false);
        }
        break;
      case 'global_search_results':
        if (_recipientSearchFetching) {
          _recipientSearchTimer?.cancel();
          _setState(() => _recipientSearchFetching = false);
        }
        break;
    }
  }

  void _onSendResult() {
    final res = widget.store.starGiftSendResultNotifier.value;
    if (!mounted || res == null || res.seq <= _lastSeenSendSeq) {
      return;
    }
    _lastSeenSendSeq = res.seq;
    if (!_sending) {
      return;
    }
    if (res.ok) {
      GiftCelebrationOverlay.show(context);
      _setState(() {
        _sending = false;
        _sendError = '';
      });
      widget.store.loadPremiumStars();
      if (_recipientPeerId != 0) {
        widget.store.loadStarGifts(peerId: _recipientPeerId);
      }
      Navigator.of(context).pop();
    } else {
      _setState(() {
        _sending = false;
        _sendError =
            res.error.isNotEmpty ? res.error : 'Unable to send Star Gift';
      });
    }
  }

  void _onGiftActionResult() {
    final res = widget.store.starGiftActionNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq <= _lastGiftActionSeq) {
      return;
    }
    _lastGiftActionSeq = seq;
    final ok = res['ok'] as bool? ?? false;
    final err = res['error'] as String? ?? '';
    final action = res['action'] as String? ?? '';
    if (ok && (action == 'buy_resale' || action == 'transfer')) {
      GiftCelebrationOverlay.show(context);
    }
    _setState(() {
      _actionBusy = false;
      if (ok) {
        _actionError = '';
        if (_selectedResaleGift != null) {
          _selectedResaleGift = null;
          _loadResaleForCurrentModel();
        }
        if (_selectedOwnedGift != null && action == 'transfer') {
          _selectedOwnedGift = null;
          final selfId = widget.store.session.selfId;
          if (selfId != 0) {
            widget.store.loadStarGifts(peerId: selfId);
          }
        }
        if (_selectedAuction != null) {
          widget.store.starGiftAuctionAction(<String, dynamic>{
            'action': 'load_state',
            'giftId': _selectedAuction!.giftId.toString(),
            'slug': _selectedAuction!.slug,
          });
        }
      } else {
        _actionError = err.isNotEmpty ? err : 'Action failed';
      }
    });
  }

  void _onTabChanged(_ShopTab next) {
    _setState(() {
      _tab = next;
      _selectedGift = null;
      _selectedOwnedGift = null;
      _selectedResaleGift = null;
      _selectedAuction = null;
      _pickingRecipient = false;
      _actionError = '';
    });
    _countdownTimer?.cancel();
    if (next != _ShopTab.catalog) {
      _catalogScrimProgress.value = 0.0;
    }
    if (next == _ShopTab.myGifts) {
      final selfId = widget.store.session.selfId;
      if (!_myGiftsLoaded && selfId != 0) {
        _myGiftsLoaded = true;
        _startMyGiftsFetch(selfId);
      }
    } else if (next == _ShopTab.marketplace) {
      _ensureResaleLoaded();
    } else if (next == _ShopTab.auctions) {
      _startAuctionsFetch();
    }
  }

  void _startMyGiftsFetch(int selfId) {
    if (selfId == 0) {
      return;
    }
    _myGiftsFetchTimer?.cancel();
    _setState(() => _myGiftsFetching = true);
    widget.store.loadStarGifts(peerId: selfId);
    _myGiftsFetchTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _myGiftsFetching) {
        _setState(() => _myGiftsFetching = false);
      }
    });
  }

  void _startAuctionsFetch() {
    _auctionsFetchTimer?.cancel();
    _setState(() => _auctionsFetching = true);
    widget.store.starGiftAuctionAction(
      const <String, dynamic>{'action': 'load_active'},
    );
    _auctionsFetchTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _auctionsFetching) {
        _setState(() => _auctionsFetching = false);
      }
    });
  }

  void _ensureResaleLoaded() {
    if (_resaleModelGiftId == 0) {
      final catalog = widget.store.starGiftCatalog;
      final withResell =
          catalog.where((g) => g.resellCount > 0).toList(growable: false);
      final withMinStars = catalog
          .where((g) => g.resellMinStars > 0)
          .toList(growable: false);
      final limited = catalog.where((g) => g.limited).toList(growable: false);
      final list = withResell.isNotEmpty
          ? withResell
          : (withMinStars.isNotEmpty
              ? withMinStars
              : (limited.isNotEmpty ? limited : catalog));
      if (list.isNotEmpty) {
        _resaleModelGiftId = list.first.id;
      }
    }
    if (_resaleModelGiftId != 0) {
      _loadResaleForCurrentModel();
    }
  }

  void _loadResaleForCurrentModel({String offset = ''}) {
    if (_resaleModelGiftId == 0) {
      return;
    }
    if (offset.isEmpty) {
      _resaleFetchTimer?.cancel();
      _setState(() => _resaleFetching = true);
      _resaleFetchTimer = Timer(const Duration(seconds: 5), () {
        if (mounted && _resaleFetching) {
          _setState(() => _resaleFetching = false);
        }
      });
    }
    widget.store.loadResaleStarGifts(
      _resaleModelGiftId,
      sortMode: _resaleSort == _ResaleSort.price ? 'price' : 'num',
      starsOnly: _resaleCurrency == _ResaleCurrency.stars,
      tonOnly: _resaleCurrency == _ResaleCurrency.ton,
      offset: offset,
    );
  }

  void _openAuctionDetail(StarGiftAuctionState auction) {
    _countdownTimer?.cancel();
    _setState(() {
      _selectedAuction = auction;
      _actionError = '';
      _bidAmountCtrl.text =
          auction.minBidStars > 0 ? auction.minBidStars.toString() : '';
    });
    widget.store.starGiftAuctionAction(<String, dynamic>{
      'action': 'load_state',
      'giftId': auction.giftId.toString(),
      'slug': auction.slug,
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (!_tickerEnabled) {
        return;
      }
      _setState(() {});
    });
  }

  void _selectGift(StarGiftCatalogItem gift) {
    if (gift.isAuction) {
      _onTabChanged(_ShopTab.auctions);
      return;
    }
    if (gift.soldOut) {
      if (gift.resellCount > 0) {
        _setState(() {
          _resaleModelGiftId = gift.id;
          _tab = _ShopTab.marketplace;
          _selectedGift = null;
          _actionError = '';
        });
        _loadResaleForCurrentModel();
      }
      return;
    }
    _setState(() {
      _selectedGift = gift;
      _captionCtrl.clear();
      _hideName = false;
      _includeUpgrade = false;
      _sending = false;
      _sendError = '';
    });
  }

  void _navigateBack() {
    if (_sending || _actionBusy) {
      return;
    }
    if (_pickingRecipient) {
      if (widget.peerId == 0 &&
          _selectedOwnedGift == null &&
          _selectedGift == null &&
          _selectedResaleGift == null &&
          _selectedAuction == null) {
        Navigator.of(context).pop();
      } else {
        _setState(() {
          _pickingRecipient = false;
          _showPeerSearch = false;
          _peerSearchCtrl.clear();
        });
      }
      return;
    }
    _setState(() {
      if (_selectedGift != null) {
        _selectedGift = null;
        _sendError = '';
      } else if (_selectedOwnedGift != null) {
        _selectedOwnedGift = null;
        _actionError = '';
      } else if (_selectedResaleGift != null) {
        _selectedResaleGift = null;
        _actionError = '';
      } else if (_selectedAuction != null) {
        _selectedAuction = null;
        _countdownTimer?.cancel();
        _actionError = '';
      } else if (widget.peerId == 0) {
        _pickingRecipient = true;
      }
    });
  }

  void _submitSend() {
    final gift = _selectedGift;
    final pid = _recipientPeerId;
    if (gift == null || pid == 0 || gift.id == 0 || _sending) {
      return;
    }
    _setState(() {
      _sending = true;
      _sendError = '';
    });
    widget.store.sendStarGift(
      pid,
      gift.id,
      message: _captionCtrl.text.trim(),
      hideName: _hideName,
      includeUpgrade: _includeUpgrade && gift.upgradeStars > 0,
    );
  }

  String _recipientLabel() {
    if (_recipientPeerId == 0 ||
        _recipientPeerId == widget.store.session.selfId) {
      return 'Yourself';
    }
    if (_recipientTitle.isNotEmpty) {
      return _recipientTitle;
    }
    for (final d in widget.store.dialogs) {
      if (d.peerId == _recipientPeerId) {
        return d.title;
      }
    }
    return 'Peer $_recipientPeerId';
  }

  String _headerTitle() {
    if (_pickingRecipient) {
      return 'Choose Recipient';
    }
    if (_selectedGift != null) {
      final gt = _selectedGift!.title.trim();
      return gt.isNotEmpty ? gt : 'Send Star Gift';
    }
    if (_selectedOwnedGift != null) {
      final g = _selectedOwnedGift!;
      final n = g.num > 0 ? g.num : g.number;
      return n > 0 ? '${g.title} #${formatGroupedInt(n)}' : g.title;
    }
    if (_selectedResaleGift != null) {
      final g = _selectedResaleGift!;
      final n = g.num > 0 ? g.num : g.number;
      return n > 0 ? '${g.title} #${formatGroupedInt(n)}' : g.title;
    }
    if (_selectedAuction != null) {
      return _selectedAuction!.title.isNotEmpty
          ? _selectedAuction!.title
          : 'Live Auction';
    }
    return 'Star Gifts';
  }
}
