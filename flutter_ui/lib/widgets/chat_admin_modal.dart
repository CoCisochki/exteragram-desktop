import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
import 'peer_avatar.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';

/// Opens the native glass group/channel administration modal for [peerId].
Future<void> showChatAdminModal(
  BuildContext context,
  ChatStore store,
  int peerId,
) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ChatAdminDialog(store: store, peerId: peerId),
  );
}

class _PermissionBitDef {
  const _PermissionBitDef(this.bit, this.label);

  final int bit;
  final String label;
}

const List<_PermissionBitDef> _kDefaultRightDefs = <_PermissionBitDef>[
  _PermissionBitDef(0, 'Send Messages'),
  _PermissionBitDef(1, 'Send Photos'),
  _PermissionBitDef(2, 'Send Videos'),
  _PermissionBitDef(3, 'Send Stickers'),
  _PermissionBitDef(4, 'Send GIFs'),
  _PermissionBitDef(5, 'Send Voice'),
  _PermissionBitDef(6, 'Send Video Notes'),
  _PermissionBitDef(7, 'Send Files'),
  _PermissionBitDef(8, 'Send Music'),
  _PermissionBitDef(9, 'Send Polls'),
  _PermissionBitDef(10, 'Embed Links'),
  _PermissionBitDef(11, 'Add Users'),
  _PermissionBitDef(12, 'Pin Messages'),
  _PermissionBitDef(13, 'Change Info'),
  _PermissionBitDef(14, 'Create Topics'),
];

const List<({int value, String label})> _kSlowModeOptions =
    <({int value, String label})>[
  (value: 0, label: 'Off'),
  (value: 10, label: '10s'),
  (value: 30, label: '30s'),
  (value: 60, label: '1m'),
  (value: 300, label: '5m'),
  (value: 900, label: '15m'),
  (value: 3600, label: '1h'),
];

const List<({int value, String label})> _kAdminTabs =
    <({int value, String label})>[
  (value: 0, label: 'Info'),
  (value: 1, label: 'Permissions'),
  (value: 2, label: 'Members'),
  (value: 3, label: 'Admins'),
  (value: 4, label: 'Banned'),
  (value: 5, label: 'Invites'),
];

class _ChatAdminDialog extends StatefulWidget {
  const _ChatAdminDialog({
    required this.store,
    required this.peerId,
  });

  final ChatStore store;
  final int peerId;

  @override
  State<_ChatAdminDialog> createState() => _ChatAdminDialogState();
}

class _ChatAdminDialogState extends State<_ChatAdminDialog> {
  int _tab = 0;

  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _aboutCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();

  bool _initializedFromAdmin = false;
  String _lastServerTitle = '';
  String _lastServerAbout = '';
  int _lastServerMask = 0;
  int _lastServerSlowMode = 0;

  int _rightsMask = 0;
  int _slowMode = 0;

  Timer? _searchDebounce;
  Timer? _reloadTimer;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
    widget.store.loadChatAdmin(widget.peerId);
    final current = widget.store.chatAdmin;
    if (current != null && current.peerId == widget.peerId) {
      _syncFromAdmin(current, force: true);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _searchDebounce?.cancel();
    _reloadTimer?.cancel();
    _titleCtrl.dispose();
    _aboutCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    final current = widget.store.chatAdmin;
    if (current != null && current.peerId == widget.peerId) {
      _syncFromAdmin(current);
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _syncFromAdmin(ChatAdminState admin, {bool force = false}) {
    if (force || !_initializedFromAdmin) {
      _initializedFromAdmin = true;
      _titleCtrl.text = admin.title;
      _aboutCtrl.text = admin.about;
      _rightsMask = admin.defaultRightsMask;
      _slowMode = admin.slowMode;
      _lastServerTitle = admin.title;
      _lastServerAbout = admin.about;
      _lastServerMask = admin.defaultRightsMask;
      _lastServerSlowMode = admin.slowMode;
      return;
    }

    if (admin.title != _lastServerTitle) {
      if (_titleCtrl.text == _lastServerTitle) {
        _titleCtrl.text = admin.title;
      }
      _lastServerTitle = admin.title;
    }
    if (admin.about != _lastServerAbout) {
      if (_aboutCtrl.text == _lastServerAbout) {
        _aboutCtrl.text = admin.about;
      }
      _lastServerAbout = admin.about;
    }
    if (admin.defaultRightsMask != _lastServerMask) {
      if (_rightsMask == _lastServerMask) {
        _rightsMask = admin.defaultRightsMask;
      }
      _lastServerMask = admin.defaultRightsMask;
    }
    if (admin.slowMode != _lastServerSlowMode) {
      _slowMode = admin.slowMode;
      _lastServerSlowMode = admin.slowMode;
    }
  }

  String? _filterForTab(int tab) {
    switch (tab) {
      case 2:
        return 'recent';
      case 3:
        return 'admins';
      case 4:
        return 'banned';
      default:
        return null;
    }
  }

  void _selectTab(int nextTab) {
    if (_tab == nextTab) {
      return;
    }
    _searchDebounce?.cancel();
    setState(() {
      _tab = nextTab;
      _searchCtrl.clear();
    });
    final filter = _filterForTab(nextTab);
    if (filter != null) {
      widget.store.loadChatParticipants(widget.peerId, filter, query: '');
    } else if (nextTab == 5) {
      widget.store.loadChatAdmin(widget.peerId);
    }
  }

  void _onSearchChanged(String query) {
    setState(() {});
    _searchDebounce?.cancel();
    final filter = _filterForTab(_tab);
    if (filter == null) {
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 260), () {
      if (!mounted) {
        return;
      }
      widget.store.loadChatParticipants(
        widget.peerId,
        filter,
        query: query.trim(),
      );
    });
  }

  void _scheduleParticipantsReload() {
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 420), () {
      if (!mounted) {
        return;
      }
      final filter = _filterForTab(_tab);
      if (filter != null) {
        widget.store.loadChatParticipants(
          widget.peerId,
          filter,
          query: _searchCtrl.text.trim(),
        );
      }
    });
  }

  void _saveInfo(ChatAdminState admin) {
    if (!admin.canEditInfo) {
      return;
    }
    final nextTitle = _titleCtrl.text.trim();
    final nextAbout = _aboutCtrl.text;
    if (nextTitle.isEmpty) {
      widget.store.showToast('Title cannot be empty');
      return;
    }
    var changed = false;
    if (nextTitle != admin.title) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'edit_title',
        extra: <String, dynamic>{'title': nextTitle},
      );
      changed = true;
    }
    if (nextAbout != admin.about) {
      widget.store.updateChatAdmin(
        widget.peerId,
        'edit_about',
        extra: <String, dynamic>{'about': nextAbout},
      );
      changed = true;
    }
    if (changed) {
      widget.store.showToast('Changes saved');
    }
  }

  void _setSlowMode(int seconds) {
    if (_slowMode == seconds) {
      return;
    }
    setState(() => _slowMode = seconds);
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_slow_mode',
      extra: <String, dynamic>{'seconds': seconds},
    );
  }

  void _toggleRightBit(int bit, bool allowed) {
    setState(() {
      // Bit set in C++ mask means restricted; switch ON means allowed (bit 0).
      if (allowed) {
        _rightsMask &= ~(1 << bit);
      } else {
        _rightsMask |= (1 << bit);
      }
    });
  }

  void _saveDefaultRights() {
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_default_rights',
      extra: <String, dynamic>{'defaultRightsMask': _rightsMask},
    );
    widget.store.showToast('Permissions updated');
  }

  Future<void> _promoteOrEditAdmin(
    ChatParticipantItem item, {
    required bool isAlreadyAdmin,
  }) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final rank = await showExteraTextInputDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: isAlreadyAdmin ? 'Edit Admin Title' : 'Promote to Admin',
      message: isAlreadyAdmin
          ? 'Set a custom title for ${item.name} (leave empty for default).'
          : 'Promote ${item.name} to administrator with an optional custom title.',
      initialValue: item.rank,
      hintText: 'Custom title (optional)',
      confirmLabel: isAlreadyAdmin ? 'Save' : 'Promote',
    );
    if (rank == null || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_admin',
      extra: <String, dynamic>{
        'userPeerId': '${item.peerId}',
        'isAdmin': true,
        'rank': rank.trim(),
      },
    );
    _scheduleParticipantsReload();
  }

  Future<void> _demoteAdmin(ChatParticipantItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Dismiss Admin',
      message: 'Remove administrator rights from ${item.name}?',
      confirmLabel: 'Demote',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'set_admin',
      extra: <String, dynamic>{
        'userPeerId': '${item.peerId}',
        'isAdmin': false,
      },
    );
    _scheduleParticipantsReload();
  }

  Future<void> _kickMember(ChatParticipantItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Remove Member',
      message: 'Remove ${item.name} from this chat?',
      confirmLabel: 'Kick',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'kick_member',
      extra: <String, dynamic>{'userPeerId': '${item.peerId}'},
    );
    _scheduleParticipantsReload();
  }

  Future<void> _banMember(ChatParticipantItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Ban Member',
      message: 'Ban ${item.name} from this chat?',
      confirmLabel: 'Ban',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'ban_member',
      extra: <String, dynamic>{'userPeerId': '${item.peerId}'},
    );
    _scheduleParticipantsReload();
  }

  Future<void> _unbanMember(ChatParticipantItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Unban Member',
      message: 'Remove ${item.name} from the banned list?',
      confirmLabel: 'Unban',
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'unban_member',
      extra: <String, dynamic>{'userPeerId': '${item.peerId}'},
    );
    _scheduleParticipantsReload();
  }

  Future<void> _createInviteLink() async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final label = await showExteraTextInputDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Create Invite Link',
      message: 'Optionally give this invite link a label to identify it later.',
      hintText: 'Label (optional)',
      confirmLabel: 'Create',
    );
    if (label == null || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'create_invite',
      extra: <String, dynamic>{'label': label.trim()},
    );
  }

  Future<void> _revokeInviteLink(InviteLinkItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Revoke Invite Link',
      message:
          'Revoke "${item.label.isNotEmpty ? item.label : item.link}"? Nobody will be able to join using it.',
      confirmLabel: 'Revoke',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'revoke_invite',
      extra: <String, dynamic>{'link': item.link},
    );
  }

  Future<void> _deleteInviteLink(InviteLinkItem item) async {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ok = await showExteraConfirmDialog(
      context,
      palette: p,
      config: config,
      fontFamily: fontFamily,
      title: 'Delete Invite Link',
      message:
          'Permanently delete "${item.label.isNotEmpty ? item.label : item.link}"?',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) {
      return;
    }
    widget.store.updateChatAdmin(
      widget.peerId,
      'delete_invite',
      extra: <String, dynamic>{'link': item.link},
    );
  }

  void _copyInviteLink(String link) {
    Clipboard.setData(ClipboardData(text: link));
    widget.store.showToast('Invite link copied');
  }

  String _chatTypeLabel(ChatAdminState admin) {
    if (admin.isChannel) {
      return 'Channel';
    }
    if (admin.isMegagroup) {
      return 'Supergroup';
    }
    if (admin.isBasicGroup) {
      return 'Basic Group';
    }
    return 'Group';
  }

  Widget _buildInfoTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    final canEdit = admin.canEditInfo;
    final hasDirty = _titleCtrl.text.trim() != admin.title ||
        _aboutCtrl.text != admin.about;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSectionHeader(
            title: 'Details',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
          ),
          ExteraSectionCard(
            palette: p,
            padding: const EdgeInsets.all(14),
            showDividers: false,
            children: <Widget>[
              Opacity(
                opacity: canEdit ? 1.0 : 0.65,
                child: ExteraTextField(
                  controller: _titleCtrl,
                  palette: p,
                  fontFamily: fontFamily,
                  labelText: 'Title',
                  hintText: 'Chat title',
                  readOnly: !canEdit,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 10),
              Opacity(
                opacity: canEdit ? 1.0 : 0.65,
                child: ExteraTextField(
                  controller: _aboutCtrl,
                  palette: p,
                  fontFamily: fontFamily,
                  labelText: 'About / Description',
                  hintText: 'Description',
                  maxLines: 3,
                  readOnly: !canEdit,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 12),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: fontFamily,
                label: 'Save',
                icon: 'check',
                onTap: canEdit && hasDirty && _titleCtrl.text.trim().isNotEmpty
                    ? () => _saveInfo(admin)
                    : null,
              ),
            ],
          ),
          if (!canEdit)
            ExteraSectionCaption(
              text: 'You do not have permission to edit chat info.',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
            ),
          ExteraSectionHeader(
            title: 'Overview',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
          ),
          ExteraSectionCard(
            palette: p,
            children: <Widget>[
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: admin.isChannel ? 'channel' : 'group',
                title: 'Chat Type',
                trailingText: _chatTypeLabel(admin),
              ),
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'info',
                title: admin.isChannel ? 'Subscribers' : 'Members',
                trailingText: '${admin.membersCount}',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionsTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    if (admin.isChannel) {
      return _AdminEmptyState(
        palette: p,
        icon: 'channel',
        message: 'Broadcast channels do not use default member permissions.',
        fontFamily: fontFamily,
      );
    }

    final config = widget.store.config;
    final canEditPerms = admin.canBanUsers || admin.canEditInfo;
    final rightsChanged = _rightsMask != admin.defaultRightsMask;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (admin.isMegagroup) ...<Widget>[
            ExteraSectionHeader(
              title: 'Slow Mode',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: IgnorePointer(
                ignoring: !canEditPerms,
                child: Opacity(
                  opacity: canEditPerms ? 1.0 : 0.55,
                  child: ExteraPillSelector<int>(
                    palette: p,
                    fontFamily: fontFamily,
                    options: _kSlowModeOptions,
                    value: _kSlowModeOptions.any((o) => o.value == _slowMode)
                        ? _slowMode
                        : 0,
                    onChanged: _setSlowMode,
                  ),
                ),
              ),
            ),
            ExteraSectionCaption(
              text:
                  'Members will only be able to send one message per selected interval.',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
            ),
          ],
          ExteraSectionHeader(
            title: 'What members of this group can do',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
          ),
          ExteraSectionCard(
            palette: p,
            dividerIndent: 16,
            children: _kDefaultRightDefs.map((def) {
              final allowed = (_rightsMask & (1 << def.bit)) == 0;
              return ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: def.label,
                switchValue: allowed,
                md3Controls: config.md3Controls,
                transitionMode: config.transitionMode,
                minHeight: 44,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                onSwitchChanged: canEditPerms
                    ? (v) => _toggleRightBit(def.bit, v)
                    : null,
              );
            }).toList(growable: false),
          ),
          if (!canEditPerms)
            ExteraSectionCaption(
              text: 'You do not have permission to change default rights.',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: ExteraPrimaryButton(
              palette: p,
              fontFamily: fontFamily,
              label: 'Save Permissions',
              icon: 'check',
              onTap: canEditPerms && rightsChanged ? _saveDefaultRights : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParticipantsTab(
    ChatAdminState admin,
    String filter,
    ExteraPalette p,
    String? fontFamily,
  ) {
    if (filter == 'banned' && admin.isBasicGroup) {
      return _AdminEmptyState(
        palette: p,
        icon: 'settings_privacy',
        message: 'Banned users list is available for supergroups and channels.',
        fontFamily: fontFamily,
      );
    }

    final rawList = widget.store.chatParticipantsFor(widget.peerId, filter);
    final q = _searchCtrl.text.trim().toLowerCase();
    final items = q.isEmpty
        ? rawList
        : rawList.where((m) {
            return m.name.toLowerCase().contains(q) ||
                m.username.toLowerCase().contains(q) ||
                m.rank.toLowerCase().contains(q);
          }).toList(growable: false);

    final emptyLabel = switch (filter) {
      'admins' => 'No administrators found.',
      'banned' => 'No banned users.',
      _ => 'No members found.',
    };

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          child: ExteraSearchBar(
            controller: _searchCtrl,
            palette: p,
            fontFamily: fontFamily,
            hintText: switch (filter) {
              'admins' => 'Search admins',
              'banned' => 'Search banned users',
              _ => 'Search members',
            },
            onChanged: _onSearchChanged,
            onClear: () => _onSearchChanged(''),
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? _AdminEmptyState(
                  palette: p,
                  icon: filter == 'banned' ? 'privacy' : 'group',
                  message: emptyLabel,
                  fontFamily: fontFamily,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _ParticipantRow(
                      item: item,
                      admin: admin,
                      filter: filter,
                      store: widget.store,
                      palette: p,
                      fontFamily: fontFamily,
                      onPromote: () =>
                          _promoteOrEditAdmin(item, isAlreadyAdmin: false),
                      onEditAdmin: () =>
                          _promoteOrEditAdmin(item, isAlreadyAdmin: true),
                      onDemote: () => _demoteAdmin(item),
                      onKick: () => _kickMember(item),
                      onBan: () => _banMember(item),
                      onUnban: () => _unbanMember(item),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildInvitesTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    if (!admin.canInvite) {
      return _AdminEmptyState(
        palette: p,
        icon: 'link',
        message: 'You do not have permission to manage invite links.',
        fontFamily: fontFamily,
      );
    }

    final links = admin.inviteLinks;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: ExteraPrimaryButton(
            palette: p,
            fontFamily: fontFamily,
            label: 'Create Invite Link',
            icon: 'add',
            onTap: _createInviteLink,
          ),
        ),
        Expanded(
          child: links.isEmpty
              ? _AdminEmptyState(
                  palette: p,
                  icon: 'link',
                  message: 'No invite links yet.',
                  fontFamily: fontFamily,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  itemCount: links.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final link = links[index];
                    return _InviteLinkCard(
                      item: link,
                      palette: p,
                      fontFamily: fontFamily,
                      onCopy: () => _copyInviteLink(link.link),
                      onRevoke: !link.revoked
                          ? () => _revokeInviteLink(link)
                          : null,
                      onDelete: (!link.permanent || link.revoked)
                          ? () => _deleteInviteLink(link)
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final config = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final rawAdmin = widget.store.chatAdmin;
    final admin = (rawAdmin != null && rawAdmin.peerId == widget.peerId)
        ? rawAdmin
        : null;

    final headerTitle = admin != null && admin.title.isNotEmpty
        ? 'Manage ${admin.title}'
        : 'Manage Chat';

    return ExteraDialogShell(
      palette: p,
      config: config,
      title: headerTitle,
      fontFamily: fontFamily,
      width: 520,
      maxHeight: 660,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
            child: ExteraPillSelector<int>(
              palette: p,
              fontFamily: fontFamily,
              options: _kAdminTabs,
              value: _tab,
              onChanged: _selectTab,
            ),
          ),
          Expanded(
            child: admin == null
                ? _AdminEmptyState(
                    palette: p,
                    icon: 'info',
                    message: 'Loading chat management…',
                    fontFamily: fontFamily,
                  )
                : switch (_tab) {
                    0 => _buildInfoTab(admin, p, fontFamily),
                    1 => _buildPermissionsTab(admin, p, fontFamily),
                    2 => _buildParticipantsTab(admin, 'recent', p, fontFamily),
                    3 => _buildParticipantsTab(admin, 'admins', p, fontFamily),
                    4 => _buildParticipantsTab(admin, 'banned', p, fontFamily),
                    5 => _buildInvitesTab(admin, p, fontFamily),
                    _ => const SizedBox.shrink(),
                  },
          ),
        ],
      ),
    );
  }
}

class _ParticipantRow extends StatelessWidget {
  const _ParticipantRow({
    required this.item,
    required this.admin,
    required this.filter,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.onPromote,
    required this.onEditAdmin,
    required this.onDemote,
    required this.onKick,
    required this.onBan,
    required this.onUnban,
  });

  final ChatParticipantItem item;
  final ChatAdminState admin;
  final String filter;
  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onPromote;
  final VoidCallback onEditAdmin;
  final VoidCallback onDemote;
  final VoidCallback onKick;
  final VoidCallback onBan;
  final VoidCallback onUnban;

  ({String label, Color fg, Color bg})? _roleBadge(ExteraPalette p) {
    if (item.role == 'creator') {
      return (
        label: item.rank.isNotEmpty ? item.rank : 'Creator',
        fg: p.accent,
        bg: p.accent.withValues(alpha: 0.15),
      );
    }
    if (item.role == 'admin') {
      return (
        label: item.rank.isNotEmpty ? item.rank : 'Admin',
        fg: p.accent,
        bg: p.accent.withValues(alpha: 0.14),
      );
    }
    if (item.role == 'banned') {
      return (
        label: 'Banned',
        fg: p.danger,
        bg: p.danger.withValues(alpha: 0.14),
      );
    }
    if (item.role == 'restricted') {
      return (
        label: 'Restricted',
        fg: p.danger,
        bg: p.danger.withValues(alpha: 0.12),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final config = store.config;
    final isSelf = item.peerId == store.session.selfId;
    final isCreator = item.role == 'creator';
    final isAdmin = item.role == 'admin';
    final canActOnTarget = !isSelf && !isCreator;
    final canEditRole =
        canActOnTarget && admin.canManageAdmins && (!isAdmin || item.canBeEdited);
    final canModerate =
        canActOnTarget && admin.canBanUsers && (!isAdmin || item.canBeEdited);

    final badge = _roleBadge(p);
    final actions = <Widget>[];

    if (filter == 'banned') {
      if (canActOnTarget && admin.canBanUsers) {
        actions.add(
          _CompactActionPill(
            palette: p,
            label: 'Unban',
            fontFamily: fontFamily,
            onTap: onUnban,
          ),
        );
      }
    } else if (filter == 'admins') {
      if (canEditRole && isAdmin) {
        if (!admin.isBasicGroup) {
          actions.add(
            _CompactIconAction(
              palette: p,
              icon: 'edit',
              tooltip: 'Edit Admin Title',
              onTap: onEditAdmin,
            ),
          );
        }
        actions.add(
          _CompactActionPill(
            palette: p,
            label: 'Demote',
            danger: true,
            fontFamily: fontFamily,
            onTap: onDemote,
          ),
        );
      }
    } else {
      if (canEditRole) {
        if (isAdmin) {
          actions.add(
            _CompactActionPill(
              palette: p,
              label: 'Demote',
              fontFamily: fontFamily,
              onTap: onDemote,
            ),
          );
        } else {
          actions.add(
            _CompactActionPill(
              palette: p,
              label: 'Promote',
              fontFamily: fontFamily,
              onTap: onPromote,
            ),
          );
        }
      }
      if (canModerate) {
        actions.add(
          _CompactActionPill(
            palette: p,
            label: 'Kick',
            danger: true,
            fontFamily: fontFamily,
            onTap: onKick,
          ),
        );
        if (!admin.isBasicGroup) {
          actions.add(
            _CompactActionPill(
              palette: p,
              label: 'Ban',
              danger: true,
              fontFamily: fontFamily,
              onTap: onBan,
            ),
          );
        }
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          PeerAvatar(
            size: 38,
            colorIndex: item.colorIndex,
            initials: item.initials,
            avatarCorners: config.avatarCorners,
            store: store,
            peerId: item.peerId,
            hasAvatar: item.hasAvatar,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        item.name.isNotEmpty ? item.name : 'User ${item.peerId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.8,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    if (badge != null) ...<Widget>[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badge.bg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          badge.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: badge.fg,
                            fontSize: 10.8,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (item.username.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 1),
                  Text(
                    '@${item.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.0,
                      fontFamily: fontFamily,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (actions.isNotEmpty) ...<Widget>[
            const SizedBox(width: 8),
            Wrap(
              spacing: 5,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

class _InviteLinkCard extends StatelessWidget {
  const _InviteLinkCard({
    required this.item,
    required this.palette,
    required this.fontFamily,
    required this.onCopy,
    this.onRevoke,
    this.onDelete,
  });

  final InviteLinkItem item;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onCopy;
  final VoidCallback? onRevoke;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final usageText = item.usageLimit > 0
        ? '${item.usage} / ${item.usageLimit} joined'
        : '${item.usage} joined';
    final statusParts = <String>[usageText];
    if (item.permanent) {
      statusParts.add('Primary');
    }
    if (item.requestApproval) {
      statusParts.add('Approval');
    }
    if (item.revoked) {
      statusParts.add('Revoked');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: (item.revoked ? p.danger : p.accent)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  'link',
                  size: 17,
                  color: item.revoked ? p.danger : p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.label.isNotEmpty ? item.label : item.link,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: item.revoked ? p.textSecondary : p.textPrimary,
                        fontSize: 13.6,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (item.label.isNotEmpty)
                      Text(
                        item.link,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.8,
                          fontFamily: fontFamily,
                        ),
                      ),
                    const SizedBox(height: 1),
                    Text(
                      statusParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: item.revoked ? p.danger : p.textSecondary,
                        fontSize: 11.8,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              _CompactActionPill(
                palette: p,
                label: 'Copy',
                icon: 'copy',
                fontFamily: fontFamily,
                onTap: onCopy,
              ),
              if (onRevoke != null) ...<Widget>[
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'Revoke',
                  danger: true,
                  fontFamily: fontFamily,
                  onTap: onRevoke!,
                ),
              ],
              if (onDelete != null) ...<Widget>[
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'Delete',
                  icon: 'delete',
                  danger: true,
                  fontFamily: fontFamily,
                  onTap: onDelete!,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactActionPill extends StatefulWidget {
  const _CompactActionPill({
    required this.palette,
    required this.label,
    required this.onTap,
    this.icon,
    this.danger = false,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final String label;
  final String? icon;
  final bool danger;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  State<_CompactActionPill> createState() => _CompactActionPillState();
}

class _CompactActionPillState extends State<_CompactActionPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = widget.danger ? p.danger : p.accent;
    final bg = fg.withValues(alpha: _hovered ? 0.22 : 0.13);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (widget.icon != null) ...<Widget>[
                SolarIcon(widget.icon!, size: 13.5, color: fg),
                const SizedBox(width: 5),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.0,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactIconAction extends StatefulWidget {
  const _CompactIconAction({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_CompactIconAction> createState() => _CompactIconActionState();
}

class _CompactIconActionState extends State<_CompactIconAction> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: _hovered ? 0.22 : 0.13),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: SolarIcon(widget.icon, size: 14.5, color: p.accent),
          ),
        ),
      ),
    );
  }
}

class _AdminEmptyState extends StatelessWidget {
  const _AdminEmptyState({
    required this.palette,
    required this.icon,
    required this.message,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final String icon;
  final String message;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: palette.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: SolarIcon(icon, size: 22, color: palette.accent),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 13.4,
                height: 1.35,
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
