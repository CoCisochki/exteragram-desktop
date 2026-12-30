import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../extera_m3_controls.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

String _formatUnixDateTime(int unixSeconds) {
  final dt =
      DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000).toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
      '${two(dt.hour)}:${two(dt.minute)}';
}

class _InlineBanner extends StatelessWidget {
  const _InlineBanner({
    required this.palette,
    required this.text,
    this.fontFamily,
    this.onDismiss,
  });

  final ExteraPalette palette;
  final String text;
  final String? fontFamily;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final tint = palette.danger;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: SolarIcon('info', size: 17, color: tint),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: tint,
                fontSize: 13.0,
                height: 1.32,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          if (onDismiss != null) ...<Widget>[
            const SizedBox(width: 8),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onDismiss,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: SolarIcon('close', size: 15, color: tint),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.controller,
    required this.palette,
    this.labelText,
    this.hintText,
    this.fontFamily,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final ExteraPalette palette;
  final String? labelText;
  final String? hintText;
  final String? fontFamily;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return ExteraTextField(
      controller: widget.controller,
      palette: widget.palette,
      labelText: widget.labelText,
      hintText: widget.hintText,
      fontFamily: widget.fontFamily,
      obscureText: _obscure,
      autofocus: widget.autofocus,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      trailing: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _obscure = !_obscure),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: SolarIcon(
              _obscure ? 'eye' : 'eye_off',
              size: 18,
              color: widget.palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

Future<String?> _showSecretPromptDialog(
  BuildContext context, {
  required ExteraPalette palette,
  required ExteraConfig config,
  required String title,
  required String message,
  required String hintText,
  required String confirmLabel,
  String? fontFamily,
}) {
  return showExteraDialog<String>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => _SecretPromptDialogBody(
      palette: palette,
      config: config,
      title: title,
      message: message,
      hintText: hintText,
      confirmLabel: confirmLabel,
      fontFamily: fontFamily,
    ),
  );
}

class _SecretPromptDialogBody extends StatefulWidget {
  const _SecretPromptDialogBody({
    required this.palette,
    required this.config,
    required this.title,
    required this.message,
    required this.hintText,
    required this.confirmLabel,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String title;
  final String message;
  final String hintText;
  final String confirmLabel;
  final String? fontFamily;

  @override
  State<_SecretPromptDialogBody> createState() =>
      _SecretPromptDialogBodyState();
}

class _SecretPromptDialogBodyState extends State<_SecretPromptDialogBody> {
  final TextEditingController _ctrl = TextEditingController();
  String? _validationError;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _ctrl.text;
    if (value.isEmpty) {
      setState(() => _validationError = 'This field cannot be empty.');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: widget.title,
      fontFamily: widget.fontFamily,
      width: 400,
      maxHeight: 340,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.message,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 13.2,
                height: 1.35,
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 12),
            _PasswordField(
              controller: _ctrl,
              palette: p,
              fontFamily: widget.fontFamily,
              hintText: widget.hintText,
              autofocus: true,
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
              onSubmitted: (_) => _submit(),
            ),
            if (_validationError != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _validationError!,
                style: TextStyle(
                  color: p.danger,
                  fontSize: 12.2,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraDangerButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: widget.confirmLabel,
                    onTap: _submit,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class TwoStepVerificationPage extends StatefulWidget {
  const TwoStepVerificationPage({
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
  State<TwoStepVerificationPage> createState() =>
      _TwoStepVerificationPageState();
}

class _TwoStepVerificationPageState extends State<TwoStepVerificationPage> {
  final TextEditingController _currentCtrl = TextEditingController();
  final TextEditingController _newCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();
  final TextEditingController _hintCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _codeCtrl = TextEditingController();
  final TextEditingController _recoveryCodeCtrl = TextEditingController();
  final TextEditingController _recoveryNewPwdCtrl = TextEditingController();

  int _lastResultSeq = 0;
  int _lastSecuritySeq = 0;
  Map<String, dynamic>? _lastSecurityRes;
  bool _submitting = false;
  bool _showChangeForm = false;
  bool _recoveryMode = false;
  String _recoveryEmailPattern = '';
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    _lastResultSeq = widget.store.lastCloudPasswordResult?.seq ?? 0;
    _lastSecurityRes = widget.store.securityActionNotifier.value;
    _lastSecuritySeq = (_lastSecurityRes?['seq'] as num?)?.toInt() ?? 0;
    widget.store.addListener(_onStoreChanged);
    widget.store.securityActionNotifier.addListener(_onSecurityAction);
    widget.store.loadCloudPassword();
  }

  @override
  void didUpdateWidget(covariant TwoStepVerificationPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChanged);
      oldWidget.store.securityActionNotifier.removeListener(_onSecurityAction);
      _lastResultSeq = widget.store.lastCloudPasswordResult?.seq ?? 0;
      _lastSecurityRes = widget.store.securityActionNotifier.value;
      _lastSecuritySeq = (_lastSecurityRes?['seq'] as num?)?.toInt() ?? 0;
      widget.store.addListener(_onStoreChanged);
      widget.store.securityActionNotifier.addListener(_onSecurityAction);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    widget.store.securityActionNotifier.removeListener(_onSecurityAction);
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    _hintCtrl.dispose();
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _recoveryCodeCtrl.dispose();
    _recoveryNewPwdCtrl.dispose();
    super.dispose();
  }

  void _clearForms() {
    _currentCtrl.clear();
    _newCtrl.clear();
    _confirmCtrl.clear();
    _hintCtrl.clear();
    _emailCtrl.clear();
    _codeCtrl.clear();
    _recoveryCodeCtrl.clear();
    _recoveryNewPwdCtrl.clear();
  }

  void _onSecurityAction() {
    if (!mounted) {
      return;
    }
    final res = widget.store.securityActionNotifier.value;
    if (res == null) {
      return;
    }
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq > 0) {
      if (seq <= _lastSecuritySeq) {
        return;
      }
      _lastSecuritySeq = seq;
    } else if (identical(res, _lastSecurityRes)) {
      return;
    }
    _lastSecurityRes = res;
    final action = res['action'] as String? ?? '';
    final ok = res['ok'] as bool? ?? false;
    final err = res['error'] as String? ?? '';
    setState(() {
      _submitting = false;
      if (ok) {
        _inlineError = null;
        if (action == 'set_email') {
          widget.store.showToast('Recovery email updated');
          widget.store.loadCloudPassword();
        } else if (action == 'clear_unconfirmed') {
          widget.store.showToast('Pending recovery email cancelled');
          widget.store.loadCloudPassword();
        } else if (action == 'request_recovery') {
          _recoveryMode = true;
          _recoveryEmailPattern =
              res['emailPattern'] as String? ?? _recoveryEmailPattern;
          widget.store.showToast('Recovery code sent');
        } else if (action == 'recover') {
          _recoveryMode = false;
          _recoveryCodeCtrl.clear();
          _recoveryNewPwdCtrl.clear();
          widget.store.showToast('Two-step verification recovered');
          widget.store.loadCloudPassword();
        }
      } else if (err.isNotEmpty) {
        _inlineError = err;
      }
    });
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final res = widget.store.lastCloudPasswordResult;
    if (res != null && res.seq > _lastResultSeq) {
      _lastResultSeq = res.seq;
      _submitting = false;
      if (res.ok) {
        _clearForms();
        _inlineError = null;
        _showChangeForm = false;
        switch (res.action) {
          case 'confirm_email':
            widget.store.showToast('Recovery email confirmed');
            break;
          case 'resend_email':
            widget.store.showToast('Verification code resent');
            break;
          case 'reset':
            widget.store.showToast('Password reset requested');
            break;
          case 'cancel_reset':
            widget.store.showToast('Password reset cancelled');
            break;
          default:
            widget.store.showToast('Two-step verification updated');
            break;
        }
      } else {
        _inlineError =
            res.error.isNotEmpty ? res.error : 'Two-step verification error.';
      }
    }
    setState(() {});
  }

  void _enablePassword() {
    if (_submitting) {
      return;
    }
    final next = _newCtrl.text;
    final confirm = _confirmCtrl.text;
    final hint = _hintCtrl.text.trim();
    final email = _emailCtrl.text.trim();

    if (next.isEmpty) {
      setState(() => _inlineError = 'Enter a new password.');
      return;
    }
    if (next != confirm) {
      setState(() => _inlineError = 'Passwords do not match.');
      return;
    }
    if (hint.isNotEmpty && hint == next) {
      setState(() => _inlineError = 'Hint must differ from the password.');
      return;
    }

    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.setCloudPassword(
      oldPassword: '',
      newPassword: next,
      hint: hint,
      recoveryEmail: email,
      hasRecoveryEmail: email.isNotEmpty,
    );
  }

  void _changePassword() {
    if (_submitting) {
      return;
    }
    final current = _currentCtrl.text;
    final next = _newCtrl.text;
    final confirm = _confirmCtrl.text;
    final hint = _hintCtrl.text.trim();
    final email = _emailCtrl.text.trim();

    if (current.isEmpty) {
      setState(() => _inlineError = 'Enter your current password.');
      return;
    }
    if (next.isEmpty) {
      setState(() => _inlineError = 'Enter a new password.');
      return;
    }
    if (next != confirm) {
      setState(() => _inlineError = 'New passwords do not match.');
      return;
    }
    if (hint.isNotEmpty && hint == next) {
      setState(() => _inlineError = 'Hint must differ from the password.');
      return;
    }

    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.setCloudPassword(
      oldPassword: current,
      newPassword: next,
      hint: hint,
      recoveryEmail: email,
      hasRecoveryEmail: email.isNotEmpty,
    );
  }

  Future<void> _disablePassword() async {
    final old = await _showSecretPromptDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      title: 'Turn Off Password',
      message:
          'Enter your current cloud password to disable two-step verification.',
      hintText: 'Current password',
      confirmLabel: 'Turn Off',
      fontFamily: widget.fontFamily,
    );
    if (!mounted || old == null) {
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.setCloudPassword(oldPassword: old, newPassword: '');
  }

  Future<void> _requestReset() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      title: 'Reset Cloud Password',
      message:
          'Start a password reset on Telegram? Without a recovery email, Telegram enforces a 7-day waiting period before the password is removed.',
      confirmLabel: 'Reset Password',
      cancelLabel: 'Cancel',
      destructive: true,
      fontFamily: widget.fontFamily,
    );
    if (!mounted || !confirmed) {
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.resetCloudPassword(cancel: false);
  }

  void _cancelReset() {
    if (_submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.resetCloudPassword(cancel: true);
  }

  void _confirmEmail() {
    if (_submitting) {
      return;
    }
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      setState(() => _inlineError = 'Enter the email verification code.');
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.confirmCloudEmail(code);
  }

  void _resendEmail() {
    if (_submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.resendCloudEmail();
  }

  void _cancelPendingEmail() {
    if (_submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.cloudPasswordExtra(
      const <String, dynamic>{'action': 'clear_unconfirmed'},
    );
  }

  Future<void> _openLoginEmailDialog() async {
    await showExteraDialog<void>(
      context: context,
      builder: (_) => _LoginEmailDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
      ),
    );
  }

  Future<void> _openChangeRecoveryEmailDialog() async {
    final email = await showExteraTextInputDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Recovery Email',
      message:
          'Enter a recovery email address for resetting a forgotten password.',
      hintText: 'name@example.com',
      confirmLabel: 'Next',
    );
    if (email == null || !mounted) {
      return;
    }
    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty) {
      return;
    }
    final curPwd = await _showSecretPromptDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      title: 'Confirm Current Password',
      message:
          'Enter your current two-step verification password to update recovery email.',
      hintText: 'Current password',
      confirmLabel: 'Update Email',
      fontFamily: widget.fontFamily,
    );
    if (curPwd == null || !mounted) {
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.cloudPasswordExtra(<String, dynamic>{
      'action': 'set_email',
      'oldPassword': curPwd,
      'email': trimmedEmail,
    });
  }

  void _requestEmailRecovery() {
    if (_submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
      _recoveryMode = true;
    });
    widget.store.cloudPasswordExtra(
      const <String, dynamic>{'action': 'request_recovery'},
    );
  }

  void _submitEmailRecovery() {
    if (_submitting) {
      return;
    }
    final code = _recoveryCodeCtrl.text.trim();
    if (code.isEmpty) {
      setState(() => _inlineError = 'Enter the recovery code sent to your email.');
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    final newPwd = _recoveryNewPwdCtrl.text;
    widget.store.cloudPasswordExtra(<String, dynamic>{
      'action': 'recover',
      'code': code,
      if (newPwd.isNotEmpty) 'newPassword': newPwd,
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final info = widget.store.cloudPassword;

    if (!info.loaded) {
      return Center(
        child: ExteraM3Loader(
          color: p.accent,
          enabled: cfg.md3Controls,
        ),
      );
    }

    final emailStatus = info.hasRecovery
        ? 'Configured'
        : (info.unconfirmedPattern.isNotEmpty ? 'Pending' : 'Not set');
    final emailSubtitle = info.unconfirmedPattern.isNotEmpty
        ? 'Awaiting confirmation: ${info.unconfirmedPattern}'
        : null;
    final loginEmail = widget.store.loginEmailState.pattern.trim().isNotEmpty
        ? widget.store.loginEmailState.pattern.trim()
        : info.loginEmailPattern.trim();

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        if (_inlineError != null && _inlineError!.isNotEmpty)
          _InlineBanner(
            palette: p,
            fontFamily: widget.fontFamily,
            text: _inlineError!,
            onDismiss: () => setState(() => _inlineError = null),
          ),
        ExteraSectionHeader(
          title: 'Login Email',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          showDividers: false,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'settings_account',
              iconColor: p.accent,
              title: 'Login Email',
              subtitle: loginEmail.isNotEmpty
                  ? 'Login verification codes sent to $loginEmail'
                  : 'Set or verify an email for login codes',
              trailing: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  loginEmail.isNotEmpty ? loginEmail : 'Not set',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              showChevron: true,
              onTap: _openLoginEmailDialog,
            ),
          ],
        ),
        if (info.unknownAlgorithm) ...<Widget>[
          ExteraSectionHeader(
            title: 'Unsupported Algorithm',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            showDividers: false,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'info',
                iconColor: p.danger,
                title: 'Unsupported SRP Algorithm',
                subtitle:
                    'This account uses a newer Telegram SRP algorithm that is not supported by this client build. Update the client before changing two-step verification.',
              ),
            ],
          ),
        ] else ...<Widget>[
          if (info.pendingResetDate > 0) ...<Widget>[
            ExteraSectionHeader(
              title: 'Password Reset Pending',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
            ExteraSectionCard(
              palette: p,
              radius: cfg.sectionRadius,
              showDividers: false,
              padding: const EdgeInsets.all(14),
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: SolarIcon('info', size: 19, color: p.danger),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Cloud password reset is scheduled for '
                        '${_formatUnixDateTime(info.pendingResetDate)}.',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.6,
                          height: 1.35,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: _submitting ? 'Cancelling...' : 'Cancel Password Reset',
                  icon: 'close',
                  onTap: _submitting ? null : _cancelReset,
                ),
              ],
            ),
            ExteraSectionCaption(
              text:
                  'Cancel the pending reset if you remember your password or did not request this action.',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
          ],
          if (info.unconfirmedPattern.isNotEmpty) ...<Widget>[
            ExteraSectionHeader(
              title: 'Verify Recovery Email',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
            ExteraSectionCard(
              palette: p,
              radius: cfg.sectionRadius,
              showDividers: false,
              padding: const EdgeInsets.all(14),
              children: <Widget>[
                Text(
                  'Enter the verification code sent to ${info.unconfirmedPattern}.',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.2,
                    height: 1.35,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 12),
                ExteraTextField(
                  controller: _codeCtrl,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  labelText: 'Verification Code',
                  hintText: 'Enter code',
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => _confirmEmail(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        label: _submitting ? 'Confirming...' : 'Confirm Email',
                        icon: 'check',
                        onTap: _submitting ? null : _confirmEmail,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        label: 'Resend Code',
                        onTap: _submitting ? null : _resendEmail,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: 'Cancel Pending Email',
                  icon: 'close',
                  onTap: _submitting ? null : _cancelPendingEmail,
                ),
              ],
            ),
          ],
          if (!info.hasPassword) ...<Widget>[
            ExteraSectionHeader(
              title: 'Set Cloud Password',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
            ExteraSectionCard(
              palette: p,
              radius: cfg.sectionRadius,
              showDividers: false,
              padding: const EdgeInsets.all(14),
              children: <Widget>[
                _PasswordField(
                  controller: _newCtrl,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  labelText: 'New Password',
                  hintText: 'Enter password',
                ),
                const SizedBox(height: 10),
                _PasswordField(
                  controller: _confirmCtrl,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  labelText: 'Confirm Password',
                  hintText: 'Re-enter password',
                ),
                const SizedBox(height: 10),
                ExteraTextField(
                  controller: _hintCtrl,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  labelText: 'Hint (Optional)',
                  hintText: 'Password hint',
                ),
                const SizedBox(height: 10),
                ExteraTextField(
                  controller: _emailCtrl,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  labelText: 'Recovery Email (Optional)',
                  hintText: 'name@example.com',
                  keyboardType: TextInputType.emailAddress,
                  onSubmitted: (_) => _enablePassword(),
                ),
                const SizedBox(height: 14),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: _submitting
                      ? 'Enabling...'
                      : 'Enable Two-Step Verification',
                  icon: 'two_step',
                  onTap: _submitting ? null : _enablePassword,
                ),
              ],
            ),
            ExteraSectionCaption(
              text:
                  'An additional password will be required when logging in on a new device.',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
          ] else ...<Widget>[
            ExteraSectionHeader(
              title: 'Status',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
            ExteraSectionCard(
              palette: p,
              radius: cfg.sectionRadius,
              dividerIndent: 60,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  leading: ExteraIconBadge(
                    icon: 'two_step',
                    color: p.accent,
                    palette: p,
                    style: cfg.settingsIconStyle,
                  ),
                  title: 'Two-Step Verification',
                  trailingText: 'Enabled',
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  icon: 'info',
                  title: 'Hint',
                  trailing: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(
                      info.hint.isNotEmpty ? info.hint : 'None',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  icon: 'settings_account',
                  title: 'Recovery Email',
                  subtitle: emailSubtitle,
                  trailing: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(
                      emailStatus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                  onTap: _submitting ? null : _openChangeRecoveryEmailDialog,
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  icon: 'edit',
                  title: 'Change Recovery Email',
                  onTap: _submitting ? null : _openChangeRecoveryEmailDialog,
                ),
                if (info.unconfirmedPattern.isNotEmpty)
                  ExteraDestructiveRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    icon: 'close',
                    title: 'Cancel Pending Email',
                    onTap: () {
                      if (!_submitting) {
                        _cancelPendingEmail();
                      }
                    },
                  ),
              ],
            ),
            ExteraSectionHeader(
              title: 'Change Password',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
            ExteraSectionCard(
              palette: p,
              radius: cfg.sectionRadius,
              showDividers: _showChangeForm,
              dividerIndent: 60,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  icon: 'two_step',
                  title: 'Change Password',
                  subtitle: _showChangeForm
                      ? 'Collapse form'
                      : 'Update cloud password, hint, or recovery email',
                  trailingText: _showChangeForm ? 'Hide' : 'Edit',
                  onTap: () => setState(() {
                    _showChangeForm = !_showChangeForm;
                    _inlineError = null;
                  }),
                ),
                if (_showChangeForm)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _PasswordField(
                          controller: _currentCtrl,
                          palette: p,
                          fontFamily: widget.fontFamily,
                          labelText: 'Current Password',
                          hintText: 'Enter current password',
                        ),
                        const SizedBox(height: 10),
                        _PasswordField(
                          controller: _newCtrl,
                          palette: p,
                          fontFamily: widget.fontFamily,
                          labelText: 'New Password',
                          hintText: 'Enter new password',
                        ),
                        const SizedBox(height: 10),
                        _PasswordField(
                          controller: _confirmCtrl,
                          palette: p,
                          fontFamily: widget.fontFamily,
                          labelText: 'Confirm Password',
                          hintText: 'Re-enter new password',
                        ),
                        const SizedBox(height: 10),
                        ExteraTextField(
                          controller: _hintCtrl,
                          palette: p,
                          fontFamily: widget.fontFamily,
                          labelText: 'Hint (Optional)',
                          hintText: info.hint.isNotEmpty
                              ? info.hint
                              : 'Password hint',
                        ),
                        const SizedBox(height: 10),
                        ExteraTextField(
                          controller: _emailCtrl,
                          palette: p,
                          fontFamily: widget.fontFamily,
                          labelText: 'Recovery Email (Optional)',
                          hintText: 'Leave empty to keep current',
                          keyboardType: TextInputType.emailAddress,
                          onSubmitted: (_) => _changePassword(),
                        ),
                        const SizedBox(height: 14),
                        ExteraPrimaryButton(
                          palette: p,
                          fontFamily: widget.fontFamily,
                          label: _submitting ? 'Updating...' : 'Save Password',
                          icon: 'check',
                          onTap: _submitting ? null : _changePassword,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            ExteraSectionHeader(
              title: 'Disable or Reset',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
            ExteraSectionCard(
              palette: p,
              radius: cfg.sectionRadius,
              dividerIndent: 60,
              children: <Widget>[
                ExteraDestructiveRow(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  icon: 'close',
                  title: 'Disable Password',
                  subtitle:
                      'Turn off two-step verification with current password',
                  onTap: () {
                    if (!_submitting) {
                      _disablePassword();
                    }
                  },
                ),
                if (info.hasRecovery)
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    icon: 'two_step',
                    iconColor: p.accent,
                    title: 'Recover via Email Code',
                    subtitle:
                        'Reset or replace password using a recovery email code',
                    onTap: _submitting ? null : _requestEmailRecovery,
                  ),
                if (info.pendingResetDate <= 0)
                  ExteraDestructiveRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    icon: 'info',
                    title: 'Forgot Password? Reset',
                    subtitle: 'Request a Telegram cloud password reset',
                    onTap: () {
                      if (!_submitting) {
                        _requestReset();
                      }
                    },
                  ),
              ],
            ),
            if (_recoveryMode) ...<Widget>[
              ExteraSectionHeader(
                title: 'Recover via Email Code',
                palette: p,
                fontFamily: widget.fontFamily,
              ),
              ExteraSectionCard(
                palette: p,
                radius: cfg.sectionRadius,
                showDividers: false,
                padding: const EdgeInsets.all(14),
                children: <Widget>[
                  Text(
                    _recoveryEmailPattern.isNotEmpty
                        ? 'Enter the recovery code sent to $_recoveryEmailPattern.'
                        : 'Enter the recovery code sent to your recovery email.',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.0,
                      height: 1.35,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ExteraTextField(
                    controller: _recoveryCodeCtrl,
                    palette: p,
                    fontFamily: widget.fontFamily,
                    labelText: 'Recovery Code',
                    hintText: 'Enter code',
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 10),
                  _PasswordField(
                    controller: _recoveryNewPwdCtrl,
                    palette: p,
                    fontFamily: widget.fontFamily,
                    labelText: 'New Password (Optional)',
                    hintText: 'Leave empty to disable password',
                    onSubmitted: (_) => _submitEmailRecovery(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: widget.fontFamily,
                          label: 'Cancel',
                          onTap: _submitting
                              ? null
                              : () => setState(() => _recoveryMode = false),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ExteraPrimaryButton(
                          palette: p,
                          fontFamily: widget.fontFamily,
                          label: _submitting ? 'Recovering...' : 'Recover',
                          icon: 'check',
                          onTap: _submitting ? null : _submitEmailRecovery,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
            ExteraSectionCaption(
              text:
                  'Resetting a forgotten password without a recovery email requires waiting 7 days.',
              palette: p,
              fontFamily: widget.fontFamily,
            ),
          ],
        ],
      ],
    );
  }
}

class PasscodeLockPage extends StatefulWidget {
  const PasscodeLockPage({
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
  State<PasscodeLockPage> createState() => _PasscodeLockPageState();
}

class _PasscodeLockPageState extends State<PasscodeLockPage> {
  static int _normalizeAutoLock(int seconds) {
    if (seconds <= 0) {
      return 0;
    }
    if (seconds <= 60) {
      return 60;
    }
    if (seconds <= 300) {
      return 300;
    }
    if (seconds <= 3600) {
      return 3600;
    }
    return 18000;
  }

  final TextEditingController _currentCtrl = TextEditingController();
  final TextEditingController _newCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();

  int _lastResultSeq = 0;
  int _lastBackendAutoLockSec = 0;
  bool _submitting = false;
  int? _pendingAutoLockSec;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    _lastResultSeq = widget.store.lastPasscodeResult?.seq ?? 0;
    _lastBackendAutoLockSec = widget.store.passcodeState.autoLockSeconds;
    widget.store.addListener(_onStoreChanged);
    widget.store.loadPasscodeState();
  }

  @override
  void didUpdateWidget(covariant PasscodeLockPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChanged);
      _lastResultSeq = widget.store.lastPasscodeResult?.seq ?? 0;
      _lastBackendAutoLockSec = widget.store.passcodeState.autoLockSeconds;
      _pendingAutoLockSec = null;
      widget.store.addListener(_onStoreChanged);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _clearForms() {
    _currentCtrl.clear();
    _newCtrl.clear();
    _confirmCtrl.clear();
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final backendAutoLock = widget.store.passcodeState.autoLockSeconds;
    if (backendAutoLock != _lastBackendAutoLockSec) {
      _lastBackendAutoLockSec = backendAutoLock;
      _pendingAutoLockSec = null;
    }
    final res = widget.store.lastPasscodeResult;
    if (res != null && res.seq > _lastResultSeq) {
      _lastResultSeq = res.seq;
      _submitting = false;
      if (res.ok) {
        _clearForms();
        _inlineError = null;
        if (res.action != 'unlock' && res.action != 'lock') {
          widget.store.showToast(
            widget.store.passcodeState.hasPasscode
                ? 'Passcode updated'
                : 'Passcode disabled',
          );
        }
      } else if (res.action != 'unlock') {
        _inlineError =
            res.error.isNotEmpty ? res.error : 'Passcode update failed.';
      }
    }
    setState(() {});
  }

  void _enablePasscode() {
    if (_submitting) {
      return;
    }
    final code = _newCtrl.text;
    final confirm = _confirmCtrl.text;
    if (code.isEmpty) {
      setState(() => _inlineError = 'Enter a passcode.');
      return;
    }
    if (code != confirm) {
      setState(() => _inlineError = 'Passcodes do not match.');
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.setLocalPasscode('', code);
  }

  void _changePasscode() {
    if (_submitting) {
      return;
    }
    final old = _currentCtrl.text;
    final next = _newCtrl.text;
    final confirm = _confirmCtrl.text;
    if (old.isEmpty) {
      setState(() => _inlineError = 'Enter your current passcode.');
      return;
    }
    if (next.isEmpty) {
      setState(() => _inlineError = 'Enter a new passcode.');
      return;
    }
    if (next != confirm) {
      setState(() => _inlineError = 'New passcodes do not match.');
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.setLocalPasscode(old, next);
  }

  Future<void> _disablePasscode() async {
    final old = await _showSecretPromptDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      title: 'Disable Passcode',
      message: 'Enter your current local passcode to remove the lock screen.',
      hintText: 'Current passcode',
      confirmLabel: 'Disable Passcode',
      fontFamily: widget.fontFamily,
    );
    if (!mounted || old == null) {
      return;
    }
    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    widget.store.setLocalPasscode(old, '');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final passcode = widget.store.passcodeState;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        if (_inlineError != null && _inlineError!.isNotEmpty)
          _InlineBanner(
            palette: p,
            fontFamily: widget.fontFamily,
            text: _inlineError!,
            onDismiss: () => setState(() => _inlineError = null),
          ),
        if (!passcode.hasPasscode) ...<Widget>[
          ExteraSectionHeader(
            title: 'Enable Local Passcode',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            showDividers: false,
            padding: const EdgeInsets.all(14),
            children: <Widget>[
              _PasswordField(
                controller: _newCtrl,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'New Passcode',
                hintText: 'Enter passcode',
              ),
              const SizedBox(height: 10),
              _PasswordField(
                controller: _confirmCtrl,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'Confirm Passcode',
                hintText: 'Re-enter passcode',
                onSubmitted: (_) => _enablePasscode(),
              ),
              const SizedBox(height: 14),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: widget.fontFamily,
                label: _submitting ? 'Enabling...' : 'Enable Passcode',
                icon: 'privacy',
                onTap: _submitting ? null : _enablePasscode,
              ),
            ],
          ),
          ExteraSectionCaption(
            text:
                'Local passcode encrypts local session access on this device. If you forget it, you must log out and sign in again.',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
        ] else ...<Widget>[
          ExteraSectionHeader(
            title: 'Status',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            showDividers: false,
            padding: const EdgeInsets.all(14),
            children: <Widget>[
              Row(
                children: <Widget>[
                  ExteraIconBadge(
                    icon: 'privacy',
                    color: p.accent,
                    palette: p,
                    style: cfg.settingsIconStyle,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Passcode Lock is enabled',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Local data is protected on this device.',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: widget.fontFamily,
                label: 'Lock Now',
                icon: 'privacy',
                onTap: () => widget.store.lockPasscode(),
              ),
            ],
          ),
          ExteraSectionHeader(
            title: 'Auto-Lock Timer',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            showDividers: false,
            children: <Widget>[
              ExteraSettingsPickerRow<int>(
                palette: p,
                config: cfg,
                fontFamily: widget.fontFamily,
                icon: 'autodelete',
                title: 'Auto-Lock If Away For',
                value: _normalizeAutoLock(
                  _pendingAutoLockSec ?? passcode.autoLockSeconds,
                ),
                options: const <ExteraPickerOption<int>>[
                  ExteraPickerOption(value: 60, label: '1 minute'),
                  ExteraPickerOption(value: 300, label: '5 minutes'),
                  ExteraPickerOption(value: 3600, label: '1 hour'),
                  ExteraPickerOption(value: 18000, label: '5 hours'),
                  ExteraPickerOption(value: 0, label: 'Disabled'),
                ],
                onChanged: (sec) {
                  setState(() => _pendingAutoLockSec = sec);
                  widget.store.setAutoLock(sec);
                  final label = switch (sec) {
                    60 => '1 minute',
                    300 => '5 minutes',
                    3600 => '1 hour',
                    18000 => '5 hours',
                    _ => 'Disabled',
                  };
                  widget.store.showToast('Auto-lock set to $label');
                },
              ),
            ],
          ),
          ExteraSectionHeader(
            title: 'Change Passcode',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            showDividers: false,
            padding: const EdgeInsets.all(14),
            children: <Widget>[
              _PasswordField(
                controller: _currentCtrl,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'Current Passcode',
                hintText: 'Enter current passcode',
              ),
              const SizedBox(height: 10),
              _PasswordField(
                controller: _newCtrl,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'New Passcode',
                hintText: 'Enter new passcode',
              ),
              const SizedBox(height: 10),
              _PasswordField(
                controller: _confirmCtrl,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'Confirm Passcode',
                hintText: 'Re-enter new passcode',
                onSubmitted: (_) => _changePasscode(),
              ),
              const SizedBox(height: 14),
              ExteraTonalButton(
                palette: p,
                fontFamily: widget.fontFamily,
                label: _submitting ? 'Updating...' : 'Change Passcode',
                icon: 'check',
                onTap: _submitting ? null : _changePasscode,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            showDividers: false,
            children: <Widget>[
              ExteraDestructiveRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'close',
                title: 'Disable Passcode',
                onTap: () {
                  if (!_submitting) {
                    _disablePasscode();
                  }
                },
              ),
            ],
          ),
          ExteraSectionCaption(
            text:
                'Removing the local passcode disables the lock screen on this device.',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
        ],
      ],
    );
  }
}


class _LoginEmailDialog extends StatefulWidget {
  const _LoginEmailDialog({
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
  State<_LoginEmailDialog> createState() => _LoginEmailDialogState();
}

class _LoginEmailDialogState extends State<_LoginEmailDialog> {
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _codeCtrl = TextEditingController();
  bool _codeRequested = false;
  bool _verifySubmitted = false;
  bool _forceStep1 = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final state = widget.store.loginEmailState;
    if (_verifySubmitted &&
        state.error.isEmpty &&
        (state.step == 'done' || state.step == 'verified')) {
      widget.store.showToast('Login email verified');
      widget.store.loadCloudPassword();
      Navigator.of(context).pop();
      return;
    }
    if (state.error.isNotEmpty) {
      _verifySubmitted = false;
    }
    setState(() {});
  }

  void _sendCode() {
    final step = widget.store.loginEmailState.step;
    if (step == 'sending' || step == 'verifying') {
      return;
    }
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _localError = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _localError = null;
      _forceStep1 = false;
      _codeRequested = true;
    });
    widget.store.sendLoginEmailCode(email);
  }

  void _verifyCode() {
    final step = widget.store.loginEmailState.step;
    if (step == 'sending' || step == 'verifying') {
      return;
    }
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      setState(() => _localError = 'Enter the verification code.');
      return;
    }
    setState(() {
      _localError = null;
      _verifySubmitted = true;
    });
    widget.store.verifyLoginEmail(code);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final state = widget.store.loginEmailState;
    final currentPattern = state.pattern.trim().isNotEmpty
        ? state.pattern.trim()
        : widget.store.cloudPassword.loginEmailPattern.trim();
    final inCodeStep = !_forceStep1 &&
        (state.step == 'code_sent' ||
            state.step == 'code' ||
            (_codeRequested && state.error.isEmpty && state.step != 'idle'));
    final loading = state.step == 'sending' || state.step == 'verifying';
    final errorText =
        _localError ?? (state.error.isNotEmpty ? state.error : null);

    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Login Email',
      fontFamily: ff,
      width: 410,
      maxHeight: 450,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (currentPattern.isNotEmpty && !inCodeStep) ...<Widget>[
              Text(
                'Current login email: $currentPattern',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (!inCodeStep) ...<Widget>[
              Text(
                'Enter an email address to receive login verification codes.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  height: 1.35,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 12),
              ExteraTextField(
                controller: _emailCtrl,
                palette: p,
                fontFamily: ff,
                prefixIcon: 'settings_account',
                labelText: 'Email Address',
                hintText: 'name@example.com',
                keyboardType: TextInputType.emailAddress,
                autofocus: true,
                onSubmitted: (_) => _sendCode(),
              ),
            ] else ...<Widget>[
              Text(
                state.length > 0
                    ? 'Enter the ${state.length}-digit code sent to ${state.pattern.isNotEmpty ? state.pattern : _emailCtrl.text.trim()}.'
                    : 'Enter the verification code sent to ${state.pattern.isNotEmpty ? state.pattern : _emailCtrl.text.trim()}.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  height: 1.35,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 12),
              ExteraTextField(
                controller: _codeCtrl,
                palette: p,
                fontFamily: ff,
                prefixIcon: 'code',
                labelText: 'Verification Code',
                hintText: 'Enter code',
                keyboardType: TextInputType.number,
                autofocus: true,
                onSubmitted: (_) => _verifyCode(),
              ),
            ],
            if (errorText != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                errorText,
                style: TextStyle(
                  color: p.danger,
                  fontSize: 12.5,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: inCodeStep ? 'Back' : 'Cancel',
                    onTap: loading
                        ? null
                        : (inCodeStep
                            ? () => setState(() {
                                  _codeRequested = false;
                                  _verifySubmitted = false;
                                  _forceStep1 = true;
                                  _localError = null;
                                })
                            : () => Navigator.of(context).pop()),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    label: loading
                        ? 'Please wait...'
                        : (inCodeStep ? 'Verify Email' : 'Send Code'),
                    onTap: loading
                        ? null
                        : (inCodeStep ? _verifyCode : _sendCode),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
