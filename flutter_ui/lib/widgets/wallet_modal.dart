import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_media_frame.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'peer_avatar.dart';
import 'qr_code_modal.dart';
import 'solar_icon.dart';

part 'wallet_parts/wallet_bank_card.dart';
part 'wallet_parts/wallet_balance_widgets.dart';
part 'wallet_parts/wallet_chrome_controls.dart';
part 'wallet_parts/wallet_activity_rows.dart';
part 'wallet_parts/wallet_collectibles_tonconnect.dart';
part 'wallet_parts/wallet_state_actions.dart';
part 'wallet_parts/wallet_overview_and_chrome.dart';
part 'wallet_parts/wallet_onboarding_lock_views.dart';
part 'wallet_parts/wallet_transfer_views.dart';
part 'wallet_parts/wallet_settings_and_detail_views.dart';

const Color _kActionBlue = Color(0xFF1F91F5);
const Color _kRowIconBlue = Color(0xFF1E8DF2);
const Color _kStakingGreen = Color(0xFF1EC455);
const Color _kIncomeGreen = Color(0xFF2ECC71);

Future<void> showWalletModal(BuildContext context, ChatStore store) {
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close TON Wallet',
    barrierColor: Colors.black.withValues(alpha: 0.62),
    builder: (dialogCtx) => _WalletModal(store: store),
  );
}

enum _WalletTab { activity, collectibles, tonConnect }

enum _WalletSubView {
  none,
  send,
  buy,
  staking,
  security,
  customizeCard,
  collectibleDetail,
}

enum _OnboardingMode { create, importSeed, restoreBackup }

class _WalletModal extends StatefulWidget {
  const _WalletModal({required this.store});

  final ChatStore store;

  @override
  State<_WalletModal> createState() => _WalletModalState();
}

class _WalletModalState extends State<_WalletModal> {
  final TextEditingController _destCtrl = TextEditingController();
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _commentCtrl = TextEditingController();

  // Onboarding & Security controllers
  final TextEditingController _cloudPwdCtrl = TextEditingController();
  final TextEditingController _seedWordCtrl = TextEditingController();
  final TextEditingController _unlockPasscodeCtrl = TextEditingController();
  final TextEditingController _curPasscodeCtrl = TextEditingController();
  final TextEditingController _newPasscodeCtrl = TextEditingController();

  // Staking, TON Connect, NFT controllers
  final TextEditingController _stakeAmountCtrl = TextEditingController();
  final TextEditingController _tcLinkCtrl = TextEditingController();
  final Map<String, TextEditingController> _tcPasscodeCtrls =
      <String, TextEditingController>{};
  final List<TextEditingController> _pendingDisposeTcCtrls =
      <TextEditingController>[];
  final TextEditingController _nftDestCtrl = TextEditingController();
  final TextEditingController _nftCommentCtrl = TextEditingController();
  final TextEditingController _nftMaxFeeCtrl = TextEditingController();

  final FocusNode _dialogFocus = FocusNode();

  _WalletTab _tab = _WalletTab.activity;
  _WalletTab _prevTab = _WalletTab.activity;
  _WalletSubView _subView = _WalletSubView.none;
  bool _navForward = true;
  String _lastWalletViewKey = '';

  static int _walletViewRank(String viewKey) {
    if (viewKey == 'onboarding') {
      return 0;
    }
    if (viewKey == 'locked') {
      return 1;
    }
    if (viewKey == 'sub_none') {
      return 2;
    }
    for (final v in _WalletSubView.values) {
      if (viewKey == 'sub_${v.name}') {
        return 2 + v.index;
      }
    }
    return 2;
  }
  int _balancePulseTick = 0;
  int? _lastKnownBalanceNano;
  _OnboardingMode _onboardingMode = _OnboardingMode.create;
  bool _importUseRestorePhrase = false;
  final List<String> _seedWords = <String>[];
  bool _menuOpen = false;

  // Card customization
  String _draftCardBg = '';
  final Set<String> _draftCardStickers = <String>{};

  // Collectible detail
  WalletCollectibleItem? _activeCollectible;

  // Staking & Onramp
  bool _stakingDeposit = true;
  bool _stakingAll = false;
  String _onrampCurrency = 'USD';

  // Async action tracking
  bool _estimatingFee = false;
  bool _sending = false;
  bool _actionBusy = false;
  bool _confirmingReset = false;
  bool _stakingLoading = false;
  bool _stakingFailed = false;
  String _stakingError = '';
  int _stakingReqSeq = 0;
  int _stakingStartActionSeq = 0;
  Timer? _stakingTimeoutTimer;
  Timer? _actionTimeoutTimer;
  int _lastSeenFeeSeq = 0;
  int _lastSeenSendSeq = 0;
  int _lastActionSeq = 0;
  String _formError = '';

  void _setState(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    _lastKnownBalanceNano = widget.store.walletState.balanceNano;
    _lastSeenFeeSeq = widget.store.walletFeeEstimate?.seq ?? 0;
    _lastSeenSendSeq = widget.store.walletSendResult?.seq ?? 0;
    _lastActionSeq =
        widget.store.walletActionResultNotifier.value?['seq'] as int? ?? 0;
    widget.store.addListener(_onStoreChanged);
    widget.store.walletActionResultNotifier.addListener(_onWalletActionResult);
    widget.store.loadWalletState();
    widget.store.walletAction(const <String, dynamic>{'action': 'refresh'});
    _requestStaking(notify: false);
  }

  @override
  void dispose() {
    _stakingTimeoutTimer?.cancel();
    _actionTimeoutTimer?.cancel();
    widget.store.removeListener(_onStoreChanged);
    widget.store.walletActionResultNotifier
        .removeListener(_onWalletActionResult);
    _destCtrl.dispose();
    _amountCtrl.dispose();
    _commentCtrl.dispose();
    _cloudPwdCtrl.dispose();
    _seedWordCtrl.dispose();
    _unlockPasscodeCtrl.dispose();
    _curPasscodeCtrl.dispose();
    _newPasscodeCtrl.dispose();
    _stakeAmountCtrl.dispose();
    _tcLinkCtrl.dispose();
    for (final ctrl in _tcPasscodeCtrls.values) {
      ctrl.dispose();
    }
    _tcPasscodeCtrls.clear();
    for (final ctrl in _pendingDisposeTcCtrls) {
      ctrl.dispose();
    }
    _pendingDisposeTcCtrls.clear();
    _nftDestCtrl.dispose();
    _nftCommentCtrl.dispose();
    _nftMaxFeeCtrl.dispose();
    _dialogFocus.dispose();
    super.dispose();
  }

  TextEditingController _tcPasscodeCtrlFor(String id) {
    return _tcPasscodeCtrls.putIfAbsent(id, TextEditingController.new);
  }

  void _pruneTcPasscodeCtrls(Iterable<String> activeIds) {
    final active = activeIds.toSet();
    final stale = _tcPasscodeCtrls.keys
        .where((id) => !active.contains(id))
        .toList(growable: false);
    if (stale.isEmpty) {
      return;
    }
    final toDispose = <TextEditingController>[];
    for (final id in stale) {
      final ctrl = _tcPasscodeCtrls.remove(id);
      if (ctrl != null) {
        toDispose.add(ctrl);
      }
    }
    if (toDispose.isEmpty) {
      return;
    }
    _pendingDisposeTcCtrls.addAll(toDispose);
    // Defer disposal until after the removed pending card unmounts this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final ctrl in toDispose) {
        if (_pendingDisposeTcCtrls.remove(ctrl)) {
          ctrl.dispose();
        }
      }
    });
  }

  static int? _parseTonToNano(String raw) {
    final normalized = raw.trim().replaceAll(',', '.');
    if (normalized.isEmpty ||
        !RegExp(r'^(?:\d+(?:\.\d*)?|\.\d+)$').hasMatch(normalized)) {
      return null;
    }
    final dot = normalized.indexOf('.');
    final wholeStr = dot < 0 ? normalized : normalized.substring(0, dot);
    final fracStr = dot < 0 ? '' : normalized.substring(dot + 1);
    if (fracStr.length > 9) {
      return null;
    }
    const nanoPerTon = 1000000000;
    const maxInt64 = 0x7FFFFFFFFFFFFFFF;
    const maxWhole = maxInt64 ~/ nanoPerTon;
    const maxFrac = maxInt64 % nanoPerTon;
    final whole = wholeStr.isEmpty ? 0 : int.tryParse(wholeStr);
    if (whole == null || whole < 0 || whole > maxWhole) {
      return null;
    }
    final frac = fracStr.isEmpty ? 0 : int.tryParse(fracStr.padRight(9, '0'));
    if (frac == null || frac < 0) {
      return null;
    }
    if (whole == maxWhole && frac > maxFrac) {
      return null;
    }
    final nano = whole * nanoPerTon + frac;
    return nano > 0 ? nano : null;
  }

  static String _formatTon(int nano, {int maxDecimals = 4}) {
    final neg = nano < 0;
    final absNano = nano.abs();
    final whole = absNano ~/ 1000000000;
    final frac = absNano % 1000000000;
    if (frac == 0) {
      return '${neg ? '-' : ''}$whole';
    }
    var fracStr = frac.toString().padLeft(9, '0');
    if (maxDecimals < 9) {
      fracStr = fracStr.substring(0, maxDecimals);
    }
    fracStr = fracStr.replaceFirst(RegExp(r'0+$'), '');
    if (fracStr.isEmpty) {
      return '${neg ? '-' : ''}$whole';
    }
    return '${neg ? '-' : ''}$whole.$fracStr';
  }

  static int _crc16Ccitt(Uint8List bytes) {
    var crc = 0;
    for (var i = 0; i < 34; i++) {
      crc ^= bytes[i] << 8;
      for (var bit = 0; bit < 8; bit++) {
        if ((crc & 0x8000) != 0) {
          crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
        } else {
          crc = (crc << 1) & 0xFFFF;
        }
      }
    }
    return crc;
  }

  static String _toFriendlyTonAddress(String addr, {bool bounceable = false}) {
    final trimmed = addr.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    if (trimmed.length == 48 &&
        (trimmed.startsWith('UQ') ||
            trimmed.startsWith('EQ') ||
            trimmed.startsWith('kQ') ||
            trimmed.startsWith('0Q'))) {
      try {
        final decoded = base64Url.decode(trimmed);
        if (decoded.length != 36) {
          return trimmed;
        }
        final bytes = Uint8List.fromList(decoded);
        final crc = _crc16Ccitt(bytes);
        if (bytes[34] != ((crc >> 8) & 0xFF) || bytes[35] != (crc & 0xFF)) {
          return trimmed;
        }
        if (bytes[1] != 0x00 && bytes[1] != 0xFF) {
          return trimmed;
        }
        final tag = bytes[0];
        final baseTag = tag & 0x7F;
        if (baseTag != 0x11 && baseTag != 0x51) {
          return trimmed;
        }
        final isTestnet = (tag & 0x80) != 0;
        final desiredTag = (isTestnet ? 0x80 : 0) | (bounceable ? 0x11 : 0x51);
        if (tag == desiredTag) {
          return trimmed;
        }
        bytes[0] = desiredTag;
        final nextCrc = _crc16Ccitt(bytes);
        bytes[34] = (nextCrc >> 8) & 0xFF;
        bytes[35] = nextCrc & 0xFF;
        return base64Url.encode(bytes);
      } catch (_) {
        return trimmed;
      }
    }
    final colon = trimmed.indexOf(':');
    if (colon <= 0) {
      return trimmed;
    }
    final wc = int.tryParse(trimmed.substring(0, colon));
    final hex = trimmed.substring(colon + 1);
    if (wc == null || (wc != 0 && wc != -1) || hex.length != 64) {
      return trimmed;
    }
    final bytes = Uint8List(36);
    bytes[0] = bounceable ? 0x11 : 0x51;
    bytes[1] = wc == -1 ? 0xFF : 0x00;
    for (var i = 0; i < 32; i++) {
      final parsed = int.tryParse(hex.substring(i * 2, i * 2 + 2), radix: 16);
      if (parsed == null) {
        return trimmed;
      }
      bytes[2 + i] = parsed;
    }
    final crc = _crc16Ccitt(bytes);
    bytes[34] = (crc >> 8) & 0xFF;
    bytes[35] = crc & 0xFF;
    return base64Url.encode(bytes);
  }

  static String _shortAddress(String addr) {
    final friendly = _toFriendlyTonAddress(addr);
    if (friendly.length <= 16) {
      return friendly;
    }
    return '${friendly.substring(0, 6)}...${friendly.substring(friendly.length - 6)}';
  }

  static String _formatDate12h(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${months[(dt.month - 1).clamp(0, 11)]} ${dt.day}, $h12:$mm $amPm';
  }

  static String _currencySymbol(String code) {
    switch (code.toUpperCase()) {
      case 'EUR':
        return '€';
      case 'RUB':
        return '₽';
      case 'USD':
        return '\$';
      default:
        return '';
    }
  }

  static String _sanitizeTransferComment(String raw) {
    final collapsed = raw
        .replaceAll(RegExp(r'[\u0000-\u001F\u007F]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (collapsed.isEmpty) {
      return '';
    }
    // Suppress spammy emoji-only or high-emoji-density memo text in overview rows.
    final runes = collapsed.runes.toList(growable: false);
    var alnum = 0;
    var nonBasic = 0;
    for (final r in runes) {
      final isAsciiAlnum = (r >= 48 && r <= 57) ||
          (r >= 65 && r <= 90) ||
          (r >= 97 && r <= 122);
      final isCyrillic = r >= 0x0400 && r <= 0x04FF;
      if (isAsciiAlnum || isCyrillic) {
        alnum++;
      } else if (r > 0x2000) {
        nonBasic++;
      }
    }
    if (alnum == 0 || (nonBasic > 0 && nonBasic * 2 >= alnum)) {
      return '';
    }
    return collapsed;
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final modalW = math.min(500.0, screen.width * 0.92);
    final modalH = math.min(760.0, screen.height * 0.90);

    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: Focus(
          focusNode: _dialogFocus,
          autofocus: true,
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.escape) {
              if (_menuOpen) {
                setState(() => _menuOpen = false);
                return KeyEventResult.handled;
              }
              if (_subView != _WalletSubView.none && !_sending && !_actionBusy) {
                _setSubView(_WalletSubView.none);
              } else {
                Navigator.of(context).pop();
              }
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: ListenableBuilder(
            listenable: widget.store,
            builder: (context, _) {
              final store = widget.store;
              final p = store.palette;
              final config = store.config;
              final fontFamily = ExteraTypography.fontFamily(config.fontMode);
              final state = store.walletState;
              final surfaceStyle =
                  config.glassSurfaceStyle == GlassSurfaceStyle.solid
                      ? GlassSurfaceStyle.frosted
                      : config.glassSurfaceStyle;
              final outlineStyle =
                  config.glassOutlineStyle == GlassOutlineStyle.hidden
                      ? GlassOutlineStyle.glare
                      : config.glassOutlineStyle;

              final statusLower = state.status.toLowerCase();
              final missingWallet = !state.available ||
                  statusLower == 'missing' ||
                  statusLower == 'unavailable' ||
                  statusLower == 'absent' ||
                  (!state.ready &&
                      state.address.isEmpty &&
                      !state.locked &&
                      state.balanceNano == 0);
              final isLocked = state.locked || statusLower == 'locked';
              final viewKey = missingWallet
                  ? 'onboarding'
                  : (isLocked ? 'locked' : 'sub_${_subView.name}');
              if (_lastWalletViewKey.isEmpty) {
                _lastWalletViewKey = viewKey;
              } else if (_lastWalletViewKey != viewKey) {
                _navForward = _walletViewRank(viewKey) >=
                    _walletViewRank(_lastWalletViewKey);
                _lastWalletViewKey = viewKey;
              }
              final canvasColor = p.settingsCanvas.withValues(alpha: 1.0);

              return SelectionContainer.disabled(
                child: GlassSurface(
                  palette: p,
                  baseColor: canvasColor,
                  surfaceStyle: surfaceStyle,
                  outlineStyle: outlineStyle,
                  borderRadius: BorderRadius.circular(26),
                  width: modalW,
                  height: modalH,
                  child: Stack(
                    children: <Widget>[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          _buildTopBar(
                            p: p,
                            fontFamily: fontFamily,
                            state: state,
                            missingWallet: missingWallet,
                            isLocked: isLocked,
                          ),
                          Expanded(
                            child: ClipRect(
                              child: AnimatedSwitcher(
                                duration: ExteraMotion.duration(
                                  context,
                                  ExteraSprings.snappyDuration,
                                ),
                                reverseDuration: ExteraMotion.duration(
                                  context,
                                  ExteraSprings.dismissDuration,
                                ),
                                switchInCurve: ExteraMotion.curve(context),
                                switchOutCurve: Curves.easeOutCubic,
                                layoutBuilder:
                                    (currentChild, previousChildren) {
                                  final prevIgnored = <Widget>[
                                    for (final prev in previousChildren)
                                      IgnorePointer(child: prev),
                                  ];
                                  return Stack(
                                    fit: StackFit.expand,
                                    children: _navForward
                                        ? <Widget>[
                                            ...prevIgnored,
                                            if (currentChild != null)
                                              currentChild,
                                          ]
                                        : <Widget>[
                                            if (currentChild != null)
                                              currentChild,
                                            ...prevIgnored,
                                          ],
                                  );
                                },
                                transitionBuilder: (child, animation) {
                                  return AnimatedBuilder(
                                    animation: animation,
                                    child: child,
                                    builder: (context, inner) {
                                      final isCurrent = inner?.key ==
                                          ValueKey<String>(_lastWalletViewKey);
                                      final isForeground = isCurrent
                                          ? _navForward
                                          : !_navForward;
                                      final t =
                                          animation.value.clamp(0.0, 1.0);
                                      if (isForeground) {
                                        return FractionalTranslation(
                                          translation: Offset(1.0 - t, 0.0),
                                          child: inner,
                                        );
                                      }
                                      final scrimAlpha = (1.0 - t) * 0.28;
                                      return FractionalTranslation(
                                        translation:
                                            Offset(-0.24 * (1.0 - t), 0.0),
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: <Widget>[
                                            if (inner != null) inner,
                                            if (scrimAlpha > 0.001)
                                              IgnorePointer(
                                                child: ColoredBox(
                                                  color: Colors.black
                                                      .withValues(
                                                    alpha: scrimAlpha,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      );
                                    },
                                  );
                                },
                                child: KeyedSubtree(
                                  key: ValueKey<String>(viewKey),
                                  child: ClipRect(
                                    child: ColoredBox(
                                      color: canvasColor,
                                      child: missingWallet
                                          ? _buildOnboardingView(
                                              p,
                                              config,
                                              fontFamily,
                                              state,
                                            )
                                          : isLocked
                                              ? _buildLockedVaultView(
                                                  p,
                                                  config,
                                                  fontFamily,
                                                  state,
                                                )
                                              : switch (_subView) {
                                                  _WalletSubView.none =>
                                                    _buildOverview(
                                                      p: p,
                                                      config: config,
                                                      fontFamily: fontFamily,
                                                      state: state,
                                                    ),
                                                  _WalletSubView.send =>
                                                    _buildSendView(
                                                      p: p,
                                                      config: config,
                                                      fontFamily: fontFamily,
                                                      state: state,
                                                    ),
                                                  _WalletSubView.buy =>
                                                    _buildBuyTonView(
                                                      p: p,
                                                      config: config,
                                                      fontFamily: fontFamily,
                                                      state: state,
                                                    ),
                                                  _WalletSubView.staking =>
                                                    _buildStakingView(
                                                      p: p,
                                                      config: config,
                                                      fontFamily: fontFamily,
                                                    ),
                                                  _WalletSubView.security =>
                                                    _buildSecurityView(
                                                      p: p,
                                                      config: config,
                                                      fontFamily: fontFamily,
                                                      state: state,
                                                    ),
                                                  _WalletSubView
                                                      .customizeCard =>
                                                    _buildCustomizeCardView(
                                                      p: p,
                                                      config: config,
                                                      fontFamily: fontFamily,
                                                      state: state,
                                                    ),
                                                  _WalletSubView
                                                      .collectibleDetail =>
                                                    _buildCollectibleDetailView(
                                                      p: p,
                                                      config: config,
                                                      fontFamily: fontFamily,
                                                    ),
                                                },
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_menuOpen &&
                          !missingWallet &&
                          !isLocked &&
                          _subView == _WalletSubView.none) ...<Widget>[
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _menuOpen = false),
                            child: const SizedBox.expand(),
                          ),
                        ),
                        Positioned(
                          top: 62,
                          right: 16,
                          child: _buildOverflowMenu(
                            p: p,
                            surfaceStyle: surfaceStyle,
                            outlineStyle: outlineStyle,
                            fontFamily: fontFamily,
                            state: state,
                          ),
                        ),
                      ],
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
