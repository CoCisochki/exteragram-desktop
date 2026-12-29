import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge/native_bridge.dart';
import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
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

part 'star_gift_shop_parts/star_gift_shop_actions.dart';
part 'star_gift_shop_parts/star_gift_shop_header_recipient.dart';
part 'star_gift_shop_parts/star_gift_shop_catalog.dart';
part 'star_gift_shop_parts/star_gift_shop_marketplace.dart';
part 'star_gift_shop_parts/star_gift_shop_auctions.dart';
part 'star_gift_shop_parts/star_gift_shop_my_gifts.dart';
part 'star_gift_shop_parts/star_gift_shop_widgets.dart';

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
  bool _tickerEnabled = true;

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

  void _setState(VoidCallback fn) => setState(fn);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.of(context);
  }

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

  bool get _inSubView =>
      _pickingRecipient ||
      _selectedGift != null ||
      _selectedOwnedGift != null ||
      _selectedResaleGift != null ||
      _selectedAuction != null;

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
                        child: ClipRect(
                          child: AnimatedSwitcher(
                            duration: ExteraMotion.duration(
                              context,
                              const Duration(milliseconds: 220),
                            ),
                            switchInCurve: ExteraMotion.curve(context),
                            switchOutCurve: Curves.easeOutCubic,
                            layoutBuilder: (currentChild, previousChildren) {
                              return Stack(
                                fit: StackFit.expand,
                                alignment: Alignment.topCenter,
                                children: <Widget>[
                                  for (final prev in previousChildren)
                                    IgnorePointer(child: prev),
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
                              child: ColoredBox(
                                color: p.settingsCanvas.withValues(alpha: 1.0),
                                child: activeBody,
                              ),
                            ),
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
                                final allowChromeBlur = PerformanceController
                                    .instance.policy.allowChromeBlur;
                                return ClipRect(
                                  child: exteraOptionalBlur(
                                    enabled: allowChromeBlur,
                                    sigmaX: 10.0 * t,
                                    sigmaY: 10.0 * t,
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
                                            p.settingsCanvas.withValues(
                                              alpha:
                                                  (allowChromeBlur ? 0.94 : 0.98) *
                                                      t,
                                            ),
                                            p.settingsCanvas.withValues(
                                              alpha:
                                                  (allowChromeBlur ? 0.80 : 0.90) *
                                                      t,
                                            ),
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
}
