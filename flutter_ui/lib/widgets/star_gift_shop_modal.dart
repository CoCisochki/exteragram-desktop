import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge/native_bridge.dart';
import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'animated_media_frame.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'gift_visual_helpers.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'settings/premium_3d_hero.dart'
    show StarParticleMode, TelegramStarParticlesWidget;
import 'solar_icon.dart';
import 'star_gift_detail_modal.dart';

const Color _kStarGold = Color(0xFFF5B73E);
const Color _kStarPillDark = Color(0xFF2B2418);
const Color _kTonBlue = Color(0xFF3390EC);

Future<void> showSendStarGiftModal(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  String? peerTitle,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close Star Gifts shop',
    barrierColor: Colors.black.withValues(alpha: 0.62),
    builder: (dialogCtx) => _StarGiftShopModal(
      store: store,
      peerId: peerId,
      peerTitle: peerTitle,
    ),
  );
}

enum _ShopTab { catalog, myGifts, marketplace, auctions }

enum _ResaleSort { price, num }

enum _ResaleCurrency { all, stars, ton }

class _StarGiftShopModal extends StatefulWidget {
  const _StarGiftShopModal({
    required this.store,
    required this.peerId,
    this.peerTitle,
  });

  final ChatStore store;
  final int peerId;
  final String? peerTitle;

  @override
  State<_StarGiftShopModal> createState() => _StarGiftShopModalState();
}

class _StarGiftShopModalState extends State<_StarGiftShopModal> {
  final TextEditingController _captionCtrl = TextEditingController();
  final TextEditingController _resaleMsgCtrl = TextEditingController();
  final TextEditingController _bidAmountCtrl = TextEditingController();
  final TextEditingController _bidMsgCtrl = TextEditingController();
  final TextEditingController _peerSearchCtrl = TextEditingController();
  final FocusNode _dialogFocus = FocusNode();
  final ValueNotifier<double> _catalogScrimProgress =
      ValueNotifier<double>(0.0);

  _ShopTab _tab = _ShopTab.catalog;

  // Recipient override (for Catalog send, Resale buy, Auction bid)
  int _recipientPeerId = 0;
  String _recipientTitle = '';
  bool _pickingRecipient = false;
  bool _showPeerSearch = false;

  // Catalog send sheet
  StarGiftCatalogItem? _selectedGift;
  bool _hideName = false;
  bool _includeUpgrade = false;
  bool _sending = false;
  String _sendError = '';
  int _lastSeenSendSeq = 0;

  // Marketplace resale
  int _resaleModelGiftId = 0;
  bool _resaleAutoLoadPending = false;
  _ResaleSort _resaleSort = _ResaleSort.price;
  _ResaleCurrency _resaleCurrency = _ResaleCurrency.all;
  StarGiftItem? _selectedResaleGift;
  bool _resalePayTon = false;
  bool _resaleShowName = true;

  // Auctions
  StarGiftAuctionState? _selectedAuction;
  bool _bidHideName = false;
  Timer? _countdownTimer;

  // My Gifts (transfer owned collectible)
  StarGiftItem? _selectedOwnedGift;
  bool _transferPayStars = true;
  bool _myGiftsLoaded = false;
  bool _myGiftsFetching = false;
  bool _resaleFetching = false;
  bool _auctionsFetching = false;
  bool _recipientSearchFetching = false;
  StreamSubscription<BridgeJsonEvent>? _shopEventSub;
  Timer? _myGiftsFetchTimer;
  Timer? _resaleFetchTimer;
  Timer? _auctionsFetchTimer;
  Timer? _recipientSearchTimer;

  // Shared gift action feedback
  bool _actionBusy = false;
  String _actionError = '';
  int _lastGiftActionSeq = 0;

  @override
  void initState() {
    super.initState();
    _recipientPeerId =
        widget.peerId != 0 ? widget.peerId : widget.store.session.selfId;
    _recipientTitle = widget.peerTitle?.trim() ?? '';
    _pickingRecipient = widget.peerId == 0;
    _lastSeenSendSeq = widget.store.starGiftSendResultNotifier.value?.seq ?? 0;
    _lastGiftActionSeq =
        widget.store.starGiftActionNotifier.value?['seq'] as int? ?? 0;
    widget.store.starGiftSendResultNotifier.addListener(_onSendResult);
    widget.store.starGiftActionNotifier.addListener(_onGiftActionResult);
    _shopEventSub = widget.store.bridge.jsonStream.listen(_onShopBridgeEvent);
    widget.store.loadStarGiftCatalog();
    widget.store.loadPremiumStars();
    widget.store.loadContacts();
    if (widget.store.walletState.available) {
      widget.store.walletAction(const <String, dynamic>{'action': 'refresh'});
    }
  }

  void _onShopBridgeEvent(BridgeJsonEvent event) {
    if (!mounted) {
      return;
    }
    switch (event.kind) {
      case 'star_gifts':
        final pid = parseUint64Id(event.payload['peerId']);
        if (pid == widget.store.session.selfId && _myGiftsFetching) {
          _myGiftsFetchTimer?.cancel();
          setState(() => _myGiftsFetching = false);
        }
        break;
      case 'resale_star_gifts':
        if (_resaleFetching) {
          _resaleFetchTimer?.cancel();
          setState(() => _resaleFetching = false);
        }
        break;
      case 'star_gift_auctions':
        if (_auctionsFetching) {
          _auctionsFetchTimer?.cancel();
          setState(() => _auctionsFetching = false);
        }
        break;
      case 'global_search_results':
        if (_recipientSearchFetching) {
          _recipientSearchTimer?.cancel();
          setState(() => _recipientSearchFetching = false);
        }
        break;
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _myGiftsFetchTimer?.cancel();
    _resaleFetchTimer?.cancel();
    _auctionsFetchTimer?.cancel();
    _recipientSearchTimer?.cancel();
    _shopEventSub?.cancel();
    widget.store.starGiftSendResultNotifier.removeListener(_onSendResult);
    widget.store.starGiftActionNotifier.removeListener(_onGiftActionResult);
    _captionCtrl.dispose();
    _resaleMsgCtrl.dispose();
    _bidAmountCtrl.dispose();
    _bidMsgCtrl.dispose();
    _peerSearchCtrl.dispose();
    _dialogFocus.dispose();
    _catalogScrimProgress.dispose();
    super.dispose();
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
      setState(() {
        _sending = false;
        _sendError = '';
      });
      widget.store.loadPremiumStars();
      if (_recipientPeerId != 0) {
        widget.store.loadStarGifts(peerId: _recipientPeerId);
      }
      Navigator.of(context).pop();
    } else {
      setState(() {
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
    setState(() {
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
    setState(() {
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
    setState(() => _myGiftsFetching = true);
    widget.store.loadStarGifts(peerId: selfId);
    _myGiftsFetchTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _myGiftsFetching) {
        setState(() => _myGiftsFetching = false);
      }
    });
  }

  void _startAuctionsFetch() {
    _auctionsFetchTimer?.cancel();
    setState(() => _auctionsFetching = true);
    widget.store.starGiftAuctionAction(
      const <String, dynamic>{'action': 'load_active'},
    );
    _auctionsFetchTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _auctionsFetching) {
        setState(() => _auctionsFetching = false);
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
      setState(() => _resaleFetching = true);
      _resaleFetchTimer = Timer(const Duration(seconds: 5), () {
        if (mounted && _resaleFetching) {
          setState(() => _resaleFetching = false);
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
    setState(() {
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
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  void _selectGift(StarGiftCatalogItem gift) {
    if (gift.isAuction) {
      _onTabChanged(_ShopTab.auctions);
      return;
    }
    if (gift.soldOut) {
      if (gift.resellCount > 0) {
        setState(() {
          _resaleModelGiftId = gift.id;
          _tab = _ShopTab.marketplace;
          _selectedGift = null;
          _actionError = '';
        });
        _loadResaleForCurrentModel();
      }
      return;
    }
    setState(() {
      _selectedGift = gift;
      _captionCtrl.clear();
      _hideName = false;
      _includeUpgrade = false;
      _sending = false;
      _sendError = '';
    });
  }

  bool get _inSubView =>
      _pickingRecipient ||
      _selectedGift != null ||
      _selectedOwnedGift != null ||
      _selectedResaleGift != null ||
      _selectedAuction != null;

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
        setState(() {
          _pickingRecipient = false;
          _showPeerSearch = false;
          _peerSearchCtrl.clear();
        });
      }
      return;
    }
    setState(() {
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

  static String _compactCount(int value) {
    if (value >= 1000000) {
      final m = value / 1000000.0;
      return m == m.roundToDouble() ? '${m.toInt()}M' : '${m.toStringAsFixed(1)}M';
    }
    if (value >= 1000) {
      final k = value / 1000.0;
      return k == k.roundToDouble() ? '${k.toInt()}K' : '${k.toStringAsFixed(1)}K';
    }
    return '$value';
  }

  void _submitSend() {
    final gift = _selectedGift;
    final pid = _recipientPeerId;
    if (gift == null || pid == 0 || gift.id == 0 || _sending) {
      return;
    }
    setState(() {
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

  static String _formatCount(int value) => formatGroupedInt(value);

  static String _formatTon(int nano) {
    if (nano <= 0) {
      return '0';
    }
    final whole = nano ~/ 1000000000;
    final frac = nano % 1000000000;
    if (frac == 0) {
      return '$whole';
    }
    var fracStr = frac.toString().padLeft(9, '0').substring(0, 3);
    fracStr = fracStr.replaceFirst(RegExp(r'0+$'), '');
    return fracStr.isEmpty ? '$whole' : '$whole.$fracStr';
  }

  static String _formatCountdown(int targetUnixSec) {
    if (targetUnixSec <= 0) {
      return '--:--';
    }
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final diff = targetUnixSec - nowSec;
    if (diff <= 0) {
      return 'Ended';
    }
    final h = diff ~/ 3600;
    final m = (diff % 3600) ~/ 60;
    final s = diff % 60;
    if (h > 0) {
      return '${h}h ${m.toString().padLeft(2, '0')}m';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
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

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: Focus(
          focusNode: _dialogFocus,
          autofocus: true,
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.escape) {
              if (_inSubView) {
                _navigateBack();
              } else {
                Navigator.of(context).pop();
              }
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Builder(
            builder: (context) {
              final store = widget.store;
              final p = store.palette;
              final config = store.config;
              final fontFamily = ExteraTypography.fontFamily(config.fontMode);
              final animateStickers = store.coreSettings
                  .isAnimationEnabled(PowerSavingBits.stickersPanel);
              final screen = MediaQuery.sizeOf(context);
              final modalWidth = math.min(500.0, screen.width * 0.92);
              final modalHeight = math.min(760.0, screen.height * 0.90);

              final showBackInHeader = _inSubView || widget.peerId == 0;
              final leftIcon = (_pickingRecipient &&
                      widget.peerId == 0 &&
                      _selectedOwnedGift == null &&
                      _selectedGift == null &&
                      _selectedResaleGift == null &&
                      _selectedAuction == null)
                  ? 'close'
                  : (showBackInHeader ? 'back' : 'close');
              final leftTooltip = leftIcon == 'close' ? 'Close (Esc)' : 'Back';
              final onLeftTap = leftIcon == 'close'
                  ? () => Navigator.of(context).pop()
                  : _navigateBack;

              final viewKey = _pickingRecipient
                  ? 'picker'
                  : _selectedGift != null
                      ? 'send_${_selectedGift!.id}'
                      : _selectedOwnedGift != null
                          ? 'owned_${_selectedOwnedGift!.savedId}_${_selectedOwnedGift!.docId}'
                          : _selectedResaleGift != null
                              ? 'resale_${_selectedResaleGift!.slug}'
                              : _selectedAuction != null
                                  ? 'auction_${_selectedAuction!.giftId}'
                                  : 'tab_${_tab.name}';

              final activeBody = _pickingRecipient
                  ? _RecipientPickerScope(
                      store: store,
                      builder: () =>
                          _buildRecipientPicker(p, config, fontFamily),
                    )
                  : _selectedGift != null
                      ? _ShopSliceScope<int>(
                          store: store,
                          selector: (s) => s.premiumStars.starsBalance,
                          builder: (context, starsBalance) => _buildSendSheet(
                            p: p,
                            config: config,
                            fontFamily: fontFamily,
                            gift: _selectedGift!,
                            starsBalance: starsBalance,
                            animateStickers: animateStickers,
                          ),
                        )
                      : _selectedOwnedGift != null
                          ? _ShopSliceScope<(List<StarGiftItem>, int)>(
                              store: store,
                              selector: (s) => (
                                s.starGiftsFor(s.session.selfId),
                                s.premiumStars.starsBalance,
                              ),
                              builder: (context, _) => _buildSendOwnedGiftSheet(
                                p: p,
                                config: config,
                                fontFamily: fontFamily,
                                gift: _selectedOwnedGift!,
                                animateStickers: animateStickers,
                              ),
                            )
                          : _selectedResaleGift != null
                              ? _ShopSliceScope<(int, int)>(
                                  store: store,
                                  selector: (s) => (
                                    s.premiumStars.starsBalance,
                                    s.walletState.balanceNano,
                                  ),
                                  builder: (context, _) => _buildBuyResaleSheet(
                                    p: p,
                                    config: config,
                                    fontFamily: fontFamily,
                                    gift: _selectedResaleGift!,
                                    animateStickers: animateStickers,
                                  ),
                                )
                              : _selectedAuction != null
                                  ? _ShopSliceScope<
                                      (
                                        List<StarGiftAuctionState>,
                                        StarGiftAuctionState?,
                                      )>(
                                      store: store,
                                      selector: (s) => (
                                        s.activeStarGiftAuctions,
                                        s.starGiftAuctionState,
                                      ),
                                      builder: (context, _) =>
                                          _buildAuctionBidSheet(
                                        p: p,
                                        config: config,
                                        fontFamily: fontFamily,
                                        fallbackAuction: _selectedAuction!,
                                        animateStickers: animateStickers,
                                      ),
                                    )
                                  : switch (_tab) {
                                      _ShopTab.catalog => _ShopSliceScope<
                                          List<StarGiftCatalogItem>>(
                                          store: store,
                                          selector: (s) => s.starGiftCatalog,
                                          builder: (context, catalog) =>
                                              _buildCatalogView(
                                            p: p,
                                            config: config,
                                            fontFamily: fontFamily,
                                            catalog: catalog,
                                            animateStickers: animateStickers,
                                          ),
                                        ),
                                      _ShopTab.myGifts =>
                                        _ShopSliceScope<List<StarGiftItem>>(
                                          store: store,
                                          selector: (s) =>
                                              s.starGiftsFor(s.session.selfId),
                                          builder: (context, _) =>
                                              _buildMyGiftsView(
                                            p: p,
                                            config: config,
                                            fontFamily: fontFamily,
                                            animateStickers: animateStickers,
                                          ),
                                        ),
                                      _ShopTab.marketplace => _ShopSliceScope<
                                          (
                                            List<StarGiftCatalogItem>,
                                            List<StarGiftItem>,
                                            bool,
                                          )>(
                                          store: store,
                                          selector: (s) => (
                                            s.starGiftCatalog,
                                            s.resaleStarGifts,
                                            s.resaleStarGiftsHasMore,
                                          ),
                                          builder: (context, slice) {
                                            final catalog = slice.$1;
                                            if (_resaleModelGiftId == 0 &&
                                                catalog.isNotEmpty &&
                                                !_resaleAutoLoadPending) {
                                              _resaleAutoLoadPending = true;
                                              WidgetsBinding.instance
                                                  .addPostFrameCallback(
                                                (_) {
                                                  _resaleAutoLoadPending =
                                                      false;
                                                  if (mounted &&
                                                      _tab ==
                                                          _ShopTab.marketplace &&
                                                      _resaleModelGiftId == 0 &&
                                                      widget
                                                          .store
                                                          .starGiftCatalog
                                                          .isNotEmpty) {
                                                    setState(
                                                      _ensureResaleLoaded,
                                                    );
                                                  }
                                                },
                                              );
                                            }
                                            return _buildMarketplaceView(
                                              p: p,
                                              config: config,
                                              fontFamily: fontFamily,
                                              catalog: catalog,
                                              animateStickers: animateStickers,
                                            );
                                          },
                                        ),
                                      _ShopTab.auctions => _ShopSliceScope<
                                          List<StarGiftAuctionState>>(
                                          store: store,
                                          selector: (s) =>
                                              s.activeStarGiftAuctions,
                                          builder: (context, _) =>
                                              _buildAuctionsView(
                                            p: p,
                                            config: config,
                                            fontFamily: fontFamily,
                                            animateStickers: animateStickers,
                                          ),
                                        ),
                                    };

              return SelectionContainer.disabled(
                child: GlassSurface(
                  palette: p,
                  baseColor: p.settingsCanvas,
                  surfaceStyle: config.glassSurfaceStyle,
                  outlineStyle: GlassOutlineStyle.hidden,
                  borderRadius: BorderRadius.circular(24),
                  width: modalWidth,
                  height: modalHeight,
                  child: Stack(
                    children: <Widget>[
                      Positioned.fill(
                        child: AnimatedSwitcher(
                          duration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 220),
                          ),
                          switchInCurve: ExteraMotion.curve(context),
                          switchOutCurve: ExteraMotion.curve(
                            context,
                            smooth: true,
                          ),
                          layoutBuilder: (currentChild, previousChildren) {
                            return Stack(
                              fit: StackFit.expand,
                              children: <Widget>[
                                ...previousChildren,
                                if (currentChild != null) currentChild,
                              ],
                            );
                          },
                          transitionBuilder: (child, animation) {
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0.0, 0.03),
                                  end: Offset.zero,
                                ).animate(animation),
                                child: child,
                              ),
                            );
                          },
                          child: KeyedSubtree(
                            key: ValueKey<String>(viewKey),
                            child: activeBody,
                          ),
                        ),
                      ),
                      if (!_pickingRecipient &&
                          _selectedGift == null &&
                          _selectedOwnedGift == null &&
                          _selectedResaleGift == null &&
                          _selectedAuction == null &&
                          _tab == _ShopTab.catalog)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: 62,
                          child: IgnorePointer(
                            child: ValueListenableBuilder<double>(
                              valueListenable: _catalogScrimProgress,
                              builder: (context, t, _) {
                                if (t <= 0.001) {
                                  return const SizedBox.shrink();
                                }
                                return ClipRect(
                                  child: BackdropFilter(
                                    filter: ui.ImageFilter.blur(
                                      sigmaX: 10.0 * t,
                                      sigmaY: 10.0 * t,
                                    ),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          stops: const <double>[
                                            0.0,
                                            0.72,
                                            1.0,
                                          ],
                                          colors: <Color>[
                                            p.settingsCanvas
                                                .withValues(alpha: 0.94 * t),
                                            p.settingsCanvas
                                                .withValues(alpha: 0.80 * t),
                                            p.settingsCanvas
                                                .withValues(alpha: 0.0),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      Positioned(
                        top: 12,
                        left: 14,
                        right: 14,
                        child: Row(
                          children: <Widget>[
                            _CircleHeaderButton(
                              palette: p,
                              icon: leftIcon,
                              tooltip: leftTooltip,
                              size: 40,
                              onTap: onLeftTap,
                            ),
                            if (_pickingRecipient) ...<Widget>[
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Send a Gift',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 18.5,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              _CircleHeaderButton(
                                palette: p,
                                icon: _showPeerSearch ? 'close' : 'search',
                                tooltip: _showPeerSearch
                                    ? 'Hide search'
                                    : 'Search recipients',
                                size: 40,
                                onTap: () => setState(() {
                                  _showPeerSearch = !_showPeerSearch;
                                  if (!_showPeerSearch) {
                                    _peerSearchCtrl.clear();
                                    widget.store.searchGlobalDebounced('');
                                  }
                                }),
                              ),
                            ] else ...<Widget>[
                              if (_selectedGift != null ||
                                  _selectedOwnedGift != null ||
                                  _selectedResaleGift != null ||
                                  _selectedAuction != null) ...<Widget>[
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _headerTitle(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 17.0,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                              ] else
                                const Spacer(),
                              _ShopSliceScope<(int, int)>(
                                store: store,
                                selector: (s) => (
                                  s.premiumStars.starsBalance,
                                  s.walletState.balanceNano,
                                ),
                                builder: (context, bal) => _DualBalancePill(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  starsBalance: bal.$1,
                                  tonBalanceNano: bal.$2,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildShopHeroAndTabs(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final store = widget.store;
    final selfId = store.session.selfId;
    final isSelf = _recipientPeerId == 0 || _recipientPeerId == selfId;
    final targetId = isSelf ? selfId : _recipientPeerId;

    DialogItem? peerDialog;
    for (final d in store.dialogs) {
      if (d.peerId == targetId) {
        peerDialog = d;
        break;
      }
    }
    final heroTitle = isSelf
        ? 'Buy a gift'
        : 'Send a gift to ${_recipientLabel()}';
    final heroSubtitle = isSelf
        ? 'Buy yourself a gift to add to your profile or reserve for later.\nLimited-edition gifts upgraded to collectibles can be gifted to others.'
        : 'Send a gift to ${_recipientLabel()} to display on their profile.\nLimited-edition gifts can be upgraded to collectibles.';

    return Column(
      children: <Widget>[
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
          widget.store.loadContacts();
          setState(() => _pickingRecipient = true);
        },
            child: Tooltip(
              message: 'Switch recipient',
              child: SizedBox(
                width: double.infinity,
                height: 152,
                child: TelegramStarParticlesWidget(
                  mode: StarParticleMode.stars,
                  animationsEnabled: store.coreSettings
                      .isAnimationEnabled(PowerSavingBits.stickersPanel),
                  child: Center(
                    child: ValueListenableBuilder<int>(
                      valueListenable: store.avatarNotifier(targetId),
                      builder: (context, _, __) {
                        final bytes = store.avatarFor(
                          targetId,
                          hasAvatar: peerDialog?.hasAvatar ?? true,
                        );
                        return PeerAvatar(
                          size: 80,
                          colorIndex: peerDialog?.colorIndex ?? 0,
                          initials: peerDialog?.initials ??
                              (_recipientLabel().isNotEmpty
                                  ? _recipientLabel()[0].toUpperCase()
                                  : '?'),
                          imageBytes: bytes,
                          avatarCorners: 40,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text.rich(
            TextSpan(
              children: buildAppleEmojiSpans(
                heroTitle,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 22.0,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            heroSubtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.8,
              height: 1.38,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _buildRecipientRow(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final store = widget.store;
    final selfId = store.session.selfId;
    final isSelf = _recipientPeerId == 0 || _recipientPeerId == selfId;
    final targetId = isSelf ? selfId : _recipientPeerId;
    DialogItem? dialog;
    for (final d in store.dialogs) {
      if (d.peerId == targetId) {
        dialog = d;
        break;
      }
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          widget.store.loadContacts();
          setState(() => _pickingRecipient = true);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: p.settingsCard,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: <Widget>[
              ValueListenableBuilder<int>(
                valueListenable: store.avatarNotifier(targetId),
                builder: (context, _, __) {
                  return PeerAvatar(
                    size: 28,
                    colorIndex: dialog?.colorIndex ?? 0,
                    initials: dialog?.initials ?? '?',
                    imageBytes: store.avatarFor(
                      targetId,
                      hasAvatar: dialog?.hasAvatar ?? true,
                    ),
                    avatarCorners: config.avatarCorners,
                  );
                },
              ),
              const SizedBox(width: 10),
              Text(
                'Recipient',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: buildAppleEmojiSpans(
                      _recipientLabel(),
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              SolarIcon('chevron_right', size: 15, color: p.iconSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecipientPicker(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final store = widget.store;
    final query = _peerSearchCtrl.text.trim().toLowerCase();
    final selfId = store.session.selfId;
    final selfName = store.session.selfName.trim();
    final seen = <int>{};
    final peers = <({
      int peerId,
      String title,
      String subtitle,
      String initials,
      int colorIndex,
      bool hasAvatar,
    })>[];

    void addPeer({
      required int peerId,
      required String title,
      required String subtitle,
      required String initials,
      required int colorIndex,
      required bool hasAvatar,
    }) {
      if (peerId == 0 || peerId == selfId || !seen.add(peerId)) {
        return;
      }
      final trimmed = title.trim();
      if (trimmed.isEmpty) {
        return;
      }
      if (query.isNotEmpty && !trimmed.toLowerCase().contains(query)) {
        return;
      }
      peers.add((
        peerId: peerId,
        title: trimmed,
        subtitle: subtitle,
        initials: initials,
        colorIndex: colorIndex,
        hasAvatar: hasAvatar,
      ));
    }

    for (final d in store.dialogs) {
      if (d.peerKind != 'user' && d.peerKind != 'channel') {
        continue;
      }
      addPeer(
        peerId: d.peerId,
        title: d.title,
        subtitle: d.isOnline
            ? 'online'
            : (d.peerKind == 'channel' ? 'channel' : 'last seen recently'),
        initials: d.initials,
        colorIndex: d.colorIndex,
        hasAvatar: d.hasAvatar,
      );
    }
    for (final c in store.contacts) {
      addPeer(
        peerId: c.peerId,
        title: c.name,
        subtitle: c.isOnline ? 'online' : 'last seen recently',
        initials: c.initials,
        colorIndex: c.colorIndex,
        hasAvatar: c.hasAvatar,
      );
    }
    if (query.length >= 2) {
      for (final g in store.globalSearchResults) {
        if (g.peerKind != 'user' && g.peerKind != 'channel') {
          continue;
        }
        addPeer(
          peerId: g.peerId,
          title: g.title,
          subtitle: g.peerKind == 'channel' ? 'channel' : 'last seen recently',
          initials: g.initials,
          colorIndex: g.colorIndex,
          hasAvatar: g.hasAvatar,
        );
      }
    }

    peers.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

    final grouped = <String,
        List<
            ({
              int peerId,
              String title,
              String subtitle,
              String initials,
              int colorIndex,
              bool hasAvatar,
            })>>{};
    for (final peer in peers) {
      final first = peer.title.characters.first.toUpperCase();
      final isLetter = RegExp(r'^[A-ZА-ЯЁ0-9]$').hasMatch(first);
      final key = isLetter ? first : '#';
      grouped.putIfAbsent(key, () => []).add(peer);
    }
    final sortedKeys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == '#') return 1;
        if (b == '#') return -1;
        return a.compareTo(b);
      });

    return Column(
      children: <Widget>[
        const SizedBox(height: 60),
        if (_showPeerSearch)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: ExteraSearchBar(
              controller: _peerSearchCtrl,
              palette: p,
              hintText: 'Search contacts or channels...',
              fontFamily: fontFamily,
              autofocus: true,
              onChanged: (val) {
                _recipientSearchTimer?.cancel();
                final trimmed = val.trim();
                setState(() {
                  _recipientSearchFetching = trimmed.length >= 2;
                });
                if (trimmed.length >= 2) {
                  _recipientSearchTimer = Timer(const Duration(seconds: 3), () {
                    if (mounted && _recipientSearchFetching) {
                      setState(() => _recipientSearchFetching = false);
                    }
                  });
                }
                store.searchGlobalDebounced(val);
              },
              onClear: () {
                _recipientSearchTimer?.cancel();
                setState(() => _recipientSearchFetching = false);
                store.searchGlobalDebounced('');
              },
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            children: <Widget>[
              if (selfId != 0 &&
                  (query.isEmpty ||
                      selfName.toLowerCase().contains(query) ||
                      'yourself'.contains(query))) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
                  child: Text(
                    'This is You',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 13.0,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                _RecipientPeerCard(
                  store: store,
                  palette: p,
                  fontFamily: fontFamily,
                  peerId: selfId,
                  title: selfName.isNotEmpty ? selfName : 'Yourself',
                  subtitle: 'buy yourself a gift',
                  initials: selfName.isNotEmpty
                      ? selfName.characters.first.toUpperCase()
                      : 'Y',
                  colorIndex: store.session.selfColorIndex,
                  avatarCorners: config.avatarCorners,
                  selected: _recipientPeerId == selfId,
                  showMore: false,
                  onTap: () => setState(() {
                    _recipientPeerId = selfId;
                    _recipientTitle = selfName.isNotEmpty ? selfName : 'Yourself';
                    _pickingRecipient = false;
                    _showPeerSearch = false;
                    _peerSearchCtrl.clear();
                    store.searchGlobalDebounced('');
                  }),
                ),
                const SizedBox(height: 12),
              ],
              if (sortedKeys.isEmpty && query.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: _recipientSearchFetching
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            ExteraM3Loader(
                              color: p.accent,
                              size: 26,
                              enabled: config.newLoadingStyle,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Searching recipients…',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          'No matching recipients found.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.0,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                )
              else if (sortedKeys.isEmpty &&
                  store.dialogs.isEmpty &&
                  store.contacts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ExteraM3Loader(
                        color: p.accent,
                        size: 28,
                        enabled: config.newLoadingStyle,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Loading recipients…',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.0,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                ),
              for (final key in sortedKeys) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
                  child: Text(
                    key,
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 13.0,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                for (final d in grouped[key]!)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _RecipientPeerCard(
                      store: store,
                      palette: p,
                      fontFamily: fontFamily,
                      peerId: d.peerId,
                      title: d.title,
                      subtitle: d.subtitle,
                      initials: d.initials,
                      colorIndex: d.colorIndex,
                      avatarCorners: config.avatarCorners,
                      hasAvatar: d.hasAvatar,
                      selected: _recipientPeerId == d.peerId,
                      showMore: true,
                      onTap: () => setState(() {
                        _recipientPeerId = d.peerId;
                        _recipientTitle = d.title;
                        _pickingRecipient = false;
                        _showPeerSearch = false;
                        _peerSearchCtrl.clear();
                        store.searchGlobalDebounced('');
                      }),
                    ),
                  ),
                const SizedBox(height: 4),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCatalogView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required List<StarGiftCatalogItem> catalog,
    required bool animateStickers,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 62),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.metrics.axis == Axis.vertical) {
            final t = ((notification.metrics.pixels - 4.0) / 32.0)
                .clamp(0.0, 1.0);
            if ((t - _catalogScrimProgress.value).abs() > 0.01 ||
                (t == 0.0 && _catalogScrimProgress.value != 0.0) ||
                (t == 1.0 && _catalogScrimProgress.value != 1.0)) {
              _catalogScrimProgress.value = t;
            }
          }
          return false;
        },
        child: CustomScrollView(
          key: const ValueKey<String>('catalog'),
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: _buildShopHeroAndTabs(p, config, fontFamily),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _ShopTabBarHeaderDelegate(
                palette: p,
                fontFamily: fontFamily,
                activeTab: _tab,
                onChanged: _onTabChanged,
              ),
            ),
            if (catalog.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  ExteraM3Loader(
                    color: p.accent,
                    size: 32,
                    enabled: config.newLoadingStyle,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Loading Star Gifts...',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.0,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 0.88,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final item = catalog[index];
                  return _GiftCatalogTile(
                    store: widget.store,
                    palette: p,
                    item: item,
                    animate: animateStickers,
                    fontFamily: fontFamily,
                    onTap: () => _selectGift(item),
                  );
                },
                childCount: catalog.length,
              ),
            ),
          ),
      ],
        ),
      ),
    );
  }

  Widget _buildSendSheet({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required StarGiftCatalogItem gift,
    required int starsBalance,
    required bool animateStickers,
  }) {
    final totalStars = gift.stars +
        (_includeUpgrade && gift.upgradeStars > 0 ? gift.upgradeStars : 0);

    return ListView(
      key: ValueKey<int>(gift.id),
      padding: const EdgeInsets.fromLTRB(16, 62, 16, 20),
      children: <Widget>[
        Center(
          child: Container(
            width: 124,
            height: 124,
            decoration: BoxDecoration(
              color: p.settingsCard,
              borderRadius: BorderRadius.circular(24),
            ),
            alignment: Alignment.center,
            child: _CatalogStickerPreview(
              store: widget.store,
              docId: gift.docId,
              size: 92,
              animate: animateStickers,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          gift.title.trim().isNotEmpty ? gift.title.trim() : 'Star Gift',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 18.0,
            fontWeight: FontWeight.w700,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        if (gift.limited && gift.availabilityTotal > 0) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            '${_formatCount(gift.availabilityRemains)} of ${_formatCount(gift.availabilityTotal)} left',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.2,
              fontFamily: fontFamily,
            ),
          ),
        ],
        const SizedBox(height: 14),
        _buildRecipientRow(p, config, fontFamily),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _captionCtrl,
          palette: p,
          fontFamily: fontFamily,
          hintText: 'Add a message',
          borderless: true,
          maxLines: 3,
        ),
        const SizedBox(height: 10),
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: 20,
          showDividers: config.dividerStyle == DividerStyle.line,
          children: <Widget>[
            _SwitchOptionRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'eye_off',
              title: 'Hide my name',
              subtitle: 'Show sender as Anonymous on profile',
              value: _hideName,
              md3: config.md3Controls,
              transitionMode: config.transitionMode,
              onChanged: (val) => setState(() => _hideName = val),
            ),
            if (gift.upgradeStars > 0)
              _SwitchOptionRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'settings_premium',
                title: 'Make it Unique',
                subtitle: 'Upgrade to collectible (+${_formatCount(gift.upgradeStars)} Stars)',
                value: _includeUpgrade,
                md3: config.md3Controls,
                transitionMode: config.transitionMode,
                onChanged: (val) => setState(() => _includeUpgrade = val),
              ),
          ],
        ),
        if (_sendError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _ErrorBox(palette: p, fontFamily: fontFamily, text: _sendError),
        ] else if (starsBalance > 0 && totalStars > starsBalance) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _kStarGold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Requires ${_formatCount(totalStars)} Stars (balance: ${_formatCount(starsBalance)})',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _kStarGold,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          height: 46,
          radius: 999,
          icon: _sending ? null : 'gift',
          label: _sending
              ? 'Sending Gift...'
              : 'Send Gift · ${_formatCount(totalStars)} Stars',
          onTap: _sending ? null : _submitSend,
        ),
      ],
    );
  }

  Widget _buildMarketplaceView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required List<StarGiftCatalogItem> catalog,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final withResell =
        catalog.where((g) => g.resellCount > 0).toList(growable: false);
    final candidates = catalog
        .where((g) => g.resellCount > 0 || g.resellMinStars > 0 || g.limited)
        .toList(growable: false);
    final models = withResell.isNotEmpty
        ? withResell
        : (candidates.isNotEmpty ? candidates : catalog);
    final resale = store.resaleStarGifts;

    return Column(
      key: const ValueKey<String>('marketplace'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 58),
        Center(
          child: _ShopSegmentedPillBar(
            palette: p,
            fontFamily: fontFamily,
            activeTab: _tab,
            onChanged: _onTabChanged,
          ),
        ),
        const SizedBox(height: 12),
        if (models.isNotEmpty)
          SizedBox(
            height: 62,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              itemCount: models.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final m = models[idx];
                final selected = m.id == _resaleModelGiftId;
                return GestureDetector(
                  onTap: () {
                    setState(() => _resaleModelGiftId = m.id);
                    _loadResaleForCurrentModel();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? p.accent.withValues(alpha: 0.20)
                          : p.settingsCard,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _CatalogStickerPreview(
                          store: store,
                          docId: m.docId,
                          size: 30,
                          animate: false,
                        ),
                        const SizedBox(width: 6),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              m.title.isNotEmpty ? m.title : 'Model',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                            if (m.resellCount > 0)
                              Text(
                                '${_formatCount(m.resellCount)} listed',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 10.0,
                                  fontFamily: fontFamily,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final sortPill = ExteraPillSelector<_ResaleSort>(
                palette: p,
                fontFamily: fontFamily,
                value: _resaleSort,
                options: const <({_ResaleSort value, String label})>[
                  (value: _ResaleSort.price, label: 'Price'),
                  (value: _ResaleSort.num, label: 'Number'),
                ],
                onChanged: (next) {
                  setState(() => _resaleSort = next);
                  _loadResaleForCurrentModel();
                },
              );
              final currencyPill = ExteraPillSelector<_ResaleCurrency>(
                palette: p,
                fontFamily: fontFamily,
                value: _resaleCurrency,
                options: const <({_ResaleCurrency value, String label})>[
                  (value: _ResaleCurrency.all, label: 'All'),
                  (value: _ResaleCurrency.stars, label: 'Stars'),
                  (value: _ResaleCurrency.ton, label: 'TON'),
                ],
                onChanged: (next) {
                  setState(() => _resaleCurrency = next);
                  _loadResaleForCurrentModel();
                },
              );
              if (constraints.maxWidth < 360) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    sortPill,
                    const SizedBox(height: 8),
                    currencyPill,
                  ],
                );
              }
              return Row(
                children: <Widget>[
                  Expanded(flex: 2, child: sortPill),
                  const SizedBox(width: 8),
                  Expanded(flex: 3, child: currencyPill),
                ],
              );
            },
          ),
        ),
        Expanded(
          child: resale.isEmpty
              ? Center(
                  child: _resaleFetching
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            ExteraM3Loader(
                              color: p.accent,
                              size: 30,
                              enabled: config.newLoadingStyle,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Loading resale listings…',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SolarIcon(
                              'filter_trade',
                              size: 32,
                              color: p.textMuted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No resale listings for this model',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        ),
                )
              : CustomScrollView(
                  slivers: <Widget>[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 0.76,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (_, idx) {
                            final item = resale[idx];
                            return _ResaleGiftTile(
                              store: store,
                              palette: p,
                              item: item,
                              animate: animateStickers,
                              fontFamily: fontFamily,
                              onTap: () => setState(() {
                                _selectedResaleGift = item;
                                _resalePayTon = item.resaleTonOnly ||
                                    (item.resaleStars <= 0 &&
                                        item.resaleNanoTon > 0);
                                _resaleShowName = true;
                                _resaleMsgCtrl.clear();
                                _actionError = '';
                              }),
                            );
                          },
                          childCount: resale.length,
                        ),
                      ),
                    ),
                    if (store.resaleStarGiftsHasMore)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: ExteraTonalButton(
                            palette: p,
                            fontFamily: fontFamily,
                            label: 'Load More Listings',
                            onTap: () => _loadResaleForCurrentModel(
                              offset: store.resaleStarGiftsNextOffset,
                            ),
                          ),
                        ),
                      )
                    else
                      const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildBuyResaleSheet({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required StarGiftItem gift,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final hasStars = gift.resaleStars > 0 && !gift.resaleTonOnly;
    final hasTon = gift.resaleNanoTon > 0;
    final effectiveTon =
        gift.resaleTonOnly || (!hasStars && hasTon) || _resalePayTon;

    return ListView(
      key: ValueKey<String>('resale_${gift.slug}'),
      padding: const EdgeInsets.fromLTRB(16, 62, 16, 20),
      children: <Widget>[
        Container(
          decoration: _uniqueDecoration(gift, p, radius: 20),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: <Widget>[
              if (gift.patternDocId != 0)
                Positioned.fill(
                  child: GiftBackdropPatternOverlay(
                    store: store,
                    patternDocId: gift.patternDocId,
                    color: gift.backdropPattern != 0
                        ? _resolveBgColor(gift.backdropPattern)
                        : Colors.white,
                    opacity: 0.24,
                    scatter: true,
                    fallbackSparkles: false,
                  ),
                ),
              if (animateStickers)
                const Positioned.fill(
                  child: GiftSheenOverlay(enabled: true, opacity: 0.14),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: <Widget>[
                    _CatalogStickerPreview(
                      store: store,
                      docId: gift.docId,
                      size: 96,
                      animate: animateStickers,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      gift.num > 0 ? '${gift.title} #${gift.num}' : gift.title,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        fontFamily: fontFamily,
                      ),
                    ),
                    if (gift.modelName.isNotEmpty ||
                        gift.backdropName.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (gift.modelName.isNotEmpty) gift.modelName,
                          if (gift.patternName.isNotEmpty) gift.patternName,
                          if (gift.backdropName.isNotEmpty) gift.backdropName,
                        ].join(' · '),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 11.8,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (hasStars && hasTon) ...<Widget>[
          ExteraPillSelector<bool>(
            palette: p,
            fontFamily: fontFamily,
            value: _resalePayTon,
            options: <({bool value, String label})>[
              (
                value: false,
                label: '${_formatCount(gift.resaleStars)} Stars',
              ),
              (
                value: true,
                label: '${_formatTon(gift.resaleNanoTon)} TON',
              ),
            ],
            onChanged: (v) => setState(() => _resalePayTon = v),
          ),
          const SizedBox(height: 10),
        ],
        _buildRecipientRow(p, config, fontFamily),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _resaleMsgCtrl,
          palette: p,
          fontFamily: fontFamily,
          hintText: 'Gift message (optional)',
          maxLines: 2,
        ),
        const SizedBox(height: 10),
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'eye',
              title: 'Show my name',
              subtitle: 'Display your profile as sender',
              switchValue: _resaleShowName,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) => setState(() => _resaleShowName = v),
            ),
          ],
        ),
        if (_actionError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _ErrorBox(palette: p, fontFamily: fontFamily, text: _actionError),
        ],
        const SizedBox(height: 12),
        ExteraTonalButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'info',
          label: 'Inspect Traits & Make Offer',
          onTap: () => StarGiftDetailModal.show(
            context,
            store,
            gift,
            peerId: gift.ownerPeerId,
            isOwner: false,
          ),
        ),
        const SizedBox(height: 8),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: effectiveTon ? 'filter_money' : 'star',
          label: _actionBusy
              ? 'Purchasing...'
              : effectiveTon
                  ? 'Buy for ${_formatTon(gift.resaleNanoTon)} TON'
                  : 'Buy for ${_formatCount(gift.resaleStars)} Stars',
          onTap: _actionBusy || gift.slug.isEmpty
              ? null
              : () {
                  setState(() {
                    _actionBusy = true;
                    _actionError = '';
                  });
                  store.buyResaleStarGift(
                    gift.slug,
                    toPeerId: _recipientPeerId,
                    payTon: effectiveTon,
                    message: _resaleMsgCtrl.text.trim(),
                    showName: _resaleShowName,
                  );
                },
        ),
      ],
    );
  }

  Widget _buildAuctionsView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final auctions = store.activeStarGiftAuctions;
    return Column(
      key: const ValueKey<String>('auctions'),
      children: <Widget>[
        const SizedBox(height: 58),
        Center(
          child: _ShopSegmentedPillBar(
            palette: p,
            fontFamily: fontFamily,
            activeTab: _tab,
            onChanged: _onTabChanged,
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: <Widget>[
              Text(
                'Active Gift Auctions',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _startAuctionsFetch,
                child: Text(
                  'Refresh',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: auctions.isEmpty
              ? Center(
                  child: _auctionsFetching
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            ExteraM3Loader(
                              color: p.accent,
                              size: 30,
                              enabled: config.newLoadingStyle,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Loading active auctions…',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SolarIcon(
                              'settings_stars',
                              size: 32,
                              color: p.textMuted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No active auctions right now',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: auctions.length,
                  itemBuilder: (_, idx) {
                    final a = auctions[idx];
                    return RepaintBoundary(
                      child: GestureDetector(
                        onTap: () => _openAuctionDetail(a),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: p.isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.black.withValues(alpha: 0.035),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: <Widget>[
                              TelegramGiftStickerThumb(
                                store: store,
                                docId: a.docId,
                                size: 54,
                                animate: false,
                                streamKey: 'auction_row:${a.giftId}:${a.docId}',
                                fallbackColor: _kStarGold,
                              ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    a.title.isNotEmpty
                                        ? a.title
                                        : 'Gift Auction',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 14.0,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    a.finished
                                        ? 'Finished'
                                        : 'Round ${a.round}/${a.totalRounds} · ${a.giftsLeft} left',
                                    style: TextStyle(
                                      color: p.textSecondary,
                                      fontSize: 11.8,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                  if (a.myBidStars > 0)
                                    Text(
                                      'Your bid: ${_formatCount(a.myBidStars)} Stars'
                                      '${a.myPosition > 0 ? ' (Rank #${a.myPosition})' : ''}',
                                      style: TextStyle(
                                        color: p.accent,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _kStarGold.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Min ${_formatCount(a.minBidStars)}',
                                    style: TextStyle(
                                      color: _kStarGold,
                                      fontSize: 11.0,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SolarIcon(
                                  'chevron_right',
                                  size: 15,
                                  color: p.iconSecondary,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAuctionBidSheet({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required StarGiftAuctionState fallbackAuction,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final live = store.starGiftAuctionState;
    final state = (live != null &&
            (live.giftId == fallbackAuction.giftId ||
                (fallbackAuction.slug.isNotEmpty &&
                    live.slug == fallbackAuction.slug)))
        ? live
        : fallbackAuction;
    final isUpdate = state.myBidStars > 0;

    return ListView(
      key: ValueKey<String>('auction_${state.giftId}_${state.slug}'),
      padding: const EdgeInsets.fromLTRB(16, 62, 16, 20),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.settingsCard,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: <Widget>[
              _CatalogStickerPreview(
                store: store,
                docId: state.docId,
                size: 64,
                animate: animateStickers,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      state.finished
                          ? 'Auction Finished'
                          : 'Round ${state.round} of ${state.totalRounds}',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${state.giftsLeft} gifts left · Ends in ${_formatCountdown(state.roundEndDate > 0 ? state.roundEndDate : state.endDate)}',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.0,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        Text(
                          'Min bid: ${_formatCount(state.minBidStars)} Stars',
                          style: TextStyle(
                            color: _kStarGold,
                            fontSize: 12.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                        if (state.myPosition > 0) ...<Widget>[
                          const SizedBox(width: 10),
                          Text(
                            'Rank #${state.myPosition}',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 12.0,
                              fontWeight: FontWeight.w700,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (state.bidLevels.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: state.bidLevels.take(6).map((lvl) {
              return GestureDetector(
                onTap: () => _bidAmountCtrl.text = lvl.toString(),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _kStarGold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${_formatCount(lvl)} Stars',
                    style: TextStyle(
                      color: _kStarGold,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              );
            }).toList(growable: false),
          ),
        ],
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _bidAmountCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: isUpdate ? 'New Bid Amount (Stars)' : 'Bid Amount (Stars)',
          hintText: state.minBidStars.toString(),
          prefixIcon: 'star',
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 10),
        _buildRecipientRow(p, config, fontFamily),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _bidMsgCtrl,
          palette: p,
          fontFamily: fontFamily,
          hintText: 'Message (optional)',
        ),
        const SizedBox(height: 8),
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'eye_off',
              title: 'Hide my name',
              switchValue: _bidHideName,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) => setState(() => _bidHideName = v),
            ),
          ],
        ),
        if (_actionError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _ErrorBox(palette: p, fontFamily: fontFamily, text: _actionError),
        ],
        const SizedBox(height: 12),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'star',
          label: _actionBusy
              ? 'Submitting Bid...'
              : (isUpdate ? 'Update Bid' : 'Place Bid'),
          onTap: _actionBusy || state.finished
              ? null
              : () {
                  final amt = int.tryParse(_bidAmountCtrl.text.trim()) ?? 0;
                  if (amt <= 0 || amt < state.minBidStars) {
                    setState(
                      () => _actionError =
                          'Minimum bid is ${_formatCount(state.minBidStars)} Stars',
                    );
                    return;
                  }
                  setState(() {
                    _actionBusy = true;
                    _actionError = '';
                  });
                  store.starGiftAuctionAction(<String, dynamic>{
                    'action': 'bid',
                    'giftId': state.giftId.toString(),
                    'amount': amt,
                    'peerId': _recipientPeerId.toString(),
                    'message': _bidMsgCtrl.text.trim(),
                    'hideName': _bidHideName,
                    'updateBid': isUpdate,
                  });
                },
        ),
        if (state.topBids.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          ExteraSectionHeader(
            title: 'Recent & Top Bids',
            palette: p,
            fontFamily: fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: config.sectionRadius,
            showDividers: config.dividerStyle == DividerStyle.line,
            children: state.topBids.take(10).map((b) {
              return ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: b.peerName.isNotEmpty
                    ? '#${b.position} · ${b.peerName}'
                    : 'Rank #${b.position}',
                titleColor: b.isSelf ? p.accent : null,
                trailingText: '${_formatCount(b.amountStars)} Stars',
                minHeight: 40,
              );
            }).toList(growable: false),
          ),
        ],
      ],
    );
  }

  Widget _buildMyGiftsView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final selfId = store.session.selfId;
    final owned = store
        .starGiftsFor(selfId)
        .where(
          (g) => g.isUnique && !g.refunded && !g.burned && g.savedId.isNotEmpty,
        )
        .toList(growable: false);

    return Column(
      key: const ValueKey<String>('myGifts'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 58),
        Center(
          child: _ShopSegmentedPillBar(
            palette: p,
            fontFamily: fontFamily,
            activeTab: _tab,
            onChanged: _onTabChanged,
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: <Widget>[
              Text(
                'Your Collectible Gifts',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: fontFamily,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => _startMyGiftsFetch(selfId),
                child: Text(
                  'Refresh',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: owned.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: _myGiftsFetching
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              ExteraM3Loader(
                                color: p.accent,
                                size: 30,
                                enabled: config.newLoadingStyle,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Loading your collectibles…',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13.0,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              SolarIcon('gift', size: 34, color: p.textMuted),
                              const SizedBox(height: 10),
                              Text(
                                'No collectible gifts to send',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 14.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Upgrade a limited gift or buy a collectible to transfer it to friends.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.4,
                                  height: 1.35,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ],
                          ),
                  ),
                )
              : CustomScrollView(
                  slivers: <Widget>[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 0.78,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (_, idx) {
                            final g = owned[idx];
                            return _MyGiftTile(
                              store: store,
                              palette: p,
                              item: g,
                              animate: animateStickers,
                              fontFamily: fontFamily,
                              onTap: () => setState(() {
                                _selectedOwnedGift = g;
                                _transferPayStars = true;
                                _actionError = '';
                              }),
                            );
                          },
                          childCount: owned.length,
                        ),
                      ),
                    ),
                    if (selfId != 0 && store.hasMoreStarGiftsFor(selfId))
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: store.starGiftsLoadingMoreFor(selfId)
                              ? Center(
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    child: ExteraM3Loader(
                                      color: p.accent,
                                      size: 24,
                                      enabled: config.newLoadingStyle,
                                    ),
                                  ),
                                )
                              : ExteraTonalButton(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  label: 'Load More Gifts',
                                  onTap: () => store.loadMoreStarGifts(selfId),
                                ),
                        ),
                      )
                    else
                      const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildSendOwnedGiftSheet({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required StarGiftItem gift,
    required bool animateStickers,
  }) {
    final store = widget.store;
    final selfId = store.session.selfId;
    final isTonNft = gift.ownerAddress.isNotEmpty;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final canTransfer =
        !isTonNft && (gift.canTransferAt == 0 || gift.canTransferAt <= nowSec);
    final needPickRecipient =
        _recipientPeerId == 0 || _recipientPeerId == selfId;
    final numVal = gift.num > 0 ? gift.num : gift.number;
    final transferStars = gift.transferStars;
    final remSec = gift.canTransferAt > nowSec ? gift.canTransferAt - nowSec : 0;
    final remDays = remSec ~/ 86400;
    final remHours = (remSec % 86400) ~/ 3600;
    final cooldownLabel = remDays > 0
        ? (remHours > 0 ? 'in ${remDays}d ${remHours}h' : 'in ${remDays}d')
        : 'in ${math.max(1, remSec ~/ 60)}m';

    return ListView(
      key: ValueKey<String>('owned_${gift.savedId}_${gift.docId}'),
      padding: const EdgeInsets.fromLTRB(16, 62, 16, 20),
      children: <Widget>[
        Container(
          decoration: _uniqueDecoration(gift, p, radius: 20),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: <Widget>[
              if (gift.patternDocId != 0)
                Positioned.fill(
                  child: GiftBackdropPatternOverlay(
                    store: store,
                    patternDocId: gift.patternDocId,
                    color: gift.backdropPattern != 0
                        ? _resolveBgColor(gift.backdropPattern)
                        : Colors.white,
                    opacity: 0.24,
                    scatter: true,
                    fallbackSparkles: false,
                  ),
                ),
              if (animateStickers)
                const Positioned.fill(
                  child: GiftSheenOverlay(enabled: true, opacity: 0.14),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: <Widget>[
                    TelegramGiftStickerThumb(
                      store: store,
                      docId: gift.docId,
                      size: 96,
                      animate: animateStickers,
                      streamKey: 'owned_sheet:${gift.savedId}:${gift.docId}',
                      fallbackColor: Colors.white,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      numVal > 0
                          ? '${gift.title} #${formatGroupedInt(numVal)}'
                          : gift.title,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        fontFamily: fontFamily,
                      ),
                    ),
                    if (gift.modelName.isNotEmpty ||
                        gift.backdropName.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (gift.modelName.isNotEmpty) gift.modelName,
                          if (gift.patternName.isNotEmpty) gift.patternName,
                          if (gift.backdropName.isNotEmpty) gift.backdropName,
                        ].join(' · '),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 11.8,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildRecipientRow(p, config, fontFamily),
        if (isTonNft) ...<Widget>[
          const SizedBox(height: 10),
          _ErrorBox(
            palette: p,
            fontFamily: fontFamily,
            text: 'TON Blockchain gifts must be transferred via TON.',
          ),
        ] else if (!canTransfer) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _kStarGold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Transfer available $cooldownLabel',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _kStarGold,
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ] else if (needPickRecipient) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: p.accentSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Choose a recipient above to send this collectible.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.accent,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ],
        if (_actionError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _ErrorBox(palette: p, fontFamily: fontFamily, text: _actionError),
        ],
        const SizedBox(height: 12),
        ExteraTonalButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'info',
          label: 'View Details & Manage',
          onTap: () => StarGiftDetailModal.show(
            context,
            store,
            gift,
            peerId: selfId,
            isOwner: true,
          ),
        ),
        const SizedBox(height: 8),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'forward',
          label: _actionBusy
              ? 'Sending Gift...'
              : (needPickRecipient
                  ? 'Choose Recipient'
                  : (transferStars > 0
                      ? 'Send to ${_recipientLabel()} · ${formatGroupedInt(transferStars)} Stars'
                      : 'Send to ${_recipientLabel()}')),
          onTap: _actionBusy || !canTransfer
              ? null
              : () {
                  if (needPickRecipient) {
                    store.loadContacts();
                    setState(() => _pickingRecipient = true);
                    return;
                  }
                  setState(() {
                    _actionBusy = true;
                    _actionError = '';
                  });
                  store.transferStarGift(
                    gift.savedId,
                    _recipientPeerId,
                    payStars: _transferPayStars,
                  );
                },
        ),
      ],
    );
  }
}

Color _resolveBgColor(int raw) {
  if ((raw & 0xFF000000) == 0) {
    return Color(0xFF000000 | raw);
  }
  return Color(raw);
}

BoxDecoration _uniqueDecoration(
  StarGiftItem gift,
  ExteraPalette p, {
  double radius = 16,
}) {
  if (gift.isUnique &&
      (gift.backdropCenterColor != 0 ||
          gift.backdropEdgeColor != 0 ||
          gift.backdropCenter != 0 ||
          gift.backdropEdge != 0)) {
    final c = _resolveBgColor(gift.backdropCenterColor != 0
        ? gift.backdropCenterColor
        : (gift.backdropCenter != 0
            ? gift.backdropCenter
            : gift.backdropEdge));
    final e = _resolveBgColor(gift.backdropEdgeColor != 0
        ? gift.backdropEdgeColor
        : (gift.backdropEdge != 0
            ? gift.backdropEdge
            : gift.backdropCenter));
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: RadialGradient(
        center: Alignment.center,
        radius: 0.95,
        colors: <Color>[c, e],
      ),
    );
  }
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    color: p.isDark
        ? Colors.white.withValues(alpha: 0.05)
        : Colors.black.withValues(alpha: 0.035),
  );
}

class _ResaleGiftTile extends StatefulWidget {
  const _ResaleGiftTile({
    required this.store,
    required this.palette,
    required this.item,
    required this.animate,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftItem item;
  final bool animate;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_ResaleGiftTile> createState() => _ResaleGiftTileState();
}

class _ResaleGiftTileState extends State<_ResaleGiftTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final numVal = item.num > 0 ? item.num : item.number;
    final hasBackdrop = item.isUnique &&
        (item.backdropCenterColor != 0 || item.backdropCenter != 0);
    final isTonPrice = item.resaleTonOnly ||
        (item.resaleStars <= 0 && item.resaleNanoTon > 0);
    final priceText = isTonPrice
        ? _StarGiftShopModalState._formatTon(item.resaleNanoTon)
        : _StarGiftShopModalState._formatCount(item.resaleStars);
    final patternColor = item.backdropPattern != 0
        ? _resolveBgColor(item.backdropPattern)
        : Colors.white;
    final edgeColor = item.backdropEdgeColor != 0
        ? _resolveBgColor(item.backdropEdgeColor)
        : (item.backdropEdge != 0
            ? _resolveBgColor(item.backdropEdge)
            : p.accent);
    final ribbonLabel = numVal > 0
        ? '#$numVal'
        : (item.resaleStars > 0 || item.resaleNanoTon > 0
            ? 'resale'
            : '');
    final ribbonColors = numVal > 0
        ? <Color>[
            edgeColor,
            Color.lerp(edgeColor, patternColor, 0.35) ?? patternColor,
          ]
        : const <Color>[Color(0xFF2ECC71), Color(0xFF1F9D55)];

    return RepaintBoundary(
      child: ExteraSpringTap(
        onTap: widget.onTap,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: _hovered ? 1.03 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              decoration: _uniqueDecoration(item, p, radius: 12),
              child: Stack(
                children: <Widget>[
                  if (item.patternDocId != 0)
                    Positioned.fill(
                      child: TelegramGiftPatternOverlay(
                        store: widget.store,
                        patternDocId: item.patternDocId,
                        patternColor: patternColor,
                        small: true,
                        opacityScale: 0.92,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 9),
                    child: Column(
                      children: <Widget>[
                        Expanded(
                          child: Center(
                            child: TelegramGiftStickerThumb(
                              store: widget.store,
                              docId: item.docId,
                              size: 70,
                              animate: widget.animate && _hovered,
                              streamKey:
                                  'resale_tile:${item.slug.isNotEmpty ? item.slug : item.docId}',
                              fallbackColor:
                                  hasBackdrop ? Colors.white : _kStarGold,
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: hasBackdrop
                              ? Colors.black.withValues(alpha: 0.34)
                              : (isTonPrice
                                  ? _kTonBlue.withValues(alpha: 0.16)
                                  : _kStarGold.withValues(alpha: 0.16)),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (isTonPrice)
                              TonDiamondIcon(
                                size: 11.5,
                                color: hasBackdrop
                                    ? Colors.white
                                    : _kTonBlue,
                              )
                            else
                              const SolarIcon(
                                'star',
                                size: 11.5,
                                color: _kStarGold,
                              ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                priceText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: hasBackdrop
                                      ? Colors.white
                                      : (isTonPrice ? _kTonBlue : _kStarGold),
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: widget.fontFamily,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (ribbonLabel.isNotEmpty)
                  TelegramDiagonalRibbon(
                    label: ribbonLabel,
                    gradientColors: ribbonColors,
                    topOffset: 10,
                    fontSize: 9.2,
                    fontFamily: widget.fontFamily,
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({
    required this.palette,
    required this.fontFamily,
    required this.text,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.danger.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          SolarIcon('info', size: 16, color: palette.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: palette.danger,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogStickerPreview extends StatefulWidget {
  const _CatalogStickerPreview({
    required this.store,
    required this.docId,
    required this.size,
    required this.animate,
  });

  final ChatStore store;
  final int docId;
  final double size;
  final bool animate;

  @override
  State<_CatalogStickerPreview> createState() => _CatalogStickerPreviewState();
}

class _CatalogStickerPreviewState extends State<_CatalogStickerPreview> {
  @override
  void initState() {
    super.initState();
    if (widget.docId != 0) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  void didUpdateWidget(covariant _CatalogStickerPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.docId != 0 &&
        (oldWidget.store != widget.store || oldWidget.docId != widget.docId)) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final docId = widget.docId;
    final size = widget.size;
    final store = widget.store;
    if (docId == 0) {
      return SolarIcon('gift', size: size * 0.48, color: _kStarGold);
    }
    return ValueListenableBuilder<int>(
      valueListenable: store.docThumbByIdNotifier(docId),
      builder: (context, _, __) {
        final thumb = store.docThumbById(docId);
        final fallback = thumb != null
            ? Image.memory(
                thumb,
                width: size,
                height: size,
                cacheWidth: (size * 2).round(),
                cacheHeight: (size * 2).round(),
                fit: BoxFit.contain,
                gaplessPlayback: true,
              )
            : SolarIcon('gift', size: size * 0.46, color: _kStarGold);
        if (!widget.animate) {
          return fallback;
        }
        return AnimatedMediaFrame(
          store: store,
          streamKey: 'gift_cat:$docId',
          docId: docId,
          targetSize: (size * 2).round(),
          width: size,
          height: size,
          fit: BoxFit.contain,
          fallbackBytes: thumb,
          placeholder: fallback,
        );
      },
    );
  }
}

class _GiftCatalogTile extends StatefulWidget {
  const _GiftCatalogTile({
    required this.store,
    required this.palette,
    required this.item,
    required this.animate,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftCatalogItem item;
  final bool animate;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_GiftCatalogTile> createState() => _GiftCatalogTileState();
}

class _GiftCatalogTileState extends State<_GiftCatalogTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final soldOut = item.soldOut;

    String? ribbonText;
    Color? ribbonColor;
    if (item.isAuction) {
      ribbonText = 'auction';
      ribbonColor = const Color(0xFFF59E0B);
    } else if (soldOut && item.resellCount > 0) {
      ribbonText = 'resale';
      ribbonColor = const Color(0xFF34C759);
    } else if (soldOut) {
      ribbonText = 'sold out';
      ribbonColor = const Color(0xFFD9383A);
    } else if (item.limited && item.availabilityTotal > 0) {
      ribbonText =
          '${_StarGiftShopModalState._compactCount(item.availabilityRemains)} of ${_StarGiftShopModalState._compactCount(item.availabilityTotal)}';
      ribbonColor = const Color(0xFF5E5CE6);
    } else if (item.resellCount > 0) {
      ribbonText = 'resale';
      ribbonColor = const Color(0xFF34C759);
    }

    final clickable = !soldOut || item.resellCount > 0 || item.isAuction;

    return RepaintBoundary(
      child: ExteraSpringTap(
        enabled: clickable,
        onTap: clickable ? widget.onTap : null,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: (clickable && _hovered) ? 1.03 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              decoration: BoxDecoration(
                color: _hovered && clickable
                    ? (Color.lerp(
                          p.settingsCard,
                          p.isDark ? Colors.white : Colors.black,
                          0.04,
                        ) ??
                        p.settingsCard)
                    : p.settingsCard,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Stack(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Expanded(
                          child: Center(
                            child: Opacity(
                              opacity: soldOut && item.resellCount == 0
                                  ? 0.55
                                  : 1.0,
                              child: TelegramGiftStickerThumb(
                                store: widget.store,
                                docId: item.docId,
                                size: 72,
                                animate: widget.animate &&
                                    _hovered &&
                                    clickable &&
                                    !soldOut,
                                streamKey: 'cat_tile:${item.id}:${item.docId}',
                                fallbackColor: _kStarGold,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: soldOut && item.resellCount == 0
                              ? p.textMuted.withValues(alpha: 0.16)
                              : (p.isDark
                                  ? _kStarPillDark
                                  : _kStarGold.withValues(alpha: 0.16)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: soldOut && item.resellCount == 0
                            ? Text(
                                'Sold out',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11.2,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: widget.fontFamily,
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const SolarIcon(
                                    'star',
                                    size: 12.5,
                                    color: _kStarGold,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _StarGiftShopModalState._formatCount(
                                      item.stars,
                                    ),
                                    style: TextStyle(
                                      color: _kStarGold,
                                      fontSize: 12.0,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: widget.fontFamily,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
                if (ribbonText != null && ribbonColor != null)
                  TelegramDiagonalRibbon(
                    label: ribbonText,
                    gradientColors: <Color>[
                      ribbonColor,
                      Color.lerp(ribbonColor, Colors.black, 0.16) ?? ribbonColor,
                    ],
                    topOffset: 10,
                    fontSize: 9.5,
                    fontFamily: widget.fontFamily,
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}

class _ShopTabBarHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _ShopTabBarHeaderDelegate({
    required this.palette,
    required this.fontFamily,
    required this.activeTab,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final _ShopTab activeTab;
  final ValueChanged<_ShopTab> onChanged;

  static const double _height = 56.0;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final p = palette;
    final pinned = shrinkOffset > 0.5 || overlapsContent;
    final bar = DecoratedBox(
      decoration: BoxDecoration(
        color: pinned
            ? p.settingsCanvas.withValues(alpha: 0.90)
            : p.settingsCanvas,
        border: pinned
            ? Border(
                bottom: BorderSide(
                  color: p.divider.withValues(alpha: p.isDark ? 0.35 : 0.65),
                  width: 0.8,
                ),
              )
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Center(
          child: _ShopSegmentedPillBar(
            palette: p,
            fontFamily: fontFamily,
            activeTab: activeTab,
            onChanged: onChanged,
          ),
        ),
      ),
    );
    if (!pinned) {
      return bar;
    }
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: 12.0,
          sigmaY: 12.0,
          tileMode: TileMode.clamp,
        ),
        child: bar,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _ShopTabBarHeaderDelegate oldDelegate) {
    return oldDelegate.palette != palette ||
        oldDelegate.fontFamily != fontFamily ||
        oldDelegate.activeTab != activeTab ||
        oldDelegate.onChanged != onChanged;
  }
}

class _ShopSegmentedPillBar extends StatelessWidget {
  const _ShopSegmentedPillBar({
    required this.palette,
    required this.fontFamily,
    required this.activeTab,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final _ShopTab activeTab;
  final ValueChanged<_ShopTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    const tabs = <ExteraPillTabItem<_ShopTab>>[
      ExteraPillTabItem<_ShopTab>(value: _ShopTab.catalog, label: 'All Gifts'),
      ExteraPillTabItem<_ShopTab>(value: _ShopTab.myGifts, label: 'My Gifts'),
      ExteraPillTabItem<_ShopTab>(
        value: _ShopTab.marketplace,
        label: 'Collectibles',
      ),
      ExteraPillTabItem<_ShopTab>(value: _ShopTab.auctions, label: 'Auctions'),
    ];

    final bar = ExteraSlidingPillBar<_ShopTab>(
      items: tabs,
      selected: activeTab,
      onSelected: onChanged,
      pillColor: p.isDark
          ? Colors.white.withValues(alpha: 0.13)
          : Colors.black.withValues(alpha: 0.08),
      backgroundColor: p.settingsCard,
      activeTextColor: p.textPrimary,
      inactiveTextColor: p.textSecondary,
      height: 40,
      padding: const EdgeInsets.all(4),
      fontFamily: fontFamily,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        const minBarWidth = 380.0;
        if (constraints.maxWidth < minBarWidth) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: minBarWidth, child: bar),
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: bar,
        );
      },
    );
  }
}

class _DualBalancePill extends StatelessWidget {
  const _DualBalancePill({
    required this.palette,
    required this.fontFamily,
    required this.starsBalance,
    required this.tonBalanceNano,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final int starsBalance;
  final int tonBalanceNano;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: p.isDark
            ? Colors.white.withValues(alpha: 0.09)
            : p.settingsCard.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SolarIcon('star', size: 13.5, color: _kStarGold),
              const SizedBox(width: 6),
              Text(
                _StarGiftShopModalState._formatCount(starsBalance),
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const _TonDiamondIcon(size: 13.0, color: _kTonBlue),
              const SizedBox(width: 6),
              Text(
                _StarGiftShopModalState._formatTon(tonBalanceNano),
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  fontFamily: fontFamily,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TonDiamondIcon extends StatelessWidget {
  const _TonDiamondIcon({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _TonDiamondPainter(color)),
    );
  }
}

class _TonDiamondPainter extends CustomPainter {
  const _TonDiamondPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.22, h * 0.14)
      ..lineTo(w * 0.78, h * 0.14)
      ..lineTo(w * 0.96, h * 0.42)
      ..lineTo(w * 0.50, h * 0.92)
      ..lineTo(w * 0.04, h * 0.42)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _TonDiamondPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _RecipientPeerCard extends StatelessWidget {
  const _RecipientPeerCard({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.peerId,
    required this.title,
    required this.subtitle,
    required this.initials,
    required this.colorIndex,
    required this.avatarCorners,
    required this.selected,
    required this.showMore,
    required this.onTap,
    this.hasAvatar = true,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final int peerId;
  final String title;
  final String subtitle;
  final String initials;
  final int colorIndex;
  final double avatarCorners;
  final bool hasAvatar;
  final bool selected;
  final bool showMore;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? p.accent.withValues(alpha: 0.16)
                : p.settingsCard,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 42,
                colorIndex: colorIndex,
                initials: initials,
                store: store,
                peerId: peerId,
                hasAvatar: hasAvatar,
                avatarCorners: avatarCorners,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          title,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                SolarIcon('check_circle', size: 18, color: p.accent)
              else if (showMore)
                SolarIcon('more', size: 18, color: p.iconSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchOptionRow extends StatelessWidget {
  const _SwitchOptionRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.md3,
    required this.transitionMode,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String title;
  final String subtitle;
  final bool value;
  final bool md3;
  final TransitionMode transitionMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: <Widget>[
            SolarIcon(icon, size: 19, color: p.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 14.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.0,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ExteraM3Switch(
              palette: p,
              value: value,
              md3: md3,
              transitionMode: transitionMode,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleHeaderButton extends StatefulWidget {
  const _CircleHeaderButton({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 40.0,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  State<_CircleHeaderButton> createState() => _CircleHeaderButtonState();
}

class _CircleHeaderButtonState extends State<_CircleHeaderButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: _hovered
                  ? (p.isDark
                      ? Colors.white.withValues(alpha: 0.16)
                      : Colors.black.withValues(alpha: 0.10))
                  : (p.isDark
                      ? Colors.white.withValues(alpha: 0.09)
                      : p.settingsCard.withValues(alpha: 0.92)),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: 18,
              color: p.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MyGiftTile extends StatefulWidget {
  const _MyGiftTile({
    required this.store,
    required this.palette,
    required this.item,
    required this.animate,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftItem item;
  final bool animate;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_MyGiftTile> createState() => _MyGiftTileState();
}

class _MyGiftTileState extends State<_MyGiftTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final numVal = item.num > 0 ? item.num : item.number;
    final hasBackdrop = item.isUnique &&
        (item.backdropCenterColor != 0 || item.backdropCenter != 0);
    final patternColor = item.backdropPattern != 0
        ? _resolveBgColor(item.backdropPattern)
        : Colors.white;
    final edgeColor = item.backdropEdgeColor != 0
        ? _resolveBgColor(item.backdropEdgeColor)
        : (item.backdropEdge != 0
            ? _resolveBgColor(item.backdropEdge)
            : p.accent);
    final ribbonLabel = numVal > 0 ? '#${formatGroupedInt(numVal)}' : '';
    final ribbonColors = <Color>[
      edgeColor,
      Color.lerp(edgeColor, patternColor, 0.35) ?? patternColor,
    ];
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final isLocked = item.ownerAddress.isNotEmpty ||
        (item.canTransferAt > nowSec);

    return RepaintBoundary(
      child: ExteraSpringTap(
        onTap: widget.onTap,
        onHoverChanged: (hovered) => setState(() => _hovered = hovered),
        child: AnimatedScale(
          scale: _hovered ? 1.03 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              decoration: _uniqueDecoration(item, p, radius: 12),
              child: Stack(
                children: <Widget>[
                  if (item.patternDocId != 0)
                    Positioned.fill(
                      child: TelegramGiftPatternOverlay(
                        store: widget.store,
                        patternDocId: item.patternDocId,
                        patternColor: patternColor,
                        small: true,
                        opacityScale: 0.92,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 9),
                    child: Column(
                      children: <Widget>[
                        Expanded(
                          child: Center(
                            child: TelegramGiftStickerThumb(
                              store: widget.store,
                              docId: item.docId,
                              size: 70,
                              animate: widget.animate && _hovered,
                              streamKey:
                                  'my_gift_tile:${item.savedId}:${item.docId}',
                              fallbackColor:
                                  hasBackdrop ? Colors.white : _kStarGold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.title.isNotEmpty ? item.title : 'Collectible',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: hasBackdrop ? Colors.white : p.textPrimary,
                            fontSize: 10.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (ribbonLabel.isNotEmpty)
                    TelegramDiagonalRibbon(
                      label: ribbonLabel,
                      gradientColors: ribbonColors,
                      topOffset: 10,
                      fontSize: 9.2,
                      fontFamily: widget.fontFamily,
                    ),
                  if (isLocked)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const SolarIcon(
                          'history',
                          size: 10.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Scoped listener that triggers rebuilds ONLY when the selected store slice changes.
class _ShopSliceScope<T> extends StatefulWidget {
  const _ShopSliceScope({
    required this.store,
    required this.selector,
    required this.builder,
  });

  final ChatStore store;
  final T Function(ChatStore store) selector;
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<_ShopSliceScope<T>> createState() => _ShopSliceScopeState<T>();
}

class _ShopSliceScopeState<T> extends State<_ShopSliceScope<T>> {
  late T _lastValue;

  @override
  void initState() {
    super.initState();
    _lastValue = widget.selector(widget.store);
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void didUpdateWidget(covariant _ShopSliceScope<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChanged);
      _lastValue = widget.selector(widget.store);
      widget.store.addListener(_onStoreChanged);
    }
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final next = widget.selector(widget.store);
    if (next != _lastValue) {
      _lastValue = next;
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _lastValue);
}

/// Scoped listener for recipient picker updating on dialogs/search/contacts without root store coupling.
class _RecipientPickerScope extends StatefulWidget {
  const _RecipientPickerScope({
    required this.store,
    required this.builder,
  });

  final ChatStore store;
  final Widget Function() builder;

  @override
  State<_RecipientPickerScope> createState() => _RecipientPickerScopeState();
}

class _RecipientPickerScopeState extends State<_RecipientPickerScope> {
  List<ContactPeerItem> _lastContacts = const <ContactPeerItem>[];

  @override
  void initState() {
    super.initState();
    _lastContacts = widget.store.contacts;
    widget.store.addListener(_onContactsChanged);
  }

  @override
  void didUpdateWidget(covariant _RecipientPickerScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onContactsChanged);
      _lastContacts = widget.store.contacts;
      widget.store.addListener(_onContactsChanged);
    }
  }

  void _onContactsChanged() {
    if (!mounted) {
      return;
    }
    final next = widget.store.contacts;
    if (!identical(next, _lastContacts)) {
      _lastContacts = next;
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onContactsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store.dialogsTick,
      builder: (context, _) => widget.builder(),
    );
  }
}
