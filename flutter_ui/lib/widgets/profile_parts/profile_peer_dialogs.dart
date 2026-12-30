part of '../profile_modal.dart';

Future<void> showAutoDeleteTtlDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required int currentTtl,
}) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  const options = <({int value, String label})>[
    (value: 0, label: 'Off'),
    (value: 86400, label: '1 day'),
    (value: 604800, label: '1 week'),
    (value: 2592000, label: '1 month'),
    (value: 7776000, label: '3 months'),
    (value: 15552000, label: '6 months'),
    (value: 31536000, label: '1 year'),
  ];
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Auto-Delete Messages',
      width: 350,
      maxHeight: 480,
      fontFamily: ff,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
        child: ExteraSectionCard(
          palette: p,
          margin: EdgeInsets.zero,
          radius: cfg.sectionRadius,
          dividerIndent: 48,
          children: <Widget>[
            for (final opt in options)
              ExteraSettingsRow(
                palette: p,
                fontFamily: ff,
                icon: 'autodelete',
                iconColor: opt.value == currentTtl ? p.accent : p.iconSecondary,
                title: opt.label,
                trailing: opt.value == currentTtl
                    ? SolarIcon('check', size: 17, color: p.accent)
                    : null,
                onTap: () {
                  store.updateChatAdmin(
                    peerId,
                    'set_history_ttl',
                    extra: <String, dynamic>{'period': opt.value},
                  );
                  store.showToast(
                    opt.value == 0
                        ? 'Auto-delete disabled'
                        : 'Auto-delete set to ${opt.label}',
                  );
                  Navigator.of(ctx).pop();
                },
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showAddPeerToFolderDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
}) {
  store.loadFoldersDetail();
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final folders = store.foldersDetail;
        return ExteraDialogShell(
          palette: p,
          config: cfg,
          fontFamily: ff,
          title: 'Add to Folder',
          width: 360,
          maxHeight: 460,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 10),
                if (folders.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SolarIcon('folder', size: 32, color: p.iconSecondary),
                        const SizedBox(height: 8),
                        Text(
                          'No custom folders yet',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.0,
                            fontFamily: ff,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Manage Folders',
                          onTap: () {
                            Navigator.of(dialogCtx).pop();
                            showExteraSettingsModal(
                              context,
                              store,
                              initialPage: 'folders',
                            );
                          },
                        ),
                      ],
                    ),
                  )
                else
                  Flexible(
                    child: SingleChildScrollView(
                      child: ExteraSectionCard(
                        palette: p,
                        radius: cfg.sectionRadius,
                        dividerIndent: 48.0,
                        children: <Widget>[
                          for (final f in folders)
                            Builder(
                              builder: (_) {
                                final included =
                                    f.includePeerIds.contains(peerId);
                                return ExteraSettingsRow(
                                  palette: p,
                                  fontFamily: ff,
                                  icon: f.icon.startsWith('filter_')
                                      ? f.icon
                                      : 'folder',
                                  iconColor:
                                      included ? p.accent : p.iconSecondary,
                                  title: f.title,
                                  trailing: SolarIcon(
                                    included ? 'check_circle' : 'add',
                                    size: 18,
                                    color:
                                        included ? p.accent : p.iconSecondary,
                                  ),
                                  onTap: () {
                                    final nextInc =
                                        List<int>.from(f.includePeerIds);
                                    final nextExc =
                                        List<int>.from(f.excludePeerIds);
                                    if (included) {
                                      nextInc.remove(peerId);
                                    } else {
                                      if (!nextInc.contains(peerId)) {
                                        nextInc.add(peerId);
                                      }
                                      nextExc.remove(peerId);
                                    }
                                    store.bridge.saveFolder(<String, dynamic>{
                                      'id': f.id,
                                      'title': f.title,
                                      'icon': f.iconEmoji.isNotEmpty
                                          ? f.iconEmoji
                                          : f.icon,
                                      'contacts': f.contacts,
                                      'nonContacts': f.nonContacts,
                                      'groups': f.groups,
                                      'channels': f.channels,
                                      'bots': f.bots,
                                      'excludeMuted': f.excludeMuted,
                                      'excludeRead': f.excludeRead,
                                      'excludeArchived': f.excludeArchived,
                                      'includePeerIds': nextInc
                                          .map((id) => '$id')
                                          .toList(growable: false),
                                      'excludePeerIds': nextExc
                                          .map((id) => '$id')
                                          .toList(growable: false),
                                    });
                                    store.loadFoldersDetail();
                                    store.showToast(
                                      included
                                          ? 'Removed from "${f.title}"'
                                          : 'Added to "${f.title}"',
                                    );
                                  },
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: ff,
                  label: 'Done',
                  onTap: () => Navigator.of(dialogCtx).pop(),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Future<void> showReportPeerDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ReportPeerDialog(
      store: store,
      peerId: peerId,
      title: title,
    ),
  );
}

class _ReportPeerDialog extends StatefulWidget {
  const _ReportPeerDialog({
    required this.store,
    required this.peerId,
    required this.title,
  });

  final ChatStore store;
  final int peerId;
  final String title;

  @override
  State<_ReportPeerDialog> createState() => _ReportPeerDialogState();
}

class _ReportPeerDialogState extends State<_ReportPeerDialog> {
  static const List<String> _reasons = <String>[
    'Spam',
    'Violence',
    'Pornography',
    'Child Abuse',
    'Copyright',
    'Fake',
    'Other',
  ];

  final TextEditingController _noteCtrl = TextEditingController();
  StreamSubscription<dynamic>? _sub;
  Timer? _timeoutTimer;
  String _selectedReason = _reasons.first;
  List<Map<String, String>> _serverOptions = const <Map<String, String>>[];
  String _selectedOptionHex = '';
  String? _stepTitle;
  bool _commentStep = false;
  bool _commentRequired = false;
  bool _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _sub = widget.store.bridge.jsonStream.listen((event) {
      if (!mounted || event.kind != 'report_result') {
        return;
      }
      final payload = event.payload;
      final kind = payload['kind']?.toString() ?? '';
      if (kind != 'peer' ||
          parseUint64Id(payload['peerId']) != widget.peerId) {
        return;
      }
      _timeoutTimer?.cancel();
      if (payload['ok'] != true) {
        final err = payload['error']?.toString().trim() ?? '';
        setState(() {
          _submitting = false;
          _errorText = err.isNotEmpty ? err : 'Failed to submit report';
        });
        return;
      }
      if (payload['done'] == true) {
        Navigator.of(context).pop();
        widget.store.showToast('Report submitted');
        return;
      }
      final rawOptions = payload['options'];
      if (rawOptions is List && rawOptions.isNotEmpty) {
        final parsed = <Map<String, String>>[];
        for (final entry in rawOptions) {
          if (entry is Map) {
            final text = entry['text']?.toString() ?? '';
            final hex = entry['optionHex']?.toString() ?? '';
            if (text.isNotEmpty && hex.isNotEmpty) {
              parsed.add(<String, String>{'text': text, 'optionHex': hex});
            }
          }
        }
        if (parsed.isNotEmpty) {
          final title = payload['title']?.toString().trim() ?? '';
          setState(() {
            _submitting = false;
            _serverOptions = parsed;
            _selectedOptionHex = parsed.first['optionHex']!;
            _stepTitle = title.isNotEmpty ? title : null;
            _commentStep = false;
            _commentRequired = false;
            _errorText = null;
          });
          return;
        }
      }
      if (payload['commentRequired'] == true ||
          payload['commentOptional'] == true) {
        final title = payload['title']?.toString().trim() ?? '';
        final optionHex = payload['optionHex']?.toString().trim() ?? '';
        setState(() {
          _submitting = false;
          if (optionHex.isNotEmpty) {
            _selectedOptionHex = optionHex;
          }
          _commentStep = true;
          _commentRequired = payload['commentRequired'] == true;
          _stepTitle = title.isNotEmpty ? title : null;
          _errorText = null;
        });
        return;
      }
      setState(() {
        _submitting = false;
        _errorText = 'Report was not accepted';
      });
    });
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    _sub?.cancel();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (_submitting) {
      return;
    }
    final note = _noteCtrl.text.trim();
    if (_commentStep && _commentRequired && note.isEmpty) {
      setState(() => _errorText = 'Please enter details to submit this report');
      return;
    }
    final isServerStep = _serverOptions.isNotEmpty || _commentStep;
    final optionHex = isServerStep ? _selectedOptionHex : '';
    final comment = isServerStep
        ? note
        : (note.isEmpty ? _selectedReason : '$_selectedReason: $note');
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(const Duration(seconds: 15), () {
      if (mounted && _submitting) {
        setState(() {
          _submitting = false;
          _errorText = 'Report request timed out';
        });
      }
    });
    widget.store.bridge.messageExtraAction(<String, dynamic>{
      'action': 'report_content',
      'kind': 'peer',
      'peerId': '${widget.peerId}',
      'msgId': 0,
      'storyId': 0,
      'option': optionHex,
      'comment': comment,
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final showServerOptions = _serverOptions.isNotEmpty && !_commentStep;

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      fontFamily: ff,
      title: _stepTitle ?? 'Report ${widget.title}',
      width: 390,
      maxHeight: 540,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (!_commentStep)
              ExteraSectionCard(
                palette: p,
                radius: cfg.sectionRadius,
                dividerIndent: 16.0,
                children: showServerOptions
                    ? <Widget>[
                        for (final opt in _serverOptions)
                          ExteraSettingsRow(
                            palette: p,
                            fontFamily: ff,
                            title: opt['text']!,
                            trailing: _selectedOptionHex == opt['optionHex']
                                ? SolarIcon(
                                    'check_circle',
                                    size: 18,
                                    color: p.accent,
                                  )
                                : null,
                            onTap: _submitting
                                ? null
                                : () => setState(
                                      () => _selectedOptionHex =
                                          opt['optionHex']!,
                                    ),
                          ),
                      ]
                    : <Widget>[
                        for (final reason in _reasons)
                          ExteraSettingsRow(
                            palette: p,
                            fontFamily: ff,
                            title: reason,
                            trailing: _selectedReason == reason
                                ? SolarIcon(
                                    'check_circle',
                                    size: 18,
                                    color: p.accent,
                                  )
                                : null,
                            onTap: _submitting
                                ? null
                                : () =>
                                    setState(() => _selectedReason = reason),
                          ),
                      ],
              ),
            if (!_commentStep) const SizedBox(height: 10),
            ExteraTextField(
              controller: _noteCtrl,
              palette: p,
              fontFamily: ff,
              labelText: _commentStep && _commentRequired
                  ? 'Additional details (required)'
                  : 'Additional details (optional)',
              hintText: 'Describe the issue...',
            ),
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: TextStyle(
                  color: p.danger,
                  fontSize: 12.5,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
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
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: _submitting
                        ? 'Sending...'
                        : (showServerOptions ? 'Next' : 'Report'),
                    danger: true,
                    onTap: _submitting ? null : _submit,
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

Future<void> showSearchMembersDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _SearchMembersDialog(
      store: store,
      peerId: peerId,
      title: title,
    ),
  );
}

class _SearchMembersDialog extends StatefulWidget {
  const _SearchMembersDialog({
    required this.store,
    required this.peerId,
    required this.title,
  });

  final ChatStore store;
  final int peerId;
  final String title;

  @override
  State<_SearchMembersDialog> createState() => _SearchMembersDialogState();
}

class _SearchMembersDialogState extends State<_SearchMembersDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.store.loadChatParticipants(widget.peerId, 'recent');
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Search Members',
      width: 410,
      maxHeight: 540,
      fontFamily: ff,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: ExteraTextField(
              controller: _searchCtrl,
              palette: p,
              fontFamily: ff,
              labelText: 'Search in ${widget.title}',
              prefixIcon: 'search',
              onChanged: (v) {
                setState(() => _query = v);
                store.loadChatParticipants(
                  widget.peerId,
                  'recent',
                  query: v.trim(),
                );
              },
            ),
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: store,
              builder: (context, _) {
                final q = _query.trim().toLowerCase();
                final all = store.chatParticipantsFor(widget.peerId, 'recent');
                final filtered = q.isEmpty
                    ? all
                    : all
                        .where((m) =>
                            m.name.toLowerCase().contains(q) ||
                            m.username.toLowerCase().contains(q))
                        .toList(growable: false);
                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      'No matching members',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.0,
                        fontFamily: ff,
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: filtered.length,
                  itemBuilder: (context, i) {
                    final member = filtered[i];
                    return _ProfileMemberRow(
                      store: store,
                      palette: p,
                      member: member,
                      avatarCorners: cfg.avatarCorners,
                      fontFamily: ff,
                      onTap: () {
                        Navigator.of(context).pop();
                        showPeerProfileModal(
                          context,
                          store,
                          peerId: member.peerId,
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showChangeUsernameDialog(
  BuildContext context,
  ChatStore store,
) {
  final current = store.session.selfUsername.replaceFirst(RegExp(r'^@+'), '');
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ChangeUsernameDialog(
      store: store,
      initialUsername: current,
    ),
  );
}

class _ChangeUsernameDialog extends StatefulWidget {
  const _ChangeUsernameDialog({
    required this.store,
    required this.initialUsername,
  });

  final ChatStore store;
  final String initialUsername;

  @override
  State<_ChangeUsernameDialog> createState() => _ChangeUsernameDialogState();
}

class _ChangeUsernameDialogState extends State<_ChangeUsernameDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialUsername);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final clean = _ctrl.text.trim().replaceFirst(RegExp(r'^@+'), '');
    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Change Username',
      width: 390,
      maxHeight: 330,
      fontFamily: ff,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _ctrl,
              palette: p,
              fontFamily: ff,
              labelText: 'Username',
              hintText: 'username',
              prefixIcon: 'profile',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Text(
              clean.isEmpty
                  ? 'Leave empty to remove your public username.'
                  : 'Public link: https://t.me/$clean',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.2,
                fontFamily: ff,
              ),
            ),
            const SizedBox(height: 16),
            Row(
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
                    icon: 'check',
                    label: 'Save',
                    onTap: () {
                      final s = store.session;
                      final firstName = s.selfFirstName.isNotEmpty
                          ? s.selfFirstName
                          : s.selfName;
                      store.updateProfile(
                        firstName: firstName,
                        lastName: s.selfLastName,
                        bio: s.selfBio,
                        username: clean,
                      );
                      store.showToast('Username updated');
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

Future<void> showChangeProfileColorDialog(
  BuildContext context,
  ChatStore store,
) {
  store.loadPeerColors();
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final selfProf = store.selfProfile;
  var selectedIdx = selfProf != null && selfProf.profileColorIndex >= 0
      ? selfProf.profileColorIndex
      : store.peerColorsPalette.selfProfileColorIndex;

  Color entryColor(PeerColorEntry e) {
    final list = p.isDark && e.darkColors.isNotEmpty
        ? e.darkColors
        : (e.colors.isNotEmpty
            ? e.colors
            : (e.bgColors.isNotEmpty ? e.bgColors : e.palette));
    final rgb = list.isNotEmpty ? list.first : null;
    return rgb != null && rgb != 0
        ? (rgb <= 0xFFFFFF ? Color(0xFF000000 | rgb) : Color(rgb))
        : ExteraTokens.peerColor(e.index);
  }

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final entries = store.peerColorsPalette.profileColors;
          final swatches = entries.isNotEmpty
              ? entries
                  .map((e) => (index: e.index, color: entryColor(e)))
                  .toList(growable: false)
              : List<({int index, Color color})>.generate(
                  ExteraTokens.peerColors.length,
                  (i) => (index: i, color: ExteraTokens.peerColor(i)),
                );
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            title: 'Profile Color',
            width: 380,
            maxHeight: 420,
            fontFamily: ff,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      for (final sw in swatches)
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () =>
                                setModalState(() => selectedIdx = sw.index),
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: sw.color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selectedIdx == sw.index
                                      ? Colors.white
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: selectedIdx == sw.index
                                  ? const SolarIcon(
                                      'check',
                                      size: 18,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Reset',
                          onTap: () {
                            store.updatePeerColor(-1, isProfile: true);
                            store.showToast('Profile color reset');
                            Navigator.of(ctx).pop();
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ExteraPrimaryButton(
                          palette: p,
                          fontFamily: ff,
                          icon: 'check',
                          label: 'Apply',
                          onTap: () {
                            store.updatePeerColor(selectedIdx, isProfile: true);
                            store.showToast('Profile color updated');
                            Navigator.of(ctx).pop();
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

Future<void> confirmAndDeleteMyMessages(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String title,
}) async {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final ok = await showExteraConfirmDialog(
    context,
    palette: p,
    config: cfg,
    title: 'Delete My Messages',
    message: 'Delete all messages you sent in "$title"?',
    confirmLabel: 'Delete',
    destructive: true,
    fontFamily: ff,
  );
  if (!ok) {
    return;
  }
  store.deleteOwnMessages(peerId);
}
