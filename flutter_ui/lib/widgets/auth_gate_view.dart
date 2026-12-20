import 'dart:async';

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
import 'chat_wallpaper.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'qr_matrix_painter.dart';
import 'solar_icon.dart';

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
  final TextEditingController _passwordCtrl = TextEditingController();

  bool _obscurePassword = true;
  String _lastStep = '';
  String _lastQrUrl = '';
  String _lastQrBits = '';
  int _qrSecondsLeft = 0;
  Timer? _qrTimer;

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
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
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
        _phoneCtrl.text = auth.phone;
      } else if (auth.step == 'code') {
        _codeCtrl.clear();
      } else if (auth.step == 'password') {
        _passwordCtrl.clear();
        _obscurePassword = true;
      }
    }

    if (auth.step == 'qr') {
      final tokenChanged = stepChanged ||
          auth.url != _lastQrUrl ||
          auth.qrBits != _lastQrBits;
      if (tokenChanged) {
        _lastQrUrl = auth.url;
        _lastQrBits = auth.qrBits;
        _qrSecondsLeft = auth.expiresIn > 0 ? auth.expiresIn : 30;
        _startQrTimer();
      }
    } else {
      _stopQrTimer();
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
      }
    });
  }

  void _stopQrTimer() {
    _qrTimer?.cancel();
    _qrTimer = null;
  }

  void _handleCancel() {
    if (widget.onCancel != null) {
      widget.onCancel!();
    } else {
      widget.store.authCancel();
    }
  }

  void _submitPhone() {
    final phone = _phoneCtrl.text.trim();
    if (phone.isEmpty) {
      return;
    }
    widget.store.authSendPhone(phone);
  }

  void _submitCode() {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      return;
    }
    widget.store.authSendCode(code);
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
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeOut,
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
              ? QrMatrixView(
                  qrSize: auth.qrSize,
                  qrBits: auth.qrBits,
                  dimension: 220,
                )
              : Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : Colors.black.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(20),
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
        ExteraTextField(
          controller: _phoneCtrl,
          palette: p,
          hintText: '+1 555 0100',
          keyboardType: TextInputType.phone,
          autofocus: true,
          fontFamily: fontFamily,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submitPhone(),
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
        ExteraTextField(
          controller: _codeCtrl,
          palette: p,
          hintText: '$codeLen-digit code',
          keyboardType: TextInputType.number,
          autofocus: true,
          fontFamily: fontFamily,
          onChanged: (_) => setState(() {}),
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
                label: 'Resend Code',
                fontFamily: fontFamily,
                onTap: widget.store.authResendCode,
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
          trailing: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _obscurePassword = !_obscurePassword),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Text(
                  _obscurePassword ? 'Show' : 'Hide',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 12.5,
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
