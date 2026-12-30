import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'glass_surface.dart';
import 'solar_icon.dart';

class PasscodeLockScreen extends StatefulWidget {
  const PasscodeLockScreen({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  State<PasscodeLockScreen> createState() => _PasscodeLockScreenState();
}

class _PasscodeLockScreenState extends State<PasscodeLockScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _passcodeCtrl = TextEditingController();
  final FocusScopeNode _lockScopeNode = FocusScopeNode(
    debugLabel: 'PasscodeLockScope',
  );
  late final AnimationController _shakeCtrl;

  bool _obscure = true;
  bool _submitting = false;
  bool _logoutHovered = false;
  bool _confirmingLogout = false;
  int _lastResultSeq = 0;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _lastResultSeq = widget.store.lastPasscodeResult?.seq ?? 0;
    widget.store.addListener(_onStoreChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _lockScopeNode.requestFocus();
      }
    });
  }

  @override
  void didUpdateWidget(covariant PasscodeLockScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChanged);
      _lastResultSeq = widget.store.lastPasscodeResult?.seq ?? 0;
      widget.store.addListener(_onStoreChanged);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _shakeCtrl.dispose();
    _lockScopeNode.dispose();
    _passcodeCtrl.dispose();
    super.dispose();
  }

  void _triggerShake() {
    if (!mounted) {
      return;
    }
    if (!ExteraMotion.animationsEnabled(context)) {
      return;
    }
    _shakeCtrl.forward(from: 0.0);
  }

  KeyEventResult _trapShortcuts(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final hw = HardwareKeyboard.instance;
    final ctrlOrMeta = hw.isControlPressed || hw.isMetaPressed;
    final alt = hw.isAltPressed;

    // Allow clipboard/select-all edits inside the passcode input, but block
    // every other modifier shortcut or F-key from reaching DesktopShortcutController.
    if (ctrlOrMeta && !alt) {
      final isEditKey = key == LogicalKeyboardKey.keyA ||
          key == LogicalKeyboardKey.keyC ||
          key == LogicalKeyboardKey.keyV ||
          key == LogicalKeyboardKey.keyX ||
          key == LogicalKeyboardKey.backspace ||
          key == LogicalKeyboardKey.delete;
      return isEditKey ? KeyEventResult.ignored : KeyEventResult.handled;
    }
    if (alt) {
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.tab ||
        key == LogicalKeyboardKey.f1 ||
        key == LogicalKeyboardKey.f2 ||
        key == LogicalKeyboardKey.f3 ||
        key == LogicalKeyboardKey.f4 ||
        key == LogicalKeyboardKey.f5 ||
        key == LogicalKeyboardKey.f6 ||
        key == LogicalKeyboardKey.f7 ||
        key == LogicalKeyboardKey.f8 ||
        key == LogicalKeyboardKey.f9 ||
        key == LogicalKeyboardKey.f10 ||
        key == LogicalKeyboardKey.f11 ||
        key == LogicalKeyboardKey.f12) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final res = widget.store.lastPasscodeResult;
    if (res != null && res.seq > _lastResultSeq) {
      _lastResultSeq = res.seq;
      _submitting = false;
      if (res.action == 'unlock') {
        if (res.ok) {
          _passcodeCtrl.clear();
          _errorText = null;
        } else {
          _errorText =
              res.error.isNotEmpty ? res.error : 'Incorrect passcode.';
          _passcodeCtrl.clear();
          _triggerShake();
        }
      }
      setState(() {});
    }
  }

  void _submit() {
    if (_submitting) {
      return;
    }
    final code = _passcodeCtrl.text;
    if (code.isEmpty) {
      setState(() => _errorText = 'Enter your passcode.');
      _triggerShake();
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    widget.store.unlockPasscode(code);
  }

  void _toggleConfirmLogout() {
    setState(() => _confirmingLogout = !_confirmingLogout);
  }

  void _performLogout() {
    setState(() => _confirmingLogout = false);
    widget.store.logout();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final allowStaticBlur =
        PerformanceController.instance.policy.allowStaticBlur;

    return FocusScope(
      node: _lockScopeNode,
      autofocus: true,
      onKeyEvent: _trapShortcuts,
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox.expand(
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: exteraOptionalBlur(
                    enabled: allowStaticBlur,
                    sigmaX: 24.0,
                    sigmaY: 24.0,
                    tileMode: TileMode.clamp,
                    child: ColoredBox(
                      color: p.windowBg.withValues(
                        alpha: allowStaticBlur
                            ? (p.isDark ? 0.78 : 0.84)
                            : 0.98,
                      ),
                    ),
                  ),
                ),
                Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: AnimatedBuilder(
                        animation: _shakeCtrl,
                        builder: (context, child) {
                          final t = _shakeCtrl.value;
                          final dx = t <= 0.0 || t >= 1.0
                              ? 0.0
                              : math.sin(t * math.pi * 5.0) * (1.0 - t) * 12.0;
                          return Transform.translate(
                            offset: Offset(dx, 0.0),
                            child: child,
                          );
                        },
                        child: GlassSurface(
                          palette: p,
                          surfaceStyle: cfg.glassSurfaceStyle,
                          outlineStyle: cfg.glassOutlineStyle,
                          // Opaque baseColor required: GlassSurface replaces alpha.
                          baseColor: p.settingsCard,
                          borderRadius: BorderRadius.circular(24),
                          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                          child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Center(
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: p.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Center(
                                child: SolarIcon(
                                  'privacy',
                                  size: 28,
                                  color: p.accent,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'exteraGram Locked',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 18.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Enter your local passcode to continue.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.2,
                              height: 1.32,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(height: 20),
                          ExteraTextField(
                            controller: _passcodeCtrl,
                            palette: p,
                            fontFamily: widget.fontFamily,
                            hintText: 'Passcode',
                            prefixIcon: 'privacy',
                            obscureText: _obscure,
                            autofocus: true,
                            onChanged: (_) {
                              if (_errorText != null) {
                                setState(() => _errorText = null);
                              }
                            },
                            onSubmitted: (_) => _submit(),
                            trailing: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () =>
                                    setState(() => _obscure = !_obscure),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: SolarIcon(
                                    _obscure ? 'eye' : 'eye_off',
                                    size: 18,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (_errorText != null &&
                              _errorText!.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 9),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: SolarIcon(
                                    'info',
                                    size: 15,
                                    color: p.danger,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    _errorText!,
                                    style: TextStyle(
                                      color: p.danger,
                                      fontSize: 12.5,
                                      height: 1.3,
                                      fontFamily: widget.fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 16),
                          ExteraPrimaryButton(
                            palette: p,
                            fontFamily: widget.fontFamily,
                            label: _submitting ? 'Unlocking...' : 'Unlock',
                            icon: 'check',
                            onTap: _submitting ? null : _submit,
                          ),
                          const SizedBox(height: 12),
                          if (_confirmingLogout)
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  'Reset passcode and log out of this device?',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12.2,
                                    fontFamily: widget.fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: ExteraTonalButton(
                                        palette: p,
                                        fontFamily: widget.fontFamily,
                                        label: 'Cancel',
                                        height: 38,
                                        onTap: _toggleConfirmLogout,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: ExteraDangerButton(
                                        palette: p,
                                        fontFamily: widget.fontFamily,
                                        label: 'Log Out',
                                        height: 38,
                                        onTap: _performLogout,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            )
                          else
                            Center(
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                onEnter: (_) =>
                                    setState(() => _logoutHovered = true),
                                onExit: (_) =>
                                    setState(() => _logoutHovered = false),
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _toggleConfirmLogout,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        SolarIcon(
                                          'logout',
                                          size: 15,
                                          color: _logoutHovered
                                              ? p.danger
                                              : p.textSecondary,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Log Out',
                                          style: TextStyle(
                                            color: _logoutHovered
                                                ? p.danger
                                                : p.textSecondary,
                                            fontSize: 13.0,
                                            fontWeight: FontWeight.w500,
                                            fontFamily: widget.fontFamily,
                                            fontFamilyFallback:
                                                ExteraTypography.fallbackChain,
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
                    ),
                  ),
                ),
              ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
