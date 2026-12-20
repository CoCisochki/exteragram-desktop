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

enum _WalletTab { history, collectibles, tonConnect }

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
  final FocusNode _dialogFocus = FocusNode();

  _WalletTab _tab = _WalletTab.history;
  bool _sendMode = false;
  bool _estimatingFee = false;
  bool _sending = false;
  int _lastSeenFeeSeq = 0;
  int _lastSeenSendSeq = 0;
  String _formError = '';

  @override
  void initState() {
    super.initState();
    _lastSeenFeeSeq = widget.store.walletFeeEstimate?.seq ?? 0;
    _lastSeenSendSeq = widget.store.walletSendResult?.seq ?? 0;
    widget.store.addListener(_onStoreChanged);
    widget.store.loadWalletState();
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _destCtrl.dispose();
    _amountCtrl.dispose();
    _commentCtrl.dispose();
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
            _sendMode = false;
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

  static bool _isUnlockError(String err) {
    final lower = err.toLowerCase();
    return lower.contains('unlock') ||
        lower.contains('vaultlocked') ||
        lower == 'locked' ||
        err == 'WALLET_UNLOCK_REQUIRED';
  }

  void _copyAddress(String address) {
    if (address.isEmpty) {
      return;
    }
    Clipboard.setData(ClipboardData(text: address));
    widget.store.showToast('TON address copied');
  }

  void _openReceiveQr(WalletState state) {
    if (state.address.isEmpty) {
      widget.store.openNativeWallet();
      return;
    }
    showProfileQrModal(
      context,
      widget.store,
      title: 'Receive TON',
      url: state.address,
      subtitle: _shortAddress(state.address),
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

  String _statusLabel(WalletState state) {
    if (state.locked || state.status.toLowerCase() == 'locked') {
      return 'Locked';
    }
    if (state.ready) {
      return 'Ready';
    }
    if (state.status.trim().isNotEmpty) {
      final raw = state.status.trim();
      return '${raw[0].toUpperCase()}${raw.substring(1)}';
    }
    return state.available ? 'Available' : 'Not Configured';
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
              if (_sendMode && !_sending) {
                setState(() {
                  _sendMode = false;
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

              final missingWallet = !state.available ||
                  state.status.toLowerCase() == 'missing' ||
                  state.status.toLowerCase() == 'unavailable' ||
                  (!state.ready &&
                      state.address.isEmpty &&
                      !state.locked &&
                      state.balanceNano == 0);

              return SelectionContainer.disabled(
                child: GlassSurface(
                  palette: p,
                  baseColor: p.settingsCanvas,
                  surfaceStyle: surfaceStyle,
                  outlineStyle: outlineStyle,
                  borderRadius: BorderRadius.circular(24),
                  width: 468,
                  height: 600,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
                        child: Row(
                          children: <Widget>[
                            if (_sendMode) ...<Widget>[
                              _WalletIconBtn(
                                palette: p,
                                tooltip: 'Back',
                                onTap: () {
                                  if (!_sending) {
                                    setState(() {
                                      _sendMode = false;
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
                                _sendMode ? 'Send TON' : 'TON Wallet',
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
                              onTap: store.loadWalletState,
                              child: _RefreshVectorIcon(
                                size: 16,
                                color: p.iconSecondary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _HeaderPillButton(
                              palette: p,
                              label: (state.locked || missingWallet)
                                  ? 'Unlock / Setup'
                                  : 'Full Window',
                              icon: 'external',
                              fontFamily: fontFamily,
                              onTap: store.openNativeWallet,
                            ),
                            const SizedBox(width: 6),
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
                            ? _buildSetupCard(p, config, fontFamily, state)
                            : (_sendMode
                                ? _buildSendView(
                                    p: p,
                                    config: config,
                                    fontFamily: fontFamily,
                                    state: state,
                                  )
                                : _buildOverview(
                                    p: p,
                                    config: config,
                                    fontFamily: fontFamily,
                                    state: state,
                                  )),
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

  Widget _buildSetupCard(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    WalletState state,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: config.sectionRadius,
          showDividers: false,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: _kTonBlue.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const SolarIcon(
                      'filter_money',
                      size: 30,
                      color: _kTonBlue,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Set Up TON Wallet',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 17.0,
                      fontWeight: FontWeight.w600,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    state.error.isNotEmpty
                        ? state.error
                        : 'Create or import your TON wallet in the native wallet window to view balances, transfers, collectibles, and TON Connect sessions.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.0,
                      height: 1.4,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 18),
                  ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'external',
                    label: 'Set Up TON Wallet',
                    onTap: widget.store.openNativeWallet,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverview({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletState state,
  }) {
    final fiatTotal = state.tonUsdRate > 0
        ? '\$${(state.balanceTon * state.tonUsdRate).toStringAsFixed(2)} USD'
        : null;
    final statusLabel = _statusLabel(state);
    final isLocked = state.locked || state.status.toLowerCase() == 'locked';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color.lerp(p.settingsCard, _kTonBlue, p.isDark ? 0.24 : 0.14)!,
                  p.settingsCard,
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _kTonBlue.withValues(alpha: 0.24),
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
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (isLocked ? const Color(0xFFF59E0B) : p.onlineDot)
                            .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          color:
                              isLocked ? const Color(0xFFF59E0B) : p.onlineDot,
                          fontSize: 11.0,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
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
                        fontSize: 28.0,
                        fontWeight: FontWeight.w700,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'TON',
                      style: TextStyle(
                        color: _kTonBlue,
                        fontSize: 15.0,
                        fontWeight: FontWeight.w700,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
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
                      fontSize: 12.8,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
                if (state.address.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => _copyAddress(state.address),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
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
                              _shortAddress(state.address),
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.0,
                                fontFamily: 'RobotoMono',
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            const SizedBox(width: 6),
                            SolarIcon(
                              'copy',
                              size: 13,
                              color: p.iconSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: fontFamily,
                        height: 38,
                        radius: 12,
                        icon: 'send',
                        label: 'Send',
                        onTap: () => setState(() {
                          _sendMode = true;
                          _formError = '';
                        }),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        height: 38,
                        radius: 12,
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
            options: const <({ _WalletTab value, String label })>[
              (value: _WalletTab.history, label: 'History'),
              (value: _WalletTab.collectibles, label: 'Collectibles'),
              (value: _WalletTab.tonConnect, label: 'TON Connect'),
            ],
            onChanged: (next) => setState(() => _tab = next),
          ),
        ),
        Expanded(
          child: _buildTabContent(p, config, fontFamily, state),
        ),
      ],
    );
  }

  Widget _buildSendView({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required WalletState state,
  }) {
    final feeEst = widget.store.walletFeeEstimate;
    final sendRes = widget.store.walletSendResult;
    final showUnlockPrompt = state.locked ||
        _isUnlockError(_formError) ||
        (feeEst != null && !feeEst.ok && _isUnlockError(feeEst.error)) ||
        (sendRes != null && !sendRes.ok && _isUnlockError(sendRes.error));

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
                  fontFamilyFallback: ExteraTypography.fallbackChain,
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
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const Spacer(),
              if (state.balanceNano > 0)
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () {
                      _amountCtrl.text =
                          _formatTon(state.balanceNano, maxDecimals: 6);
                    },
                    child: Text(
                      'Max',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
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
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
        if (_formError.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: p.danger.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                SolarIcon('info', size: 16, color: p.danger),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _formError,
                    style: TextStyle(
                      color: p.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (showUnlockPrompt) ...<Widget>[
          ExteraTonalButton(
            palette: p,
            fontFamily: fontFamily,
            icon: 'two_step',
            label: 'Unlock in Native Wallet',
            onTap: widget.store.openNativeWallet,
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

  Widget _buildTabContent(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    WalletState state,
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
          itemCount: state.transfers.length,
          itemBuilder: (context, index) {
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
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.82,
          ),
          itemCount: state.collectibles.length,
          itemBuilder: (context, index) {
            final c = state.collectibles[index];
            return _CollectibleCard(
              store: widget.store,
              item: c,
              palette: p,
              animate: animate,
              fontFamily: fontFamily,
            );
          },
        );
      case _WalletTab.tonConnect:
        if (state.tonConnectSessions.isEmpty) {
          return _EmptyWalletTab(
            icon: 'link',
            title: 'No Connected Apps',
            subtitle: 'Active TON Connect dApp sessions will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          itemCount: state.tonConnectSessions.length,
          itemBuilder: (context, index) {
            final session = state.tonConnectSessions[index];
            return _TonConnectRow(
              session: session,
              palette: p,
              fontFamily: fontFamily,
              dateLabel: _formatDate(session.connectedAt),
            );
          },
        );
    }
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
    final title = tx.counterpartyName.trim().isNotEmpty
        ? tx.counterpartyName.trim()
        : (shortAddress.isNotEmpty
            ? shortAddress
            : (tx.incoming ? 'Received TON' : 'Sent TON'));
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
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (dateLabel.isNotEmpty) dateLabel,
                    statusText,
                    if (tx.comment.trim().isNotEmpty) tx.comment.trim(),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tx.failed ? p.danger : p.textSecondary,
                    fontSize: 11.5,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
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
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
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

    Widget preview;
    if (item.docId != 0) {
      preview = ValueListenableBuilder<int>(
        valueListenable: store.docThumbByIdNotifier(item.docId),
        builder: (context, _, __) {
          final thumb = store.docThumbById(item.docId);
          final fallback = thumb != null
              ? Image.memory(
                  thumb,
                  width: 68,
                  height: 68,
                  cacheWidth: 136,
                  cacheHeight: 136,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                )
              : SolarIcon('gift', size: 30, color: _kTonBlue);
          if (!animate) {
            return fallback;
          }
          return AnimatedMediaFrame(
            store: store,
            streamKey: 'wallet_nft:${item.docId}',
            docId: item.docId,
            targetSize: 140,
            width: 68,
            height: 68,
            fit: BoxFit.contain,
            fallbackBytes: thumb,
            placeholder: fallback,
          );
        },
      );
    } else if (item.imageUrl.isNotEmpty) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          item.imageUrl,
          width: 68,
          height: 68,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) =>
              const SolarIcon('gift', size: 30, color: _kTonBlue),
        ),
      );
    } else {
      preview = const SolarIcon('gift', size: 30, color: _kTonBlue);
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: p.isDark
            ? Colors.white.withValues(alpha: 0.045)
            : Colors.black.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: <Widget>[
          Expanded(child: Center(child: preview)),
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
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          if (item.onSale) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              'On Sale',
              style: TextStyle(
                color: _kTonBlue,
                fontSize: 10.0,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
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
  });

  final TonConnectSessionItem session;
  final ExteraPalette palette;
  final String fontFamily;
  final String dateLabel;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final name = session.appName.trim().isNotEmpty
        ? session.appName.trim()
        : (session.appUrl.trim().isNotEmpty ? session.appUrl.trim() : 'TON App');

    return MouseRegion(
      cursor: session.appUrl.isNotEmpty
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: session.appUrl.isNotEmpty
            ? () => openExternalUrl(session.appUrl)
            : null,
        child: Container(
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
                        fontFamilyFallback: ExteraTypography.fallbackChain,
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
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                  ],
                ),
              ),
              if (session.appUrl.isNotEmpty)
                SolarIcon('external', size: 14, color: p.iconSecondary),
            ],
          ),
        ),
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
                fontFamilyFallback: ExteraTypography.fallbackChain,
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
                fontFamilyFallback: ExteraTypography.fallbackChain,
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

class _HeaderPillButton extends StatefulWidget {
  const _HeaderPillButton({
    required this.palette,
    required this.label,
    required this.icon,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String label;
  final String icon;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_HeaderPillButton> createState() => _HeaderPillButtonState();
}

class _HeaderPillButtonState extends State<_HeaderPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _hovered
                ? p.accent.withValues(alpha: 0.22)
                : p.accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 13, color: p.accent),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: TextStyle(
                  color: p.accent,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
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
