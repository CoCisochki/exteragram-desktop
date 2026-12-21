import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'peer_avatar.dart';
import 'profile_modal.dart';
import 'solar_icon.dart';

Future<void> showContactsModal(BuildContext context, ChatStore store) {
  store.loadContacts();
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ContactsDialog(store: store),
  );
}

Future<void> showCreateGroupModal(BuildContext context, ChatStore store) {
  store.loadContacts();
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _CreateGroupDialog(store: store),
  );
}

Future<void> showCreateChannelModal(BuildContext context, ChatStore store) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _CreateChannelDialog(store: store),
  );
}

Future<void> showAccountSwitcherModal(BuildContext context, ChatStore store) {
  store.loadAccounts();
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _AccountSwitcherDialog(store: store),
  );
}

Future<void> showCallsModal(BuildContext context, ChatStore store) {
  store.loadContacts();
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _CallsDialog(store: store),
  );
}

class _ModalListCard extends StatelessWidget {
  const _ModalListCard({
    required this.palette,
    required this.radius,
    required this.itemCount,
    required this.itemBuilder,
    this.dividerIndent = 68.0,
    this.margin = const EdgeInsets.symmetric(horizontal: 14),
  });

  final ExteraPalette palette;
  final double radius;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double dividerIndent;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final dividerColor = palette.divider.withValues(
      alpha: palette.isDark ? 0.36 : 0.72,
    );
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        margin: margin,
        decoration: BoxDecoration(
          color: palette.settingsCard,
          borderRadius: BorderRadius.circular(radius),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListView.separated(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          itemCount: itemCount,
          separatorBuilder: (_, __) => Padding(
            padding: EdgeInsets.only(left: dividerIndent),
            child: ColoredBox(
              color: dividerColor,
              child: const SizedBox(width: double.infinity, height: 0.75),
            ),
          ),
          itemBuilder: itemBuilder,
        ),
      ),
    );
  }
}

class _ModalEmptyState extends StatelessWidget {
  const _ModalEmptyState({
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
    final p = palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: p.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: SolarIcon(icon, size: 22, color: p.textSecondary),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 13.2,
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

class _ModalIconButton extends StatefulWidget {
  const _ModalIconButton({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
    this.size = 34.0,
    this.iconSize = 17.0,
  });

  final ExteraPalette palette;
  final String icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? color;
  final double size;
  final double iconSize;

  @override
  State<_ModalIconButton> createState() => _ModalIconButtonState();
}

class _ModalIconButtonState extends State<_ModalIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = widget.color ?? p.accent;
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
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: _hovered
                  ? fg.withValues(alpha: 0.16)
                  : fg.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: SolarIcon(widget.icon, size: widget.iconSize, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

class _ContactsDialog extends StatefulWidget {
  const _ContactsDialog({required this.store});
  final ChatStore store;

  @override
  State<_ContactsDialog> createState() => _ContactsDialogState();
}

class _ContactsDialogState extends State<_ContactsDialog> {
  final TextEditingController _search = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _firstName = TextEditingController();
  final TextEditingController _lastName = TextEditingController();

  String _query = '';
  bool _showAddForm = false;
  bool _submitting = false;
  String? _formError;
  late int _seenAddContactSeq;

  @override
  void initState() {
    super.initState();
    _seenAddContactSeq = widget.store.addContactSeq;
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _search.dispose();
    _phone.dispose();
    _firstName.dispose();
    _lastName.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    final store = widget.store;
    if (store.addContactSeq != _seenAddContactSeq) {
      _seenAddContactSeq = store.addContactSeq;
      if (_submitting) {
        _submitting = false;
        if (store.lastAddContactOk) {
          _phone.clear();
          _firstName.clear();
          _lastName.clear();
          _formError = null;
          _showAddForm = false;
          store.loadContacts();
        } else {
          final err = store.lastAddContactError?.trim() ?? '';
          _formError = err.isNotEmpty ? err : 'Unable to add contact.';
        }
        if (mounted) {
          setState(() {});
        }
      }
    }
  }

  void _openAddForm() {
    setState(() {
      _showAddForm = true;
      _formError = null;
      _submitting = false;
    });
  }

  void _closeAddForm() {
    setState(() {
      _showAddForm = false;
      _formError = null;
      _submitting = false;
    });
  }

  void _submitAddContact() {
    if (_submitting) {
      return;
    }
    final phone = _phone.text.trim();
    final firstName = _firstName.text.trim();
    final lastName = _lastName.text.trim();

    if (phone.isEmpty) {
      setState(() => _formError = 'Phone number with country code is required.');
      return;
    }
    if (firstName.isEmpty) {
      setState(() => _formError = 'First name is required.');
      return;
    }

    setState(() {
      _formError = null;
      _submitting = true;
    });
    widget.store.addContact(
      phone: phone,
      firstName: firstName,
      lastName: lastName,
    );
  }

  Widget _buildAddContactForm(
    ExteraPalette p,
    ExteraConfig config,
    String? fontFamily,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(0, 6, 0, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSectionCard(
            palette: p,
            radius: config.sectionRadius,
            showDividers: false,
            padding: const EdgeInsets.all(14),
            children: <Widget>[
              ExteraTextField(
                controller: _phone,
                palette: p,
                fontFamily: fontFamily,
                labelText: 'Phone',
                hintText: '+1 555 123 4567',
                keyboardType: TextInputType.phone,
                autofocus: true,
                onChanged: (_) {
                  if (_formError != null) {
                    setState(() => _formError = null);
                  }
                },
              ),
              const SizedBox(height: 10),
              ExteraTextField(
                controller: _firstName,
                palette: p,
                fontFamily: fontFamily,
                labelText: 'First Name',
                hintText: 'Required',
                prefixIcon: 'profile',
                onChanged: (_) {
                  if (_formError != null) {
                    setState(() => _formError = null);
                  }
                },
              ),
              const SizedBox(height: 10),
              ExteraTextField(
                controller: _lastName,
                palette: p,
                fontFamily: fontFamily,
                labelText: 'Last Name (optional)',
                hintText: 'Optional',
                onSubmitted: (_) => _submitAddContact(),
              ),
            ],
          ),
          if (_formError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: Text(
                _formError!,
                style: TextStyle(
                  color: p.danger,
                  fontSize: 12.5,
                  height: 1.3,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Cancel',
                    onTap: _submitting ? null : _closeAddForm,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: _submitting ? 'Adding...' : 'Add',
                    icon: 'add',
                    onTap: _submitting ? null : _submitAddContact,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final q = _query.trim().toLowerCase();
        final items = store.contacts.where((c) {
          if (q.isEmpty) {
            return true;
          }
          return c.name.toLowerCase().contains(q) ||
              c.username.toLowerCase().contains(q);
        }).toList(growable: false);

        return ExteraDialogShell(
          palette: p,
          config: config,
          title: _showAddForm ? 'Add Contact' : 'Contacts',
          fontFamily: fontFamily,
          width: 440,
          maxHeight: _showAddForm ? 430 : 600,
          child: _showAddForm
              ? _buildAddContactForm(p, config, fontFamily)
              : Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                      child: ExteraSearchBar(
                        controller: _search,
                        palette: p,
                        fontFamily: fontFamily,
                        hintText: 'Search contacts',
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                    Expanded(
                      child: items.isEmpty
                          ? _ModalEmptyState(
                              palette: p,
                              icon: 'contacts',
                              fontFamily: fontFamily,
                              message: store.contacts.isEmpty
                                  ? 'No contacts loaded.'
                                  : 'No matching contacts.',
                            )
                          : _ModalListCard(
                              palette: p,
                              radius: config.sectionRadius,
                              itemCount: items.length,
                              itemBuilder: (context, index) {
                                final c = items[index];
                                final subtitle = c.onlineText.isNotEmpty
                                    ? c.onlineText
                                    : (c.username.isNotEmpty
                                        ? '@${c.username}'
                                        : null);
                                return ExteraSettingsRow(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  minHeight: 56,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  leading: MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: c.peerId != 0
                                          ? () => showPeerProfileModal(
                                                context,
                                                store,
                                                peerId: c.peerId,
                                              )
                                          : null,
                                      child: PeerAvatar(
                                        size: 40,
                                        colorIndex: c.colorIndex,
                                        initials: c.initials,
                                        store: store,
                                        peerId: c.peerId,
                                        hasAvatar: c.hasAvatar,
                                        avatarCorners: config.avatarCorners,
                                      ),
                                    ),
                                  ),
                                  title: c.name,
                                  subtitle: subtitle,
                                  subtitleColor:
                                      c.isOnline ? p.accent : p.textSecondary,
                                  trailing: c.peerId != 0
                                      ? _ModalIconButton(
                                          palette: p,
                                          icon: 'profile',
                                          tooltip: 'View Profile',
                                          onTap: () => showPeerProfileModal(
                                            context,
                                            store,
                                            peerId: c.peerId,
                                          ),
                                        )
                                      : null,
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    store.openChat(c.peerId);
                                  },
                                );
                              },
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Add Contact',
                        icon: 'add',
                        onTap: _openAddForm,
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _CreateGroupDialog extends StatefulWidget {
  const _CreateGroupDialog({required this.store});
  final ChatStore store;

  @override
  State<_CreateGroupDialog> createState() => _CreateGroupDialogState();
}

class _CreateGroupDialogState extends State<_CreateGroupDialog> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _search = TextEditingController();
  final Set<int> _selectedIds = <int>{};
  String _query = '';

  @override
  void dispose() {
    _title.dispose();
    _search.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _title.text.trim();
    if (name.isEmpty) {
      widget.store.showToast('Enter a group name');
      return;
    }
    widget.store.createGroup(name, _selectedIds.toList());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final q = _query.trim().toLowerCase();
        final contacts = store.contacts.where((c) {
          if (q.isEmpty) {
            return true;
          }
          return c.name.toLowerCase().contains(q) ||
              c.username.toLowerCase().contains(q);
        }).toList(growable: false);

        return ExteraDialogShell(
          palette: p,
          config: config,
          title: 'New Group',
          fontFamily: fontFamily,
          width: 440,
          maxHeight: 620,
          child: Column(
            children: <Widget>[
              ExteraSectionCard(
                palette: p,
                radius: config.sectionRadius,
                margin: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                padding: const EdgeInsets.all(12),
                showDividers: false,
                children: <Widget>[
                  ExteraTextField(
                    controller: _title,
                    palette: p,
                    fontFamily: fontFamily,
                    labelText: 'Group Name',
                    hintText: 'Enter group name',
                    prefixIcon: 'group',
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) {
                      if (_title.text.trim().isNotEmpty) {
                        _submit();
                      }
                    },
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: ExteraSearchBar(
                  controller: _search,
                  palette: p,
                  fontFamily: fontFamily,
                  hintText: 'Add members (${_selectedIds.length} selected)',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Expanded(
                child: contacts.isEmpty
                    ? _ModalEmptyState(
                        palette: p,
                        icon: 'contacts',
                        fontFamily: fontFamily,
                        message: store.contacts.isEmpty
                            ? 'No contacts available.'
                            : 'No matching contacts.',
                      )
                    : _ModalListCard(
                        palette: p,
                        radius: config.sectionRadius,
                        dividerIndent: 66,
                        itemCount: contacts.length,
                        itemBuilder: (context, index) {
                          final c = contacts[index];
                          final selected = _selectedIds.contains(c.peerId);
                          final subtitle = c.username.isNotEmpty
                              ? '@${c.username}'
                              : (c.onlineText.isNotEmpty ? c.onlineText : null);
                          return ExteraSettingsRow(
                            palette: p,
                            fontFamily: fontFamily,
                            minHeight: 54,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            leading: PeerAvatar(
                              size: 38,
                              colorIndex: c.colorIndex,
                              initials: c.initials,
                              store: store,
                              peerId: c.peerId,
                              hasAvatar: c.hasAvatar,
                              avatarCorners: config.avatarCorners,
                            ),
                            title: c.name,
                            subtitle: subtitle,
                            trailing: selected
                                ? SolarIcon('check', size: 18, color: p.accent)
                                : null,
                            onTap: () => setState(() {
                              if (!selected) {
                                _selectedIds.add(c.peerId);
                              } else {
                                _selectedIds.remove(c.peerId);
                              }
                            }),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Create Group',
                  icon: 'group',
                  onTap: _title.text.trim().isNotEmpty ? _submit : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CreateChannelDialog extends StatefulWidget {
  const _CreateChannelDialog({required this.store});
  final ChatStore store;

  @override
  State<_CreateChannelDialog> createState() => _CreateChannelDialogState();
}

class _CreateChannelDialogState extends State<_CreateChannelDialog> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _about = TextEditingController();
  bool _isSupergroup = false;
  bool _isForum = false;

  @override
  void dispose() {
    _title.dispose();
    _about.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _title.text.trim();
    if (name.isEmpty) {
      widget.store.showToast('Enter a name');
      return;
    }
    widget.store.createChannel(
      name,
      about: _about.text.trim(),
      isGroup: _isSupergroup,
      isForum: _isSupergroup && _isForum,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final config = store.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);

    return ExteraDialogShell(
      palette: p,
      config: config,
      title: _isSupergroup ? 'New Supergroup' : 'New Channel',
      fontFamily: fontFamily,
      width: 430,
      maxHeight: 500,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(0, 6, 0, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraSectionCard(
              palette: p,
              radius: config.sectionRadius,
              showDividers: false,
              padding: const EdgeInsets.all(14),
              children: <Widget>[
                ExteraTextField(
                  controller: _title,
                  palette: p,
                  fontFamily: fontFamily,
                  labelText: 'Name',
                  hintText: _isSupergroup ? 'Supergroup name' : 'Channel name',
                  prefixIcon: _isSupergroup ? 'group' : 'channel',
                  autofocus: true,
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 10),
                ExteraTextField(
                  controller: _about,
                  palette: p,
                  fontFamily: fontFamily,
                  labelText: 'Description (optional)',
                  hintText: 'Short description',
                  maxLines: 3,
                ),
              ],
            ),
            const SizedBox(height: 6),
            ExteraSectionCard(
              palette: p,
              radius: config.sectionRadius,
              dividerIndent: 16,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  title: 'Create as Supergroup',
                  switchValue: _isSupergroup,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: (v) => setState(() => _isSupergroup = v),
                ),
                if (_isSupergroup)
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    title: 'Enable Forum Topics',
                    switchValue: _isForum,
                    md3Controls: config.md3Controls,
                    transitionMode: config.transitionMode,
                    onSwitchChanged: (v) => setState(() => _isForum = v),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
              child: ExteraPrimaryButton(
                palette: p,
                fontFamily: fontFamily,
                label: _isSupergroup ? 'Create Supergroup' : 'Create Channel',
                icon: _isSupergroup ? 'group' : 'channel',
                onTap: _submit,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountSwitcherDialog extends StatelessWidget {
  const _AccountSwitcherDialog({required this.store});
  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final accounts = store.accounts;

        return ExteraDialogShell(
          palette: p,
          config: config,
          title: 'Accounts',
          fontFamily: fontFamily,
          width: 420,
          maxHeight: 440,
          child: Column(
            children: <Widget>[
              Expanded(
                child: accounts.isEmpty
                    ? _ModalEmptyState(
                        palette: p,
                        icon: 'profile',
                        fontFamily: fontFamily,
                        message: 'No signed-in accounts.',
                      )
                    : _ModalListCard(
                        palette: p,
                        radius: config.sectionRadius,
                        margin: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                        itemCount: accounts.length,
                        itemBuilder: (context, idx) {
                          final a = accounts[idx];
                          final subtitle = a.username.isNotEmpty
                              ? '@${a.username}'
                              : (!config.hidePhoneNumber && a.phone.isNotEmpty
                                  ? '+${a.phone}'
                                  : 'Signed in');
                          return ExteraSettingsRow(
                            palette: p,
                            fontFamily: fontFamily,
                            minHeight: 58,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            leading: PeerAvatar(
                              size: 40,
                              colorIndex: a.colorIndex,
                              initials: a.initials,
                              store: a.userId != 0 ? store : null,
                              peerId: a.userId,
                              hasAvatar: a.hasAvatar,
                              avatarCorners: config.avatarCorners,
                            ),
                            title: a.name,
                            subtitle: subtitle,
                            trailing: a.isActive
                                ? SolarIcon('check', size: 18, color: p.accent)
                                : null,
                            onTap: () {
                              store.switchAccount(a.index);
                              Navigator.of(context).pop();
                            },
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Add Account',
                  icon: 'add',
                  onTap: () {
                    Navigator.of(context).pop();
                    store.beginAddAccountFlow();
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CallsDialog extends StatefulWidget {
  const _CallsDialog({required this.store});
  final ChatStore store;

  @override
  State<_CallsDialog> createState() => _CallsDialogState();
}

class _CallsDialogState extends State<_CallsDialog> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final q = _query.trim().toLowerCase();
        final contacts = store.contacts.where((c) {
          if (q.isEmpty) {
            return true;
          }
          return c.name.toLowerCase().contains(q) ||
              c.username.toLowerCase().contains(q);
        }).toList(growable: false);

        return ExteraDialogShell(
          palette: p,
          config: config,
          title: 'Start a Call',
          fontFamily: fontFamily,
          width: 440,
          maxHeight: 580,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: ExteraSearchBar(
                  controller: _search,
                  palette: p,
                  fontFamily: fontFamily,
                  hintText: 'Search contact to call',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Expanded(
                child: contacts.isEmpty
                    ? _ModalEmptyState(
                        palette: p,
                        icon: 'contacts',
                        fontFamily: fontFamily,
                        message: store.contacts.isEmpty
                            ? 'No contacts available.'
                            : 'No matching contacts.',
                      )
                    : _ModalListCard(
                        palette: p,
                        radius: config.sectionRadius,
                        margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                        dividerIndent: 66,
                        itemCount: contacts.length,
                        itemBuilder: (context, index) {
                          final c = contacts[index];
                          final subtitle = c.onlineText.isNotEmpty
                              ? c.onlineText
                              : (c.username.isNotEmpty
                                  ? '@${c.username}'
                                  : null);
                          return ExteraSettingsRow(
                            palette: p,
                            fontFamily: fontFamily,
                            minHeight: 56,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            leading: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: c.peerId != 0
                                    ? () => showPeerProfileModal(
                                          context,
                                          store,
                                          peerId: c.peerId,
                                        )
                                    : null,
                                child: PeerAvatar(
                                  size: 38,
                                  colorIndex: c.colorIndex,
                                  initials: c.initials,
                                  store: store,
                                  peerId: c.peerId,
                                  hasAvatar: c.hasAvatar,
                                  avatarCorners: config.avatarCorners,
                                ),
                              ),
                            ),
                            title: c.name,
                            subtitle: subtitle,
                            subtitleColor:
                                c.isOnline ? p.accent : p.textSecondary,
                            onTap: c.peerId != 0
                                ? () => showPeerProfileModal(
                                      context,
                                      store,
                                      peerId: c.peerId,
                                    )
                                : null,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                _ModalIconButton(
                                  palette: p,
                                  icon: 'calls',
                                  tooltip: 'Voice Call',
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    store.startCall(c.peerId);
                                  },
                                ),
                                const SizedBox(width: 6),
                                _ModalIconButton(
                                  palette: p,
                                  icon: 'video',
                                  tooltip: 'Video Call',
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    store.startCall(c.peerId, video: true);
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
