part of '../chat_admin_modal.dart';

class _AdminRightsDialog extends StatefulWidget {
  const _AdminRightsDialog({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.item,
    required this.admin,
    required this.isAlreadyAdmin,
    required this.initialRightsMask,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ChatParticipantItem item;
  final ChatAdminState admin;
  final bool isAlreadyAdmin;
  final int initialRightsMask;

  @override
  State<_AdminRightsDialog> createState() => _AdminRightsDialogState();
}

class _AdminRightsDialogState extends State<_AdminRightsDialog> {
  late final TextEditingController _rankCtrl;
  late int _mask;

  @override
  void initState() {
    super.initState();
    _rankCtrl = TextEditingController(text: widget.item.rank);
    _mask = widget.initialRightsMask;
  }

  @override
  void dispose() {
    _rankCtrl.dispose();
    super.dispose();
  }

  void _toggleBit(int bit, bool enabled) {
    setState(() {
      if (enabled) {
        _mask |= (1 << bit);
      } else {
        _mask &= ~(1 << bit);
      }
    });
  }

  List<_PermissionBitDef> _visibleDefs() {
    return _kAdminRightDefs.where((d) {
      if (d.channelOnly && !widget.admin.isChannel) {
        return false;
      }
      if (d.groupOnly && widget.admin.isChannel) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  void _grantAll() {
    var m = 0;
    for (final def in _visibleDefs()) {
      m |= (1 << def.bit);
    }
    setState(() => _mask = m);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final defs = _visibleDefs();

    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: widget.isAlreadyAdmin ? 'Admin Rights' : 'Promote to Admin',
      fontFamily: widget.fontFamily,
      width: 470,
      maxHeight: 650,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  widget.item.name.isNotEmpty
                      ? widget.item.name
                      : 'User ${widget.item.peerId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: widget.fontFamily,
                  ),
                ),
                const SizedBox(height: 8),
                ExteraTextField(
                  controller: _rankCtrl,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  labelText: 'Custom Title (Rank)',
                  hintText: 'e.g. Moderator (optional)',
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: <Widget>[
                Text(
                  'PERMISSIONS (${defs.length})',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: widget.fontFamily,
                  ),
                ),
                const Spacer(),
                _CompactActionPill(
                  palette: p,
                  label: 'All',
                  fontFamily: widget.fontFamily,
                  onTap: _grantAll,
                ),
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'Clear',
                  fontFamily: widget.fontFamily,
                  onTap: () => setState(() => _mask = 0),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 10),
              child: ExteraSectionCard(
                palette: p,
                dividerIndent: 16,
                children: defs.map((def) {
                  final enabled = (_mask & (1 << def.bit)) != 0;
                  return ExteraSettingsRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    title: def.label,
                    switchValue: enabled,
                    md3Controls: widget.config.md3Controls,
                    transitionMode: widget.config.transitionMode,
                    minHeight: 42,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    onSwitchChanged: (v) => _toggleBit(def.bit, v),
                  );
                }).toList(growable: false),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              children: <Widget>[
                if (widget.isAlreadyAdmin) ...<Widget>[
                  ExteraDangerButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Dismiss',
                    expanded: false,
                    onTap: () => Navigator.of(context).pop((
                      rightsMask: 0,
                      rank: '',
                      demote: true,
                    )),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: widget.isAlreadyAdmin ? 'Save' : 'Promote',
                    onTap: () => Navigator.of(context).pop((
                      rightsMask: _mask,
                      rank: _rankCtrl.text,
                      demote: false,
                    )),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberRestrictionsDialog extends StatefulWidget {
  const _MemberRestrictionsDialog({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.item,
    required this.initialRightsMask,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ChatParticipantItem item;
  final int initialRightsMask;

  @override
  State<_MemberRestrictionsDialog> createState() =>
      _MemberRestrictionsDialogState();
}

class _MemberRestrictionsDialogState extends State<_MemberRestrictionsDialog> {
  static const List<({int seconds, String label})> _durations =
      <({int seconds, String label})>[
    (seconds: 3600, label: '1h'),
    (seconds: 86400, label: '1d'),
    (seconds: 604800, label: '1w'),
    (seconds: 0, label: 'Forever'),
  ];

  late int _mask;
  int _durationSec = 86400;

  @override
  void initState() {
    super.initState();
    _mask = widget.initialRightsMask;
  }

  void _toggleBit(int bit, bool allowed) {
    setState(() {
      if (allowed) {
        _mask &= ~(1 << bit);
      } else {
        _mask |= (1 << bit);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Restrict ${widget.item.name}',
      fontFamily: widget.fontFamily,
      width: 460,
      maxHeight: 620,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Duration',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                  ),
                ),
                const SizedBox(height: 6),
                ExteraPillSelector<int>(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  options: _durations
                      .map((d) => (value: d.seconds, label: d.label))
                      .toList(growable: false),
                  value: _durationSec,
                  onChanged: (v) => setState(() => _durationSec = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Text(
                      'RESTRICTIONS (${_kMemberRestrictionDefs.length})',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                    const Spacer(),
                    _CompactActionPill(
                      palette: p,
                      label: 'Allow All',
                      fontFamily: widget.fontFamily,
                      onTap: () => setState(() => _mask = 0),
                    ),
                    const SizedBox(width: 6),
                    _CompactActionPill(
                      palette: p,
                      label: 'Restrict All',
                      danger: true,
                      fontFamily: widget.fontFamily,
                      onTap: () {
                        var m = 0;
                        for (final def in _kMemberRestrictionDefs) {
                          m |= (1 << def.bit);
                        }
                        setState(() => _mask = m);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 10),
              child: ExteraSectionCard(
                palette: p,
                dividerIndent: 16,
                children: _kMemberRestrictionDefs.map((def) {
                  final allowed = (_mask & (1 << def.bit)) == 0;
                  return ExteraSettingsRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    title: def.label,
                    switchValue: allowed,
                    md3Controls: widget.config.md3Controls,
                    transitionMode: widget.config.transitionMode,
                    minHeight: 42,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    onSwitchChanged: (v) => _toggleBit(def.bit, v),
                  );
                }).toList(growable: false),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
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
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Apply Restrictions',
                    onTap: () {
                      final nowSec =
                          DateTime.now().millisecondsSinceEpoch ~/ 1000;
                      final untilDate =
                          _durationSec == 0 ? 0 : nowSec + _durationSec;
                      Navigator.of(context).pop((
                        rightsMask: _mask,
                        untilDate: untilDate,
                      ));
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InviteLinkEditorDialog extends StatefulWidget {
  const _InviteLinkEditorDialog({
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.existing,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final InviteLinkItem? existing;

  @override
  State<_InviteLinkEditorDialog> createState() =>
      _InviteLinkEditorDialogState();
}

class _InviteLinkEditorDialogState extends State<_InviteLinkEditorDialog> {
  static const List<({int seconds, String label})> _expirePresets =
      <({int seconds, String label})>[
    (seconds: 3600, label: '1h'),
    (seconds: 86400, label: '1d'),
    (seconds: 604800, label: '7d'),
    (seconds: 0, label: 'Never'),
  ];

  static const List<int> _usagePresets = <int>[0, 1, 10, 50, 100];

  late final TextEditingController _labelCtrl;
  late final TextEditingController _usageLimitCtrl;
  int _expirePresetSec = 0;
  late bool _requestApproval;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _labelCtrl = TextEditingController(text: ex?.label ?? '');
    _usageLimitCtrl = TextEditingController(
      text: (ex != null && ex.usageLimit > 0) ? '${ex.usageLimit}' : '',
    );
    _requestApproval = ex?.requestApproval ?? false;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _usageLimitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final isEdit = widget.existing != null;
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: isEdit ? 'Edit Invite Link' : 'Create Invite Link',
      fontFamily: widget.fontFamily,
      width: 440,
      maxHeight: 500,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraTextField(
                controller: _labelCtrl,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'Link Name (Optional)',
                hintText: 'e.g. Website banner',
              ),
              const SizedBox(height: 14),
              Text(
                'Limit by Time',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                ),
              ),
              const SizedBox(height: 6),
              ExteraPillSelector<int>(
                palette: p,
                fontFamily: widget.fontFamily,
                options: _expirePresets
                    .map((e) => (value: e.seconds, label: e.label))
                    .toList(growable: false),
                value: _expirePresetSec,
                onChanged: (v) => setState(() => _expirePresetSec = v),
              ),
              const SizedBox(height: 14),
              ExteraTextField(
                controller: _usageLimitCtrl,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'Limit by Number of Users',
                hintText: 'Unlimited (leave empty or 0)',
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _usagePresets.map((count) {
                  final current = int.tryParse(_usageLimitCtrl.text.trim()) ?? 0;
                  final selected = current == count;
                  return _FilterChipPill(
                    palette: p,
                    label: count == 0 ? 'Unlimited' : '$count',
                    selected: selected,
                    fontFamily: widget.fontFamily,
                    onTap: () => setState(() {
                      _usageLimitCtrl.text = count == 0 ? '' : '$count';
                    }),
                  );
                }).toList(growable: false),
              ),
              const SizedBox(height: 12),
              ExteraSectionCard(
                palette: p,
                margin: EdgeInsets.zero,
                children: <Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    title: 'Request Admin Approval',
                    subtitle: 'Require admins to approve join requests',
                    switchValue: _requestApproval,
                    md3Controls: widget.config.md3Controls,
                    transitionMode: widget.config.transitionMode,
                    onSwitchChanged: (v) =>
                        setState(() => _requestApproval = v),
                  ),
                ],
              ),
              const SizedBox(height: 18),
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
                    child: ExteraPrimaryButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      label: isEdit ? 'Save' : 'Create',
                      onTap: () {
                        final nowSec =
                            DateTime.now().millisecondsSinceEpoch ~/ 1000;
                        final expireDate = _expirePresetSec == 0
                            ? 0
                            : nowSec + _expirePresetSec;
                        final usageLimit =
                            (int.tryParse(_usageLimitCtrl.text.trim()) ?? 0)
                                .clamp(0, 999999);
                        Navigator.of(context).pop((
                          label: _labelCtrl.text.trim(),
                          expireDate: expireDate,
                          usageLimit: usageLimit,
                          requestApproval: _requestApproval,
                        ));
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
