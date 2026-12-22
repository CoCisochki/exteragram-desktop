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
  final TextEditingController _tcPasscodeCtrl = TextEditingController();
  final TextEditingController _nftDestCtrl = TextEditingController();
  final TextEditingController _nftCommentCtrl = TextEditingController();
  final TextEditingController _nftMaxFeeCtrl = TextEditingController();

  final FocusNode _dialogFocus = FocusNode();

  _WalletTab _tab = _WalletTab.activity;
  _WalletTab _prevTab = _WalletTab.activity;
  _WalletSubView _subView = _WalletSubView.none;
  bool _navForward = true;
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
  Timer? _stakingTimeoutTimer;
  int _lastSeenFeeSeq = 0;
  int _lastSeenSendSeq = 0;
  int _lastActionSeq = 0;
  String _formError = '';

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
    _tcPasscodeCtrl.dispose();
    _nftDestCtrl.dispose();
    _nftCommentCtrl.dispose();
    _nftMaxFeeCtrl.dispose();
    _dialogFocus.dispose();
    super.dispose();
  }

  void _requestStaking({bool notify = true}) {
    _stakingTimeoutTimer?.cancel();
    void begin() {
      _stakingLoading = true;
      _stakingFailed = false;
      _stakingError = '';
    }

    if (notify) {
      setState(begin);
    } else {
      begin();
    }
    widget.store.walletAction(const <String, dynamic>{'action': 'load_staking'});
    _stakingTimeoutTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && widget.store.walletStakingInfo == null && _stakingLoading) {
        setState(() {
          _stakingLoading = false;
          _stakingFailed = true;
          _stakingError = 'Timed out loading staking info';
        });
      }
    });
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final curBal = widget.store.walletState.balanceNano;
    if (_lastKnownBalanceNano == null) {
      _lastKnownBalanceNano = curBal;
    } else if (curBal != _lastKnownBalanceNano) {
      _lastKnownBalanceNano = curBal;
      setState(() => _balancePulseTick++);
    }
    if (widget.store.walletStakingInfo != null &&
        (_stakingLoading || _stakingFailed)) {
      _stakingTimeoutTimer?.cancel();
      setState(() {
        _stakingLoading = false;
        _stakingFailed = false;
        _stakingError = '';
      });
    }
    final fee = widget.store.walletFeeEstimate;
    if (fee != null && fee.seq > _lastSeenFeeSeq) {
      _lastSeenFeeSeq = fee.seq;
      if (_estimatingFee) {
        setState(() {
          _estimatingFee = false;
          if (!fee.ok && fee.error.isNotEmpty) {
            _formError = fee.error;
          }
        });
      }
    }
    final send = widget.store.walletSendResult;
    if (send != null && send.seq > _lastSeenSendSeq) {
      _lastSeenSendSeq = send.seq;
      if (_sending) {
        setState(() {
          _sending = false;
          if (send.ok) {
            _formError = '';
            _navForward = false;
            _subView = _WalletSubView.none;
            _balancePulseTick++;
            _destCtrl.clear();
            _amountCtrl.clear();
            _commentCtrl.clear();
          } else if (send.error.isNotEmpty) {
            _formError = send.error;
          }
        });
      }
    }
  }

  void _onWalletActionResult() {
    final res = widget.store.walletActionResultNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq <= _lastActionSeq) {
      return;
    }
    _lastActionSeq = seq;
    final ok = res['ok'] as bool? ?? false;
    final err = res['error'] as String? ?? '';
    final action = res['action'] as String? ?? '';
    setState(() {
      _actionBusy = false;
      if (ok) {
        _formError = '';
        _confirmingReset = false;
        if (action == 'unlock_vault') {
          _unlockPasscodeCtrl.clear();
        } else if (action == 'change_passcode') {
          _curPasscodeCtrl.clear();
          _newPasscodeCtrl.clear();
          widget.store.showToast('Passcode updated');
        } else if (action == 'save_card') {
          _navForward = false;
          _subView = _WalletSubView.none;
          widget.store.showToast('Wallet card updated');
        } else if (action == 'send_nft' || action == 'move_gift_to_telegram') {
          _navForward = false;
          _subView = _WalletSubView.none;
          _balancePulseTick++;
          _activeCollectible = null;
          _nftDestCtrl.clear();
          _nftCommentCtrl.clear();
        } else if (action == 'tonconnect_connect') {
          _tcLinkCtrl.clear();
        } else if (action == 'refresh') {
          _balancePulseTick++;
        } else if (action == 'stake' || action == 'unstake') {
          _balancePulseTick++;
          _stakeAmountCtrl.clear();
          _stakingAll = false;
          _requestStaking(notify: false);
        }
      } else if (action == 'load_staking') {
        _stakingTimeoutTimer?.cancel();
        _stakingLoading = false;
        _stakingFailed = true;
        _stakingError =
            err.isNotEmpty ? err : 'Failed to load staking info';
      } else if (err.isNotEmpty) {
        _formError = err;
      }
    });
  }

  void _dispatchAction(Map<String, dynamic> payload) {
    setState(() {
      _actionBusy = true;
      _formError = '';
    });
    widget.store.walletAction(payload);
  }

  static int? _parseTonToNano(String raw) {
    final normalized = raw.trim().replaceAll(',', '.');
    if (normalized.isEmpty) {
      return null;
    }
    final val = double.tryParse(normalized);
    if (val == null || val <= 0 || val.isNaN || val.isInfinite) {
      return null;
    }
    return (val * 1000000000.0).round();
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

  static String _toFriendlyTonAddress(String addr, {bool bounceable = false}) {
    final trimmed = addr.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    // Already user-friendly 48-char TON address
    if (trimmed.length == 48 &&
        (trimmed.startsWith('UQ') ||
            trimmed.startsWith('EQ') ||
            trimmed.startsWith('kQ') ||
            trimmed.startsWith('0Q'))) {
      return trimmed;
    }
    final colon = trimmed.indexOf(':');
    if (colon <= 0) {
      return trimmed;
    }
    final wc = int.tryParse(trimmed.substring(0, colon));
    final hex = trimmed.substring(colon + 1);
    if (wc == null || hex.length != 64) {
      return trimmed;
    }
    final bytes = Uint8List(36);
    bytes[0] = bounceable ? 0x11 : 0x51;
    bytes[1] = wc & 0xFF;
    for (var i = 0; i < 32; i++) {
      final parsed = int.tryParse(hex.substring(i * 2, i * 2 + 2), radix: 16);
      if (parsed == null) {
        return trimmed;
      }
      bytes[2 + i] = parsed;
    }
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

  String _resolveSelfCardName() {
    final s = widget.store.session;
    final joined = '${s.selfFirstName} ${s.selfLastName}'.trim();
    final raw = s.selfName.trim().isNotEmpty
        ? s.selfName.trim()
        : (joined.isNotEmpty ? joined : s.selfUsername.trim());
    if (raw.isEmpty) {
      return 'TON WALLET';
    }
    return raw.toUpperCase();
  }

  DialogItem? _findPeerByName(String name) {
    final target = name.trim().toLowerCase();
    if (target.isEmpty) {
      return null;
    }
    for (final d in widget.store.dialogs) {
      if (d.peerId != 0 && d.title.trim().toLowerCase() == target) {
        return d;
      }
    }
    return null;
  }

  void _copyAddress(String address) {
    if (address.isEmpty) {
      return;
    }
    Clipboard.setData(ClipboardData(text: address));
    widget.store.showToast('TON address copied');
  }

  void _openReceiveQr(WalletStateInfo state) {
    final rawAddr =
        state.addressFriendly.isNotEmpty ? state.addressFriendly : state.address;
    final addr = _toFriendlyTonAddress(rawAddr);
    if (addr.isEmpty) {
      return;
    }
    showProfileQrModal(
      context,
      widget.store,
      title: 'Receive TON',
      url: addr,
      subtitle: _shortAddress(addr),
      peerId: widget.store.session.selfId,
      colorIndex: widget.store.session.selfColorIndex,
      isTonAddress: true,
    );
  }

  void _estimateFee() {
    final dest = _destCtrl.text.trim();
    if (dest.isEmpty) {
      setState(() => _formError = 'Enter a recipient TON address or domain');
      return;
    }
    final nano = _parseTonToNano(_amountCtrl.text);
    if (nano == null || nano <= 0) {
      setState(() => _formError = 'Enter a valid TON amount');
      return;
    }
    setState(() {
      _formError = '';
      _estimatingFee = true;
    });
    widget.store.walletEstimateFee(
      dest,
      nano,
      comment: _commentCtrl.text.trim(),
    );
  }

  void _submitSend() {
    final dest = _destCtrl.text.trim();
    if (dest.isEmpty) {
      setState(() => _formError = 'Enter a recipient TON address or domain');
      return;
    }
    final nano = _parseTonToNano(_amountCtrl.text);
    if (nano == null || nano <= 0) {
      setState(() => _formError = 'Enter a valid TON amount');
      return;
    }
    setState(() {
      _formError = '';
      _sending = true;
    });
    widget.store.walletSend(
      dest,
      nano,
      comment: _commentCtrl.text.trim(),
    );
  }

  void _addSeedWord(String raw) {
    final parts = raw
        .trim()
        .toLowerCase()
        .split(RegExp(r'[\s,;]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return;
    }
    setState(() {
      for (final w in parts) {
        if (_seedWords.length < 24) {
          _seedWords.add(w);
        }
      }
      _seedWordCtrl.clear();
    });
  }

  void _openCustomizeCard(WalletStateInfo state) {
    final card = state.ownCard;
    setState(() {
      _menuOpen = false;
      _draftCardBg = card?.backgroundAddress ?? '';
      _draftCardStickers
        ..clear()
        ..addAll(card?.stickerAddresses ?? const <String>[]);
      _formError = '';
      _navForward = true;
      _subView = _WalletSubView.customizeCard;
    });
  }

  void _setSubView(_WalletSubView next) {
    if (_subView == next) {
      return;
    }
    _navForward = next != _WalletSubView.none;
    setState(() {
      _subView = next;
      _formError = '';
    });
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

  void _showTransactionDetailsModal(
    WalletTransferItem tx, {
    required DialogItem? matchedPeer,
    required String friendlyCounterparty,
    required String amountText,
    required String dateLabel,
  }) {
    final hasHash = tx.hash.trim().isNotEmpty;
    final statusLabel = tx.failed
        ? 'Failed'
        : (tx.pending ? 'Pending' : 'Completed');
    final explorerUrl = hasHash
        ? 'https://tonviewer.com/transaction/${tx.hash.trim()}'
        : (friendlyCounterparty.isNotEmpty
            ? 'https://tonviewer.com/$friendlyCounterparty'
            : '');
    final counterpartyLabel = tx.counterpartyName.trim().isNotEmpty
        ? tx.counterpartyName.trim()
        : (friendlyCounterparty.isNotEmpty
            ? friendlyCounterparty
            : (tx.incoming ? 'Unknown sender' : 'Unknown recipient'));
    final cleanComment = tx.comment.trim();

    showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close transaction details',
      barrierColor: Colors.black.withValues(alpha: 0.56),
      builder: (dialogCtx) {
        final p = widget.store.palette;
        final cfg = widget.store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final statusColor = tx.failed
            ? p.danger
            : (tx.pending ? const Color(0xFFF5A623) : _kIncomeGreen);
        final amountColor = tx.failed
            ? p.danger
            : (tx.incoming ? _kIncomeGreen : p.textPrimary);

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Transaction Details',
          fontFamily: fontFamily,
          width: 420,
          maxHeight: 620,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: cfg.sectionRadius,
                  showDividers: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  children: <Widget>[
                    Center(
                      child: matchedPeer != null
                          ? PeerAvatar(
                              size: 52,
                              colorIndex: matchedPeer.colorIndex,
                              initials: matchedPeer.initials,
                              store: widget.store,
                              peerId: matchedPeer.peerId,
                              hasAvatar: matchedPeer.hasAvatar,
                              avatarCorners: 26.0,
                            )
                          : Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: tx.failed ? p.danger : _kRowIconBlue,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: CustomPaint(
                                size: const Size(52, 52),
                                painter: _TransferDirectionPainter(
                                  incoming: tx.incoming,
                                  accentColor:
                                      tx.failed ? p.danger : _kRowIconBlue,
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          amountText,
                          style: TextStyle(
                            color: amountColor,
                            fontSize: 24.0,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            fontFamily: fontFamily,
                          ),
                        ),
                        const SizedBox(width: 7),
                        const _TonDiamondIcon(
                          size: 19,
                          color: Color(0xFF2395F7),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: cfg.sectionRadius,
                  dividerIndent: 16,
                  children: <Widget>[
                    _TxDetailRow(
                      palette: p,
                      fontFamily: fontFamily,
                      label: tx.incoming ? 'From' : 'To',
                      value: counterpartyLabel,
                      useEmoji: tx.counterpartyName.trim().isNotEmpty,
                      monospace: tx.counterpartyName.trim().isEmpty &&
                          friendlyCounterparty.isNotEmpty,
                      onCopy: friendlyCounterparty.isNotEmpty
                          ? () {
                              Clipboard.setData(
                                ClipboardData(text: friendlyCounterparty),
                              );
                              widget.store.showToast('Address copied');
                            }
                          : null,
                    ),
                    if (dateLabel.isNotEmpty)
                      _TxDetailRow(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Date',
                        value: dateLabel,
                      ),
                    _TxDetailRow(
                      palette: p,
                      fontFamily: fontFamily,
                      label: 'Network Fee',
                      value: '${_formatTon(tx.feeNano, maxDecimals: 6)} TON',
                    ),
                    if (tx.stakingKind.trim().isNotEmpty)
                      _TxDetailRow(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Staking',
                        value: tx.stakingKind.trim(),
                      ),
                    if (tx.nftName.trim().isNotEmpty)
                      _TxDetailRow(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Collectible',
                        value: tx.nftName.trim(),
                        useEmoji: true,
                      ),
                    if (cleanComment.isNotEmpty)
                      _TxDetailRow(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Comment',
                        value: cleanComment,
                        useEmoji: true,
                      ),
                    if (hasHash)
                      _TxDetailRow(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Hash',
                        value: tx.hash.trim(),
                        monospace: true,
                        maxLines: 2,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: 'copy',
                        label: hasHash ? 'Copy Hash' : 'Copy Address',
                        onTap: (hasHash || friendlyCounterparty.isNotEmpty)
                            ? () {
                                Clipboard.setData(
                                  ClipboardData(
                                    text: hasHash
                                        ? tx.hash.trim()
                                        : friendlyCounterparty,
                                  ),
                                );
                                widget.store.showToast(
                                  hasHash ? 'Hash copied' : 'Address copied',
                                );
                              }
                            : null,
                      ),
                    ),
                    if (explorerUrl.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 8),
                      ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: 'external',
                        label: 'Open in Tonviewer',
                        expanded: false,
                        onTap: () => unawaited(openExternalUrl(explorerUrl)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _headerTitle() {
    switch (_subView) {
      case _WalletSubView.send:
        return 'Send TON';
      case _WalletSubView.buy:
        return 'Add Funds';
      case _WalletSubView.staking:
        return 'Staking';
      case _WalletSubView.security:
        return 'Security & Backup';
      case _WalletSubView.customizeCard:
        return 'Customize Card';
      case _WalletSubView.collectibleDetail:
        final t = _activeCollectible?.title.trim() ?? '';
        return t.isNotEmpty ? t : 'Collectible';
      case _WalletSubView.none:
        return 'Money';
    }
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

              return SelectionContainer.disabled(
                child: GlassSurface(
                  palette: p,
                  baseColor: p.settingsCanvas,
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
                                switchInCurve: ExteraMotion.curve(context),
                                switchOutCurve: ExteraMotion.curve(
                                  context,
                                  smooth: true,
                                ),
                                layoutBuilder:
                                    (currentChild, previousChildren) {
                                  return Stack(
                                    fit: StackFit.expand,
                                    children: _navForward
                                        ? <Widget>[
                                            ...previousChildren,
                                            if (currentChild != null)
                                              currentChild,
                                          ]
                                        : <Widget>[
                                            if (currentChild != null)
                                              currentChild,
                                            ...previousChildren,
                                          ],
                                  );
                                },
                                transitionBuilder: (child, animation) {
                                  final keyVal =
                                      (child.key as ValueKey<String>?)?.value ??
                                          '';
                                  final isForegroundSub =
                                      keyVal.startsWith('sub_') &&
                                          keyVal != 'sub_none';
                                  if (isForegroundSub) {
                                    final slide = Tween<Offset>(
                                      begin: const Offset(0.24, 0.0),
                                      end: Offset.zero,
                                    ).animate(animation);
                                    return SlideTransition(
                                      position: slide,
                                      child: FadeTransition(
                                        opacity: animation,
                                        child: child,
                                      ),
                                    );
                                  }
                                  final slide = Tween<Offset>(
                                    begin: const Offset(-0.14, 0.0),
                                    end: Offset.zero,
                                  ).animate(animation);
                                  return SlideTransition(
                                    position: slide,
                                    child: FadeTransition(
                                      opacity: Tween<double>(
                                        begin: 0.86,
                                        end: 1.0,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  );
                                },
                                child: KeyedSubtree(
                                  key: ValueKey<String>(
                                    missingWallet
                                        ? 'onboarding'
                                        : (isLocked
                                            ? 'locked'
                                            : 'sub_${_subView.name}'),
                                  ),
                                  child: ClipRect(
                                    child: ColoredBox(
                                      color: p.settingsCanvas,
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

  Widget _buildTopBar({
    required ExteraPalette p,
    required String fontFamily,
    required WalletStateInfo state,
    required bool missingWallet,
    required bool isLocked,
  }) {
    final isSubView = _subView != _WalletSubView.none;
    final showOverviewCapsule = !missingWallet && !isLocked && !isSubView;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(
        children: <Widget>[
          _GlassCircleButton(
            palette: p,
            size: 40,
            tooltip: isSubView ? 'Back' : 'Close (Esc)',
            onTap: () {
              if (_menuOpen) {
                setState(() => _menuOpen = false);
                return;
              }
              if (isSubView) {
                if (!_sending && !_actionBusy) {
                  _setSubView(_WalletSubView.none);
                }
              } else {
                Navigator.of(context).pop();
              }
            },
            child: SolarIcon(
              isSubView ? 'back' : 'close',
              size: 18,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              _headerTitle(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 19.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          if (showOverviewCapsule)
            _MergedHeaderCapsule(
              palette: p,
              hasPendingBadge: state.pendingTonConnectList.isNotEmpty,
              onQrTap: () {
                if (_menuOpen) {
                  setState(() => _menuOpen = false);
                }
                _openReceiveQr(state);
              },
              onMoreTap: () => setState(() => _menuOpen = !_menuOpen),
            )
          else if (isSubView)
            _GlassCircleButton(
              palette: p,
              size: 40,
              tooltip: 'Close (Esc)',
              onTap: () => Navigator.of(context).pop(),
              child: SolarIcon('close', size: 17, color: p.iconSecondary),
            )
          else
            _GlassCircleButton(
              palette: p,
              size: 40,
              tooltip: 'Refresh',
              onTap: () {
                setState(() => _balancePulseTick++);
                widget.store.walletAction(
                  const <String, dynamic>{'action': 'refresh'},
                );
              },
              child: _RefreshVectorIcon(size: 17, color: p.textPrimary),
            ),
        ],
      ),
    );
  }

  Widget _buildOverflowMenu({
    required ExteraPalette p,
    required GlassSurfaceStyle surfaceStyle,
    required GlassOutlineStyle outlineStyle,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final activeCode =
        state.fiatCurrency.isNotEmpty ? state.fiatCurrency.toUpperCase() : 'USD';
    final pendingCount = state.pendingTonConnectList.length;

    return GlassSurface(
      palette: p,
      baseColor: p.settingsCard,
      surfaceStyle: surfaceStyle,
      outlineStyle: outlineStyle,
      borderRadius: BorderRadius.circular(18),
      width: 226,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Currency',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    for (final code in const <String>['USD', 'EUR', 'RUB', 'TON'])
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: code == 'TON' ? 0 : 4,
                          ),
                          child: GestureDetector(
                            onTap: () {
                              widget.store.walletAction(<String, dynamic>{
                                'action': 'set_currency',
                                'currency': code,
                              });
                              setState(() => _menuOpen = false);
                            },
                            child: Container(
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: activeCode == code
                                    ? _kActionBlue
                                    : (p.isDark
                                        ? Colors.white.withValues(alpha: 0.07)
                                        : Colors.black.withValues(alpha: 0.06)),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                code,
                                style: TextStyle(
                                  color: activeCode == code
                                      ? Colors.white
                                      : p.textPrimary,
                                  fontSize: 11.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'palette',
            label: 'Customize Card',
            onTap: () => _openCustomizeCard(state),
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'two_step',
            label: 'Security & Backup',
            onTap: () => setState(() {
              _menuOpen = false;
              _navForward = true;
              _subView = _WalletSubView.security;
              _formError = '';
              _confirmingReset = false;
            }),
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'link',
            label: pendingCount > 0
                ? 'TON Connect ($pendingCount)'
                : 'TON Connect',
            accentDot: pendingCount > 0,
            onTap: () => setState(() {
              _menuOpen = false;
              _prevTab = _tab;
              _tab = _WalletTab.tonConnect;
            }),
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'gift',
            label: 'Collectibles (NFTs)',
            onTap: () => setState(() {
              _menuOpen = false;
              _prevTab = _tab;
              _tab = _WalletTab.collectibles;
            }),
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'history',
            label: 'Refresh',
            customIcon: _RefreshVectorIcon(size: 16, color: p.iconPrimary),
            onTap: () {
              setState(() {
                _menuOpen = false;
                _balancePulseTick++;
              });
              widget.store.walletAction(
                const <String, dynamic>{'action': 'refresh'},
              );
              _requestStaking();
            },
          ),
          _MenuActionRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'external',
            label: 'Open Native Wallet',
            onTap: () {
              setState(() => _menuOpen = false);
              widget.store.openNativeWallet();
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Native Onboarding
  // ---------------------------------------------------------------------------

  Widget _buildOnboardingView(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    WalletStateInfo state,
  ) {
    final suggestions = widget.store.walletWordSuggestions;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.settingsCard,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _kActionBlue.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const _TonDiamondIcon(size: 24, color: _kActionBlue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Set Up TON Wallet',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Create a self-custodial wallet, import a 24-word phrase, or restore from Telegram Cloud.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        height: 1.35,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ExteraPillSelector<_OnboardingMode>(
          palette: p,
          fontFamily: fontFamily,
          value: _onboardingMode,
          options: const <({_OnboardingMode value, String label})>[
            (value: _OnboardingMode.create, label: 'Create New'),
            (value: _OnboardingMode.importSeed, label: '24-Word Seed'),
            (value: _OnboardingMode.restoreBackup, label: 'Cloud Backup'),
          ],
          onChanged: (next) => setState(() {
            _onboardingMode = next;
            _formError = '';
          }),
        ),
        const SizedBox(height: 14),
        if (_onboardingMode == _OnboardingMode.create) ...<Widget>[
          ExteraTextField(
            controller: _cloudPwdCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: 'Cloud Password (optional)',
            hintText: 'For encrypted Telegram Cloud backup',
            obscureText: true,
            prefixIcon: 'two_step',
          ),
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'add',
            label: _actionBusy ? 'Creating Wallet...' : 'Create New Wallet',
            onTap: _actionBusy
                ? null
                : () => _dispatchAction(<String, dynamic>{
                      'action': 'create_new',
                      'cloudPassword': _cloudPwdCtrl.text,
                    }),
          ),
        ] else if (_onboardingMode == _OnboardingMode.importSeed) ...<Widget>[
          Row(
            children: <Widget>[
              Text(
                'Words (${_seedWords.length}/24)',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
              const Spacer(),
              if (_seedWords.isNotEmpty)
                GestureDetector(
                  onTap: () => setState(() => _seedWords.clear()),
                  child: Text(
                    'Clear all',
                    style: TextStyle(
                      color: p.danger,
                      fontSize: 12.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
            ],
          ),
          if (_seedWords.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: List<Widget>.generate(_seedWords.length, (idx) {
                return GestureDetector(
                  onTap: () => setState(() => _seedWords.removeAt(idx)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          '${idx + 1}. ${_seedWords[idx]}',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                          ),
                        ),
                        const SizedBox(width: 4),
                        SolarIcon('close', size: 11, color: p.iconSecondary),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ],
          const SizedBox(height: 10),
          ExteraTextField(
            controller: _seedWordCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText:
                'Word #${(_seedWords.length + 1).clamp(1, 24)} (or paste 24 words)',
            hintText: 'Type word prefix...',
            onChanged: (val) {
              if (val.contains(' ') || val.contains('\n')) {
                _addSeedWord(val);
              } else {
                widget.store.walletAction(<String, dynamic>{
                  'action': 'wordlist_suggest',
                  'prefix': val.trim().toLowerCase(),
                });
              }
            },
            onSubmitted: _addSeedWord,
            trailing: GestureDetector(
              onTap: () => _addSeedWord(_seedWordCtrl.text),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Add',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ),
          ),
          if (suggestions.isNotEmpty &&
              _seedWordCtrl.text.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: suggestions.take(8).map((word) {
                return GestureDetector(
                  onTap: () => _addSeedWord(word),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      word,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                );
              }).toList(growable: false),
            ),
          ],
          const SizedBox(height: 10),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: config.sectionRadius,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'two_step',
                title: 'Restore existing custody only',
                subtitle: 'Skip creating a new backup entry',
                switchValue: _importUseRestorePhrase,
                md3Controls: config.md3Controls,
                transitionMode: config.transitionMode,
                onSwitchChanged: (v) =>
                    setState(() => _importUseRestorePhrase = v),
              ),
            ],
          ),
          if (!_importUseRestorePhrase) ...<Widget>[
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _cloudPwdCtrl,
              palette: p,
              fontFamily: fontFamily,
              labelText: 'Cloud Password (optional)',
              hintText: 'Encrypt cloud backup with 2FA password',
              obscureText: true,
              prefixIcon: 'two_step',
            ),
          ],
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'check',
            label: _actionBusy ? 'Importing...' : 'Import Wallet',
            onTap: _actionBusy || _seedWords.length != 24
                ? null
                : () {
                    if (_importUseRestorePhrase) {
                      _dispatchAction(<String, dynamic>{
                        'action': 'restore_phrase',
                        'words': List<String>.from(_seedWords),
                      });
                    } else {
                      _dispatchAction(<String, dynamic>{
                        'action': 'import_seed',
                        'words': List<String>.from(_seedWords),
                        'cloudPassword': _cloudPwdCtrl.text,
                      });
                    }
                  },
          ),
        ] else ...<Widget>[
          ExteraTextField(
            controller: _cloudPwdCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: 'Cloud Password',
            hintText: 'Telegram 2FA password (if set)',
            obscureText: true,
            prefixIcon: 'two_step',
          ),
          const SizedBox(height: 14),
          ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'download',
            label: _actionBusy ? 'Restoring...' : 'Restore from Cloud Backup',
            onTap: _actionBusy
                ? null
                : () => _dispatchAction(<String, dynamic>{
                      'action': 'restore_backup',
                      'cloudPassword': _cloudPwdCtrl.text,
                    }),
          ),
        ],
        if (_formError.isNotEmpty || state.error.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError.isNotEmpty ? _formError : state.error,
          ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Locked Vault View
  // ---------------------------------------------------------------------------

  Widget _buildLockedVaultView(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    WalletStateInfo state,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      children: <Widget>[
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const SolarIcon(
              'two_step',
              size: 30,
              color: Color(0xFFF59E0B),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Wallet Vault Locked',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 17.0,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Enter your local wallet passcode to unlock signing and transfers.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12.8,
            fontFamily: fontFamily,
          ),
        ),
        const SizedBox(height: 18),
        ExteraTextField(
          controller: _unlockPasscodeCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Wallet Passcode',
          hintText: 'Enter passcode',
          obscureText: true,
          autofocus: true,
          prefixIcon: 'privacy',
          onSubmitted: (_) => _dispatchAction(<String, dynamic>{
            'action': 'unlock_vault',
            'passcode': _unlockPasscodeCtrl.text,
          }),
        ),
        if (_formError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
        ],
        const SizedBox(height: 14),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'two_step',
          label: _actionBusy ? 'Unlocking...' : 'Unlock Vault',
          onTap: _actionBusy
              ? null
              : () => _dispatchAction(<String, dynamic>{
                    'action': 'unlock_vault',
                    'passcode': _unlockPasscodeCtrl.text,
                  }),
        ),
        const SizedBox(height: 10),
        ExteraDangerButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'delete',
          label: _confirmingReset
              ? 'Confirm Reset Device Custody'
              : 'Reset Device Custody',
          onTap: _actionBusy
              ? null
              : () {
                  if (!_confirmingReset) {
                    setState(() => _confirmingReset = true);
                    return;
                  }
                  _dispatchAction(
                    const <String, dynamic>{'action': 'reset_custody'},
                  );
                },
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Overview (1:1 Physical Bank Card + Action Row + Staking + Activity)
  // ---------------------------------------------------------------------------

  Widget _buildOverview({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final activeCode =
        state.fiatCurrency.isNotEmpty ? state.fiatCurrency.toUpperCase() : 'USD';
    final fiatSym = _currencySymbol(activeCode);
    final fiatText = state.tonUsdRate > 0 && activeCode != 'TON'
        ? '$fiatSym${(state.balanceTon * state.tonUsdRate).toStringAsFixed(2)}'
        : '';

    final rawAddr =
        state.addressFriendly.isNotEmpty ? state.addressFriendly : state.address;
    final friendlyAddr = _toFriendlyTonAddress(rawAddr);
    final staking = widget.store.walletStakingInfo;
    final aprPct = (staking != null && staking.apr > 0)
        ? (staking.apr <= 1.0 ? staking.apr * 100.0 : staking.apr)
        : 0.0;
    final aprLabel = aprPct > 0
        ? 'Earn ${aprPct.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}% per year'
        : 'Earn with TON Staking';

    final cardTint = (state.ownCard != null &&
            state.ownCard!.backgroundAddress.isNotEmpty)
        ? p.accent
        : null;
    final animateStickers = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.stickersPanel);

    final animateCardEffects = widget.store.coreSettings
            .isAnimationEnabled(PowerSavingBits.animations) &&
        ExteraMotion.animationsEnabled(context);
    final tabForward = _tab.index >= _prevTab.index;
    final tabCurve = ExteraMotion.curve(context, smooth: true);
    final tabDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 220),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      children: <Widget>[
        _PhysicalBankCard(
          balanceText: _formatTon(state.balanceNano, maxDecimals: 4),
          fiatText: fiatText,
          holderName: _resolveSelfCardName(),
          friendlyAddress: friendlyAddr,
          palette: p,
          fontFamily: fontFamily,
          customTint: cardTint,
          ownCard: state.ownCard,
          collectibles: state.collectibles,
          store: widget.store,
          animate: animateStickers,
          animateEffects: animateCardEffects,
          pulseTick: _balancePulseTick,
          onChipTap: () => _openReceiveQr(state),
          onAddressTap: () => _copyAddress(friendlyAddr),
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Expanded(
              child: _SolidBluePillButton(
                label: 'Add Funds',
                fontFamily: fontFamily,
                onTap: () {
                  _setSubView(_WalletSubView.buy);
                  widget.store.walletAction(<String, dynamic>{
                    'action': 'request_onramp',
                    'currency': _onrampCurrency,
                  });
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SolidBluePillButton(
                label: 'Send',
                fontFamily: fontFamily,
                onTap: () => _setSubView(_WalletSubView.send),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _StakingBannerCard(
          palette: p,
          fontFamily: fontFamily,
          title: aprLabel,
          subtitle: 'Withdraw any time',
          onTap: () {
            _setSubView(_WalletSubView.staking);
            _requestStaking();
          },
        ),
        const SizedBox(height: 14),
        ExteraSlidingPillBar<_WalletTab>(
          items: <ExteraPillTabItem<_WalletTab>>[
            const ExteraPillTabItem<_WalletTab>(
              value: _WalletTab.activity,
              label: 'Activity',
            ),
            const ExteraPillTabItem<_WalletTab>(
              value: _WalletTab.collectibles,
              label: 'Collectibles',
            ),
            ExteraPillTabItem<_WalletTab>(
              value: _WalletTab.tonConnect,
              label: 'TON Connect',
              badgeCount: state.pendingTonConnectList.length,
            ),
          ],
          selected: _tab,
          onSelected: (next) {
            if (_tab == next) {
              return;
            }
            setState(() {
              _prevTab = _tab;
              _tab = next;
            });
          },
          pillColor: p.isDark
              ? Colors.white.withValues(alpha: 0.13)
              : Colors.black.withValues(alpha: 0.08),
          backgroundColor: p.settingsCard,
          activeTextColor: p.textPrimary,
          inactiveTextColor: p.textSecondary,
          badgeColor: p.accent,
          badgeTextColor: p.onAccent,
          height: 38,
          padding: const EdgeInsets.all(3),
          fontFamily: fontFamily,
        ),
        const SizedBox(height: 12),
        ClipRect(
          child: AnimatedSize(
            duration: tabDuration,
            curve: tabCurve,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: tabDuration,
              switchInCurve: tabCurve,
              switchOutCurve: tabCurve,
              layoutBuilder: (currentChild, previousChildren) {
                return Stack(
                  alignment: Alignment.topCenter,
                  children: <Widget>[
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                );
              },
              transitionBuilder: (child, animation) {
                final isEntering =
                    child.key == ValueKey<_WalletTab>(_tab);
                final dx = isEntering
                    ? (tabForward ? 0.14 : -0.14)
                    : (tabForward ? -0.10 : 0.10);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: Offset(dx, 0.0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: KeyedSubtree(
                key: ValueKey<_WalletTab>(_tab),
                child: ColoredBox(
                  color: p.settingsCanvas,
                  child: _buildTabBody(p, config, fontFamily, state),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabBody(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    WalletStateInfo state,
  ) {
    switch (_tab) {
      case _WalletTab.activity:
        if (state.transfers.isEmpty) {
          return _EmptyWalletCard(
            icon: 'history',
            title: 'No Activity Yet',
            subtitle: 'Recent TON transfers will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              decoration: BoxDecoration(
                color: p.settingsCard,
                borderRadius: BorderRadius.circular(20),
              ),
              clipBehavior: Clip.antiAlias,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: <Widget>[
                  for (var i = 0; i < state.transfers.length; i++) ...<Widget>[
                    if (i > 0)
                      Container(
                        margin: const EdgeInsets.only(left: 68, right: 14),
                        height: 0.7,
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.07),
                      ),
                    Builder(
                      builder: (_) {
                        final tx = state.transfers[i];
                        final matchedPeer =
                            _findPeerByName(tx.counterpartyName);
                        final friendlyCounterparty =
                            _toFriendlyTonAddress(tx.counterparty);
                        final amountText =
                            '${tx.incoming ? '+' : '-'}${_formatTon(tx.amountNano, maxDecimals: 4)}';
                        final dateLabel = _formatDate12h(tx.date);
                        return _TransferRow(
                          tx: tx,
                          store: widget.store,
                          palette: p,
                          fontFamily: fontFamily,
                          matchedPeer: matchedPeer,
                          friendlyCounterparty: friendlyCounterparty,
                          amountText: amountText,
                          dateLabel: dateLabel,
                          sanitizedComment: _sanitizeTransferComment(tx.comment),
                          onTap: () => _showTransactionDetailsModal(
                            tx,
                            matchedPeer: matchedPeer,
                            friendlyCounterparty: friendlyCounterparty,
                            amountText: amountText,
                            dateLabel: dateLabel,
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            if (state.historyHasNext) ...<Widget>[
              const SizedBox(height: 10),
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: 'Load More Activity',
                onTap: () => widget.store.walletAction(
                  const <String, dynamic>{'action': 'load_more_history'},
                ),
              ),
            ],
          ],
        );

      case _WalletTab.collectibles:
        if (state.collectibles.isEmpty) {
          return _EmptyWalletCard(
            icon: 'gift',
            title: 'No Collectibles',
            subtitle: 'TON NFTs and collectible gifts will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        final animate = widget.store.coreSettings
            .isAnimationEnabled(PowerSavingBits.stickersPanel);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.82,
              ),
              itemCount: state.collectibles.length,
              itemBuilder: (context, index) {
                final c = state.collectibles[index];
                return GestureDetector(
                  onTap: () => setState(() {
                    _activeCollectible = c;
                    _nftDestCtrl.clear();
                    _nftCommentCtrl.clear();
                    _nftMaxFeeCtrl.clear();
                    _formError = '';
                    _navForward = true;
                    _subView = _WalletSubView.collectibleDetail;
                  }),
                  child: _CollectibleCard(
                    store: widget.store,
                    item: c,
                    palette: p,
                    animate: animate,
                    fontFamily: fontFamily,
                  ),
                );
              },
            ),
            if (state.collectiblesHasNext) ...<Widget>[
              const SizedBox(height: 10),
              ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: 'Load More Collectibles',
                onTap: () => widget.store.walletAction(
                  const <String, dynamic>{'action': 'load_more_collectibles'},
                ),
              ),
            ],
          ],
        );

      case _WalletTab.tonConnect:
        return _buildTonConnectSection(p, fontFamily, state);
    }
  }

  // ---------------------------------------------------------------------------
  // 4. Send, Buy, Staking, Security, Customize Card, Collectible Detail
  // ---------------------------------------------------------------------------

  Widget _buildSendView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final feeEst = widget.store.walletFeeEstimate;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: p.settingsCard,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: <Widget>[
              Text(
                'Available:',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.8,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${_formatTon(state.balanceNano, maxDecimals: 6)} TON',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              if (state.balanceNano > 0) ...<Widget>[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => _amountCtrl.text =
                      _formatTon(state.balanceNano, maxDecimals: 6),
                  child: Text(
                    'Max',
                    style: TextStyle(
                      color: _kActionBlue,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        ExteraTextField(
          controller: _destCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Recipient',
          hintText: 'TON address or .ton domain',
          prefixIcon: 'profile',
          autofocus: true,
        ),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _amountCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Amount (TON)',
          hintText: '0.0',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          prefixIcon: 'filter_money',
        ),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _commentCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Comment (optional)',
          hintText: 'Public memo or tag',
          prefixIcon: 'mini_quote',
        ),
        const SizedBox(height: 12),
        if (feeEst != null && feeEst.ok)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _kActionBlue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                const SolarIcon('info', size: 15, color: _kActionBlue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Estimated fee: ~${_formatTon(feeEst.feeNano, maxDecimals: 6)} TON',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _kActionBlue,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_formError.isNotEmpty) ...<Widget>[
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: <Widget>[
            Expanded(
              child: ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                label: _estimatingFee ? 'Estimating...' : 'Estimate Fee',
                onTap: _estimatingFee || _sending ? null : _estimateFee,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ExteraPrimaryButton(
                palette: p,
                fontFamily: fontFamily,
                icon: _sending ? null : 'send',
                label: _sending ? 'Sending...' : 'Send TON',
                onTap: _sending ? null : _submitSend,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBuyTonView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final url = widget.store.walletOnrampUrl;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'qr',
              title: 'Receive TON via QR Code',
              subtitle: 'Show your wallet QR & copy friendly address',
              onTap: () => _openReceiveQr(state),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Or select your payment currency to generate a verified TON on-ramp link.',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12.8,
            height: 1.4,
            fontFamily: fontFamily,
          ),
        ),
        const SizedBox(height: 12),
        ExteraPillSelector<String>(
          palette: p,
          fontFamily: fontFamily,
          value: _onrampCurrency,
          options: const <({String value, String label})>[
            (value: 'USD', label: 'USD'),
            (value: 'EUR', label: 'EUR'),
            (value: 'RUB', label: 'RUB'),
          ],
          onChanged: (code) {
            setState(() => _onrampCurrency = code);
            _dispatchAction(<String, dynamic>{
              'action': 'request_onramp',
              'currency': code,
            });
          },
        ),
        const SizedBox(height: 14),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'filter_money',
          label: _actionBusy ? 'Requesting Link...' : 'Refresh On-Ramp Link',
          onTap: _actionBusy
              ? null
              : () => _dispatchAction(<String, dynamic>{
                    'action': 'request_onramp',
                    'currency': _onrampCurrency,
                  }),
        ),
        if (url.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: config.sectionRadius,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'external',
                title: 'Checkout Link Ready',
                subtitle: url,
                onTap: () => openExternalUrl(url),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'copy',
                  label: 'Copy URL',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: url));
                    widget.store.showToast('On-ramp URL copied');
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'external',
                  label: 'Open Browser',
                  onTap: () => openExternalUrl(url),
                ),
              ),
            ],
          ),
        ],
        if (_formError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
        ],
      ],
    );
  }

  Widget _buildStakingView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
  }) {
    final staking = widget.store.walletStakingInfo;
    if (staking == null) {
      if (_stakingFailed || !_stakingLoading) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SolarIcon('info', size: 32, color: p.danger),
                const SizedBox(height: 12),
                Text(
                  _stakingError.isNotEmpty
                      ? _stakingError
                      : 'Failed to load staking info',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.5,
                    height: 1.35,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 16),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Retry',
                  height: 40,
                  onTap: _requestStaking,
                ),
              ],
            ),
          ),
        );
      }
      return Center(
        child: ExteraM3Loader(
          color: _kActionBlue,
          size: 30,
          enabled: config.newLoadingStyle,
        ),
      );
    }
    final maxNano =
        _stakingDeposit ? staking.availableNano : staking.stakedNano;
    final aprPct = staking.apr <= 1.0 ? staking.apr * 100.0 : staking.apr;
    final aprText =
        '${aprPct.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}%';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          showDividers: config.dividerStyle == DividerStyle.line,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Estimated APR',
              trailingText: aprText,
              minHeight: 42,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Staked',
              trailingText: '${_formatTon(staking.stakedNano)} TON',
              minHeight: 42,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Available',
              trailingText: '${_formatTon(staking.availableNano)} TON',
              minHeight: 42,
            ),
            if (staking.pendingNano > 0)
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: 'Pending',
                trailingText: '${_formatTon(staking.pendingNano)} TON',
                minHeight: 42,
              ),
            if (staking.yearlyNano > 0)
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: 'Est. Yearly Reward',
                trailingText: '${_formatTon(staking.yearlyNano)} TON',
                minHeight: 42,
              ),
          ],
        ),
        const SizedBox(height: 12),
        ExteraPillSelector<bool>(
          palette: p,
          fontFamily: fontFamily,
          value: _stakingDeposit,
          options: const <({bool value, String label})>[
            (value: true, label: 'Stake'),
            (value: false, label: 'Unstake'),
          ],
          onChanged: (v) => setState(() {
            _stakingDeposit = v;
            _stakingAll = false;
            _stakeAmountCtrl.clear();
          }),
        ),
        const SizedBox(height: 10),
        ExteraTextField(
          controller: _stakeAmountCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: _stakingDeposit
              ? 'Amount to Stake (TON)'
              : 'Amount to Unstake (TON)',
          hintText: '0.0',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) {
            if (_stakingAll) {
              setState(() => _stakingAll = false);
            }
          },
          trailing: maxNano > 0
              ? GestureDetector(
                  onTap: () => setState(() {
                    _stakingAll = true;
                    _stakeAmountCtrl.text =
                        _formatTon(maxNano, maxDecimals: 6);
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _kActionBlue.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Max',
                      style: TextStyle(
                        color: _kActionBlue,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ),
                )
              : null,
        ),
        if (_formError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
        ],
        const SizedBox(height: 12),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'filter_money',
          label: _actionBusy
              ? 'Submitting...'
              : (_stakingDeposit ? 'Stake TON' : 'Unstake TON'),
          onTap: _actionBusy ||
                  (_stakingDeposit &&
                      (staking.halted || staking.depositsClosed))
              ? null
              : () {
                  final nano = _parseTonToNano(_stakeAmountCtrl.text);
                  if ((nano == null || nano <= 0) && !_stakingAll) {
                    setState(() => _formError = 'Enter a valid TON amount');
                    return;
                  }
                  _dispatchAction(<String, dynamic>{
                    'action': _stakingDeposit ? 'stake' : 'unstake',
                    'amountNano': nano ?? maxNano,
                    'all': _stakingAll,
                  });
                },
        ),
      ],
    );
  }

  Widget _buildSecurityView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final phrase = widget.store.walletRevealedPhrase;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          showDividers: config.dividerStyle == DividerStyle.line,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'two_step',
              title: 'Custody Mode',
              trailingText: state.custodyMode.isNotEmpty
                  ? state.custodyMode
                  : 'Local Vault',
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'saved',
              title: 'Cloud Backup',
              trailingText: state.backupEnabled ? 'Enabled' : 'Disabled',
            ),
          ],
        ),
        const SizedBox(height: 12),
        ExteraSectionHeader(
          title: 'Recovery Phrase',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraTextField(
          controller: _cloudPwdCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Cloud Password (if required)',
          hintText: '2FA password',
          obscureText: true,
          prefixIcon: 'privacy',
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: ExteraTonalButton(
                palette: p,
                fontFamily: fontFamily,
                icon: 'eye',
                label: _actionBusy ? 'Loading...' : 'Reveal 24 Words',
                onTap: _actionBusy
                    ? null
                    : () => _dispatchAction(<String, dynamic>{
                          'action': 'reveal_phrase',
                          'cloudPassword': _cloudPwdCtrl.text,
                        }),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: state.backupEnabled
                  ? ExteraDangerButton(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'close',
                      label: 'Disable Backup',
                      onTap: _actionBusy
                          ? null
                          : () => _dispatchAction(<String, dynamic>{
                                'action': 'disable_backup',
                                'cloudPassword': _cloudPwdCtrl.text,
                              }),
                    )
                  : ExteraTonalButton(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'saved',
                      label: 'Enable Backup',
                      onTap: _actionBusy
                          ? null
                          : () => _dispatchAction(
                                const <String, dynamic>{
                                  'action': 'enable_backup',
                                },
                              ),
                    ),
            ),
          ],
        ),
        if (phrase.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.settingsCard,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: <Widget>[
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 6,
                    mainAxisSpacing: 6,
                    childAspectRatio: 2.8,
                  ),
                  itemCount: phrase.length,
                  itemBuilder: (_, idx) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.045),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${idx + 1}. ${phrase[idx]}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          fontFamily: 'RobotoMono',
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'copy',
                  label: 'Copy 24-Word Phrase',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: phrase.join(' ')));
                    widget.store.showToast('Recovery phrase copied');
                  },
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        ExteraSectionHeader(
          title: 'Vault Passcode',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraTextField(
          controller: _curPasscodeCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Current Passcode (if set)',
          obscureText: true,
        ),
        const SizedBox(height: 8),
        ExteraTextField(
          controller: _newPasscodeCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'New Passcode',
          obscureText: true,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'privacy',
          label: _actionBusy ? 'Updating...' : 'Change Passcode',
          onTap: _actionBusy || _newPasscodeCtrl.text.isEmpty
              ? null
              : () => _dispatchAction(<String, dynamic>{
                    'action': 'change_passcode',
                    'oldPasscode': _curPasscodeCtrl.text,
                    'newPasscode': _newPasscodeCtrl.text,
                  }),
        ),
        const SizedBox(height: 10),
        ExteraDangerButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'delete',
          label: _confirmingReset
              ? 'Confirm Reset Device Custody'
              : 'Reset Device Custody',
          onTap: _actionBusy
              ? null
              : () {
                  if (!_confirmingReset) {
                    setState(() => _confirmingReset = true);
                    return;
                  }
                  _dispatchAction(
                    const <String, dynamic>{'action': 'reset_custody'},
                  );
                },
        ),
        if (_formError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
        ],
      ],
    );
  }

  Widget _buildCustomizeCardView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletStateInfo state,
  }) {
    final items = state.collectibles;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Card Background',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          showDividers: config.dividerStyle == DividerStyle.line,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'palette',
              title: 'Default TON Card',
              trailing: SolarIcon(
                _draftCardBg.isEmpty ? 'check_circle' : 'add',
                size: 18,
                color: _draftCardBg.isEmpty ? p.accent : p.iconSecondary,
              ),
              onTap: () => setState(() => _draftCardBg = ''),
            ),
            for (final c in items)
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'gift',
                title: c.title.isNotEmpty ? c.title : 'Collectible',
                subtitle: c.collectionTitle,
                trailing: SolarIcon(
                  _draftCardBg == c.address ? 'check_circle' : 'add',
                  size: 18,
                  color:
                      _draftCardBg == c.address ? p.accent : p.iconSecondary,
                ),
                onTap: () => setState(() => _draftCardBg = c.address),
              ),
          ],
        ),
        if (items.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          ExteraSectionHeader(
            title: 'Card Stickers (${_draftCardStickers.length} selected)',
            palette: p,
            fontFamily: fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: config.sectionRadius,
            showDividers: config.dividerStyle == DividerStyle.line,
            children: items.map((c) {
              final checked = _draftCardStickers.contains(c.address);
              return ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'sticker',
                title: c.title.isNotEmpty ? c.title : 'Collectible',
                trailing: SolarIcon(
                  checked ? 'check_circle' : 'add',
                  size: 18,
                  color: checked ? p.accent : p.iconSecondary,
                ),
                onTap: () {
                  setState(() {
                    if (checked) {
                      _draftCardStickers.remove(c.address);
                    } else {
                      _draftCardStickers.add(c.address);
                    }
                  });
                },
              );
            }).toList(growable: false),
          ),
        ],
        if (_formError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
        ],
        const SizedBox(height: 14),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'check',
          label: _actionBusy ? 'Saving Card...' : 'Save Wallet Card',
          onTap: _actionBusy
              ? null
              : () => _dispatchAction(<String, dynamic>{
                    'action': 'save_card',
                    'background': _draftCardBg,
                    'stickers': _draftCardStickers.toList(growable: false),
                  }),
        ),
      ],
    );
  }

  Widget _buildCollectibleDetailView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
  }) {
    final c = _activeCollectible;
    if (c == null) {
      return const SizedBox.shrink();
    }
    final isGiftNft =
        c.isGift || c.giftId != 0 || c.kind.toLowerCase().contains('gift');
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        Center(
          child: SizedBox(
            width: 110,
            height: 110,
            child: _CollectiblePreview(
              store: widget.store,
              item: c,
              size: 104,
              animate: widget.store.coreSettings
                  .isAnimationEnabled(PowerSavingBits.stickersPanel),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          c.title.isNotEmpty ? c.title : 'Collectible',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 16.5,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
        if (c.collectionTitle.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            c.collectionTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.5,
              fontFamily: fontFamily,
            ),
          ),
        ],
        const SizedBox(height: 12),
        ExteraSectionHeader(
          title: 'Send NFT',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraTextField(
          controller: _nftDestCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Recipient Address or .ton',
          hintText: 'UQ... or user.ton',
          prefixIcon: 'profile',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        ExteraTextField(
          controller: _nftCommentCtrl,
          palette: p,
          fontFamily: fontFamily,
          labelText: 'Comment (optional)',
          prefixIcon: 'mini_quote',
        ),
        const SizedBox(height: 10),
        ExteraPrimaryButton(
          palette: p,
          fontFamily: fontFamily,
          icon: 'send',
          label: _actionBusy ? 'Sending NFT...' : 'Send NFT',
          onTap: _actionBusy || _nftDestCtrl.text.trim().isEmpty
              ? null
              : () => _dispatchAction(<String, dynamic>{
                    'action': 'send_nft',
                    'address': c.address,
                    'destination': _nftDestCtrl.text.trim(),
                    'comment': _nftCommentCtrl.text.trim(),
                  }),
        ),
        if (isGiftNft) ...<Widget>[
          const SizedBox(height: 14),
          ExteraSectionHeader(
            title: 'Move Gift to Telegram',
            palette: p,
            fontFamily: fontFamily,
          ),
          ExteraTextField(
            controller: _nftMaxFeeCtrl,
            palette: p,
            fontFamily: fontFamily,
            labelText: 'Max Fee (TON, optional)',
            hintText: '0.5',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 8),
          ExteraTonalButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'gift',
            label: 'Move Gift to Telegram',
            onTap: _actionBusy
                ? null
                : () {
                    final maxFeeNano =
                        _parseTonToNano(_nftMaxFeeCtrl.text) ?? 500000000;
                    _dispatchAction(<String, dynamic>{
                      'action': 'move_gift_to_telegram',
                      'address': c.address,
                      'maxFeeNano': maxFeeNano,
                    });
                  },
          ),
        ],
        if (_formError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _WalletErrorBanner(
            palette: p,
            fontFamily: fontFamily,
            text: _formError,
          ),
        ],
      ],
    );
  }

  Widget _buildTonConnectSection(
    ExteraPalette p,
    String fontFamily,
    WalletStateInfo state,
  ) {
    final pending = state.pendingTonConnectList;
    final sessions = state.tonConnectSessions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ExteraTextField(
          controller: _tcLinkCtrl,
          palette: p,
          fontFamily: fontFamily,
          hintText: 'Paste tc:// TON Connect link...',
          prefixIcon: 'link',
          trailing: GestureDetector(
            onTap: () {
              final link = _tcLinkCtrl.text.trim();
              if (link.isEmpty) {
                return;
              }
              _dispatchAction(<String, dynamic>{
                'action': 'tonconnect_connect',
                'link': link,
              });
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _kActionBlue.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Connect',
                style: TextStyle(
                  color: _kActionBlue,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ),
        ),
        if (pending.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          ExteraSectionHeader(
            title: 'Pending Requests (${pending.length})',
            palette: p,
            fontFamily: fontFamily,
          ),
          for (final req in pending)
            _TonConnectPendingCard(
              req: req,
              palette: p,
              fontFamily: fontFamily,
              passcodeCtrl: _tcPasscodeCtrl,
              busy: _actionBusy,
              onApprove: () => _dispatchAction(<String, dynamic>{
                'action': 'tonconnect_approve',
                'id': req.id,
                if (_tcPasscodeCtrl.text.isNotEmpty)
                  'passcode': _tcPasscodeCtrl.text,
              }),
              onReject: () => _dispatchAction(<String, dynamic>{
                'action': 'tonconnect_reject',
                'id': req.id,
              }),
            ),
        ],
        const SizedBox(height: 12),
        if (sessions.isEmpty && pending.isEmpty)
          _EmptyWalletCard(
            icon: 'link',
            title: 'No Connected Apps',
            subtitle: 'Paste a tc:// link above to connect a dApp.',
            palette: p,
            fontFamily: fontFamily,
          )
        else ...<Widget>[
          if (sessions.isNotEmpty)
            ExteraSectionHeader(
              title: 'Connected Apps (${sessions.length})',
              palette: p,
              fontFamily: fontFamily,
            ),
          Container(
            decoration: BoxDecoration(
              color: p.settingsCard,
              borderRadius: BorderRadius.circular(20),
            ),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: <Widget>[
                for (final session in sessions)
                  _TonConnectRow(
                    session: session,
                    palette: p,
                    fontFamily: fontFamily,
                    dateLabel: _formatDate12h(session.connectedAt),
                    onDisconnect: () => _dispatchAction(<String, dynamic>{
                      'action': 'tonconnect_disconnect',
                      'sessionId': session.id,
                    }),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// =============================================================================
// Physical Bank Card & Header Chrome
// =============================================================================

class _PhysicalBankCard extends StatefulWidget {
  const _PhysicalBankCard({
    required this.balanceText,
    required this.fiatText,
    required this.holderName,
    required this.friendlyAddress,
    required this.palette,
    required this.fontFamily,
    required this.onChipTap,
    required this.onAddressTap,
    this.customTint,
    this.ownCard,
    this.collectibles = const <WalletCollectibleItem>[],
    this.store,
    this.animate = true,
    this.animateEffects = true,
    this.pulseTick = 0,
  });

  final String balanceText;
  final String fiatText;
  final String holderName;
  final String friendlyAddress;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onChipTap;
  final VoidCallback onAddressTap;
  final Color? customTint;
  final WalletOwnCardState? ownCard;
  final List<WalletCollectibleItem> collectibles;
  final ChatStore? store;
  final bool animate;
  final bool animateEffects;
  final int pulseTick;

  @override
  State<_PhysicalBankCard> createState() => _PhysicalBankCardState();
}

class _PhysicalBankCardState extends State<_PhysicalBankCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sheenCtrl;
  Offset _tiltTarget = Offset.zero;
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _sheenCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
    if (widget.animateEffects) {
      _sheenCtrl.forward(from: 0.0);
    }
  }

  @override
  void didUpdateWidget(covariant _PhysicalBankCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animateEffects &&
        (widget.pulseTick != oldWidget.pulseTick ||
            widget.balanceText != oldWidget.balanceText)) {
      _sheenCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _sheenCtrl.dispose();
    super.dispose();
  }

  void _updatePointerTilt(Offset localPosition) {
    if (!widget.animateEffects) {
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.width <= 0 || box.size.height <= 0) {
      return;
    }
    final nx = ((localPosition.dx / box.size.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final ny = ((localPosition.dy / box.size.height) * 2.0 - 1.0).clamp(-1.0, 1.0);
    if ((nx - _tiltTarget.dx).abs() > 0.015 ||
        (ny - _tiltTarget.dy).abs() > 0.015) {
      setState(() => _tiltTarget = Offset(nx, ny));
    }
  }

  WalletCollectibleItem? _findBackgroundCollectible() {
    final bgAddr = widget.ownCard?.backgroundAddress.trim() ?? '';
    if (bgAddr.isEmpty) {
      return null;
    }
    for (final item in widget.collectibles) {
      if (item.address.trim() == bgAddr) {
        return item;
      }
    }
    return null;
  }

  Widget? _buildBackgroundMedia(WalletCollectibleItem item) {
    final s = widget.store;
    if (s != null && item.docId != 0) {
      return ValueListenableBuilder<int>(
        valueListenable: s.docThumbByIdNotifier(item.docId),
        builder: (_, __, ___) {
          final thumb = s.docThumbById(item.docId);
          final fallback = (thumb != null && thumb.isNotEmpty)
              ? Image.memory(
                  thumb,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                )
              : const SizedBox.shrink();
          if (!widget.animate) {
            return fallback;
          }
          return AnimatedMediaFrame(
            store: s,
            streamKey: 'wallet_card_bg:${item.docId}',
            docId: item.docId,
            targetSize: 512,
            fit: BoxFit.cover,
            fallbackBytes: thumb,
            placeholder: fallback,
          );
        },
      );
    }
    if (item.imageUrl.trim().isNotEmpty) {
      return Image.network(
        item.imageUrl.trim(),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }
    return null;
  }

  Widget _buildCardSticker(
    Map<String, dynamic> sticker,
    double cardW,
    double cardH,
  ) {
    final s = widget.store;
    if (s == null) {
      return const SizedBox.shrink();
    }
    final rawDoc = sticker['docId'];
    final docId = rawDoc is int
        ? rawDoc
        : (rawDoc is num ? rawDoc.toInt() : (int.tryParse('$rawDoc') ?? 0));
    if (docId == 0) {
      return const SizedBox.shrink();
    }
    final x = (sticker['x'] as num?)?.toDouble() ?? 0.0;
    final y = (sticker['y'] as num?)?.toDouble() ?? 0.0;
    final w = (sticker['width'] as num?)?.toDouble() ?? 0.0;
    final h = (sticker['height'] as num?)?.toDouble() ?? 0.0;
    final rotDeg = (sticker['rotation'] as num?)?.toDouble() ?? 0.0;
    if (!x.isFinite || !y.isFinite || !w.isFinite || !h.isFinite || w <= 0 || h <= 0) {
      return const SizedBox.shrink();
    }
    final side = math.min(w * cardW, h * cardH).clamp(20.0, 96.0);
    final cx = (x + w * 0.5) * cardW;
    final cy = (y + h * 0.5) * cardH;
    final angleRad = rotDeg.isFinite ? (rotDeg * math.pi / 180.0) : 0.0;

    return Positioned(
      left: cx - side * 0.5,
      top: cy - side * 0.5,
      width: side,
      height: side,
      child: IgnorePointer(
        child: Transform.rotate(
          angle: angleRad,
          child: ValueListenableBuilder<int>(
            valueListenable: s.docThumbByIdNotifier(docId),
            builder: (_, __, ___) {
              final thumb = s.docThumbById(docId);
              final fallback = (thumb != null && thumb.isNotEmpty)
                  ? Image.memory(
                      thumb,
                      width: side,
                      height: side,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    )
                  : const SizedBox.shrink();
              if (!widget.animate) {
                return fallback;
              }
              return AnimatedMediaFrame(
                store: s,
                streamKey: 'wallet_card_st:$docId',
                docId: docId,
                targetSize: (side * 2).round(),
                width: side,
                height: side,
                fit: BoxFit.contain,
                fallbackBytes: thumb,
                placeholder: fallback,
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final lines = _splitAddressLines(widget.friendlyAddress);
    final bgItem = _findBackgroundCollectible();
    final bgMedia = bgItem != null ? _buildBackgroundMedia(bgItem) : null;
    final stickers = widget.ownCard?.stickers ?? const <Map<String, dynamic>>[];
    final effectsOn = widget.animateEffects;
    final effectiveTilt = effectsOn ? _tiltTarget : Offset.zero;
    final targetScale = !effectsOn
        ? 1.0
        : (_isPressed ? 0.992 : (_isHovered ? 1.012 : 1.0));
    final targetFloatY = !effectsOn
        ? 0.0
        : (_isPressed ? 1.0 : (_isHovered ? -2.0 : 0.0));
    final tiltCurve = ExteraMotion.curve(context);
    final tiltDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 220),
    );
    final fiatDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 220),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
        _tiltTarget = Offset.zero;
      }),
      child: Listener(
        onPointerHover: (e) => _updatePointerTilt(e.localPosition),
        onPointerMove: (e) => _updatePointerTilt(e.localPosition),
        onPointerDown: (e) {
          if (effectsOn) {
            setState(() => _isPressed = true);
            _updatePointerTilt(e.localPosition);
          }
        },
        onPointerUp: (_) {
          if (_isPressed) {
            setState(() {
              _isPressed = false;
              if (!_isHovered) {
                _tiltTarget = Offset.zero;
              }
            });
          }
        },
        onPointerCancel: (_) => setState(() {
          _isPressed = false;
          _tiltTarget = Offset.zero;
        }),
        child: TweenAnimationBuilder<Offset>(
          tween: Tween<Offset>(end: effectiveTilt),
          duration: tiltDuration,
          curve: tiltCurve,
          builder: (context, tilt, cardBody) {
            final rotX = -tilt.dy * 0.075;
            final rotY = tilt.dx * 0.095;
            final transform = Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateX(rotX)
              ..rotateY(rotY)
              ..multiply(
                Matrix4.diagonal3Values(targetScale, targetScale, 1.0),
              );

            final showFoil = effectsOn &&
                (_isHovered ||
                    _sheenCtrl.isAnimating ||
                    tilt.dx.abs() > 0.002 ||
                    tilt.dy.abs() > 0.002);

            return Transform.translate(
              offset: Offset(0.0, targetFloatY),
              child: Transform(
                alignment: Alignment.center,
                transform: transform,
                child: AnimatedContainer(
                duration: tiltDuration,
                curve: tiltCurve,
                height: 206,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: (widget.customTint ?? const Color(0xFF0A6AE8))
                          .withValues(
                        alpha: (p.isDark ? 0.34 : 0.24) +
                            (_isHovered ? 0.08 : 0.0),
                      ),
                      blurRadius: _isHovered ? 28 : 24,
                      offset: Offset(-tilt.dx * 10.0, 10.0 - tilt.dy * 7.0),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final cardW = constraints.maxWidth;
                      final cardH = constraints.maxHeight;
                      return Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          CustomPaint(
                            painter: _BankCardSunburstPainter(
                              customTint: widget.customTint,
                            ),
                          ),
                          if (bgMedia != null) ...<Widget>[
                            Opacity(opacity: 0.72, child: bgMedia),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    const Color(0xFF041D42)
                                        .withValues(alpha: 0.56),
                                    const Color(0xFF082D64)
                                        .withValues(alpha: 0.32),
                                    const Color(0xFF03142E)
                                        .withValues(alpha: 0.62),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          // Pointer-driven iridescent foil highlight on hover + pulse sweep (no-op when static)
                          if (showFoil)
                            IgnorePointer(
                              child: TweenAnimationBuilder<double>(
                                tween: Tween<double>(
                                  end: _isHovered ? 1.0 : 0.0,
                                ),
                                duration: tiltDuration,
                                curve: ExteraMotion.curve(
                                  context,
                                  smooth: true,
                                ),
                                builder: (context, hoverAmount, _) {
                                  return AnimatedBuilder(
                                    animation: _sheenCtrl,
                                    builder: (context, _) {
                                      final pulseProgress = _sheenCtrl.isAnimating
                                          ? Curves.easeInOutCubic
                                              .transform(_sheenCtrl.value)
                                          : 0.0;
                                      return CustomPaint(
                                        painter: _BankCardFoilPainter(
                                          tilt: tilt,
                                          hoverAmount: hoverAmount,
                                          pulseProgress: pulseProgress,
                                          isPulsing: _sheenCtrl.isAnimating,
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                            ),
                          for (final st in stickers)
                            _buildCardSticker(st, cardW, cardH),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 20, 11, 18),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      const SizedBox(height: 24),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: <Widget>[
                                          _AnimatedTonDiamond(
                                            size: 32,
                                            pulseTick: widget.pulseTick,
                                            animate: effectsOn,
                                          ),
                                          const SizedBox(width: 9),
                                          Flexible(
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.baseline,
                                              textBaseline:
                                                  TextBaseline.alphabetic,
                                              children: <Widget>[
                                                Flexible(
                                                  child: _RollingTonBalanceText(
                                                    value: widget.balanceText,
                                                    animate: effectsOn,
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 30.0,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      letterSpacing: -0.6,
                                                      height: 1.05,
                                                      fontFamily:
                                                          widget.fontFamily,
                                                      fontFeatures: const <ui
                                                          .FontFeature>[
                                                        ui.FontFeature
                                                            .tabularFigures(),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 7),
                                                Text(
                                                  'TON',
                                                  style: TextStyle(
                                                    color: Colors.white
                                                        .withValues(
                                                            alpha: 0.62),
                                                    fontSize: 22.0,
                                                    fontWeight: FontWeight.w500,
                                                    letterSpacing: 0.2,
                                                    height: 1.05,
                                                    fontFamily:
                                                        widget.fontFamily,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      AnimatedSwitcher(
                                        duration: fiatDuration,
                                        switchInCurve: Curves.easeOutCubic,
                                        switchOutCurve: Curves.easeOutCubic,
                                        layoutBuilder:
                                            (currentChild, previousChildren) {
                                          return Stack(
                                            alignment: Alignment.centerLeft,
                                            children: <Widget>[
                                              ...previousChildren,
                                              if (currentChild != null)
                                                currentChild,
                                            ],
                                          );
                                        },
                                        transitionBuilder: (child, animation) {
                                          return FadeTransition(
                                            opacity: animation,
                                            child: SlideTransition(
                                              position: Tween<Offset>(
                                                begin: const Offset(0.0, 0.22),
                                                end: Offset.zero,
                                              ).animate(animation),
                                              child: child,
                                            ),
                                          );
                                        },
                                        child: widget.fiatText.isNotEmpty
                                            ? Padding(
                                                key: ValueKey<String>(
                                                  widget.fiatText,
                                                ),
                                                padding: const EdgeInsets.only(
                                                  left: 2,
                                                ),
                                                child: Text(
                                                  widget.fiatText,
                                                  style: TextStyle(
                                                    color: Colors.white
                                                        .withValues(
                                                            alpha: 0.72),
                                                    fontSize: 14.0,
                                                    fontWeight: FontWeight.w500,
                                                    fontFamily:
                                                        widget.fontFamily,
                                                    fontFeatures: const <ui
                                                        .FontFeature>[
                                                      ui.FontFeature
                                                          .tabularFigures(),
                                                    ],
                                                  ),
                                                ),
                                              )
                                            : const SizedBox.shrink(
                                                key: ValueKey<String>(''),
                                              ),
                                      ),
                                      const Spacer(),
                                      RichText(
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        text: TextSpan(
                                          children: buildAppleEmojiSpans(
                                            widget.holderName,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              letterSpacing: 0.45,
                                              fontFamily: widget.fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Center(
                                  child: _SilverEmvChipButton(
                                    onTap: widget.onChipTap,
                                  ),
                                ),
                                if (lines != null) ...<Widget>[
                                  const SizedBox(width: 10),
                                  Center(
                                    child: MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      child: Tooltip(
                                        message: 'Copy TON address',
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: widget.onAddressTap,
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.center,
                                            child: RotatedBox(
                                              quarterTurns: 1,
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.center,
                                                children: <Widget>[
                                                  for (final line in <String>[
                                                    lines.$1,
                                                    lines.$2,
                                                  ])
                                                    Text(
                                                      line,
                                                      softWrap: false,
                                                      maxLines: 1,
                                                      style: TextStyle(
                                                        color: bgMedia != null
                                                            ? Colors.white
                                                                .withValues(
                                                                    alpha: 0.50)
                                                            : const Color(
                                                                0xFF043D99,
                                                              ).withValues(
                                                                  alpha: 0.68),
                                                        shadows: bgMedia != null
                                                            ? null
                                                            : <Shadow>[
                                                                Shadow(
                                                                  color: const Color(
                                                                    0xFF6BC0FF,
                                                                  ).withValues(
                                                                    alpha: 0.34,
                                                                  ),
                                                                  offset:
                                                                      const Offset(
                                                                    0.6,
                                                                    0.4,
                                                                  ),
                                                                  blurRadius:
                                                                      0.4,
                                                                ),
                                                              ],
                                                        fontSize: 9.2,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        letterSpacing: 0.35,
                                                        height: 1.25,
                                                        fontFamily:
                                                            'RobotoMono',
                                                        fontFamilyFallback:
                                                            ExteraTypography
                                                                .fallbackChain,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          // Crisp top specular rim & subtle inner bevel
                          IgnorePointer(
                            child: CustomPaint(
                              painter: const _CardSpecularRimPainter(
                                radius: 22.0,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              ),
            );
          },
        ),
      ),
    );
  }

  static (String, String)? _splitAddressLines(String addr) {
    final compact = addr.replaceAll(RegExp(r'\s+'), '');
    if (compact.isEmpty) {
      return null;
    }
    final blocks = <String>[];
    for (var i = 0; i < compact.length; i += 4) {
      blocks.add(compact.substring(i, math.min(i + 4, compact.length)));
    }
    final half = blocks.length == 12 ? 6 : (blocks.length / 2).ceil();
    return (blocks.sublist(0, half).join(' '), blocks.sublist(half).join(' '));
  }
}

class _BankCardFoilPainter extends CustomPainter {
  const _BankCardFoilPainter({
    required this.tilt,
    required this.hoverAmount,
    required this.pulseProgress,
    required this.isPulsing,
  });

  final Offset tilt;
  final double hoverAmount;
  final double pulseProgress;
  final bool isPulsing;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final rect = Offset.zero & size;

    if (hoverAmount > 0.004) {
      final shift = tilt.dx * 0.45 + tilt.dy * 0.28;
      final foilGrad = LinearGradient(
        begin: Alignment(-1.15 + shift, -1.05 + tilt.dy * 0.35),
        end: Alignment(1.15 + shift, 1.05 + tilt.dy * 0.35),
        stops: const <double>[0.0, 0.32, 0.45, 0.54, 0.65, 1.0],
        colors: <Color>[
          Colors.transparent,
          Colors.transparent,
          const Color(0xFF9DE8FF).withValues(alpha: 0.09 * hoverAmount),
          Colors.white.withValues(alpha: 0.14 * hoverAmount),
          const Color(0xFFFFF1CE).withValues(alpha: 0.08 * hoverAmount),
          Colors.transparent,
        ],
      );
      canvas.drawRect(rect, Paint()..shader = foilGrad.createShader(rect));

      final spotCenter = Offset(
        size.width * (0.5 + tilt.dx * 0.34),
        size.height * (0.5 + tilt.dy * 0.34),
      );
      final spotRadius = size.longestSide * 0.58;
      final spotGrad = RadialGradient(
        colors: <Color>[
          Colors.white.withValues(alpha: 0.11 * hoverAmount),
          const Color(0xFFD6EEFF).withValues(alpha: 0.04 * hoverAmount),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.45, 1.0],
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = spotGrad.createShader(
            Rect.fromCircle(center: spotCenter, radius: spotRadius),
          ),
      );
    }

    if (isPulsing) {
      final sweepShift = -1.6 + pulseProgress * 3.2;
      final pulseAlpha =
          (0.22 * math.sin(math.pi * pulseProgress)).clamp(0.0, 0.24);
      if (pulseAlpha > 0.002) {
        final pulseGrad = LinearGradient(
          begin: Alignment(-1.1 + sweepShift * 0.55, -1.1),
          end: Alignment(1.1 + sweepShift * 0.55, 1.1),
          stops: const <double>[0.0, 0.38, 0.50, 0.62, 1.0],
          colors: <Color>[
            Colors.transparent,
            Colors.transparent,
            Colors.white.withValues(alpha: pulseAlpha),
            Colors.transparent,
            Colors.transparent,
          ],
        );
        canvas.drawRect(rect, Paint()..shader = pulseGrad.createShader(rect));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BankCardFoilPainter oldDelegate) {
    return oldDelegate.tilt != tilt ||
        oldDelegate.hoverAmount != hoverAmount ||
        oldDelegate.pulseProgress != pulseProgress ||
        oldDelegate.isPulsing != isPulsing;
  }
}

class _RollingTonBalanceText extends StatelessWidget {
  const _RollingTonBalanceText({
    required this.value,
    required this.style,
    this.animate = true,
  });

  final String value;
  final TextStyle style;
  final bool animate;

  static bool _isDigit(String ch) {
    if (ch.length != 1) return false;
    final code = ch.codeUnitAt(0);
    return code >= 48 && code <= 57;
  }

  @override
  Widget build(BuildContext context) {
    if (!animate || !ExteraMotion.animationsEnabled(context)) {
      return Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }

    final dotIdx = value.indexOf('.');
    final intPart = dotIdx >= 0 ? value.substring(0, dotIdx) : value;
    final fracPart = dotIdx >= 0 ? value.substring(dotIdx + 1) : '';
    final slotHeight = (style.fontSize ?? 30.0) * (style.height ?? 1.05);

    final children = <Widget>[];
    for (var i = 0; i < intPart.length; i++) {
      final ch = intPart[i];
      final place = intPart.length - 1 - i;
      if (_isDigit(ch)) {
        children.add(
          _RollingDigitChar(
            key: ValueKey<String>('int_$place'),
            digit: ch,
            height: slotHeight,
            style: style,
            staggerIndex: i,
          ),
        );
      } else {
        children.add(
          Text(
            ch,
            key: ValueKey<String>('sym_i_$i'),
            style: style,
          ),
        );
      }
    }
    if (dotIdx >= 0) {
      children.add(
        Text(
          '.',
          key: const ValueKey<String>('dot'),
          style: style,
        ),
      );
      for (var j = 0; j < fracPart.length; j++) {
        final ch = fracPart[j];
        if (_isDigit(ch)) {
          children.add(
            _RollingDigitChar(
              key: ValueKey<String>('frac_$j'),
              digit: ch,
              height: slotHeight,
              style: style,
              staggerIndex: intPart.length + j,
            ),
          );
        } else {
          children.add(
            Text(
              ch,
              key: ValueKey<String>('sym_f_$j'),
              style: style,
            ),
          );
        }
      }
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: children,
      ),
    );
  }
}

class _RollingDigitChar extends StatefulWidget {
  const _RollingDigitChar({
    super.key,
    required this.digit,
    required this.height,
    required this.style,
    this.staggerIndex = 0,
  });

  final String digit;
  final double height;
  final TextStyle style;
  final int staggerIndex;

  @override
  State<_RollingDigitChar> createState() => _RollingDigitCharState();
}

class _RollingDigitCharState extends State<_RollingDigitChar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Timer? _staggerTimer;
  String? _prevDigit;
  late String _currDigit;
  bool _rollUp = true;

  @override
  void initState() {
    super.initState();
    _currDigit = widget.digit;
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant _RollingDigitChar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.digit == _currDigit) {
      return;
    }
    _staggerTimer?.cancel();
    _prevDigit = _currDigit;
    _currDigit = widget.digit;
    final prevVal = int.tryParse(_prevDigit ?? '');
    final nextVal = int.tryParse(_currDigit);
    _rollUp = (prevVal != null && nextVal != null) ? nextVal >= prevVal : true;
    final delayMs = (widget.staggerIndex * 24).clamp(0, 120);
    if (delayMs == 0) {
      _ctrl.forward(from: 0.0);
    } else {
      _ctrl.value = 0.0;
      _staggerTimer = Timer(Duration(milliseconds: delayMs), () {
        if (mounted) {
          _ctrl.forward(from: 0.0);
        }
      });
    }
  }

  @override
  void dispose() {
    _staggerTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prev = _prevDigit;
    if (prev == null) {
      return Text(_currDigit, style: widget.style);
    }
    return ClipRect(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_ctrl.value).clamp(0.0, 1.0);
          if (t >= 0.999) {
            return Text(_currDigit, style: widget.style);
          }
          final dir = _rollUp ? 1.0 : -1.0;
          final h = widget.height * 0.72;
          return Stack(
            alignment: Alignment.center,
            children: <Widget>[
              // Stationary transparent anchor preserves width and text baseline during roll.
              Text(
                _currDigit,
                style: widget.style.copyWith(color: Colors.transparent),
              ),
              Positioned.fill(
                child: Center(
                  child: Opacity(
                    opacity: (1.0 - t).clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0.0, -dir * h * t),
                      child: Text(prev, style: widget.style),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Center(
                  child: Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0.0, dir * h * (1.0 - t)),
                      child: Text(_currDigit, style: widget.style),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AnimatedTonDiamond extends StatefulWidget {
  const _AnimatedTonDiamond({
    required this.size,
    required this.pulseTick,
    this.animate = true,
  });

  final double size;
  final int pulseTick;
  final bool animate;

  @override
  State<_AnimatedTonDiamond> createState() => _AnimatedTonDiamondState();
}

class _AnimatedTonDiamondState extends State<_AnimatedTonDiamond>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
    if (widget.animate) {
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedTonDiamond oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && widget.pulseTick != oldWidget.pulseTick) {
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.animate) {
      return _TonDiamondIcon(size: widget.size);
    }
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final raw = _ctrl.value;
        final t = Curves.easeOutCubic.transform(raw).clamp(0.0, 1.0);
        final wave = math.sin(math.pi * t);
        final scale = 1.0 + 0.14 * wave;
        final liftY = -2.8 * wave;
        final haloAlpha = _ctrl.isAnimating ? (0.34 * (1.0 - t)) : 0.0;
        final haloScale = 0.85 + 0.65 * t;

        return SizedBox(
          width: widget.size,
          height: widget.size * 0.92,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: <Widget>[
              if (haloAlpha > 0.002)
                Transform.scale(
                  scale: haloScale,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: <Color>[
                          Colors.white.withValues(alpha: haloAlpha),
                          const Color(0xFF7FD0FF).withValues(
                            alpha: haloAlpha * 0.55,
                          ),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(0.0, liftY),
                child: Transform.scale(
                  scale: scale,
                  child: ShaderMask(
                    blendMode: BlendMode.srcATop,
                    shaderCallback: (bounds) {
                      if (!_ctrl.isAnimating) {
                        return const LinearGradient(
                          colors: <Color>[
                            Colors.transparent,
                            Colors.transparent,
                          ],
                        ).createShader(bounds);
                      }
                      final sweep = -1.2 + t * 2.4;
                      return LinearGradient(
                        begin: Alignment(sweep - 0.55, -0.8),
                        end: Alignment(sweep + 0.55, 0.8),
                        colors: <Color>[
                          Colors.transparent,
                          Colors.white.withValues(alpha: 0.42 * wave),
                          Colors.transparent,
                        ],
                        stops: const <double>[0.0, 0.5, 1.0],
                      ).createShader(bounds);
                    },
                    child: _TonDiamondIcon(size: widget.size),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CardSpecularRimPainter extends CustomPainter {
  const _CardSpecularRimPainter({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.6),
      Radius.circular(radius - 0.5),
    );
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Colors.white.withValues(alpha: 0.42),
          Colors.white.withValues(alpha: 0.08),
          Colors.black.withValues(alpha: 0.14),
        ],
        stops: const <double>[0.0, 0.34, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _CardSpecularRimPainter oldDelegate) =>
      oldDelegate.radius != radius;
}

class _BankCardSunburstPainter extends CustomPainter {
  const _BankCardSunburstPainter({this.customTint});

  final Color? customTint;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = Offset(size.width * 0.48, size.height * 0.47);
    final leftColor = customTint != null
        ? Color.lerp(const Color(0xFF0656C8), customTint, 0.32)!
        : const Color(0xFF0656C8);
    final midColor = customTint != null
        ? Color.lerp(const Color(0xFF1A8DF9), customTint, 0.22)!
        : const Color(0xFF1A8DF9);
    final rightColor = customTint != null
        ? Color.lerp(const Color(0xFF0A6AE8), customTint, 0.32)!
        : const Color(0xFF0A6AE8);

    // Primary metallic royal-blue base gradient
    final basePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: <Color>[leftColor, midColor, rightColor],
        stops: const <double>[0.0, 0.50, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, basePaint);

    // Fine radial sunburst rays fanning from card center
    final maxR = math.sqrt(size.width * size.width + size.height * size.height);
    const rayCount = 72;
    final rayPaint = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < rayCount; i++) {
      final angle = (i / rayCount) * math.pi * 2.0;
      final strength = (math.sin(angle * 3.0 + 0.6) * 0.5 + 0.5);
      final isLight = i.isEven;
      rayPaint
        ..strokeWidth = isLight ? 1.1 : 0.8
        ..color = (isLight ? Colors.white : const Color(0xFF023180))
            .withValues(alpha: isLight ? (0.02 + 0.045 * strength) : 0.032);
      canvas.drawLine(
        center,
        Offset(
          center.dx + math.cos(angle) * maxR,
          center.dy + math.sin(angle) * maxR,
        ),
        rayPaint,
      );
    }

    // Subtle concentric brushed metallic sheen rings
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;
    for (var r = 18.0; r < maxR * 0.55; r += 9.5) {
      ringPaint.color = Colors.white.withValues(alpha: 0.022);
      canvas.drawCircle(center, r, ringPaint);
    }

    // Brushed metallic sweep sheen
    final sweepPaint = Paint()
      ..shader = SweepGradient(
        center: const Alignment(-0.04, -0.06),
        colors: <Color>[
          Colors.white.withValues(alpha: 0.00),
          Colors.white.withValues(alpha: 0.16),
          Colors.black.withValues(alpha: 0.10),
          Colors.white.withValues(alpha: 0.00),
          Colors.white.withValues(alpha: 0.14),
          Colors.black.withValues(alpha: 0.09),
          Colors.white.withValues(alpha: 0.00),
        ],
        stops: const <double>[0.0, 0.16, 0.32, 0.50, 0.68, 0.84, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, sweepPaint);

    // Soft radial center gleam
    final radialPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.04, -0.06),
        radius: 0.80,
        colors: <Color>[
          const Color(0xFF47B6FF).withValues(alpha: 0.42),
          const Color(0xFF1784F2).withValues(alpha: 0.10),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.52, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, radialPaint);

    // Subtle top glossy highlight band
    final topGloss = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Colors.white.withValues(alpha: 0.16),
          Colors.white.withValues(alpha: 0.00),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.28));
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * 0.28),
      topGloss,
    );

    // Crisp 4-point sparkles
    _drawSparkle(canvas, Offset(size.width * 0.77, size.height * 0.29), 4.6, 0.52);
    _drawSparkle(canvas, Offset(size.width * 0.79, size.height * 0.66), 4.8, 0.46);
    _drawSparkle(canvas, Offset(size.width * 0.35, size.height * 0.44), 3.6, 0.38);
    _drawSparkle(canvas, Offset(size.width * 0.22, size.height * 0.66), 4.6, 0.44);
    _drawSparkle(canvas, Offset(size.width * 0.10, size.height * 0.90), 4.4, 0.32);
    _drawSparkle(canvas, Offset(size.width * 0.84, size.height * 0.89), 4.0, 0.32);
  }

  void _drawSparkle(Canvas canvas, Offset center, double radius, double alpha) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: alpha)
      ..style = PaintingStyle.fill;
    final inner = radius * 0.26;
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(
          center.dx + inner, center.dy - inner, center.dx + radius, center.dy)
      ..quadraticBezierTo(
          center.dx + inner, center.dy + inner, center.dx, center.dy + radius)
      ..quadraticBezierTo(
          center.dx - inner, center.dy + inner, center.dx - radius, center.dy)
      ..quadraticBezierTo(
          center.dx - inner, center.dy - inner, center.dx, center.dy - radius)
      ..close();
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _BankCardSunburstPainter oldDelegate) {
    return oldDelegate.customTint != customTint;
  }
}

class _SilverEmvChipButton extends StatefulWidget {
  const _SilverEmvChipButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_SilverEmvChipButton> createState() => _SilverEmvChipButtonState();
}

class _SilverEmvChipButtonState extends State<_SilverEmvChipButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: 'Receive TON (QR)',
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 110),
            scale: _hovered ? 1.04 : 1.0,
            child: Container(
              width: 48,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    Color(0xFFF3F6FA),
                    Color(0xFFD6DEE8),
                    Color(0xFFE9EFF6),
                    Color(0xFFBAC5D3),
                  ],
                  stops: <double>[0.0, 0.36, 0.68, 1.0],
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: CustomPaint(
                size: const Size(20, 20),
                painter: _EmvQrGlyphPainter(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmvQrGlyphPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = const Color(0xFF475569)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = const Color(0xFF475569)
      ..style = PaintingStyle.fill;

    final box = size.width * 0.34;
    final r = const Radius.circular(2.0);
    // Top-left, top-right, bottom-left finder squares
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(2, 2, box, box), r),
      stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width - box - 2, 2, box, box),
        r,
      ),
      stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2, size.height - box - 2, box, box),
        r,
      ),
      stroke,
    );
    // Bottom-right mini pattern
    final x0 = size.width - box - 2;
    final y0 = size.height - box - 2;
    final dot = box * 0.36;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x0, y0, dot, dot), const Radius.circular(1)),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x0 + box - dot, y0, dot, dot),
        const Radius.circular(1),
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x0, y0 + box - dot, dot, dot),
        const Radius.circular(1),
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x0 + box - dot, y0 + box - dot, dot, dot),
        const Radius.circular(1),
      ),
      fill,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TonDiamondIcon extends StatelessWidget {
  const _TonDiamondIcon({
    required this.size,
    this.color,
  });

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size * 0.92),
      painter: _TonDiamondPainter(solidTint: color),
    );
  }
}

class _TonDiamondPainter extends CustomPainter {
  const _TonDiamondPainter({this.solidTint});

  final Color? solidTint;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final topLeft = Offset(w * 0.22, h * 0.04);
    final topRight = Offset(w * 0.78, h * 0.04);
    final midLeft = Offset(0, h * 0.36);
    final midInnerLeft = Offset(w * 0.30, h * 0.36);
    final midInnerRight = Offset(w * 0.70, h * 0.36);
    final midRight = Offset(w, h * 0.36);
    final bottom = Offset(w * 0.50, h * 0.98);

    final base = solidTint;
    final cTopLeft = base != null
        ? Color.lerp(base, Colors.white, 0.35)!
        : const Color(0xFFEAF6FF);
    final cTopCenter = base != null
        ? Color.lerp(base, Colors.white, 0.55)!
        : const Color(0xFFFFFFFF);
    final cTopRight = base != null
        ? Color.lerp(base, Colors.white, 0.20)!
        : const Color(0xFFCDE9FF);
    final cBotLeft = base ?? const Color(0xFF9DD3FF);
    final cBotCenter = base != null
        ? Color.lerp(base, Colors.white, 0.12)!
        : const Color(0xFFBBE3FF);
    final cBotRight = base != null
        ? Color.lerp(base, const Color(0xFF0A4DA8), 0.22)!
        : const Color(0xFF7CB8EE);

    void drawPoly(List<Offset> pts, Color color) {
      final path = Path()..moveTo(pts[0].dx, pts[0].dy);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = color);
    }

    drawPoly([topLeft, midInnerLeft, midLeft], cTopLeft);
    drawPoly([topLeft, topRight, midInnerRight, midInnerLeft], cTopCenter);
    drawPoly([topRight, midRight, midInnerRight], cTopRight);
    drawPoly([midLeft, midInnerLeft, bottom], cBotLeft);
    drawPoly([midInnerLeft, midInnerRight, bottom], cBotCenter);
    drawPoly([midInnerRight, midRight, bottom], cBotRight);
  }

  @override
  bool shouldRepaint(covariant _TonDiamondPainter oldDelegate) {
    return oldDelegate.solidTint != solidTint;
  }
}

class _GlassCircleButton extends StatefulWidget {
  const _GlassCircleButton({
    required this.palette,
    required this.size,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final ExteraPalette palette;
  final double size;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_GlassCircleButton> createState() => _GlassCircleButtonState();
}

class _GlassCircleButtonState extends State<_GlassCircleButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = p.isDark
        ? Colors.white.withValues(alpha: _hovered ? 0.14 : 0.08)
        : Colors.black.withValues(alpha: _hovered ? 0.09 : 0.055);
    final rim = p.isDark
        ? Colors.white.withValues(alpha: 0.11)
        : Colors.black.withValues(alpha: 0.06);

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
              color: bg,
              shape: BoxShape.circle,
              border: Border.all(color: rim, width: 0.8),
            ),
            alignment: Alignment.center,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _MergedHeaderCapsule extends StatefulWidget {
  const _MergedHeaderCapsule({
    required this.palette,
    required this.hasPendingBadge,
    required this.onQrTap,
    required this.onMoreTap,
  });

  final ExteraPalette palette;
  final bool hasPendingBadge;
  final VoidCallback onQrTap;
  final VoidCallback onMoreTap;

  @override
  State<_MergedHeaderCapsule> createState() => _MergedHeaderCapsuleState();
}

class _MergedHeaderCapsuleState extends State<_MergedHeaderCapsule> {
  bool _hoverLeft = false;
  bool _hoverRight = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = p.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.055);
    final rim = p.isDark
        ? Colors.white.withValues(alpha: 0.11)
        : Colors.black.withValues(alpha: 0.06);

    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: rim, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hoverLeft = true),
            onExit: (_) => setState(() => _hoverLeft = false),
            child: Tooltip(
              message: 'Receive QR',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onQrTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: 42,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _hoverLeft
                        ? (p.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.05))
                        : Colors.transparent,
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(20),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: CustomPaint(
                    size: const Size(19, 19),
                    painter: _ScanViewfinderPainter(p.textPrimary),
                  ),
                ),
              ),
            ),
          ),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hoverRight = true),
            onExit: (_) => setState(() => _hoverRight = false),
            child: Tooltip(
              message: 'Wallet Menu',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onMoreTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _hoverRight
                        ? (p.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.05))
                        : Colors.transparent,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(20),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: <Widget>[
                      CustomPaint(
                        size: const Size(16, 16),
                        painter: _ThreeDotsPainter(p.textPrimary),
                      ),
                      if (widget.hasPendingBadge)
                        Positioned(
                          right: -3,
                          top: -3,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: _kActionBlue,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanViewfinderPainter extends CustomPainter {
  const _ScanViewfinderPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.85
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    const pad = 1.6;
    const arm = 4.6;
    const r = 3.0;

    // Top-left bracket
    canvas.drawPath(
      Path()
        ..moveTo(pad, pad + arm)
        ..lineTo(pad, pad + r)
        ..quadraticBezierTo(pad, pad, pad + r, pad)
        ..lineTo(pad + arm, pad),
      stroke,
    );
    // Top-right bracket
    canvas.drawPath(
      Path()
        ..moveTo(w - pad - arm, pad)
        ..lineTo(w - pad - r, pad)
        ..quadraticBezierTo(w - pad, pad, w - pad, pad + r)
        ..lineTo(w - pad, pad + arm),
      stroke,
    );
    // Bottom-left bracket
    canvas.drawPath(
      Path()
        ..moveTo(pad, h - pad - arm)
        ..lineTo(pad, h - pad - r)
        ..quadraticBezierTo(pad, h - pad, pad + r, h - pad)
        ..lineTo(pad + arm, h - pad),
      stroke,
    );
    // Bottom-right bracket
    canvas.drawPath(
      Path()
        ..moveTo(w - pad - arm, h - pad)
        ..lineTo(w - pad - r, h - pad)
        ..quadraticBezierTo(w - pad, h - pad, w - pad, h - pad - r)
        ..lineTo(w - pad, h - pad - arm),
      stroke,
    );
    // Center horizontal scan bar
    canvas.drawLine(
      Offset(w * 0.27, h * 0.50),
      Offset(w * 0.73, h * 0.50),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _ScanViewfinderPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ThreeDotsPainter extends CustomPainter {
  const _ThreeDotsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final cx = size.width * 0.5;
    final r = 1.65;
    canvas.drawCircle(Offset(cx, size.height * 0.22), r, paint);
    canvas.drawCircle(Offset(cx, size.height * 0.50), r, paint);
    canvas.drawCircle(Offset(cx, size.height * 0.78), r, paint);
  }

  @override
  bool shouldRepaint(covariant _ThreeDotsPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _MenuActionRow extends StatefulWidget {
  const _MenuActionRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.onTap,
    this.customIcon,
    this.accentDot = false,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final VoidCallback onTap;
  final Widget? customIcon;
  final bool accentDot;

  @override
  State<_MenuActionRow> createState() => _MenuActionRowState();
}

class _MenuActionRowState extends State<_MenuActionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              widget.customIcon ??
                  SolarIcon(widget.icon, size: 16, color: p.iconPrimary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                  ),
                ),
              ),
              if (widget.accentDot)
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: _kActionBlue,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Action Row, Staking Banner, Secondary Pill Strip
// =============================================================================

class _SolidBluePillButton extends StatefulWidget {
  const _SolidBluePillButton({
    required this.label,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_SolidBluePillButton> createState() => _SolidBluePillButtonState();
}

class _SolidBluePillButtonState extends State<_SolidBluePillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return ExteraSpringTap(
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        height: 46,
        decoration: BoxDecoration(
          color: _hovered ? const Color(0xFF339CF7) : _kActionBlue,
          borderRadius: BorderRadius.circular(23),
        ),
        alignment: Alignment.center,
        child: Text(
          widget.label,
          style: TextStyle(
            color: Colors.white,
            fontSize: 15.0,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
            fontFamily: widget.fontFamily,
          ),
        ),
      ),
    );
  }
}

class _StakingBannerCard extends StatefulWidget {
  const _StakingBannerCard({
    required this.palette,
    required this.fontFamily,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  State<_StakingBannerCard> createState() => _StakingBannerCardState();
}

class _StakingBannerCardState extends State<_StakingBannerCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraSpringTap(
      pressScale: 0.985,
      onTap: widget.onTap,
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
          decoration: BoxDecoration(
            color: _hovered
                ? Color.lerp(
                    p.settingsCard,
                    p.isDark ? Colors.white : Colors.black,
                    p.isDark ? 0.045 : 0.04,
                  )
                : p.settingsCard,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: _kStakingGreen,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: CustomPaint(
                  size: const Size(20, 20),
                  painter: _StakingGrowthPainter(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 15.0,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.0,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SolarIcon('chevron_right', size: 16, color: p.iconSecondary),
            ],
          ),
        ),
    );
  }
}

class _StakingGrowthPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final barPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    // 3 ascending bars
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.16, h * 0.58, w * 0.15, h * 0.26),
        const Radius.circular(1.2),
      ),
      barPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.42, h * 0.45, w * 0.15, h * 0.39),
        const Radius.circular(1.2),
      ),
      barPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.68, h * 0.34, w * 0.15, h * 0.50),
        const Radius.circular(1.2),
      ),
      barPaint,
    );

    // Rising trend line with arrowhead
    final linePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(w * 0.14, h * 0.44)
      ..lineTo(w * 0.44, h * 0.28)
      ..lineTo(w * 0.54, h * 0.35)
      ..lineTo(w * 0.84, h * 0.14);
    canvas.drawPath(path, linePaint);

    final head = Path()
      ..moveTo(w * 0.69, h * 0.13)
      ..lineTo(w * 0.85, h * 0.13)
      ..lineTo(w * 0.85, h * 0.29);
    canvas.drawPath(head, linePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// =============================================================================
// Transaction History Rows, Details, Collectibles, TON Connect
// =============================================================================

class _TxDetailRow extends StatelessWidget {
  const _TxDetailRow({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.value,
    this.useEmoji = false,
    this.monospace = false,
    this.maxLines = 3,
    this.onCopy,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String label;
  final String value;
  final bool useEmoji;
  final bool monospace;
  final int maxLines;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: palette.textPrimary,
      fontSize: monospace ? 12.2 : 13.2,
      fontWeight: FontWeight.w500,
      fontFamily: monospace ? 'RobotoMono' : fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13.0,
              fontFamily: fontFamily,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: useEmoji
                  ? RichText(
                      maxLines: maxLines,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      text: TextSpan(
                        children: buildAppleEmojiSpans(value, style: style),
                      ),
                    )
                  : Text(
                      value,
                      maxLines: maxLines,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: style,
                    ),
            ),
          ),
          if (onCopy != null) ...<Widget>[
            const SizedBox(width: 8),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onCopy,
                child: Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: SolarIcon(
                    'copy',
                    size: 14.5,
                    color: palette.iconSecondary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TransferRow extends StatefulWidget {
  const _TransferRow({
    required this.tx,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.matchedPeer,
    required this.friendlyCounterparty,
    required this.amountText,
    required this.dateLabel,
    required this.sanitizedComment,
    required this.onTap,
  });

  final WalletTransferItem tx;
  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final DialogItem? matchedPeer;
  final String friendlyCounterparty;
  final String amountText;
  final String dateLabel;
  final String sanitizedComment;
  final VoidCallback onTap;

  @override
  State<_TransferRow> createState() => _TransferRowState();
}

class _TransferRowState extends State<_TransferRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final tx = widget.tx;
    final hasNamedCounterparty = tx.counterpartyName.trim().isNotEmpty;
    final hasNftName = tx.nftName.trim().isNotEmpty;
    final isFriendly = widget.friendlyCounterparty.length >= 16;

    final baseSubtitle = widget.sanitizedComment.isNotEmpty
        ? widget.sanitizedComment
        : (tx.stakingKind.trim().isNotEmpty
            ? tx.stakingKind.trim()
            : (tx.incoming ? 'Incoming transfer' : 'Outgoing transfer'));
    final subtitle = tx.failed
        ? '$baseSubtitle · Failed'
        : (tx.pending ? '$baseSubtitle · Pending' : baseSubtitle);

    final amountColor = tx.failed
        ? p.danger
        : (tx.incoming ? _kIncomeGreen : p.textPrimary);

    final titleStyle = TextStyle(
      color: p.textPrimary,
      fontSize: 14.5,
      fontWeight: FontWeight.w600,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );

    final subtitleStyle = TextStyle(
      color: tx.failed ? p.danger : p.textSecondary,
      fontSize: 13.0,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered
              ? (p.isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.035))
              : Colors.transparent,
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              if (widget.matchedPeer != null)
                PeerAvatar(
                  size: 42,
                  colorIndex: widget.matchedPeer!.colorIndex,
                  initials: widget.matchedPeer!.initials,
                  store: widget.store,
                  peerId: widget.matchedPeer!.peerId,
                  hasAvatar: widget.matchedPeer!.hasAvatar,
                  avatarCorners: 21.0,
                )
              else
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: tx.failed ? p.danger : _kRowIconBlue,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: CustomPaint(
                    size: const Size(42, 42),
                    painter: _TransferDirectionPainter(
                      incoming: tx.incoming,
                      accentColor: tx.failed ? p.danger : _kRowIconBlue,
                    ),
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (hasNamedCounterparty)
                      RichText(
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          children: buildAppleEmojiSpans(
                            tx.counterpartyName.trim(),
                            style: titleStyle,
                          ),
                        ),
                      )
                    else if (hasNftName)
                      RichText(
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          children: buildAppleEmojiSpans(
                            tx.nftName.trim(),
                            style: titleStyle,
                          ),
                        ),
                      )
                    else if (isFriendly)
                      _AddressMicroPills(
                        friendlyAddress: widget.friendlyCounterparty,
                        palette: p,
                        fontFamily: widget.fontFamily,
                      )
                    else
                      Text(
                        tx.incoming ? 'Received TON' : 'Sent TON',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: titleStyle,
                      ),
                    const SizedBox(height: 2),
                    RichText(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        children: buildAppleEmojiSpans(
                          subtitle,
                          style: subtitleStyle,
                        ),
                      ),
                    ),
                    if (widget.dateLabel.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        widget.dateLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary.withValues(alpha: 0.72),
                          fontSize: 12.2,
                          fontFamily: widget.fontFamily,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    widget.amountText,
                    style: TextStyle(
                      color: amountColor,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                    ),
                  ),
                  const SizedBox(width: 5),
                  const _TonDiamondIcon(
                    size: 13,
                    color: Color(0xFF2395F7),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddressMicroPills extends StatelessWidget {
  const _AddressMicroPills({
    required this.friendlyAddress,
    required this.palette,
    required this.fontFamily,
  });

  final String friendlyAddress;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final trimmed = friendlyAddress.trim();
    final len = trimmed.length;
    final label = len > 10
        ? '${trimmed.substring(0, 4)}\u2026${trimmed.substring(len - 4)}'
        : trimmed;

    return Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: p.textPrimary,
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        fontFamily: fontFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
        fontFeatures: const <ui.FontFeature>[ui.FontFeature.tabularFigures()],
      ),
    );
  }
}

class _TransferDirectionPainter extends CustomPainter {
  const _TransferDirectionPainter({
    required this.incoming,
    this.accentColor = _kRowIconBlue,
  });

  final bool incoming;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final discRadius = size.width * 0.30;

    // Solid white inner disc matching phone_12_wallet.png.
    canvas.drawCircle(
      Offset(cx, cy),
      discRadius,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill,
    );

    final arrowPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.062
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final span = discRadius * 0.52;
    if (incoming) {
      canvas.drawLine(
        Offset(cx, cy - span),
        Offset(cx, cy + span * 0.92),
        arrowPaint,
      );
      final head = Path()
        ..moveTo(cx - span * 0.78, cy + span * 0.16)
        ..lineTo(cx, cy + span * 0.98)
        ..lineTo(cx + span * 0.78, cy + span * 0.16);
      canvas.drawPath(head, arrowPaint);
    } else {
      canvas.drawLine(
        Offset(cx, cy + span),
        Offset(cx, cy - span * 0.92),
        arrowPaint,
      );
      final head = Path()
        ..moveTo(cx - span * 0.78, cy - span * 0.16)
        ..lineTo(cx, cy - span * 0.98)
        ..lineTo(cx + span * 0.78, cy - span * 0.16);
      canvas.drawPath(head, arrowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TransferDirectionPainter oldDelegate) {
    return oldDelegate.incoming != incoming ||
        oldDelegate.accentColor != accentColor;
  }
}

class _TonConnectPendingCard extends StatelessWidget {
  const _TonConnectPendingCard({
    required this.req,
    required this.palette,
    required this.fontFamily,
    required this.passcodeCtrl,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  final TonConnectPendingRequest req;
  final ExteraPalette palette;
  final String fontFamily;
  final TextEditingController passcodeCtrl;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final rawActions = req.raw['emulationActions'] ?? req.raw['actions'];
    final emulations = rawActions is List
        ? rawActions.whereType<Map<String, dynamic>>().toList(growable: false)
        : const <Map<String, dynamic>>[];

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const SolarIcon('link', size: 16, color: _kActionBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  req.appName.isNotEmpty
                      ? req.appName
                      : (req.domain.isNotEmpty ? req.domain : 'TON Connect'),
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              if (req.amountNano > 0)
                Text(
                  '${_WalletModalState._formatTon(req.amountNano)} TON',
                  style: TextStyle(
                    color: _kActionBlue,
                    fontSize: 12.8,
                    fontWeight: FontWeight.w700,
                    fontFamily: fontFamily,
                  ),
                ),
            ],
          ),
          if (req.summary.isNotEmpty || req.recipient.isNotEmpty) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              req.summary.isNotEmpty
                  ? req.summary
                  : 'To: ${_WalletModalState._shortAddress(req.recipient)}'
                      '${req.feeNano > 0 ? ' · Fee ~${_WalletModalState._formatTon(req.feeNano, maxDecimals: 4)} TON' : ''}',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 11.8,
                fontFamily: fontFamily,
              ),
            ),
          ],
          if (emulations.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            for (final em in emulations.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '• ${(em['title'] ?? em['type'] ?? em['action'] ?? 'Action').toString()}'
                  '${em['amount'] != null ? ' (${em['amount']})' : ''}',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 11.5,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 8),
          ExteraTextField(
            controller: passcodeCtrl,
            palette: p,
            fontFamily: fontFamily,
            hintText: 'Vault passcode (if locked)',
            obscureText: true,
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: ExteraDangerButton(
                  palette: p,
                  fontFamily: fontFamily,
                  height: 36,
                  radius: 10,
                  label: 'Reject',
                  onTap: busy ? null : onReject,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  height: 36,
                  radius: 10,
                  label: 'Approve',
                  onTap: busy ? null : onApprove,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CollectiblePreview extends StatelessWidget {
  const _CollectiblePreview({
    required this.store,
    required this.item,
    required this.size,
    required this.animate,
  });

  final ChatStore store;
  final WalletCollectibleItem item;
  final double size;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    if (item.docId != 0) {
      return ValueListenableBuilder<int>(
        valueListenable: store.docThumbByIdNotifier(item.docId),
        builder: (context, _, __) {
          final thumb = store.docThumbById(item.docId);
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
              : SolarIcon('gift', size: size * 0.45, color: _kActionBlue);
          if (!animate) {
            return fallback;
          }
          return AnimatedMediaFrame(
            store: store,
            streamKey: 'wallet_nft:${item.docId}',
            docId: item.docId,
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
    if (item.imageUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          item.imageUrl,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) =>
              SolarIcon('gift', size: size * 0.45, color: _kActionBlue),
        ),
      );
    }
    return SolarIcon('gift', size: size * 0.45, color: _kActionBlue);
  }
}

class _CollectibleCard extends StatelessWidget {
  const _CollectibleCard({
    required this.store,
    required this.item,
    required this.palette,
    required this.animate,
    required this.fontFamily,
  });

  final ChatStore store;
  final WalletCollectibleItem item;
  final ExteraPalette palette;
  final bool animate;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final title = item.title.trim().isNotEmpty
        ? item.title.trim()
        : (item.collectionTitle.trim().isNotEmpty
            ? item.collectionTitle.trim()
            : 'Collectible');

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: <Widget>[
          Expanded(
            child: Center(
              child: _CollectiblePreview(
                store: store,
                item: item,
                size: 66,
                animate: animate,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 11.2,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
            ),
          ),
          if (item.onSale || item.onCard) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              item.onSale ? 'On Sale' : 'On Card',
              style: TextStyle(
                color: _kActionBlue,
                fontSize: 10.0,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TonConnectRow extends StatelessWidget {
  const _TonConnectRow({
    required this.session,
    required this.palette,
    required this.fontFamily,
    required this.dateLabel,
    required this.onDisconnect,
  });

  final TonConnectSessionItem session;
  final ExteraPalette palette;
  final String fontFamily;
  final String dateLabel;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final name = session.appName.trim().isNotEmpty
        ? session.appName.trim()
        : (session.appUrl.trim().isNotEmpty ? session.appUrl.trim() : 'TON App');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _kActionBlue.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const SolarIcon('link', size: 17, color: _kActionBlue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              onTap: session.appUrl.isNotEmpty
                  ? () => openExternalUrl(session.appUrl)
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13.8,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                    ),
                  ),
                  if (session.appUrl.isNotEmpty || dateLabel.isNotEmpty)
                    Text(
                      [
                        if (session.appUrl.isNotEmpty) session.appUrl,
                        if (dateLabel.isNotEmpty) dateLabel,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.8,
                        fontFamily: fontFamily,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onDisconnect,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: p.danger.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                'Disconnect',
                style: TextStyle(
                  color: p.danger,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletErrorBanner extends StatelessWidget {
  const _WalletErrorBanner({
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

class _EmptyWalletCard extends StatelessWidget {
  const _EmptyWalletCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.palette,
    required this.fontFamily,
  });

  final String icon;
  final String title;
  final String subtitle;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: _kActionBlue.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(icon, size: 22, color: _kActionBlue),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.5,
              fontFamily: fontFamily,
            ),
          ),
        ],
      ),
    );
  }
}

class _RefreshVectorIcon extends StatelessWidget {
  const _RefreshVectorIcon({
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _RefreshVectorPainter(color),
    );
  }
}

class _RefreshVectorPainter extends CustomPainter {
  const _RefreshVectorPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final rect = Rect.fromLTWH(
      size.width * 0.14,
      size.height * 0.14,
      size.width * 0.72,
      size.height * 0.72,
    );
    canvas.drawArc(rect, -math.pi * 0.25, math.pi * 1.45, false, paint);

    final tipX = size.width * 0.80;
    final tipY = size.height * 0.30;
    final arrow = Path()
      ..moveTo(tipX - size.width * 0.16, tipY + size.height * 0.02)
      ..lineTo(tipX, tipY)
      ..lineTo(tipX + size.width * 0.02, tipY - size.height * 0.16);
    canvas.drawPath(arrow, paint);
  }

  @override
  bool shouldRepaint(covariant _RefreshVectorPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
