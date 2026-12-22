import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../peer_avatar.dart';
import '../solar_icon.dart';

String privacyRuleTitle(String key) {
  switch (key) {
    case 'phone_number':
      return 'Phone Number';
    case 'last_seen':
      return 'Last Seen & Online';
    case 'profile_photo':
      return 'Profile Photos';
    case 'forwards':
      return 'Forwarded Messages';
    case 'calls':
      return 'Calls';
    case 'calls_p2p':
      return 'Peer-to-Peer in Calls';
    case 'invites':
      return 'Groups & Channels';
    case 'voices':
      return 'Voice Messages';
    case 'about':
      return 'Bio';
    case 'birthday':
      return 'Birthday';
    case 'added_by_phone':
      return 'Who Can Find Me by Phone';
    default:
      return 'Privacy Rule';
  }
}

class PrivacyRuleEditorPage extends StatefulWidget {
  const PrivacyRuleEditorPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.ruleKey,
    this.onBack,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String ruleKey;
  final VoidCallback? onBack;

  @override
  State<PrivacyRuleEditorPage> createState() => _PrivacyRuleEditorPageState();
}

class _PrivacyRuleEditorPageState extends State<PrivacyRuleEditorPage> {
  @override
  void initState() {
    super.initState();
    widget.store.loadContacts();
    if (widget.store.privacyRules.isEmpty) {
      widget.store.loadPrivacyRules();
    }
  }

  @override
  void didUpdateWidget(covariant PrivacyRuleEditorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ruleKey != widget.ruleKey &&
        widget.store.privacyRules.isEmpty) {
      widget.store.loadPrivacyRules();
    }
  }

  String _questionTitle(String key) {
    switch (key) {
      case 'phone_number':
        return 'Who can see my phone number?';
      case 'last_seen':
        return 'Who can see my Last Seen time?';
      case 'profile_photo':
        return 'Who can see my profile photos and videos?';
      case 'forwards':
        return 'Who can link my account when forwarding messages?';
      case 'calls':
        return 'Who can call me?';
      case 'calls_p2p':
        return 'Use Peer-to-Peer with';
      case 'invites':
        return 'Who can add me to groups and channels?';
      case 'voices':
        return 'Who can send me voice or video messages?';
      case 'about':
        return 'Who can see my bio?';
      case 'birthday':
        return 'Who can see my birthday?';
      case 'added_by_phone':
        return 'Who can find me by my number?';
      default:
        return 'Who can access this?';
    }
  }

  String _ruleCaption(String key) {
    switch (key) {
      case 'phone_number':
        return 'Users who already have your number saved in their contacts will still see it.';
      case 'last_seen':
        return 'You will not see Last Seen times for people with whom you do not share yours. Approximate times are shown instead.';
      case 'profile_photo':
        return 'Control who can view your profile photos and videos.';
      case 'forwards':
        return 'Choose who can include a link back to your profile when forwarding your messages.';
      case 'calls':
        return 'Restrict who can place voice and video calls to your account.';
      case 'calls_p2p':
        return 'Peer-to-peer connections improve call quality but reveal your IP address to the other participant.';
      case 'invites':
        return 'Control who is allowed to add you to group chats and channels.';
      case 'voices':
        return 'Restrict who can send you voice and video messages.';
      case 'about':
        return 'Control who can read the bio text on your profile.';
      case 'birthday':
        return 'Control who can see your birthday on your profile.';
      case 'added_by_phone':
        return 'Choose whether anyone or only your contacts can find your account by phone number.';
      default:
        return 'Changes apply immediately to your Telegram account.';
    }
  }

  List<({String value, String label})> _baseOptionsFor(PrivacyRuleState rule) {
    final isAddedByPhone = widget.ruleKey == 'added_by_phone';
    final opts = <({String value, String label})>[
      (value: 'everyone', label: 'Everybody'),
      (value: 'contacts', label: 'My Contacts'),
    ];
    if (rule.option == 'close_friends') {
      opts.add((value: 'close_friends', label: 'Close Friends'));
    }
    if (!isAddedByPhone || rule.option == 'nobody') {
      opts.add((value: 'nobody', label: 'Nobody'));
    }
    return opts;
  }

  _ResolvedPeer _resolvePeer(int peerId, String fallbackName) {
    for (final c in widget.store.contacts) {
      if (c.peerId == peerId) {
        final name = c.name.isNotEmpty
            ? c.name
            : (fallbackName.isNotEmpty ? fallbackName : 'User $peerId');
        return _ResolvedPeer(
          peerId: peerId,
          name: name,
          username: c.username,
          colorIndex: c.colorIndex,
          initials: c.initials.isNotEmpty ? c.initials : _initialsOf(name),
          hasAvatar: c.hasAvatar,
        );
      }
    }
    for (final d in widget.store.dialogs) {
      if (d.peerId == peerId) {
        final name = d.title.isNotEmpty
            ? d.title
            : (fallbackName.isNotEmpty ? fallbackName : 'User $peerId');
        return _ResolvedPeer(
          peerId: peerId,
          name: name,
          username: '',
          colorIndex: d.colorIndex,
          initials: d.initials.isNotEmpty ? d.initials : _initialsOf(name),
          hasAvatar: d.hasAvatar,
        );
      }
    }
    final name = fallbackName.isNotEmpty ? fallbackName : 'User $peerId';
    return _ResolvedPeer(
      peerId: peerId,
      name: name,
      username: '',
      colorIndex: peerId.abs() % 7,
      initials: _initialsOf(name),
      hasAvatar: false,
    );
  }

  String _exceptionPreview(List<int> peerIds, List<String> names) {
    if (peerIds.isEmpty) {
      return 'Add users';
    }
    final resolved = <String>[];
    final previewCount = peerIds.length < 3 ? peerIds.length : 3;
    for (var i = 0; i < previewCount; i++) {
      final fallback = i < names.length ? names[i] : '';
      resolved.add(_resolvePeer(peerIds[i], fallback).name);
    }
    final remaining = peerIds.length - previewCount;
    if (remaining > 0) {
      return '${resolved.join(', ')} +$remaining more';
    }
    return resolved.join(', ');
  }

  void _selectOption(PrivacyRuleState rule, String option) {
    if (rule.option == option) {
      return;
    }
    widget.store.setPrivacyRule(rule.copyWith(option: option));
  }

  void _removeExceptionPeer(
    PrivacyRuleState rule,
    int peerId, {
    required bool isAlways,
  }) {
    final ids = isAlways ? rule.alwaysPeerIds : rule.neverPeerIds;
    final names = isAlways ? rule.alwaysNames : rule.neverNames;
    final nextIds = <int>[];
    final nextNames = <String>[];
    for (var i = 0; i < ids.length; i++) {
      if (ids[i] == peerId) {
        continue;
      }
      nextIds.add(ids[i]);
      nextNames.add(i < names.length ? names[i] : '');
    }
    final updated = isAlways
        ? rule.copyWith(alwaysPeerIds: nextIds, alwaysNames: nextNames)
        : rule.copyWith(neverPeerIds: nextIds, neverNames: nextNames);
    widget.store.setPrivacyRule(updated);
  }

  Future<void> _openPeerPicker(
    PrivacyRuleState rule, {
    required bool isAlways,
  }) async {
    widget.store.loadContacts();
    final initialIds = isAlways ? rule.alwaysPeerIds : rule.neverPeerIds;
    final initialNames = isAlways ? rule.alwaysNames : rule.neverNames;
    final initialEntries = <int, String>{};
    for (var i = 0; i < initialIds.length; i++) {
      initialEntries[initialIds[i]] =
          i < initialNames.length ? initialNames[i] : '';
    }

    final result = await showExteraDialog<List<({int peerId, String name})>>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _PrivacyPeerPickerDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        title: isAlways ? 'Always Allow' : 'Never Allow',
        initialSelected: initialEntries,
      ),
    );
    if (!mounted || result == null) {
      return;
    }

    final latest = widget.store.privacyRuleFor(widget.ruleKey);
    final selectedIds = result.map((e) => e.peerId).toList(growable: false);
    final selectedNames = result.map((e) => e.name).toList(growable: false);
    final selectedSet = selectedIds.toSet();

    // Keep Always Allow and Never Allow mutually exclusive.
    final oppositeIds = isAlways ? latest.neverPeerIds : latest.alwaysPeerIds;
    final oppositeNames = isAlways ? latest.neverNames : latest.alwaysNames;
    final filteredOppIds = <int>[];
    final filteredOppNames = <String>[];
    for (var i = 0; i < oppositeIds.length; i++) {
      if (selectedSet.contains(oppositeIds[i])) {
        continue;
      }
      filteredOppIds.add(oppositeIds[i]);
      filteredOppNames.add(i < oppositeNames.length ? oppositeNames[i] : '');
    }

    final updated = isAlways
        ? latest.copyWith(
            alwaysPeerIds: selectedIds,
            alwaysNames: selectedNames,
            neverPeerIds: filteredOppIds,
            neverNames: filteredOppNames,
          )
        : latest.copyWith(
            neverPeerIds: selectedIds,
            neverNames: selectedNames,
            alwaysPeerIds: filteredOppIds,
            alwaysNames: filteredOppNames,
          );
    widget.store.setPrivacyRule(updated);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final rule = widget.store.privacyRuleFor(widget.ruleKey);
    final options = _baseOptionsFor(rule);

    final supportsExceptions = widget.ruleKey != 'added_by_phone' ||
        rule.alwaysPeerIds.isNotEmpty ||
        rule.neverPeerIds.isNotEmpty;
    final showAlways = supportsExceptions &&
        (rule.option != 'everyone' || rule.alwaysPeerIds.isNotEmpty);
    final showNever = supportsExceptions &&
        (rule.option != 'nobody' || rule.neverPeerIds.isNotEmpty);

    final showPremiumToggle = widget.ruleKey == 'invites' ||
        widget.ruleKey == 'voices' ||
        rule.alwaysPremiums;
    final showMiniappsToggle = rule.alwaysMiniapps;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: _questionTitle(widget.ruleKey),
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: options.map((opt) {
            final selected = rule.option == opt.value;
            return ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              title: opt.label,
              trailing: selected
                  ? SolarIcon('check', size: 18, color: p.accent)
                  : null,
              onTap: () => _selectOption(rule, opt.value),
            );
          }).toList(growable: false),
        ),
        ExteraSectionCaption(
          text: _ruleCaption(widget.ruleKey),
          palette: p,
          fontFamily: ff,
        ),
        if (showAlways || showNever) ...<Widget>[
          ExteraSectionHeader(
            title: 'Add Exceptions',
            palette: p,
            fontFamily: ff,
          ),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            dividerIndent: 58,
            children: <Widget>[
              if (showAlways)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'add',
                  iconColor: p.accent,
                  title: 'Always Allow',
                  subtitle: _exceptionPreview(
                    rule.alwaysPeerIds,
                    rule.alwaysNames,
                  ),
                  trailingText: rule.alwaysPeerIds.isNotEmpty
                      ? '${rule.alwaysPeerIds.length}'
                      : 'Add',
                  onTap: () => _openPeerPicker(rule, isAlways: true),
                ),
              if (showNever)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'block',
                  iconColor: p.danger,
                  title: 'Never Allow',
                  subtitle: _exceptionPreview(
                    rule.neverPeerIds,
                    rule.neverNames,
                  ),
                  trailingText: rule.neverPeerIds.isNotEmpty
                      ? '${rule.neverPeerIds.length}'
                      : 'Add',
                  onTap: () => _openPeerPicker(rule, isAlways: false),
                ),
            ],
          ),
          ExteraSectionCaption(
            text:
                'Exceptions override the rule above. You can add or remove individual users at any time.',
            palette: p,
            fontFamily: ff,
          ),
        ],
        if (rule.alwaysPeerIds.isNotEmpty) ...<Widget>[
          ExteraSectionHeader(
            title: 'Always Allowed (${rule.alwaysPeerIds.length})',
            palette: p,
            fontFamily: ff,
          ),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            dividerIndent: 64,
            children: List<Widget>.generate(rule.alwaysPeerIds.length, (i) {
              final peerId = rule.alwaysPeerIds[i];
              final fallback =
                  i < rule.alwaysNames.length ? rule.alwaysNames[i] : '';
              final peer = _resolvePeer(peerId, fallback);
              return ExteraSettingsRow(
                palette: p,
                fontFamily: ff,
                leading: PeerAvatar(
                  size: 34,
                  colorIndex: peer.colorIndex,
                  initials: peer.initials,
                  store: widget.store,
                  peerId: peer.peerId,
                  hasAvatar: peer.hasAvatar,
                  avatarCorners: cfg.avatarCorners,
                ),
                title: peer.name,
                subtitle: peer.username.isNotEmpty ? '@${peer.username}' : null,
                trailing: _RemovePeerIconButton(
                  palette: p,
                  onTap: () => _removeExceptionPeer(
                    rule,
                    peerId,
                    isAlways: true,
                  ),
                ),
              );
            }),
          ),
        ],
        if (rule.neverPeerIds.isNotEmpty) ...<Widget>[
          ExteraSectionHeader(
            title: 'Never Allowed (${rule.neverPeerIds.length})',
            palette: p,
            fontFamily: ff,
          ),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            dividerIndent: 64,
            children: List<Widget>.generate(rule.neverPeerIds.length, (i) {
              final peerId = rule.neverPeerIds[i];
              final fallback =
                  i < rule.neverNames.length ? rule.neverNames[i] : '';
              final peer = _resolvePeer(peerId, fallback);
              return ExteraSettingsRow(
                palette: p,
                fontFamily: ff,
                leading: PeerAvatar(
                  size: 34,
                  colorIndex: peer.colorIndex,
                  initials: peer.initials,
                  store: widget.store,
                  peerId: peer.peerId,
                  hasAvatar: peer.hasAvatar,
                  avatarCorners: cfg.avatarCorners,
                ),
                title: peer.name,
                subtitle: peer.username.isNotEmpty ? '@${peer.username}' : null,
                trailing: _RemovePeerIconButton(
                  palette: p,
                  onTap: () => _removeExceptionPeer(
                    rule,
                    peerId,
                    isAlways: false,
                  ),
                ),
              );
            }),
          ),
        ],
        if (showPremiumToggle || showMiniappsToggle) ...<Widget>[
          ExteraSectionHeader(
            title: 'Additional Exceptions',
            palette: p,
            fontFamily: ff,
          ),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            dividerIndent: 58,
            children: <Widget>[
              if (showPremiumToggle)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'premium',
                  iconColor: p.accent,
                  title: 'Always Allow Premium Users',
                  subtitle: widget.ruleKey == 'voices'
                      ? 'Allow Telegram Premium users to send you voice messages'
                      : 'Allow Telegram Premium users regardless of the setting above',
                  switchValue: rule.alwaysPremiums,
                  md3Controls: cfg.md3Controls,
                  transitionMode: cfg.transitionMode,
                  onSwitchChanged: (v) => widget.store.setPrivacyRule(
                    rule.copyWith(alwaysPremiums: v),
                  ),
                ),
              if (showMiniappsToggle)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  icon: 'settings_features',
                  title: 'Always Allow Mini Apps',
                  switchValue: rule.alwaysMiniapps,
                  md3Controls: cfg.md3Controls,
                  transitionMode: cfg.transitionMode,
                  onSwitchChanged: (v) => widget.store.setPrivacyRule(
                    rule.copyWith(alwaysMiniapps: v),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ResolvedPeer {
  const _ResolvedPeer({
    required this.peerId,
    required this.name,
    required this.username,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
  });

  final int peerId;
  final String name;
  final String username;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
}

String _initialsOf(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList(growable: false);
  if (parts.isEmpty) {
    return '?';
  }
  final first = String.fromCharCode(parts.first.runes.first);
  if (parts.length == 1) {
    return first.toUpperCase();
  }
  final second = String.fromCharCode(parts[1].runes.first);
  return '$first$second'.toUpperCase();
}

class _RemovePeerIconButton extends StatefulWidget {
  const _RemovePeerIconButton({
    required this.palette,
    required this.onTap,
  });

  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_RemovePeerIconButton> createState() => _RemovePeerIconButtonState();
}

class _RemovePeerIconButtonState extends State<_RemovePeerIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Tooltip(
      message: 'Remove',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _hovered
                  ? p.danger.withValues(alpha: 0.14)
                  : Colors.transparent,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: SolarIcon(
                'close',
                size: 15,
                color: _hovered ? p.danger : p.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PrivacyPeerPickerDialog extends StatefulWidget {
  const _PrivacyPeerPickerDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.title,
    required this.initialSelected,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String title;
  final Map<int, String> initialSelected;

  @override
  State<_PrivacyPeerPickerDialog> createState() =>
      _PrivacyPeerPickerDialogState();
}

class _PrivacyPeerPickerDialogState extends State<_PrivacyPeerPickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  late final Set<int> _selectedIds;
  late final Map<int, String> _knownNames;

  @override
  void initState() {
    super.initState();
    _selectedIds = widget.initialSelected.keys.toSet();
    _knownNames = Map<int, String>.from(widget.initialSelected);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<_ResolvedPeer> _buildCandidates() {
    final byId = <int, _ResolvedPeer>{};
    final selfId = widget.store.session.selfId;

    for (final c in widget.store.contacts) {
      if (c.peerId == 0 || c.peerId == selfId) {
        continue;
      }
      final name = c.name.isNotEmpty ? c.name : 'User ${c.peerId}';
      byId[c.peerId] = _ResolvedPeer(
        peerId: c.peerId,
        name: name,
        username: c.username,
        colorIndex: c.colorIndex,
        initials: c.initials.isNotEmpty ? c.initials : _initialsOf(name),
        hasAvatar: c.hasAvatar,
      );
      _knownNames[c.peerId] = name;
    }

    for (final d in widget.store.dialogs) {
      if (d.peerKind != 'user' || d.peerId == 0 || d.peerId == selfId) {
        continue;
      }
      if (byId.containsKey(d.peerId)) {
        continue;
      }
      final name = d.title.isNotEmpty ? d.title : 'User ${d.peerId}';
      byId[d.peerId] = _ResolvedPeer(
        peerId: d.peerId,
        name: name,
        username: '',
        colorIndex: d.colorIndex,
        initials: d.initials.isNotEmpty ? d.initials : _initialsOf(name),
        hasAvatar: d.hasAvatar,
      );
      _knownNames[d.peerId] = name;
    }

    for (final id in _selectedIds) {
      if (byId.containsKey(id)) {
        continue;
      }
      final name = (_knownNames[id]?.isNotEmpty ?? false)
          ? _knownNames[id]!
          : 'User $id';
      byId[id] = _ResolvedPeer(
        peerId: id,
        name: name,
        username: '',
        colorIndex: id.abs() % 7,
        initials: _initialsOf(name),
        hasAvatar: false,
      );
    }

    final query = _searchCtrl.text.trim().toLowerCase();
    final list = byId.values.where((peer) {
      if (query.isEmpty) {
        return true;
      }
      return peer.name.toLowerCase().contains(query) ||
          peer.username.toLowerCase().contains(query);
    }).toList();

    list.sort((a, b) {
      final aSel = _selectedIds.contains(a.peerId);
      final bSel = _selectedIds.contains(b.peerId);
      if (aSel != bSel) {
        return aSel ? -1 : 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  void _togglePeer(_ResolvedPeer peer) {
    setState(() {
      if (_selectedIds.contains(peer.peerId)) {
        _selectedIds.remove(peer.peerId);
      } else {
        _selectedIds.add(peer.peerId);
        _knownNames[peer.peerId] = peer.name;
      }
    });
  }

  void _save() {
    final selected = _selectedIds
        .map(
          (id) => (
            peerId: id,
            name: (_knownNames[id]?.isNotEmpty ?? false)
                ? _knownNames[id]!
                : 'User $id',
          ),
        )
        .toList(growable: false);
    Navigator.of(context).pop(selected);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: widget.title,
      fontFamily: ff,
      width: 440,
      maxHeight: 580,
      child: AnimatedBuilder(
        animation: widget.store,
        builder: (context, _) {
          final candidates = _buildCandidates();
          return Column(
            mainAxisSize: MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                child: ExteraSearchBar(
                  controller: _searchCtrl,
                  palette: p,
                  hintText: 'Search contacts and users',
                  fontFamily: ff,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              Expanded(
                child: candidates.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 28,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              SolarIcon(
                                'search',
                                size: 30,
                                color: p.textMuted,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _searchCtrl.text.trim().isEmpty
                                    ? 'No contacts available.'
                                    : 'No matching users.',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13.5,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : Container(
                        margin: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: p.settingsCard,
                          borderRadius: BorderRadius.circular(cfg.sectionRadius),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListView.separated(
                          padding: EdgeInsets.zero,
                          itemCount: candidates.length,
                          separatorBuilder: (_, __) => Padding(
                            padding: const EdgeInsets.only(left: 64),
                            child: ColoredBox(
                              color: p.divider.withValues(
                                alpha: p.isDark ? 0.36 : 0.72,
                              ),
                              child: const SizedBox(
                                width: double.infinity,
                                height: 0.75,
                              ),
                            ),
                          ),
                          itemBuilder: (context, index) {
                            final peer = candidates[index];
                            final selected = _selectedIds.contains(peer.peerId);
                            return ExteraSettingsRow(
                              palette: p,
                              fontFamily: ff,
                              leading: PeerAvatar(
                                size: 36,
                                colorIndex: peer.colorIndex,
                                initials: peer.initials,
                                store: widget.store,
                                peerId: peer.peerId,
                                hasAvatar: peer.hasAvatar,
                                avatarCorners: cfg.avatarCorners,
                              ),
                              title: peer.name,
                              subtitle: peer.username.isNotEmpty
                                  ? '@${peer.username}'
                                  : null,
                              trailing: AnimatedContainer(
                                duration: const Duration(milliseconds: 120),
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? p.accent
                                      : Colors.transparent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selected
                                        ? p.accent
                                        : p.textMuted.withValues(alpha: 0.55),
                                    width: 1.6,
                                  ),
                                ),
                                child: selected
                                    ? const Center(
                                        child: SolarIcon(
                                          'check',
                                          size: 13,
                                          color: Colors.white,
                                        ),
                                      )
                                    : null,
                              ),
                              onTap: () => _togglePeer(peer),
                            );
                          },
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Row(
                  children: <Widget>[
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
                        label: _selectedIds.isNotEmpty
                            ? 'Save (${_selectedIds.length})'
                            : 'Save',
                        onTap: _save,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
