import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../peer_avatar.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onPickPhoto,
    required this.onLoggedOut,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final VoidCallback onPickPhoto;
  final VoidCallback onLoggedOut;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  late final TextEditingController _firstNameCtrl;
  late final TextEditingController _lastNameCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _usernameCtrl;

  String _syncedFirst = '';
  String _syncedLast = '';
  String _syncedBio = '';
  String _syncedUsername = '';
  bool _revealPhone = false;

  @override
  void initState() {
    super.initState();
    final s = widget.store.session;
    _syncedFirst = s.selfFirstName.isNotEmpty ? s.selfFirstName : s.selfName;
    _syncedLast = s.selfLastName;
    _syncedBio = s.selfBio;
    _syncedUsername = s.selfUsername.replaceFirst(RegExp(r'^@+'), '');

    _firstNameCtrl = TextEditingController(text: _syncedFirst);
    _lastNameCtrl = TextEditingController(text: _syncedLast);
    _bioCtrl = TextEditingController(text: _syncedBio);
    _usernameCtrl = TextEditingController(text: _syncedUsername);
  }

  @override
  void didUpdateWidget(covariant AccountPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final s = widget.store.session;
    final nextFirst =
        s.selfFirstName.isNotEmpty ? s.selfFirstName : s.selfName;
    final nextLast = s.selfLastName;
    final nextBio = s.selfBio;
    final nextUser = s.selfUsername.replaceFirst(RegExp(r'^@+'), '');

    if (nextFirst != _syncedFirst && _firstNameCtrl.text == _syncedFirst) {
      _firstNameCtrl.text = nextFirst;
    }
    if (nextLast != _syncedLast && _lastNameCtrl.text == _syncedLast) {
      _lastNameCtrl.text = nextLast;
    }
    if (nextBio != _syncedBio && _bioCtrl.text == _syncedBio) {
      _bioCtrl.text = nextBio;
    }
    if (nextUser != _syncedUsername && _usernameCtrl.text == _syncedUsername) {
      _usernameCtrl.text = nextUser;
    }
    _syncedFirst = nextFirst;
    _syncedLast = nextLast;
    _syncedBio = nextBio;
    _syncedUsername = nextUser;
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _bioCtrl.dispose();
    _usernameCtrl.dispose();
    super.dispose();
  }

  static String _initials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return '?';
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first.characters.first.toUpperCase();
    }
    return '${parts.first.characters.first}${parts.last.characters.first}'
        .toUpperCase();
  }

  static String _formatPhone(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    return trimmed.startsWith('+') ? trimmed : '+$trimmed';
  }

  void _copyToClipboard(String value, String toast) {
    if (value.isEmpty) {
      return;
    }
    Clipboard.setData(ClipboardData(text: value));
    widget.store.showToast(toast);
  }

  void _saveProfile() {
    final first = _firstNameCtrl.text.trim();
    if (first.isEmpty) {
      widget.store.showToast('First name cannot be empty');
      return;
    }
    final last = _lastNameCtrl.text.trim();
    final bio = _bioCtrl.text.trim();
    final username =
        _usernameCtrl.text.trim().replaceFirst(RegExp(r'^@+'), '');
    widget.store.updateProfile(
      firstName: first,
      lastName: last,
      bio: bio,
      username: username,
    );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      title: 'Log Out',
      message:
          'Log out of this Telegram account on this device? You can sign back in at any time.',
      confirmLabel: 'Log Out',
      cancelLabel: 'Cancel',
      destructive: true,
      fontFamily: widget.fontFamily,
    );
    if (!mounted || !confirmed) {
      return;
    }
    widget.store.logout();
    widget.onLoggedOut();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final session = widget.store.session;
    final displayName =
        session.selfName.trim().isNotEmpty ? session.selfName.trim() : 'Account';
    final formattedPhone = _formatPhone(session.selfPhone);
    final bioRemaining = session.bioLimit - _bioCtrl.text.characters.length;
    final canSave = _firstNameCtrl.text.trim().isNotEmpty;

    final phoneHidden = cfg.hidePhoneNumber && !_revealPhone;
    final phoneTitle = formattedPhone.isEmpty
        ? 'Not set'
        : (phoneHidden ? '+••••••' : formattedPhone);
    final phoneSubtitle = formattedPhone.isEmpty
        ? 'Phone number'
        : (cfg.hidePhoneNumber
            ? (_revealPhone
                ? 'Tap to hide • Long press to copy'
                : 'Tap to reveal • Long press to copy')
            : 'Phone number • Tap to copy');

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 64, 0, 26),
      children: <Widget>[
        const SizedBox(height: 8),
        Center(
          child: PeerAvatar(
            size: 84,
            colorIndex: session.selfColorIndex,
            initials: _initials(displayName),
            store: widget.store,
            peerId: session.selfId,
            hasAvatar: session.selfId != 0,
            avatarCorners: 28.0,
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ValueListenableBuilder<int>(
            valueListenable: widget.store.avatarNotifier(session.selfId),
            builder: (context, _, __) {
              final hasPhoto = session.selfId != 0 &&
                  widget.store.avatarFor(session.selfId) != null;
              return Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Set New Photo',
                    icon: 'camera',
                    height: 36,
                    radius: 18,
                    expanded: false,
                    onTap: widget.onPickPhoto,
                  ),
                  if (hasPhoto)
                    ExteraDangerButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Remove Photo',
                      icon: 'delete',
                      height: 36,
                      radius: 18,
                      expanded: false,
                      onTap: widget.store.clearProfilePhoto,
                    ),
                ],
              );
            },
          ),
        ),
        ExteraSectionHeader(
          title: 'Your name',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: ExteraTextField(
                controller: _firstNameCtrl,
                palette: p,
                fontFamily: ff,
                borderless: true,
                labelText: 'First name',
                hintText: 'First name',
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _saveProfile(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: ExteraTextField(
                controller: _lastNameCtrl,
                palette: p,
                fontFamily: ff,
                borderless: true,
                labelText: 'Last name',
                hintText: 'Last name (optional)',
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _saveProfile(),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Bio',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          showDividers: false,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
              child: ExteraTextField(
                controller: _bioCtrl,
                palette: p,
                fontFamily: ff,
                borderless: true,
                hintText: 'Add a few words about yourself',
                maxLines: 3,
                onChanged: (_) => setState(() {}),
                trailing: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '$bioRemaining',
                    style: TextStyle(
                      color: bioRemaining < 0 ? p.danger : p.textMuted,
                      fontSize: 13.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        ExteraSectionCaption(
          text: 'Any details such as age, occupation or city.',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionHeader(
          title: 'Your Info',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              leading: ExteraIconBadge(
                icon: 'calls',
                color: const Color(0xFF34C759),
                palette: p,
                style: cfg.settingsIconStyle,
              ),
              title: phoneTitle,
              subtitle: phoneSubtitle,
              onTap: formattedPhone.isEmpty
                  ? null
                  : () {
                      if (cfg.hidePhoneNumber) {
                        setState(() => _revealPhone = !_revealPhone);
                      } else {
                        _copyToClipboard(
                          formattedPhone,
                          'Phone number copied',
                        );
                      }
                    },
              onLongPress: formattedPhone.isEmpty
                  ? null
                  : () => _copyToClipboard(
                        formattedPhone,
                        'Phone number copied',
                      ),
              trailing: formattedPhone.isEmpty
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (cfg.hidePhoneNumber)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: SolarIcon(
                              _revealPhone ? 'eye_off' : 'eye',
                              size: 17,
                              color: p.textSecondary,
                            ),
                          ),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _copyToClipboard(
                              formattedPhone,
                              'Phone number copied',
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: SolarIcon(
                                'copy',
                                size: 17,
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Row(
                children: <Widget>[
                  ExteraIconBadge(
                    icon: 'settings_account',
                    color: const Color(0xFFF5A623),
                    palette: p,
                    style: cfg.settingsIconStyle,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: ExteraTextField(
                      controller: _usernameCtrl,
                      palette: p,
                      fontFamily: ff,
                      borderless: true,
                      labelText: 'Username',
                      hintText: '@username',
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _saveProfile(),
                    ),
                  ),
                ],
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              leading: ExteraIconBadge(
                icon: 'info',
                color: const Color(0xFF2B95F6),
                palette: p,
                style: cfg.settingsIconStyle,
              ),
              title: session.selfId != 0 ? '${session.selfId}' : 'Unavailable',
              subtitle: 'Peer ID',
              trailing: session.selfId != 0
                  ? SolarIcon('copy', size: 17, color: p.textSecondary)
                  : null,
              onTap: session.selfId != 0
                  ? () => _copyToClipboard(
                        '${session.selfId}',
                        'Peer ID copied',
                      )
                  : null,
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: ExteraPrimaryButton(
            palette: p,
            fontFamily: ff,
            label: 'Save Changes',
            icon: 'check',
            onTap: canSave ? _saveProfile : null,
          ),
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          showDividers: false,
          children: <Widget>[
            ExteraDestructiveRow(
              palette: p,
              fontFamily: ff,
              icon: 'logout',
              title: 'Log Out',
              onTap: _confirmLogout,
            ),
          ],
        ),
      ],
    );
  }
}
