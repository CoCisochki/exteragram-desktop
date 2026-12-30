import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'chat_wallpaper.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'qr_matrix_painter.dart';
import 'settings/proxy_page.dart';
import 'solar_icon.dart';

class _CountryDialCode {
  const _CountryDialCode(this.iso, this.dial, this.name);

  final String iso;
  final String dial;
  final String name;
}

const List<_CountryDialCode> _kCountryDialCodes = <_CountryDialCode>[
  _CountryDialCode('US', '1', 'United States'),
  _CountryDialCode('CA', '1', 'Canada'),
  _CountryDialCode('GB', '44', 'United Kingdom'),
  _CountryDialCode('DE', '49', 'Germany'),
  _CountryDialCode('FR', '33', 'France'),
  _CountryDialCode('ES', '34', 'Spain'),
  _CountryDialCode('IT', '39', 'Italy'),
  _CountryDialCode('NL', '31', 'Netherlands'),
  _CountryDialCode('PL', '48', 'Poland'),
  _CountryDialCode('UA', '380', 'Ukraine'),
  _CountryDialCode('RU', '7', 'Russia'),
  _CountryDialCode('KZ', '7', 'Kazakhstan'),
  _CountryDialCode('BY', '375', 'Belarus'),
  _CountryDialCode('TR', '90', 'Turkey'),
  _CountryDialCode('IL', '972', 'Israel'),
  _CountryDialCode('AE', '971', 'United Arab Emirates'),
  _CountryDialCode('SA', '966', 'Saudi Arabia'),
  _CountryDialCode('IN', '91', 'India'),
  _CountryDialCode('CN', '86', 'China'),
  _CountryDialCode('JP', '81', 'Japan'),
  _CountryDialCode('KR', '82', 'South Korea'),
  _CountryDialCode('BR', '55', 'Brazil'),
  _CountryDialCode('MX', '52', 'Mexico'),
  _CountryDialCode('AR', '54', 'Argentina'),
  _CountryDialCode('AU', '61', 'Australia'),
  _CountryDialCode('NZ', '64', 'New Zealand'),
  _CountryDialCode('ID', '62', 'Indonesia'),
  _CountryDialCode('VN', '84', 'Vietnam'),
  _CountryDialCode('TH', '66', 'Thailand'),
  _CountryDialCode('PH', '63', 'Philippines'),
  _CountryDialCode('SG', '65', 'Singapore'),
  _CountryDialCode('MY', '60', 'Malaysia'),
  _CountryDialCode('EG', '20', 'Egypt'),
  _CountryDialCode('NG', '234', 'Nigeria'),
  _CountryDialCode('ZA', '27', 'South Africa'),
  _CountryDialCode('SE', '46', 'Sweden'),
  _CountryDialCode('NO', '47', 'Norway'),
  _CountryDialCode('DK', '45', 'Denmark'),
  _CountryDialCode('FI', '358', 'Finland'),
  _CountryDialCode('CH', '41', 'Switzerland'),
  _CountryDialCode('AT', '43', 'Austria'),
  _CountryDialCode('BE', '32', 'Belgium'),
  _CountryDialCode('PT', '351', 'Portugal'),
  _CountryDialCode('GR', '30', 'Greece'),
  _CountryDialCode('CZ', '420', 'Czechia'),
  _CountryDialCode('RO', '40', 'Romania'),
  _CountryDialCode('HU', '36', 'Hungary'),
  _CountryDialCode('IE', '353', 'Ireland'),
];

class AuthGateView extends StatefulWidget {
  const AuthGateView({
    super.key,
    required this.store,
    required this.palette,
    required this.onCycleTheme,
    required this.themeMode,
    this.showCancel = false,
    this.onCancel,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final VoidCallback onCycleTheme;
  final ExteraThemeMode themeMode;
  final bool showCancel;
  final VoidCallback? onCancel;

  @override
  State<AuthGateView> createState() => _AuthGateViewState();
}

class _AuthGateViewState extends State<AuthGateView> {
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _codeCtrl = TextEditingController();
  final FocusNode _codeFocus = FocusNode();
  final TextEditingController _passwordCtrl = TextEditingController();

  _CountryDialCode _selectedCountry = _kCountryDialCodes.first;
  bool _obscurePassword = true;
  String _lastStep = '';
  String _lastQrUrl = '';
  String _lastQrBits = '';
  String _lastAutoSubmittedCode = '';
  bool _qrRefreshRequested = false;
  int _qrSecondsLeft = 0;
  int _resendSecondsLeft = 0;
  Timer? _qrTimer;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
    _syncFromAuth(widget.store.nativeAuth, initial: true);
    if (!widget.store.passcodeState.locked &&
        widget.store.nativeAuth.step == 'idle') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            !widget.store.passcodeState.locked &&
            widget.store.nativeAuth.step == 'idle') {
          widget.store.authStartQr();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant AuthGateView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChanged);
      widget.store.addListener(_onStoreChanged);
      _syncFromAuth(widget.store.nativeAuth, initial: true);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _qrTimer?.cancel();
    _resendTimer?.cancel();
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    _codeFocus.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    _syncFromAuth(widget.store.nativeAuth);
    setState(() {});
  }

  void _syncFromAuth(NativeAuthState auth, {bool initial = false}) {
    final stepChanged = initial || auth.step != _lastStep;
    _lastStep = auth.step;

    if (stepChanged) {
      if (auth.step == 'phone' &&
          auth.phone.isNotEmpty &&
          _phoneCtrl.text.isEmpty) {
        _applyInitialPhone(auth.phone);
      } else if (auth.step == 'code') {
        _codeCtrl.clear();
        _lastAutoSubmittedCode = '';
        _startResendTimer();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _codeFocus.requestFocus();
          }
        });
      } else if (auth.step == 'password') {
        _passwordCtrl.clear();
        _obscurePassword = true;
        _stopResendTimer();
      } else {
        _stopResendTimer();
      }
    }

    if (auth.step == 'code' && auth.error.isNotEmpty) {
      _lastAutoSubmittedCode = '';
    }

    if (auth.step == 'qr') {
      final tokenChanged = stepChanged ||
          auth.url != _lastQrUrl ||
          auth.qrBits != _lastQrBits;
      if (tokenChanged) {
        _lastQrUrl = auth.url;
        _lastQrBits = auth.qrBits;
        _qrRefreshRequested = false;
        _qrSecondsLeft = auth.expiresIn > 0 ? auth.expiresIn : 30;
        _startQrTimer();
      }
    } else {
      _stopQrTimer();
      _qrRefreshRequested = false;
      _lastQrUrl = '';
      _lastQrBits = '';
    }
  }

  void _startQrTimer() {
    _qrTimer?.cancel();
    _qrTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || widget.store.nativeAuth.step != 'qr') {
        timer.cancel();
        return;
      }
      if (_qrSecondsLeft > 0) {
        setState(() => _qrSecondsLeft--);
        if (_qrSecondsLeft == 0 && !_qrRefreshRequested) {
          _qrRefreshRequested = true;
          timer.cancel();
          widget.store.authStartQr();
        }
      } else if (!_qrRefreshRequested) {
        _qrRefreshRequested = true;
        timer.cancel();
        widget.store.authStartQr();
      }
    });
  }

  void _stopQrTimer() {
    _qrTimer?.cancel();
    _qrTimer = null;
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    _resendSecondsLeft = 60;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || widget.store.nativeAuth.step != 'code') {
        timer.cancel();
        return;
      }
      if (_resendSecondsLeft > 0) {
        setState(() => _resendSecondsLeft--);
      } else {
        timer.cancel();
      }
    });
  }

  void _stopResendTimer() {
    _resendTimer?.cancel();
    _resendTimer = null;
    _resendSecondsLeft = 0;
  }

  void _applyInitialPhone(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('+')) {
      _phoneCtrl.text = trimmed;
      return;
    }
    final digits = trimmed.substring(1).replaceAll(RegExp(r'\D'), '');
    _CountryDialCode? best;
    for (final c in _kCountryDialCodes) {
      if (digits.startsWith(c.dial)) {
        if (best == null || c.dial.length > best.dial.length) {
          best = c;
        }
      }
    }
    if (best != null) {
      _selectedCountry = best;
      _phoneCtrl.text = digits.substring(best.dial.length);
    } else {
      _phoneCtrl.text = trimmed;
    }
  }

  void _onPhoneChanged(String value) {
    final trimmed = value.trim();
    if (trimmed.startsWith('+')) {
      final digits = trimmed.substring(1).replaceAll(RegExp(r'\D'), '');
      _CountryDialCode? best;
      for (final c in _kCountryDialCodes) {
        if (digits.startsWith(c.dial)) {
          if (best == null || c.dial.length > best.dial.length) {
            best = c;
          }
        }
      }
      if (best != null) {
        final rest = digits.substring(best.dial.length);
        setState(() {
          _selectedCountry = best!;
          _phoneCtrl.value = TextEditingValue(
            text: rest,
            selection: TextSelection.collapsed(offset: rest.length),
          );
        });
        return;
      }
    }
    setState(() {});
  }

  String _fullPhoneNumber() {
    final local = _phoneCtrl.text.replaceAll(RegExp(r'\s+'), '');
    if (local.isEmpty) {
      return '';
    }
    if (local.startsWith('+')) {
      return local;
    }
    return '+${_selectedCountry.dial}$local';
  }

  Future<void> _openProxyDialog() async {
    final p = widget.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => ExteraDialogShell(
        palette: p,
        config: cfg,
        title: 'Proxy Settings',
        width: 480,
        maxHeight: 620,
        fontFamily: ff,
        child: ProxyPage(
          store: widget.store,
          palette: p,
          config: cfg,
          fontFamily: ff,
          embeddedInDialog: true,
        ),
      ),
    );
  }

  Future<void> _openCountryPicker() async {
    final p = widget.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final picked = await showExteraDialog<_CountryDialCode>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _CountryPickerDialog(
        palette: p,
        config: cfg,
        fontFamily: ff,
        selected: _selectedCountry,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedCountry = picked);
    }
  }

  Future<void> _openForgotPasswordDialog(NativeAuthState auth) async {
    final p = widget.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogCtx) => ExteraDialogShell(
        palette: p,
        config: cfg,
        title: 'Password Recovery',
        width: 400,
        maxHeight: 420,
        fontFamily: ff,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (auth.hint.isNotEmpty) ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: <Widget>[
                      SolarIcon('info', size: 17, color: p.accent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Hint: ${auth.hint}',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: ff,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Text(
                'Email recovery and account reset during login are not exposed by the current desktop bridge. '
                'If you still have another logged-in Telegram device, scan the QR code or reset your cloud password from Settings > Privacy and Security.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  height: 1.45,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 16),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: ff,
                icon: 'qr',
                label: 'Sign in by QR Code',
                onTap: () {
                  Navigator.of(dialogCtx).pop();
                  widget.store.authStartQr();
                },
              ),
              const SizedBox(height: 8),
              ExteraTonalButton(
                palette: p,
                fontFamily: ff,
                icon: 'back',
                label: 'Change Phone Number',
                onTap: () {
                  Navigator.of(dialogCtx).pop();
                  widget.store.authSwitchToPhone();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handleCancel() {
    if (widget.onCancel != null) {
      widget.onCancel!();
    } else {
      widget.store.authCancel();
    }
  }

  void _submitPhone() {
    final phone = _fullPhoneNumber();
    if (phone.isEmpty) {
      return;
    }
    widget.store.authSendPhone(phone);
  }

  void _onCodeChanged(String value, int codeLen) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits != _lastAutoSubmittedCode && digits.length < codeLen) {
      _lastAutoSubmittedCode = '';
    }
    setState(() {});
    if (digits.length == codeLen && digits != _lastAutoSubmittedCode) {
      _lastAutoSubmittedCode = digits;
      widget.store.authSendCode(digits);
    }
  }

  void _submitCode() {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      return;
    }
    _lastAutoSubmittedCode = code;
    widget.store.authSendCode(code);
  }

  void _resendCode() {
    if (_resendSecondsLeft > 0) {
      return;
    }
    widget.store.authResendCode();
    setState(_startResendTimer);
  }

  void _submitPassword() {
    final password = _passwordCtrl.text;
    if (password.isEmpty) {
      return;
    }
    widget.store.authSendPassword(password);
  }

  String _themeLabel(ExteraThemeMode mode) {
    switch (mode) {
      case ExteraThemeMode.darkBlue:
        return 'Dark Blue';
      case ExteraThemeMode.night:
        return 'Night';
      case ExteraThemeMode.amoled:
        return 'AMOLED';
      case ExteraThemeMode.day:
        return 'Day';
      case ExteraThemeMode.arcticBlue:
        return 'Arctic Blue';
      case ExteraThemeMode.monetDark:
        return 'Monet Dark';
      case ExteraThemeMode.monetBlack:
        return 'Monet Black';
      case ExteraThemeMode.monetLight:
        return 'Monet Light';
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final config = widget.store.config;
    final auth = widget.store.nativeAuth;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ChatWallpaper(
          palette: p,
          showPattern: config.showWallpaperPattern,
          patternIntensity: config.wallpaperPatternIntensity * 0.72,
          presetId: config.wallpaperPresetId,
          customWallpaperPath: config.customWallpaperPath,
        ),
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: GlassSurface(
                palette: p,
                baseColor: p.settingsCard,
                surfaceStyle: config.glassSurfaceStyle,
                outlineStyle: config.glassOutlineStyle,
                borderRadius: BorderRadius.circular(24),
                padding: const EdgeInsets.fromLTRB(26, 22, 26, 24),
                shadows: <BoxShadow>[
                  BoxShadow(
                    color: p.isDark
                        ? const Color(0x52000000)
                        : const Color(0x26000000),
                    blurRadius: 34,
                    offset: const Offset(0, 14),
                  ),
                ],
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _buildHeader(p, fontFamily),
                    const SizedBox(height: 18),
                    ColoredBox(
                      color: p.divider.withValues(alpha: p.isDark ? 0.32 : 0.65),
                      child: const SizedBox(height: 0.75, width: double.infinity),
                    ),
                    const SizedBox(height: 22),
                    ClipRect(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeOutCubic,
                        layoutBuilder: (currentChild, previousChildren) =>
                            Stack(
                          alignment: Alignment.topCenter,
                          children: <Widget>[
                            for (final prev in previousChildren)
                              IgnorePointer(child: prev),
                            if (currentChild != null) currentChild,
                          ],
                        ),
                        child: KeyedSubtree(
                          key: ValueKey<String>(auth.step),
                          child: _buildStepBody(
                            p: p,
                            auth: auth,
                            fontFamily: fontFamily,
                            newLoadingStyle: config.newLoadingStyle,
                          ),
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
    );
  }

  Widget _buildHeader(ExteraPalette p, String fontFamily) {
    return Row(
      children: <Widget>[
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: p.accent,
            borderRadius: BorderRadius.circular(11),
          ),
          alignment: Alignment.center,
          child: const SolarIcon(
            'extera_filled',
            size: 20,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'exteraGram',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (widget.showCancel)
                Text(
                  'Add Account',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
        Tooltip(
          message: 'Proxy settings',
          child: _HeaderIconButton(
            palette: p,
            icon: 'settings_devices',
            onTap: _openProxyDialog,
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Theme: ${_themeLabel(widget.themeMode)}',
          child: _HeaderIconButton(
            palette: p,
            icon: p.isDark ? 'moon' : 'sun',
            onTap: widget.onCycleTheme,
          ),
        ),
        if (widget.showCancel) ...<Widget>[
          const SizedBox(width: 8),
          _HeaderPillButton(
            palette: p,
            icon: 'close',
            label: 'Cancel',
            fontFamily: fontFamily,
            onTap: _handleCancel,
          ),
        ],
      ],
    );
  }

  Widget _buildStepBody({
    required ExteraPalette p,
    required NativeAuthState auth,
    required String fontFamily,
    required bool newLoadingStyle,
  }) {
    switch (auth.step) {
      case 'qr':
        return _buildQrStep(p, auth, fontFamily, newLoadingStyle);
      case 'phone':
        return _buildPhoneStep(p, auth, fontFamily);
      case 'code':
        return _buildCodeStep(p, auth, fontFamily);
      case 'password':
        return _buildPasswordStep(p, auth, fontFamily);
      case 'error':
        return _buildErrorStep(p, auth, fontFamily);
      case 'authorized':
        return _buildAuthorizedStep(p, fontFamily, newLoadingStyle);
      case 'idle':
      default:
        return _buildIdleStep(p, auth, fontFamily, newLoadingStyle);
    }
  }

  Widget _buildIdleStep(
    ExteraPalette p,
    NativeAuthState auth,
    String fontFamily,
    bool newLoadingStyle,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 16),
        Center(
          child: ExteraM3Loader(
            color: p.accent,
            size: 40,
            enabled: newLoadingStyle,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Connecting to Telegram...',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 15.0,
            fontWeight: FontWeight.w500,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        if (auth.error.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _buildErrorText(p, auth.error, fontFamily, center: true),
        ],
        const SizedBox(height: 24),
        ExteraTonalButton(
          palette: p,
          label: 'Use Phone Number',
          icon: 'settings_devices',
          fontFamily: fontFamily,
          onTap: widget.store.authSwitchToPhone,
        ),
      ],
    );
  }

  Widget _buildQrStep(
    ExteraPalette p,
    NativeAuthState auth,
    String fontFamily,
    bool newLoadingStyle,
  ) {
    final hasMatrix = auth.qrSize > 0 &&
        auth.qrBits.isNotEmpty &&
        auth.qrBits.length >= auth.qrSize * auth.qrSize;
    final expiryText = _qrSecondsLeft > 0
        ? 'Expires in ${_qrSecondsLeft}s'
        : 'Refreshing QR code...';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(
          child: hasMatrix
              ? _RoundedTelegramQr(
                  qrSize: auth.qrSize,
                  qrBits: auth.qrBits,
                  accentColor: p.accent,
                  dimension: 224,
                )
              : Container(
                  width: 224,
                  height: 224,
                  decoration: BoxDecoration(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : Colors.black.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  alignment: Alignment.center,
                  child: ExteraM3Loader(
                    color: p.accent,
                    size: 38,
                    enabled: newLoadingStyle,
                  ),
                ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            expiryText,
            style: TextStyle(
              color: p.textMuted,
              fontSize: 12.2,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '1. Open Telegram on your phone\n'
          '2. Go to Settings > Devices > Link Desktop Device\n'
          '3. Scan this QR code',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 13.0,
            height: 1.52,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        if (auth.error.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          _buildErrorText(p, auth.error, fontFamily),
        ],
        const SizedBox(height: 20),
        ExteraTonalButton(
          palette: p,
          label: 'Log in by Phone Number',
          icon: 'settings_devices',
          fontFamily: fontFamily,
          onTap: widget.store.authSwitchToPhone,
        ),
      ],
    );
  }

  Widget _buildPhoneStep(
    ExteraPalette p,
    NativeAuthState auth,
    String fontFamily,
  ) {
    final canSubmit = _phoneCtrl.text.trim().isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Sign in with Phone',
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 19.0,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Enter your phone number with country code.',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 13.0,
            height: 1.35,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _openCountryPicker,
                child: Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  decoration: BoxDecoration(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.045)
                        : Colors.black.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _selectedCountry.iso,
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '+${_selectedCountry.dial}',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 14.0,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(width: 3),
                      SolarIcon(
                        'arrow_down',
                        size: 13,
                        color: p.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ExteraTextField(
                controller: _phoneCtrl,
                palette: p,
                hintText: '555 0100',
                keyboardType: TextInputType.phone,
                autofocus: true,
                fontFamily: fontFamily,
                onChanged: _onPhoneChanged,
                onSubmitted: (_) => _submitPhone(),
              ),
            ),
          ],
        ),
        if (auth.error.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _buildErrorText(p, auth.error, fontFamily),
        ],
        const SizedBox(height: 18),
        ExteraPrimaryButton(
          palette: p,
          label: 'Next',
          fontFamily: fontFamily,
          onTap: canSubmit ? _submitPhone : null,
        ),
        const SizedBox(height: 10),
        ExteraTonalButton(
          palette: p,
          label: 'Log in by QR Code',
          icon: 'qr',
          fontFamily: fontFamily,
          onTap: widget.store.authStartQr,
        ),
      ],
    );
  }

  Widget _buildCodeStep(
    ExteraPalette p,
    NativeAuthState auth,
    String fontFamily,
  ) {
    final codeLen = auth.codeLength > 0 ? auth.codeLength : 5;
    final canSubmit = _codeCtrl.text.trim().isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Enter Verification Code',
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 19.0,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        if (auth.phone.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            auth.phone,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
        const SizedBox(height: 18),
        _SegmentedOtpInput(
          controller: _codeCtrl,
          focusNode: _codeFocus,
          length: codeLen,
          palette: p,
          fontFamily: fontFamily,
          hasError: auth.error.isNotEmpty,
          onChanged: (v) => _onCodeChanged(v, codeLen),
          onSubmitted: (_) => _submitCode(),
        ),
        if (auth.info.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            auth.info,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.5,
              height: 1.35,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
        if (auth.error.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _buildErrorText(p, auth.error, fontFamily),
        ],
        const SizedBox(height: 18),
        ExteraPrimaryButton(
          palette: p,
          label: 'Sign In',
          icon: 'check',
          fontFamily: fontFamily,
          onTap: canSubmit ? _submitCode : null,
        ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: ExteraTonalButton(
                palette: p,
                label: _resendSecondsLeft > 0
                    ? 'Resend (${_resendSecondsLeft}s)'
                    : 'Resend Code',
                fontFamily: fontFamily,
                onTap: _resendSecondsLeft > 0 ? null : _resendCode,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ExteraTonalButton(
                palette: p,
                label: 'Change Phone',
                icon: 'back',
                fontFamily: fontFamily,
                onTap: widget.store.authSwitchToPhone,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPasswordStep(
    ExteraPalette p,
    NativeAuthState auth,
    String fontFamily,
  ) {
    final canSubmit = _passwordCtrl.text.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: SolarIcon('two_step', size: 18, color: p.accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Two-Step Verification',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 19.0,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ],
        ),
        if (auth.hint.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            'Hint: ${auth.hint}',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 13.0,
              height: 1.35,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
        const SizedBox(height: 18),
        ExteraTextField(
          controller: _passwordCtrl,
          palette: p,
          prefixIcon: 'two_step',
          hintText: 'Cloud password',
          obscureText: _obscurePassword,
          autofocus: true,
          fontFamily: fontFamily,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submitPassword(),
          trailing: Tooltip(
            message: _obscurePassword ? 'Show password' : 'Hide password',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: SolarIcon(
                    _obscurePassword ? 'eye' : 'eye_off',
                    size: 18,
                    color: p.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openForgotPasswordDialog(auth),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  'Forgot password?',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 12.6,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (auth.error.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _buildErrorText(p, auth.error, fontFamily),
        ],
        const SizedBox(height: 18),
        ExteraPrimaryButton(
          palette: p,
          label: 'Sign In',
          icon: 'check',
          fontFamily: fontFamily,
          onTap: canSubmit ? _submitPassword : null,
        ),
        const SizedBox(height: 10),
        ExteraTonalButton(
          palette: p,
          label: 'Start Over',
          icon: 'qr',
          fontFamily: fontFamily,
          onTap: widget.store.authStartQr,
        ),
      ],
    );
  }

  Widget _buildErrorStep(
    ExteraPalette p,
    NativeAuthState auth,
    String fontFamily,
  ) {
    final message = auth.error.isNotEmpty
        ? auth.error
        : 'Authentication failed.';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Sign In Failed',
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 19.0,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 8),
        _buildErrorText(p, message, fontFamily),
        const SizedBox(height: 20),
        ExteraPrimaryButton(
          palette: p,
          label: 'Retry QR Login',
          icon: 'qr',
          fontFamily: fontFamily,
          onTap: widget.store.authStartQr,
        ),
        const SizedBox(height: 10),
        ExteraTonalButton(
          palette: p,
          label: 'Use Phone Number',
          icon: 'settings_devices',
          fontFamily: fontFamily,
          onTap: widget.store.authSwitchToPhone,
        ),
      ],
    );
  }

  Widget _buildAuthorizedStep(
    ExteraPalette p,
    String fontFamily,
    bool newLoadingStyle,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 18),
        Center(
          child: ExteraM3Loader(
            color: p.accent,
            size: 40,
            enabled: newLoadingStyle,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Signed in. Loading chats...',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 15.0,
            fontWeight: FontWeight.w500,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _buildErrorText(
    ExteraPalette p,
    String message,
    String fontFamily, {
    bool center = false,
  }) {
    return Text(
      message,
      textAlign: center ? TextAlign.center : TextAlign.start,
      style: TextStyle(
        color: p.danger,
        fontSize: 12.8,
        height: 1.35,
        fontFamily: fontFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
      ),
    );
  }
}

class _HeaderIconButton extends StatefulWidget {
  const _HeaderIconButton({
    required this.palette,
    required this.icon,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final VoidCallback onTap;

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _hovered
                ? p.hoverRow
                : (p.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.05)),
            borderRadius: BorderRadius.circular(17),
          ),
          alignment: Alignment.center,
          child: SolarIcon(widget.icon, size: 17, color: p.textSecondary),
        ),
      ),
    );
  }
}

class _HeaderPillButton extends StatefulWidget {
  const _HeaderPillButton({
    required this.palette,
    required this.icon,
    required this.label,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String label;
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
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: _hovered
                ? p.hoverRow
                : (p.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.05)),
            borderRadius: BorderRadius.circular(17),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 14, color: p.textSecondary),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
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

class _RoundedTelegramQr extends StatelessWidget {
  const _RoundedTelegramQr({
    required this.qrSize,
    required this.qrBits,
    required this.accentColor,
    this.dimension = 224.0,
  });

  final int qrSize;
  final String qrBits;
  final Color accentColor;
  final double dimension;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.24),
          width: 2.0,
        ),
      ),
      child: QrMatrixView(
        qrSize: qrSize,
        qrBits: qrBits,
        dimension: dimension - 4,
        borderRadius: 24,
        quietZone: 2,
        showShadow: true,
        foregroundGradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            const Color(0xFF101826),
            Color.lerp(const Color(0xFF101826), accentColor, 0.45)!,
          ],
        ),
        centerEmblemSize: 40,
        centerEmblem: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: accentColor,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3.0),
          ),
          alignment: Alignment.center,
          child: const SolarIcon(
            'extera_filled',
            size: 20,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _SegmentedOtpInput extends StatelessWidget {
  const _SegmentedOtpInput({
    required this.controller,
    required this.focusNode,
    required this.length,
    required this.palette,
    required this.fontFamily,
    required this.hasError,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final int length;
  final ExteraPalette palette;
  final String fontFamily;
  final bool hasError;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: focusNode.requestFocus,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[controller, focusNode]),
            builder: (_, __) {
              final text = controller.text;
              final activeIdx =
                  text.length < length ? text.length : length - 1;
              final isFocused = focusNode.hasFocus;
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List<Widget>.generate(length, (i) {
                  final char = i < text.length ? text[i] : '';
                  final active = isFocused && i == activeIdx;
                  final borderColor = hasError
                      ? p.danger
                      : (active
                          ? p.accent
                          : (char.isNotEmpty
                              ? p.accent.withValues(alpha: 0.45)
                              : p.divider.withValues(alpha: 0.55)));
                  return Expanded(
                    child: Container(
                      height: 54,
                      margin: EdgeInsets.only(right: i == length - 1 ? 0 : 8),
                      decoration: BoxDecoration(
                        color: active
                            ? p.accent.withValues(alpha: 0.10)
                            : (p.isDark
                                ? Colors.white.withValues(alpha: 0.045)
                                : Colors.black.withValues(alpha: 0.035)),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: borderColor,
                          width: active || hasError ? 1.8 : 1.1,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: char.isNotEmpty
                          ? Text(
                              char,
                              style: TextStyle(
                                color: hasError ? p.danger : p.textPrimary,
                                fontSize: 22.0,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            )
                          : (active
                              ? Container(
                                  width: 2,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                )
                              : const SizedBox.shrink()),
                    ),
                  );
                }),
              );
            },
          ),
          // Invisible single EditableText drives keyboard input, paste, and autofill.
          Positioned.fill(
            child: Opacity(
              opacity: 0.0,
              child: EditableText(
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                showCursor: false,
                cursorColor: Colors.transparent,
                backgroundCursorColor: Colors.transparent,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(length),
                ],
                style: const TextStyle(color: Colors.transparent, fontSize: 16),
                onChanged: onChanged,
                onSubmitted: onSubmitted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountryPickerDialog extends StatefulWidget {
  const _CountryPickerDialog({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.selected,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final _CountryDialCode selected;

  @override
  State<_CountryPickerDialog> createState() => _CountryPickerDialogState();
}

class _CountryPickerDialogState extends State<_CountryPickerDialog> {
  final TextEditingController _queryCtrl = TextEditingController();

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final q = _queryCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _kCountryDialCodes
        : _kCountryDialCodes
            .where(
              (c) =>
                  c.name.toLowerCase().contains(q) ||
                  c.iso.toLowerCase().contains(q) ||
                  '+${c.dial}'.contains(q) ||
                  c.dial.contains(q),
            )
            .toList(growable: false);

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Select Country',
      width: 390,
      maxHeight: 540,
      fontFamily: ff,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
            child: ExteraTextField(
              controller: _queryCtrl,
              palette: p,
              fontFamily: ff,
              prefixIcon: 'search',
              hintText: 'Search country or code...',
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No matching country',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.5,
                        fontFamily: ff,
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 14),
                    children: <Widget>[
                      ExteraSectionCard(
                        palette: p,
                        radius: cfg.sectionRadius,
                        dividerIndent: 58,
                        margin: const EdgeInsets.fromLTRB(14, 0, 14, 0),
                        children: filtered
                            .map(
                              (c) => ExteraSettingsRow(
                                palette: p,
                                fontFamily: ff,
                                leading: Container(
                                  width: 34,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: c == widget.selected
                                        ? p.accent.withValues(alpha: 0.18)
                                        : (p.isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.06)
                                            : Colors.black
                                                .withValues(alpha: 0.05)),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    c.iso,
                                    style: TextStyle(
                                      color: c == widget.selected
                                          ? p.accent
                                          : p.textSecondary,
                                      fontSize: 11.0,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: ff,
                                    ),
                                  ),
                                ),
                                title: c.name,
                                trailingText: '+${c.dial}',
                                onTap: () => Navigator.of(context).pop(c),
                              ),
                            )
                            .toList(growable: false),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
