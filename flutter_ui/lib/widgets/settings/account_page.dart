import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../animated_custom_emoji.dart';
import '../extera_m3_controls.dart';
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

    widget.store.loadUsernames();
    widget.store.loadPeerColors();
    if (s.selfId != 0) {
      widget.store.loadProfileInfo(s.selfId);
    }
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

  Future<void> _openChangePhoneDialog() async {
    await showExteraDialog<void>(
      context: context,
      builder: (_) => _ChangePhoneDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        currentPhone: _formatPhone(widget.store.session.selfPhone),
      ),
    );
  }

  Future<void> _openPersonalChannelPicker() async {
    final currentId = widget.store.selfProfile?.personalChannelId ?? 0;
    await showExteraDialog<void>(
      context: context,
      builder: (_) => _PersonalChannelDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        currentChannelId: currentId,
      ),
    );
  }

  Future<void> _openBirthdayEditor() async {
    final prof = widget.store.selfProfile;
    await showExteraDialog<void>(
      context: context,
      builder: (_) => _BirthdayEditorDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        initialDay: prof?.birthdayDay ?? 0,
        initialMonth: prof?.birthdayMonth ?? 0,
        initialYear: prof?.birthdayYear ?? 0,
      ),
    );
  }

  Future<void> _openEmojiStatusPicker() async {
    final currentDocId = widget.store.selfProfile?.emojiStatusDocId ?? 0;
    await showExteraDialog<void>(
      context: context,
      builder: (_) => _EmojiStatusPickerDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        currentDocId: currentDocId,
      ),
    );
  }

  Future<void> _openPeerColorEditor() async {
    widget.store.loadPeerColors();
    await showExteraDialog<void>(
      context: context,
      builder: (_) => _PeerColorEditorDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
      ),
    );
  }

  String _formattedBirthday(PeerInfo? prof) {
    if (prof == null) {
      return 'Add Birthday';
    }
    if (prof.birthdayDay > 0 && prof.birthdayMonth > 0) {
      final d = prof.birthdayDay.toString().padLeft(2, '0');
      final m = prof.birthdayMonth.toString().padLeft(2, '0');
      if (prof.birthdayYear > 0) {
        return '$d/$m/${prof.birthdayYear}';
      }
      return '$d/$m';
    }
    if (prof.birthday.trim().isNotEmpty) {
      return prof.birthday.trim();
    }
    return 'Add Birthday';
  }

  void _moveUsername(List<UsernameItem> items, int index, int delta) {
    final nextIndex = index + delta;
    if (nextIndex < 0 || nextIndex >= items.length) {
      return;
    }
    final reordered = List<UsernameItem>.of(items);
    final moved = reordered.removeAt(index);
    reordered.insert(nextIndex, moved);
    widget.store.reorderUsernames(
      reordered.map((u) => u.username).toList(growable: false),
    );
  }

  Color _resolveSelfAccentColor(ExteraPalette p, PeerInfo? prof) {
    final pal = widget.store.peerColorsPalette;
    final idx = prof != null && prof.accentColorIndex >= 0
        ? prof.accentColorIndex
        : pal.selfAccentIndex;
    if (idx < 0) {
      return p.accent;
    }
    for (final entry in pal.colors) {
      if (entry.index == idx) {
        return _peerEntryPrimaryColor(entry, p);
      }
    }
    return ExteraTokens.peerColor(idx);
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
        ? 'Tap to set phone number'
        : (cfg.hidePhoneNumber
            ? (_revealPhone
                ? 'Tap to change • Long press to copy'
                : 'Phone hidden • Tap to change')
            : 'Phone number • Tap to change');
    final selfProfile = widget.store.selfProfile;
    final usernames = widget.store.usernamesFor(session.selfId);
    final channelTitle = selfProfile?.personalChannelTitle.trim() ?? '';
    final birthdayText = _formattedBirthday(selfProfile);
    final emojiStatusId = selfProfile?.emojiStatusDocId ?? 0;
    final selfAccentColor = _resolveSelfAccentColor(p, selfProfile);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 26),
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
              showChevron: true,
              onTap: _openChangePhoneDialog,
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
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () =>
                                  setState(() => _revealPhone = !_revealPhone),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: SolarIcon(
                                  _revealPhone ? 'eye_off' : 'eye',
                                  size: 17,
                                  color: p.textSecondary,
                                ),
                              ),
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
                icon: 'channel',
                color: const Color(0xFF2B95F6),
                palette: p,
                style: cfg.settingsIconStyle,
              ),
              title: 'Personal Channel',
              trailing: Flexible(
                child: Text(
                  channelTitle.isNotEmpty ? channelTitle : 'Not set',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              showChevron: true,
              onTap: _openPersonalChannelPicker,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              leading: ExteraIconBadge(
                icon: 'gift',
                color: const Color(0xFFFF6B81),
                palette: p,
                style: cfg.settingsIconStyle,
              ),
              title: 'Birthday',
              trailingText: birthdayText,
              showChevron: true,
              onTap: _openBirthdayEditor,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              leading: ExteraIconBadge(
                icon: 'star',
                color: const Color(0xFFAF52DE),
                palette: p,
                style: cfg.settingsIconStyle,
              ),
              title: 'Emoji Status',
              subtitle: emojiStatusId != 0
                  ? 'Custom status active'
                  : 'Set a custom emoji status',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (emojiStatusId != 0)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: AnimatedCustomEmoji(
                        store: widget.store,
                        docId: emojiStatusId,
                        size: 22,
                        animate: true,
                      ),
                    ),
                  SolarIcon('chevron_right', size: 17, color: p.iconSecondary),
                ],
              ),
              onTap: _openEmojiStatusPicker,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              leading: ExteraIconBadge(
                icon: 'palette',
                color: selfAccentColor,
                palette: p,
                style: cfg.settingsIconStyle,
              ),
              title: 'Your Color',
              subtitle: 'Name accent, profile header & background emoji',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: selfAccentColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SolarIcon('chevron_right', size: 17, color: p.iconSecondary),
                ],
              ),
              onTap: _openPeerColorEditor,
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
        ExteraSectionHeader(
          title: 'Collectible Usernames',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: usernames.isEmpty
              ? <Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: ff,
                    icon: 'settings_account',
                    title: 'No collectible usernames',
                    subtitle: 'Fragment usernames linked to this account appear here',
                  ),
                ]
              : <Widget>[
                  for (var i = 0; i < usernames.length; i++)
                    _CollectibleUsernameRow(
                      palette: p,
                      config: cfg,
                      fontFamily: ff,
                      item: usernames[i],
                      canMoveUp: i > 0,
                      canMoveDown: i < usernames.length - 1,
                      onMoveUp: () => _moveUsername(usernames, i, -1),
                      onMoveDown: () => _moveUsername(usernames, i, 1),
                      onToggle: (val) => widget.store.toggleUsername(
                        usernames[i].username,
                        val,
                      ),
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


Color _peerEntryPrimaryColor(PeerColorEntry entry, ExteraPalette p) {
  final list = p.isDark && entry.darkColors.isNotEmpty
      ? entry.darkColors
      : (entry.colors.isNotEmpty ? entry.colors : entry.palette);
  if (list.isNotEmpty) {
    final raw = list.first;
    return (raw & 0xFF000000) == 0 ? Color(0xFF000000 | raw) : Color(raw);
  }
  return ExteraTokens.peerColor(entry.index);
}

List<({int docId, String emoji, String packTitle})> _collectCustomEmojis(
  ChatStore store,
) {
  final seen = <int>{};
  final items = <({int docId, String emoji, String packTitle})>[];
  for (final set in store.customEmojiSets) {
    for (final entry in set.items) {
      if (entry.docId != 0 && seen.add(entry.docId)) {
        items.add((
          docId: entry.docId,
          emoji: entry.emoji,
          packTitle: set.title,
        ));
      }
    }
  }
  for (final set in store.stickerSets) {
    if (!set.isEmoji) {
      continue;
    }
    for (final entry in set.stickers) {
      if (entry.docId != 0 && seen.add(entry.docId)) {
        items.add((
          docId: entry.docId,
          emoji: entry.emoji,
          packTitle: set.title,
        ));
      }
    }
  }
  return items;
}

class _CollectibleUsernameRow extends StatefulWidget {
  const _CollectibleUsernameRow({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.item,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onToggle,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final UsernameItem item;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final ValueChanged<bool> onToggle;

  @override
  State<_CollectibleUsernameRow> createState() =>
      _CollectibleUsernameRowState();
}

class _CollectibleUsernameRowState extends State<_CollectibleUsernameRow> {
  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final u = widget.item;
    final statusLabel = u.editable
        ? (u.active ? 'Primary username • Active' : 'Primary username • Inactive')
        : (u.active ? 'Fragment collectible • Active' : 'Fragment collectible • Inactive');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: <Widget>[
          ExteraIconBadge(
            icon: u.editable ? 'settings_account' : 'star',
            color: u.active ? p.accent : p.textSecondary,
            palette: p,
            style: widget.config.settingsIconStyle,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  '@${u.username}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
          _UsernameOrderButton(
            palette: p,
            enabled: widget.canMoveUp,
            tooltip: 'Move up',
            onTap: widget.onMoveUp,
            child: RotatedBox(
              quarterTurns: 2,
              child: SolarIcon(
                'arrow_down',
                size: 16,
                color: widget.canMoveUp
                    ? p.textSecondary
                    : p.textMuted.withValues(alpha: 0.35),
              ),
            ),
          ),
          const SizedBox(width: 2),
          _UsernameOrderButton(
            palette: p,
            enabled: widget.canMoveDown,
            tooltip: 'Move down',
            onTap: widget.onMoveDown,
            child: SolarIcon(
              'arrow_down',
              size: 16,
              color: widget.canMoveDown
                  ? p.textSecondary
                  : p.textMuted.withValues(alpha: 0.35),
            ),
          ),
          const SizedBox(width: 8),
          ExteraM3Switch(
            palette: p,
            value: u.active,
            md3: widget.config.md3Controls,
            transitionMode: widget.config.transitionMode,
            onChanged: widget.onToggle,
          ),
        ],
      ),
    );
  }
}

class _UsernameOrderButton extends StatefulWidget {
  const _UsernameOrderButton({
    required this.palette,
    required this.enabled,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final ExteraPalette palette;
  final bool enabled;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_UsernameOrderButton> createState() => _UsernameOrderButtonState();
}

class _UsernameOrderButtonState extends State<_UsernameOrderButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onTap : null,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: (widget.enabled && _hovered)
                  ? widget.palette.hoverRow
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(child: widget.child),
          ),
        ),
      ),
    );
  }
}

class _ChangePhoneDialog extends StatefulWidget {
  const _ChangePhoneDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.currentPhone,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String currentPhone;

  @override
  State<_ChangePhoneDialog> createState() => _ChangePhoneDialogState();
}

class _ChangePhoneDialogState extends State<_ChangePhoneDialog> {
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _codeCtrl = TextEditingController();
  bool _codeRequested = false;
  bool _confirmSubmitted = false;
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
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) {
      return;
    }
    final state = widget.store.changePhoneState;
    if (_confirmSubmitted &&
        state.error.isEmpty &&
        (state.step == 'done' || state.step == 'idle')) {
      widget.store.showToast('Phone number updated');
      Navigator.of(context).pop();
      return;
    }
    if (state.error.isNotEmpty) {
      _confirmSubmitted = false;
    }
    setState(() {});
  }

  void _sendCode() {
    final phone = _phoneCtrl.text.trim();
    if (phone.isEmpty) {
      setState(() => _localError = 'Enter a valid phone number with country code.');
      return;
    }
    setState(() {
      _localError = null;
      _forceStep1 = false;
      _codeRequested = true;
    });
    widget.store.sendChangePhoneCode(phone);
  }

  void _confirmCode() {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      setState(() => _localError = 'Enter the verification code.');
      return;
    }
    final state = widget.store.changePhoneState;
    setState(() {
      _localError = null;
      _confirmSubmitted = true;
    });
    widget.store.confirmChangePhone(
      code,
      phoneCodeHash: state.phoneCodeHash,
      phone: state.phone.isNotEmpty ? state.phone : _phoneCtrl.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final state = widget.store.changePhoneState;
    final inCodeStep = !_forceStep1 &&
        (state.step == 'code_sent' ||
            state.step == 'code' ||
            (_codeRequested && state.phoneCodeHash.isNotEmpty));
    final loading = state.step == 'sending' || state.step == 'confirming';
    final errorText = _localError ?? (state.error.isNotEmpty ? state.error : null);

    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Change Phone Number',
      fontFamily: ff,
      width: 410,
      maxHeight: 460,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (widget.currentPhone.isNotEmpty && !inCodeStep) ...<Widget>[
              Text(
                'Current number: ${widget.currentPhone}',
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
                'Enter the new phone number in international format. A confirmation code will be sent via SMS or Telegram.',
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
                controller: _phoneCtrl,
                palette: p,
                fontFamily: ff,
                prefixIcon: 'calls',
                labelText: 'New Phone Number',
                hintText: '+1 555 010 9988',
                keyboardType: TextInputType.phone,
                autofocus: true,
                onSubmitted: (_) => _sendCode(),
              ),
            ] else ...<Widget>[
              Text(
                'Enter the code sent to ${state.phone.isNotEmpty ? state.phone : _phoneCtrl.text.trim()}.',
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
                labelText: 'Confirmation Code',
                hintText: '12345',
                keyboardType: TextInputType.number,
                autofocus: true,
                onSubmitted: (_) => _confirmCode(),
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
                if (inCodeStep)
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Back',
                      onTap: loading
                          ? null
                          : () => setState(() {
                                _codeRequested = false;
                                _confirmSubmitted = false;
                                _forceStep1 = true;
                                _localError = null;
                              }),
                    ),
                  )
                else
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Cancel',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    label: loading
                        ? 'Please wait...'
                        : (inCodeStep ? 'Confirm' : 'Send Code'),
                    onTap: loading
                        ? null
                        : (inCodeStep ? _confirmCode : _sendCode),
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

class _PersonalChannelDialog extends StatefulWidget {
  const _PersonalChannelDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.currentChannelId,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final int currentChannelId;

  @override
  State<_PersonalChannelDialog> createState() => _PersonalChannelDialogState();
}

class _PersonalChannelDialogState extends State<_PersonalChannelDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final q = _query.trim().toLowerCase();
    final channels = widget.store.dialogs.where((d) {
      if (d.peerKind != 'channel') {
        return false;
      }
      if (q.isEmpty) {
        return true;
      }
      return d.title.toLowerCase().contains(q);
    }).toList(growable: false);

    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Personal Channel',
      fontFamily: ff,
      width: 430,
      maxHeight: 540,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: ExteraSearchBar(
              controller: _searchCtrl,
              palette: p,
              fontFamily: ff,
              hintText: 'Search channels',
              onChanged: (v) => setState(() => _query = v),
              onClear: () {
                _searchCtrl.clear();
                setState(() => _query = '');
              },
            ),
          ),
          Flexible(
            child: channels.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No channels available in your chat list.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.5,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                    itemCount: channels.length,
                    itemBuilder: (ctx, i) {
                      final ch = channels[i];
                      final selected = ch.peerId == widget.currentChannelId;
                      return ExteraSettingsRow(
                        palette: p,
                        fontFamily: ff,
                        leading: PeerAvatar(
                          size: 38,
                          colorIndex: ch.colorIndex,
                          initials: ch.initials,
                          store: widget.store,
                          peerId: ch.peerId,
                          hasAvatar: ch.hasAvatar,
                          avatarCorners: widget.config.avatarCorners,
                        ),
                        title: ch.title,
                        subtitle: 'Channel',
                        trailing: selected
                            ? SolarIcon('check_circle', size: 20, color: p.accent)
                            : null,
                        onTap: () {
                          widget.store.updatePersonalChannel(ch.peerId);
                          Navigator.of(context).pop();
                        },
                      );
                    },
                  ),
          ),
          if (widget.currentChannelId != 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: ExteraDangerButton(
                palette: p,
                fontFamily: ff,
                icon: 'delete',
                label: 'Remove Personal Channel',
                onTap: () {
                  widget.store.updatePersonalChannel(0);
                  Navigator.of(context).pop();
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _BirthdayEditorDialog extends StatefulWidget {
  const _BirthdayEditorDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.initialDay,
    required this.initialMonth,
    required this.initialYear,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final int initialDay;
  final int initialMonth;
  final int initialYear;

  @override
  State<_BirthdayEditorDialog> createState() => _BirthdayEditorDialogState();
}

class _BirthdayEditorDialogState extends State<_BirthdayEditorDialog> {
  static const List<String> _months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  late int _day;
  late int _month;
  late bool _includeYear;
  late int _year;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _day = widget.initialDay > 0 ? widget.initialDay.clamp(1, 31) : 1;
    _month = widget.initialMonth > 0 ? widget.initialMonth.clamp(1, 12) : 1;
    _includeYear = widget.initialYear > 0;
    _year = widget.initialYear > 0
        ? widget.initialYear.clamp(1900, now.year)
        : (now.year - 22);
  }

  int _daysInMonth(int month, int year) {
    const base = <int>[31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    if (month == 2 && _includeYear) {
      final isLeap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);
      return isLeap ? 29 : 28;
    }
    return base[month - 1];
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final hasExisting = widget.initialDay > 0 && widget.initialMonth > 0;
    final maxDay = _daysInMonth(_month, _year);
    if (_day > maxDay) {
      _day = maxDay;
    }
    final maxYear = DateTime.now().year;

    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Birthday',
      fontFamily: ff,
      width: 400,
      maxHeight: 500,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: widget.config.sectionRadius,
              dividerIndent: 16,
              children: <Widget>[
                _BirthdayStepperRow(
                  palette: p,
                  fontFamily: ff,
                  label: 'Day',
                  valueText: _day.toString().padLeft(2, '0'),
                  onDecrement: () => setState(() {
                    _day = _day > 1 ? _day - 1 : maxDay;
                  }),
                  onIncrement: () => setState(() {
                    _day = _day < maxDay ? _day + 1 : 1;
                  }),
                ),
                _BirthdayStepperRow(
                  palette: p,
                  fontFamily: ff,
                  label: 'Month',
                  valueText: _months[_month - 1],
                  onDecrement: () => setState(() {
                    _month = _month > 1 ? _month - 1 : 12;
                  }),
                  onIncrement: () => setState(() {
                    _month = _month < 12 ? _month + 1 : 1;
                  }),
                ),
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  title: 'Include Year',
                  switchValue: _includeYear,
                  md3Controls: widget.config.md3Controls,
                  transitionMode: widget.config.transitionMode,
                  onSwitchChanged: (v) => setState(() => _includeYear = v),
                ),
                if (_includeYear)
                  _BirthdayStepperRow(
                    palette: p,
                    fontFamily: ff,
                    label: 'Year',
                    valueText: '$_year',
                    onDecrement: () => setState(() {
                      if (_year > 1900) _year--;
                    }),
                    onIncrement: () => setState(() {
                      if (_year < maxYear) _year++;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                if (hasExisting) ...<Widget>[
                  Expanded(
                    child: ExteraDangerButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Remove',
                      onTap: () {
                        widget.store.updateBirthday(
                          day: 0,
                          month: 0,
                          year: 0,
                          clear: true,
                        );
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                ] else ...<Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Cancel',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Save',
                    icon: 'check',
                    onTap: () {
                      widget.store.updateBirthday(
                        day: _day,
                        month: _month,
                        year: _includeYear ? _year : 0,
                      );
                      Navigator.of(context).pop();
                    },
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

class _BirthdayStepperRow extends StatelessWidget {
  const _BirthdayStepperRow({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.valueText,
    required this.onDecrement,
    required this.onIncrement,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String label;
  final String valueText;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 14.5,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          ExteraSpringTap(
            onTap: onDecrement,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: p.accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: RotatedBox(
                  quarterTurns: 2,
                  child: SolarIcon('chevron_right', size: 15, color: p.accent),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 112,
            child: Text(
              valueText,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.accent,
                fontSize: 14.0,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          ExteraSpringTap(
            onTap: onIncrement,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: p.accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: SolarIcon('add', size: 15, color: p.accent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmojiStatusPickerDialog extends StatefulWidget {
  const _EmojiStatusPickerDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.currentDocId,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final int currentDocId;

  @override
  State<_EmojiStatusPickerDialog> createState() =>
      _EmojiStatusPickerDialogState();
}

class _EmojiStatusPickerDialogState extends State<_EmojiStatusPickerDialog> {
  static const List<({int seconds, String label})> _ttlPresets =
      <({int seconds, String label})>[
    (seconds: 0, label: 'Forever'),
    (seconds: 3600, label: '1h'),
    (seconds: 7200, label: '2h'),
    (seconds: 28800, label: '8h'),
    (seconds: 86400, label: '1d'),
    (seconds: 172800, label: '2d'),
  ];

  final TextEditingController _searchCtrl = TextEditingController();
  int _ttlSeconds = 0;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  int _resolveUntil() {
    if (_ttlSeconds <= 0) {
      return 0;
    }
    return (DateTime.now().millisecondsSinceEpoch ~/ 1000) + _ttlSeconds;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final q = _query.trim().toLowerCase();
    final all = _collectCustomEmojis(widget.store).where((item) {
      if (q.isEmpty) {
        return true;
      }
      return item.emoji.contains(q) ||
          item.packTitle.toLowerCase().contains(q);
    }).toList(growable: false);

    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Emoji Status',
      fontFamily: ff,
      width: 450,
      maxHeight: 580,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: ExteraSearchBar(
              controller: _searchCtrl,
              palette: p,
              fontFamily: ff,
              hintText: 'Filter custom emoji packs',
              onChanged: (v) => setState(() => _query = v),
              onClear: () {
                _searchCtrl.clear();
                setState(() => _query = '');
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final preset in _ttlPresets)
                  ExteraSpringTap(
                    onTap: () => setState(() => _ttlSeconds = preset.seconds),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _ttlSeconds == preset.seconds
                            ? p.accent
                            : p.accentSoft.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        preset.label,
                        style: TextStyle(
                          color: _ttlSeconds == preset.seconds
                              ? p.onAccent
                              : p.textPrimary,
                          fontSize: 12.2,
                          fontWeight: FontWeight.w500,
                          fontFamily: ff,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Flexible(
            child: all.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No custom emoji packs loaded yet. Open the emoji picker once or install a custom emoji pack.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.0,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 46,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                    ),
                    itemCount: all.length,
                    itemBuilder: (ctx, i) {
                      final entry = all[i];
                      final selected = entry.docId == widget.currentDocId;
                      return Tooltip(
                        message: entry.packTitle,
                        child: ExteraSpringTap(
                          onTap: () {
                            widget.store.setEmojiStatus(
                              entry.docId,
                              until: _resolveUntil(),
                            );
                            Navigator.of(context).pop();
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: selected
                                  ? p.accentSoft
                                  : (p.isDark
                                      ? Colors.white.withValues(alpha: 0.04)
                                      : Colors.black.withValues(alpha: 0.035)),
                              borderRadius: BorderRadius.circular(12),
                              border: selected
                                  ? Border.all(color: p.accent, width: 1.5)
                                  : null,
                            ),
                            child: Center(
                              child: AnimatedCustomEmoji(
                                store: widget.store,
                                docId: entry.docId,
                                fallbackEmoji: entry.emoji,
                                size: 28,
                                animate: true,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            child: ExteraDangerButton(
              palette: p,
              fontFamily: ff,
              icon: 'close',
              label: 'Clear Status',
              onTap: () {
                widget.store.setEmojiStatus(0, until: 0);
                Navigator.of(context).pop();
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PeerColorEditorDialog extends StatefulWidget {
  const _PeerColorEditorDialog({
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
  State<_PeerColorEditorDialog> createState() => _PeerColorEditorDialogState();
}

class _PeerColorEditorDialogState extends State<_PeerColorEditorDialog> {
  bool _isProfile = false;
  late int _nameColorIndex;
  late int _profileColorIndex;
  late int _nameBgEmojiId;
  late int _profileBgEmojiId;

  @override
  void initState() {
    super.initState();
    final prof = widget.store.selfProfile;
    final pal = widget.store.peerColorsPalette;
    _nameColorIndex = prof != null && prof.accentColorIndex >= 0
        ? prof.accentColorIndex
        : (pal.selfAccentIndex >= 0 ? pal.selfAccentIndex : 0);
    _profileColorIndex = prof != null && prof.profileColorIndex >= 0
        ? prof.profileColorIndex
        : pal.selfProfileColorIndex;
    _nameBgEmojiId = prof != null && prof.backgroundEmojiId != 0
        ? prof.backgroundEmojiId
        : pal.selfBackgroundEmojiId;
    _profileBgEmojiId = prof != null && prof.profileBackgroundEmojiId != 0
        ? prof.profileBackgroundEmojiId
        : pal.selfProfileBackgroundEmojiId;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final pal = widget.store.peerColorsPalette;
        final entries = _isProfile ? pal.profileColors : pal.colors;
        final activeIndex =
            _isProfile ? _profileColorIndex : _nameColorIndex;
        final activeBgEmoji =
            _isProfile ? _profileBgEmojiId : _nameBgEmojiId;

        Color resolvedColor = p.accent;
        if (activeIndex >= 0) {
          final match = entries.where((e) => e.index == activeIndex).toList();
          if (match.isNotEmpty) {
            resolvedColor = _peerEntryPrimaryColor(match.first, p);
          } else {
            resolvedColor = ExteraTokens.peerColor(activeIndex);
          }
        }

        final swatches = entries.isNotEmpty
            ? entries
                .map((e) => (
                      index: e.index,
                      color: _peerEntryPrimaryColor(e, p),
                    ))
                .toList(growable: false)
            : List<({int index, Color color})>.generate(
                ExteraTokens.peerColors.length,
                (i) => (index: i, color: ExteraTokens.peerColor(i)),
              );

        final customEmojis = _collectCustomEmojis(widget.store);
        final session = widget.store.session;
        final displayName = session.selfName.trim().isNotEmpty
            ? session.selfName.trim()
            : 'Account';

        return ExteraDialogShell(
          palette: p,
          config: widget.config,
          title: 'Your Color',
          fontFamily: ff,
          width: 460,
          maxHeight: 620,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraPillSelector<bool>(
                  palette: p,
                  fontFamily: ff,
                  value: _isProfile,
                  options: const <({bool value, String label})>[
                    (value: false, label: 'Name Color'),
                    (value: true, label: 'Profile Color'),
                  ],
                  onChanged: (v) => setState(() => _isProfile = v),
                ),
                const SizedBox(height: 12),
                Container(
                  height: 108,
                  decoration: BoxDecoration(
                    gradient: _isProfile
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              resolvedColor.withValues(alpha: 0.85),
                              resolvedColor.withValues(alpha: 0.55),
                            ],
                          )
                        : null,
                    color: _isProfile
                        ? null
                        : (p.isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : Colors.black.withValues(alpha: 0.035)),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: <Widget>[
                      if (activeBgEmoji != 0)
                        Positioned(
                          right: 14,
                          top: 10,
                          child: Opacity(
                            opacity: 0.35,
                            child: AnimatedCustomEmoji(
                              store: widget.store,
                              docId: activeBgEmoji,
                              size: 46,
                              animate: true,
                            ),
                          ),
                        ),
                      if (_isProfile)
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              PeerAvatar(
                                size: 46,
                                colorIndex: session.selfColorIndex,
                                initials: _AccountPageState._initials(displayName),
                                store: widget.store,
                                peerId: session.selfId,
                                hasAvatar: session.selfId != 0,
                                avatarCorners: widget.config.avatarCorners,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                displayName,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Center(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 18),
                            padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
                            decoration: BoxDecoration(
                              color: resolvedColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                              border: Border(
                                left: BorderSide(color: resolvedColor, width: 3.5),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  displayName,
                                  style: TextStyle(
                                    color: resolvedColor,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: ff,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Reply preview with your accent color',
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 13.0,
                                    fontFamily: ff,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Color Swatch',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: <Widget>[
                    if (_isProfile)
                      ExteraSpringTap(
                        onTap: () => setState(() => _profileColorIndex = -1),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: p.hoverRow,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: activeIndex == -1
                                  ? p.accent
                                  : p.divider,
                              width: activeIndex == -1 ? 2.2 : 1.0,
                            ),
                          ),
                          child: Center(
                            child: SolarIcon(
                              'close',
                              size: 14,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    for (final swatch in swatches)
                      ExteraSpringTap(
                        onTap: () {
                          setState(() {
                            if (_isProfile) {
                              _profileColorIndex = swatch.index;
                            } else {
                              _nameColorIndex = swatch.index;
                            }
                          });
                        },
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: swatch.color,
                            shape: BoxShape.circle,
                            border: swatch.index == activeIndex
                                ? Border.all(color: Colors.white, width: 2.5)
                                : null,
                            boxShadow: swatch.index == activeIndex
                                ? <BoxShadow>[
                                    BoxShadow(
                                      color: swatch.color.withValues(alpha: 0.45),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                          child: swatch.index == activeIndex
                              ? const Center(
                                  child: SolarIcon(
                                    'check',
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                )
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Background Emoji (Optional)',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: ff,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    if (activeBgEmoji != 0)
                      ExteraSpringTap(
                        onTap: () {
                          setState(() {
                            if (_isProfile) {
                              _profileBgEmojiId = 0;
                            } else {
                              _nameBgEmojiId = 0;
                            }
                          });
                        },
                        child: Text(
                          'Clear',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: ff,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (customEmojis.isEmpty)
                  Text(
                    'No custom emojis loaded for background icon.',
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 12.5,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  )
                else
                  SizedBox(
                    height: 44,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: customEmojis.length.clamp(0, 60),
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (ctx, i) {
                        final item = customEmojis[i];
                        final selected = item.docId == activeBgEmoji;
                        return ExteraSpringTap(
                          onTap: () {
                            setState(() {
                              if (_isProfile) {
                                _profileBgEmojiId = item.docId;
                              } else {
                                _nameBgEmojiId = item.docId;
                              }
                            });
                          },
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: selected
                                  ? p.accentSoft
                                  : (p.isDark
                                      ? Colors.white.withValues(alpha: 0.04)
                                      : Colors.black.withValues(alpha: 0.035)),
                              borderRadius: BorderRadius.circular(12),
                              border: selected
                                  ? Border.all(color: p.accent, width: 1.5)
                                  : null,
                            ),
                            child: Center(
                              child: AnimatedCustomEmoji(
                                store: widget.store,
                                docId: item.docId,
                                fallbackEmoji: item.emoji,
                                size: 24,
                                animate: true,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 16),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: ff,
                  label: 'Apply Color',
                  icon: 'check',
                  onTap: () {
                    widget.store.updatePeerColor(
                      activeIndex,
                      backgroundEmojiId: activeBgEmoji,
                      isProfile: _isProfile,
                    );
                    Navigator.of(context).pop();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
