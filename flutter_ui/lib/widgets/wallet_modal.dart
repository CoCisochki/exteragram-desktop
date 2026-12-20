import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'animated_media_frame.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'qr_code_modal.dart';
import 'solar_icon.dart';

const Color _kTonBlue = Color(0xFF0098EA);

Future<void> showWalletModal(BuildContext context, ChatStore store) {
  final config = store.config;
  final duration = Material3Tokens.durationFor(
    config.transitionMode,
    springMs: 230,
    standardMs: 160,
  );
  final curve = Material3Tokens.curveFor(config.transitionMode);

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close TON Wallet',
    barrierColor: Colors.black54,
    transitionDuration: duration,
    pageBuilder: (dialogCtx, _, __) {
      return _WalletModal(store: store);
    },
    transitionBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(parent: animation, curve: curve);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

enum _WalletTab { history, collectibles, staking, tonConnect }

enum _WalletSubView {
  none,
  send,
  buy,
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

  // Staking, TON Connect, NFT, Onramp controllers
  final TextEditingController _stakeAmountCtrl = TextEditingController();
  final TextEditingController _tcLinkCtrl = TextEditingController();
  final TextEditingController _tcPasscodeCtrl = TextEditingController();
  final TextEditingController _nftDestCtrl = TextEditingController();
  final TextEditingController _nftCommentCtrl = TextEditingController();
  final TextEditingController _nftMaxFeeCtrl = TextEditingController();

  final FocusNode _dialogFocus = FocusNode();

  _WalletTab _tab = _WalletTab.history;
  _WalletSubView _subView = _WalletSubView.none;
  _OnboardingMode _onboardingMode = _OnboardingMode.create;
  bool _importUseRestorePhrase = false;
  final List<String> _seedWords = <String>[];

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
  int _lastSeenFeeSeq = 0;
  int _lastSeenSendSeq = 0;
  int _lastActionSeq = 0;
  String _formError = '';

  @override
  void initState() {
    super.initState();
    _lastSeenFeeSeq = widget.store.walletFeeEstimate?.seq ?? 0;
    _lastSeenSendSeq = widget.store.walletSendResult?.seq ?? 0;
    _lastActionSeq =
        widget.store.walletActionResultNotifier.value?['seq'] as int? ?? 0;
    widget.store.addListener(_onStoreChanged);
    widget.store.walletActionResultNotifier.addListener(_onWalletActionResult);
    widget.store.loadWalletState();
    widget.store.walletAction(const <String, dynamic>{'action': 'refresh'});
  }

  @override
  void dispose() {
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

  void _onStoreChanged() {
    if (!mounted) {
      return;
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
            _subView = _WalletSubView.none;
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
          _subView = _WalletSubView.none;
          widget.store.showToast('Wallet card updated');
        } else if (action == 'send_nft' || action == 'move_gift_to_telegram') {
          _subView = _WalletSubView.none;
          _activeCollectible = null;
          _nftDestCtrl.clear();
          _nftCommentCtrl.clear();
        } else if (action == 'tonconnect_connect') {
          _tcLinkCtrl.clear();
        } else if (action == 'stake' || action == 'unstake') {
          _stakeAmountCtrl.clear();
          _stakingAll = false;
          widget.store.walletAction(
            const <String, dynamic>{'action': 'load_staking'},
          );
        }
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

  static String _shortAddress(String addr) {
    final trimmed = addr.trim();
    if (trimmed.length <= 16) {
      return trimmed;
    }
    return '${trimmed.substring(0, 7)}...${trimmed.substring(trimmed.length - 7)}';
  }

  static String _formatDate(int unixSec) {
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
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${months[(dt.month - 1).clamp(0, 11)]} ${dt.day}, $hh:$mm';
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

  void _copyAddress(String address) {
    if (address.isEmpty) {
      return;
    }
    Clipboard.setData(ClipboardData(text: address));
    widget.store.showToast('TON address copied');
  }

  void _openReceiveQr(WalletStateInfo state) {
    final addr =
        state.addressFriendly.isNotEmpty ? state.addressFriendly : state.address;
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
      _draftCardBg = card?.backgroundAddress ?? '';
      _draftCardStickers
        ..clear()
        ..addAll(card?.stickerAddresses ?? const <String>[]);
      _formError = '';
      _subView = _WalletSubView.customizeCard;
    });
  }

  String _headerTitle() {
    switch (_subView) {
      case _WalletSubView.send:
        return 'Send TON';
      case _WalletSubView.buy:
        return 'Buy TON';
      case _WalletSubView.security:
        return 'Security & Backup';
      case _WalletSubView.customizeCard:
        return 'Customize Wallet Card';
      case _WalletSubView.collectibleDetail:
        final t = _activeCollectible?.title.trim() ?? '';
        return t.isNotEmpty ? t : 'Collectible';
      case _WalletSubView.none:
        return 'TON Wallet';
    }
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
              if (_subView != _WalletSubView.none && !_sending && !_actionBusy) {
                setState(() {
                  _subView = _WalletSubView.none;
                  _formError = '';
                });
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
                  borderRadius: BorderRadius.circular(24),
                  width: 492,
                  height: 628,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
                        child: Row(
                          children: <Widget>[
                            if (_subView != _WalletSubView.none) ...<Widget>[
                              _WalletIconBtn(
                                palette: p,
                                tooltip: 'Back',
                                onTap: () {
                                  if (!_sending && !_actionBusy) {
                                    setState(() {
                                      _subView = _WalletSubView.none;
                                      _formError = '';
                                    });
                                  }
                                },
                                child: SolarIcon(
                                  'back',
                                  size: 16,
                                  color: p.iconPrimary,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ] else ...<Widget>[
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: _kTonBlue.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                alignment: Alignment.center,
                                child: const SolarIcon(
                                  'filter_money',
                                  size: 17,
                                  color: _kTonBlue,
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: Text(
                                _headerTitle(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            _WalletIconBtn(
                              palette: p,
                              tooltip: 'Refresh',
                              onTap: () => store.walletAction(
                                const <String, dynamic>{'action': 'refresh'},
                              ),
                              child: _RefreshVectorIcon(
                                size: 16,
                                color: p.iconSecondary,
                              ),
                            ),
                            if (!missingWallet && !isLocked) ...<Widget>[
                              const SizedBox(width: 4),
                              _WalletIconBtn(
                                palette: p,
                                tooltip: 'Security & Backup',
                                onTap: () => setState(() {
                                  _subView = _WalletSubView.security;
                                  _formError = '';
                                  _confirmingReset = false;
                                }),
                                child: SolarIcon(
                                  'two_step',
                                  size: 16,
                                  color: p.iconSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(width: 4),
                            _WalletIconBtn(
                              palette: p,
                              tooltip: 'Close (Esc)',
                              onTap: () => Navigator.of(context).pop(),
                              child: SolarIcon(
                                'close',
                                size: 16,
                                color: p.iconSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: missingWallet
                            ? _buildOnboardingView(p, config, fontFamily, state)
                            : isLocked
                                ? _buildLockedVaultView(
                                    p,
                                    config,
                                    fontFamily,
                                    state,
                                  )
                                : switch (_subView) {
                                    _WalletSubView.none => _buildOverview(
                                        p: p,
                                        config: config,
                                        fontFamily: fontFamily,
                                        state: state,
                                      ),
                                    _WalletSubView.send => _buildSendView(
                                        p: p,
                                        config: config,
                                        fontFamily: fontFamily,
                                        state: state,
                                      ),
                                    _WalletSubView.buy => _buildBuyTonView(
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
                                    _WalletSubView.customizeCard =>
                                      _buildCustomizeCardView(
                                        p: p,
                                        config: config,
                                        fontFamily: fontFamily,
                                        state: state,
                                      ),
                                    _WalletSubView.collectibleDetail =>
                                      _buildCollectibleDetailView(
                                        p: p,
                                        config: config,
                                        fontFamily: fontFamily,
                                      ),
                                  },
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
            color: _kTonBlue.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _kTonBlue.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const SolarIcon(
                  'filter_money',
                  size: 24,
                  color: _kTonBlue,
                ),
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
            labelText: 'Word #${(_seedWords.length + 1).clamp(1, 24)} (or paste 24 words)',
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
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
          if (suggestions.isNotEmpty && _seedWordCtrl.text.trim().isNotEmpty) ...<Widget>[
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
            label:
                _actionBusy ? 'Restoring...' : 'Restore from Cloud Backup',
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
  // 3. Overview & Hero Card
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
    final fiatTotal = state.tonUsdRate > 0 && activeCode != 'TON'
        ? '$fiatSym${(state.balanceTon * state.tonUsdRate).toStringAsFixed(2)} $activeCode'
        : null;
    final addr =
        state.addressFriendly.isNotEmpty ? state.addressFriendly : state.address;
    final card = state.ownCard;
    final hasCardBg = card != null && card.backgroundAddress.isNotEmpty;
    WalletCollectibleItem? bgCollectible;
    if (hasCardBg) {
      for (final c in state.collectibles) {
        if (c.address == card.backgroundAddress) {
          bgCollectible = c;
          break;
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color.lerp(
                    p.settingsCard,
                    hasCardBg ? p.accent : _kTonBlue,
                    p.isDark ? 0.30 : 0.18,
                  )!,
                  p.settingsCard,
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _kTonBlue.withValues(alpha: 0.25),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      'TON Balance',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const Spacer(),
                    for (final code in const <String>['USD', 'EUR', 'RUB', 'TON'])
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: GestureDetector(
                          onTap: () => widget.store.walletAction(
                            <String, dynamic>{
                              'action': 'set_currency',
                              'currency': code,
                            },
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: activeCode == code
                                  ? _kTonBlue
                                  : (p.isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : Colors.black.withValues(alpha: 0.06)),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              code,
                              style: TextStyle(
                                color: activeCode == code
                                    ? Colors.white
                                    : p.textSecondary,
                                fontSize: 10.2,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Text(
                      _formatTon(state.balanceNano, maxDecimals: 4),
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 27.0,
                        fontWeight: FontWeight.w700,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'TON',
                      style: TextStyle(
                        color: _kTonBlue,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => _openCustomizeCard(state),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SolarIcon('palette', size: 12, color: p.accent),
                            const SizedBox(width: 4),
                            Text(
                              'Card',
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 11.0,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (fiatTotal != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    fiatTotal,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontFamily: fontFamily,
                    ),
                  ),
                ],
                if (hasCardBg ||
                    (card != null && card.stickerAddresses.isNotEmpty)) ...<Widget>[
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      if (bgCollectible != null)
                        Text(
                          'Card: ${bgCollectible.title}',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 11.0,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                          ),
                        )
                      else if (hasCardBg)
                        Text(
                          'Custom Card Background',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 11.0,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                          ),
                        ),
                      if (card != null && card.stickerAddresses.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 8),
                        Text(
                          '${card.stickerAddresses.length} stickers',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 11.0,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                if (addr.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => _copyAddress(addr),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            _shortAddress(addr),
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11.8,
                              fontFamily: 'RobotoMono',
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 6),
                          SolarIcon('copy', size: 12, color: p.iconSecondary),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: fontFamily,
                        height: 36,
                        radius: 11,
                        icon: 'send',
                        label: 'Send',
                        onTap: () => setState(() {
                          _subView = _WalletSubView.send;
                          _formError = '';
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        height: 36,
                        radius: 11,
                        icon: 'add',
                        label: 'Buy TON',
                        onTap: () {
                          setState(() {
                            _subView = _WalletSubView.buy;
                            _formError = '';
                          });
                          widget.store.walletAction(<String, dynamic>{
                            'action': 'request_onramp',
                            'currency': _onrampCurrency,
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        height: 36,
                        radius: 11,
                        icon: 'qr',
                        label: 'Receive',
                        onTap: () => _openReceiveQr(state),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: ExteraPillSelector<_WalletTab>(
            palette: p,
            fontFamily: fontFamily,
            value: _tab,
            options: const <({_WalletTab value, String label})>[
              (value: _WalletTab.history, label: 'History'),
              (value: _WalletTab.collectibles, label: 'NFTs'),
              (value: _WalletTab.staking, label: 'Staking'),
              (value: _WalletTab.tonConnect, label: 'Connect'),
            ],
            onChanged: (next) {
              setState(() => _tab = next);
              if (next == _WalletTab.staking) {
                widget.store.walletAction(
                  const <String, dynamic>{'action': 'load_staking'},
                );
              }
            },
          ),
        ),
        Expanded(
          child: _buildTabContent(p, config, fontFamily, state),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Send, Buy, Security, Customize Card, Collectible Detail Sub-views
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _kTonBlue.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(14),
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
              Text(
                '${_formatTon(state.balanceNano, maxDecimals: 6)} TON',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.0,
                  fontWeight: FontWeight.w600,
                  fontFamily: fontFamily,
                ),
              ),
              const Spacer(),
              if (state.balanceNano > 0)
                GestureDetector(
                  onTap: () => _amountCtrl.text =
                      _formatTon(state.balanceNano, maxDecimals: 6),
                  child: Text(
                    'Max',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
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
              color: p.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                SolarIcon('info', size: 15, color: p.accent),
                const SizedBox(width: 8),
                Text(
                  'Estimated fee: ~${_formatTon(feeEst.feeNano, maxDecimals: 6)} TON',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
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
  }) {
    final url = widget.store.walletOnrampUrl;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      children: <Widget>[
        Text(
          'Select your payment currency to generate a verified TON on-ramp link.',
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
              color: p.isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.04),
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

  // ---------------------------------------------------------------------------
  // 5. Tabs: History, Collectibles, Staking, TON Connect
  // ---------------------------------------------------------------------------

  Widget _buildTabContent(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    WalletStateInfo state,
  ) {
    switch (_tab) {
      case _WalletTab.history:
        if (state.transfers.isEmpty) {
          return _EmptyWalletTab(
            icon: 'history',
            title: 'No Transactions Yet',
            subtitle: 'Recent TON transfers will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          itemCount:
              state.transfers.length + (state.historyHasNext ? 1 : 0),
          itemBuilder: (context, index) {
            if (index >= state.transfers.length) {
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Load More History',
                  onTap: () => widget.store.walletAction(
                    const <String, dynamic>{'action': 'load_more_history'},
                  ),
                ),
              );
            }
            final tx = state.transfers[index];
            return _TransferRow(
              tx: tx,
              palette: p,
              fontFamily: fontFamily,
              amountLabel:
                  '${tx.incoming ? '+' : '-'}${_formatTon(tx.amountNano, maxDecimals: 4)} TON',
              dateLabel: _formatDate(tx.date),
              shortAddress: _shortAddress(tx.counterparty),
            );
          },
        );
      case _WalletTab.collectibles:
        if (state.collectibles.isEmpty) {
          return _EmptyWalletTab(
            icon: 'gift',
            title: 'No Collectibles',
            subtitle: 'TON NFTs and collectible gifts will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        final animate = widget.store.coreSettings
            .isAnimationEnabled(PowerSavingBits.stickersPanel);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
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
      case _WalletTab.staking:
        return _buildStakingTab(p, config, fontFamily, state);
      case _WalletTab.tonConnect:
        return _buildTonConnectTab(p, config, fontFamily, state);
    }
  }

  Widget _buildStakingTab(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    WalletStateInfo state,
  ) {
    final staking = widget.store.walletStakingInfo;
    if (staking == null) {
      return Center(
        child: ExteraM3Loader(
          color: p.accent,
          size: 30,
          enabled: config.newLoadingStyle,
        ),
      );
    }
    final maxNano =
        _stakingDeposit ? staking.availableNano : staking.stakedNano;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
              trailingText: '${staking.apr.toStringAsFixed(2)}%',
              minHeight: 40,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Staked',
              trailingText: '${_formatTon(staking.stakedNano)} TON',
              minHeight: 40,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Available',
              trailingText: '${_formatTon(staking.availableNano)} TON',
              minHeight: 40,
            ),
            if (staking.pendingNano > 0)
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: 'Pending',
                trailingText: '${_formatTon(staking.pendingNano)} TON',
                minHeight: 40,
              ),
            if (staking.yearlyNano > 0)
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: 'Est. Yearly Reward',
                trailingText: '${_formatTon(staking.yearlyNano)} TON',
                minHeight: 40,
              ),
          ],
        ),
        const SizedBox(height: 10),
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
          labelText: _stakingDeposit ? 'Amount to Stake (TON)' : 'Amount to Unstake (TON)',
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
                      color: p.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Max',
                      style: TextStyle(
                        color: p.accent,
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
                  (_stakingDeposit && (staking.halted || staking.depositsClosed))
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

  Widget _buildTonConnectTab(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    WalletStateInfo state,
  ) {
    final pending = state.pendingTonConnectList;
    final sessions = state.tonConnectSessions;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
                color: _kTonBlue.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Connect',
                style: TextStyle(
                  color: _kTonBlue,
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 34),
            child: _EmptyWalletTab(
              icon: 'link',
              title: 'No Connected Apps',
              subtitle: 'Paste a tc:// link above to connect a dApp.',
              palette: p,
              fontFamily: fontFamily,
            ),
          )
        else ...<Widget>[
          if (sessions.isNotEmpty)
            ExteraSectionHeader(
              title: 'Connected Apps (${sessions.length})',
              palette: p,
              fontFamily: fontFamily,
            ),
          for (final session in sessions)
            _TonConnectRow(
              session: session,
              palette: p,
              fontFamily: fontFamily,
              dateLabel: _formatDate(session.connectedAt),
              onDisconnect: () => _dispatchAction(<String, dynamic>{
                'action': 'tonconnect_disconnect',
                'sessionId': session.id,
              }),
            ),
        ],
      ],
    );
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
    final rawActions =
        req.raw['emulationActions'] ?? req.raw['actions'];
    final emulations = rawActions is List
        ? rawActions.whereType<Map<String, dynamic>>().toList(growable: false)
        : const <Map<String, dynamic>>[];

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kTonBlue.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _kTonBlue.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const SolarIcon('link', size: 16, color: _kTonBlue),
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
                    color: _kTonBlue,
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

class _TransferRow extends StatelessWidget {
  const _TransferRow({
    required this.tx,
    required this.palette,
    required this.fontFamily,
    required this.amountLabel,
    required this.dateLabel,
    required this.shortAddress,
  });

  final WalletTransferItem tx;
  final ExteraPalette palette;
  final String fontFamily;
  final String amountLabel;
  final String dateLabel;
  final String shortAddress;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final title = tx.nftName.trim().isNotEmpty
        ? tx.nftName.trim()
        : (tx.counterpartyName.trim().isNotEmpty
            ? tx.counterpartyName.trim()
            : (shortAddress.isNotEmpty
                ? shortAddress
                : (tx.incoming ? 'Received TON' : 'Sent TON')));
    final amountColor = tx.failed
        ? p.danger
        : (tx.incoming ? p.onlineDot : p.textPrimary);
    final statusText = tx.failed
        ? 'Failed'
        : (tx.pending ? 'Pending' : 'Confirmed');

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.isDark
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.black.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: (tx.incoming ? p.onlineDot : _kTonBlue)
                  .withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Transform.rotate(
              angle: tx.incoming ? 0.0 : math.pi,
              child: SolarIcon(
                'arrow_down',
                size: 16,
                color: tx.incoming ? p.onlineDot : _kTonBlue,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (dateLabel.isNotEmpty) dateLabel,
                    if (tx.kind.isNotEmpty) tx.kind,
                    statusText,
                    if (tx.comment.trim().isNotEmpty) tx.comment.trim(),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tx.failed ? p.danger : p.textSecondary,
                    fontSize: 11.5,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            amountLabel,
            style: TextStyle(
              color: amountColor,
              fontSize: 13.0,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
            ),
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
              : SolarIcon('gift', size: size * 0.45, color: _kTonBlue);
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
              SolarIcon('gift', size: size * 0.45, color: _kTonBlue),
        ),
      );
    }
    return SolarIcon('gift', size: size * 0.45, color: _kTonBlue);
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
        color: p.isDark
            ? Colors.white.withValues(alpha: 0.045)
            : Colors.black.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: item.onCard ? p.accent.withValues(alpha: 0.5) : Colors.transparent,
          width: 1,
        ),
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
                color: _kTonBlue,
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

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.isDark
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.black.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _kTonBlue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: const SolarIcon('link', size: 16, color: _kTonBlue),
          ),
          const SizedBox(width: 10),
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
                      fontSize: 13.2,
                      fontWeight: FontWeight.w500,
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
                        fontSize: 11.5,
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
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: p.danger.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(8),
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

class _EmptyWalletTab extends StatelessWidget {
  const _EmptyWalletTab({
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: _kTonBlue.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: SolarIcon(icon, size: 22, color: _kTonBlue),
            ),
            const SizedBox(height: 12),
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
      ),
    );
  }
}

class _WalletIconBtn extends StatefulWidget {
  const _WalletIconBtn({
    required this.palette,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final ExteraPalette palette;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_WalletIconBtn> createState() => _WalletIconBtnState();
}

class _WalletIconBtnState extends State<_WalletIconBtn> {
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
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: widget.child,
          ),
        ),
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
