part of '../chat_admin_modal.dart';

class _DiscussionCandidate {
  const _DiscussionCandidate({
    required this.peerId,
    required this.title,
    required this.username,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    required this.isForum,
    required this.isMegagroup,
    required this.membersCount,
  });

  final int peerId;
  final String title;
  final String username;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isForum;
  final bool isMegagroup;
  final int membersCount;
}

class _DiscussionGroupPickerDialog extends StatefulWidget {
  const _DiscussionGroupPickerDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.channelPeerId,
    required this.currentDiscussionPeerId,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final int channelPeerId;
  final int currentDiscussionPeerId;

  @override
  State<_DiscussionGroupPickerDialog> createState() =>
      _DiscussionGroupPickerDialogState();
}

class _DiscussionGroupPickerDialogState
    extends State<_DiscussionGroupPickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  final List<_DiscussionCandidate> _remoteCandidates =
      <_DiscussionCandidate>[];
  StreamSubscription<BridgeJsonEvent>? _sub;
  Timer? _debounce;
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _sub = widget.store.bridge.jsonStream.listen((event) {
      if (event.kind != 'linked_dialog_candidates' || !mounted) {
        return;
      }
      final evPeerId = parseUint64Id(event.payload['peerId']);
      if (evPeerId != 0 && evPeerId != widget.channelPeerId) {
        return;
      }
      final raw = event.payload['groups'] as List<dynamic>? ?? const [];
      final err = event.payload['error'] as String? ?? '';
      final parsed = <_DiscussionCandidate>[];
      for (final item in raw.whereType<Map<String, dynamic>>()) {
        final pid = parseUint64Id(item['peerId']);
        if (pid == 0 || pid == widget.channelPeerId) {
          continue;
        }
        parsed.add(
          _DiscussionCandidate(
            peerId: pid,
            title: item['title'] as String? ?? 'Group #$pid',
            username: item['username'] as String? ?? '',
            colorIndex: (item['colorIndex'] as num?)?.toInt() ?? 0,
            initials: item['initials'] as String? ?? '?',
            hasAvatar: item['hasAvatar'] as bool? ?? false,
            isForum: item['isForum'] as bool? ?? false,
            isMegagroup: item['isMegagroup'] as bool? ?? false,
            membersCount: (item['membersCount'] as num?)?.toInt() ?? 0,
          ),
        );
      }
      setState(() {
        _loading = false;
        _error = err;
        _remoteCandidates
          ..clear()
          ..addAll(parsed);
      });
    });
    _requestCandidates('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _sub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _requestCandidates(String query) {
    widget.store.updateChatAdmin(
      widget.channelPeerId,
      'search_dialogs_for_linked',
      extra: <String, dynamic>{'query': query.trim()},
    );
  }

  void _onQueryChanged(String raw) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      if (mounted) {
        _requestCandidates(raw);
      }
    });
  }

  List<_DiscussionCandidate> _mergedCandidates() {
    final q = _searchCtrl.text.trim().toLowerCase();
    final byId = <int, _DiscussionCandidate>{};

    for (final c in _remoteCandidates) {
      byId[c.peerId] = c;
    }

    for (final d in widget.store.dialogs) {
      if (d.peerId == 0 || d.peerId == widget.channelPeerId) {
        continue;
      }
      if (d.peerKind != 'group' && !d.isForum) {
        continue;
      }
      byId.putIfAbsent(
        d.peerId,
        () => _DiscussionCandidate(
          peerId: d.peerId,
          title: d.title,
          username: widget.store.profileFor(d.peerId)?.username ?? '',
          colorIndex: d.colorIndex,
          initials: d.initials,
          hasAvatar: d.hasAvatar,
          isForum: d.isForum,
          isMegagroup: d.isForum,
          membersCount: widget.store.profileFor(d.peerId)?.membersCount ?? -1,
        ),
      );
    }

    final list = byId.values.where((c) {
      if (q.isEmpty) {
        return true;
      }
      return c.title.toLowerCase().contains(q) ||
          c.username.toLowerCase().contains(q);
    }).toList();

    list.sort((a, b) {
      final aLinked = a.peerId == widget.currentDiscussionPeerId;
      final bLinked = b.peerId == widget.currentDiscussionPeerId;
      if (aLinked != bLinked) {
        return aLinked ? -1 : 1;
      }
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final groups = _mergedCandidates();
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Link Discussion Group',
      fontFamily: widget.fontFamily,
      width: 440,
      maxHeight: 560,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: ExteraSearchBar(
              controller: _searchCtrl,
              palette: p,
              fontFamily: widget.fontFamily,
              hintText: 'Search groups & forums',
              onChanged: _onQueryChanged,
              onClear: () => _onQueryChanged(''),
            ),
          ),
          if (widget.currentDiscussionPeerId != 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: ExteraDangerButton(
                palette: p,
                fontFamily: widget.fontFamily,
                height: 38,
                label: 'Unlink Current Group',
                icon: 'delete',
                onTap: () => Navigator.of(context).pop(0),
              ),
            ),
          Expanded(
            child: _loading && groups.isEmpty
                ? Center(
                    child: ExteraM3Loader(
                      color: p.accent,
                      size: 28,
                      enabled: widget.config.newLoadingStyle,
                    ),
                  )
                : groups.isEmpty
                    ? _AdminEmptyState(
                        palette: p,
                        icon: 'group',
                        message: _error.isNotEmpty
                            ? 'Could not load groups ($_error).'
                            : 'No eligible groups or forums found.',
                        fontFamily: widget.fontFamily,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                        itemCount: groups.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, idx) {
                          final g = groups[idx];
                          final isLinked =
                              g.peerId == widget.currentDiscussionPeerId;
                          final subtitleParts = <String>[
                            if (g.isForum)
                              'Forum'
                            else if (g.isMegagroup)
                              'Supergroup'
                            else
                              'Group',
                            if (g.username.isNotEmpty) '@${g.username}',
                            if (g.membersCount > 0)
                              '${formatGroupedInt(g.membersCount)} members',
                          ];
                          return MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => Navigator.of(context).pop(g.peerId),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      isLinked ? p.accentSoft : p.settingsCard,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    PeerAvatar(
                                      size: 36,
                                      colorIndex: g.colorIndex,
                                      initials: g.initials,
                                      avatarCorners:
                                          widget.config.avatarCorners,
                                      store: widget.store,
                                      peerId: g.peerId,
                                      hasAvatar: g.hasAvatar,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            g.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 13.6,
                                              fontWeight: FontWeight.w500,
                                              fontFamily: widget.fontFamily,
                                            ),
                                          ),
                                          if (subtitleParts.isNotEmpty)
                                            Text(
                                              subtitleParts.join(' · '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 11.8,
                                                fontFamily: widget.fontFamily,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (isLinked)
                                      SolarIcon(
                                        'check',
                                        size: 16,
                                        color: p.accent,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _AddMembersCandidate {
  const _AddMembersCandidate({
    required this.peerId,
    required this.name,
    required this.username,
    required this.subtitle,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
  });

  final int peerId;
  final String name;
  final String username;
  final String subtitle;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
}

class _AddMembersDialog extends StatefulWidget {
  const _AddMembersDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.existingMemberIds,
    required this.isChannel,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final Set<int> existingMemberIds;
  final bool isChannel;

  @override
  State<_AddMembersDialog> createState() => _AddMembersDialogState();
}

class _AddMembersDialogState extends State<_AddMembersDialog> {
  final TextEditingController _search = TextEditingController();
  final Set<int> _selectedIds = <int>{};
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_AddMembersCandidate> _buildCandidates() {
    final byId = <int, _AddMembersCandidate>{};
    final selfId = widget.store.session.selfId;

    for (final c in widget.store.contacts) {
      if (c.peerId == 0 || c.peerId == selfId) {
        continue;
      }
      byId[c.peerId] = _AddMembersCandidate(
        peerId: c.peerId,
        name: c.name,
        username: c.username,
        subtitle: c.username.isNotEmpty
            ? '@${c.username}'
            : (c.onlineText.isNotEmpty ? c.onlineText : ''),
        colorIndex: c.colorIndex,
        initials: c.initials,
        hasAvatar: c.hasAvatar,
      );
    }

    for (final d in widget.store.dialogs) {
      if (d.peerId == 0 || d.peerId == selfId) {
        continue;
      }
      if (d.peerKind != 'user' && (widget.isChannel || d.peerKind != 'bot')) {
        continue;
      }
      final profile = widget.store.profileFor(d.peerId);
      final username = profile?.username ?? '';
      byId.putIfAbsent(
        d.peerId,
        () => _AddMembersCandidate(
          peerId: d.peerId,
          name: d.title,
          username: username,
          subtitle: username.isNotEmpty ? '@$username' : '',
          colorIndex: d.colorIndex,
          initials: d.initials,
          hasAvatar: d.hasAvatar,
        ),
      );
    }

    final q = _query.trim().toLowerCase();
    final items = byId.values.where((c) {
      if (q.isEmpty) {
        return true;
      }
      return c.name.toLowerCase().contains(q) ||
          c.username.toLowerCase().contains(q);
    }).toList();

    items.sort((a, b) {
      final aExisting = widget.existingMemberIds.contains(a.peerId);
      final bExisting = widget.existingMemberIds.contains(b.peerId);
      if (aExisting != bExisting) {
        return aExisting ? 1 : -1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final candidates = _buildCandidates();
        return ExteraDialogShell(
          palette: p,
          config: widget.config,
          title: widget.isChannel ? 'Add Subscribers' : 'Add Members',
          fontFamily: widget.fontFamily,
          width: 440,
          maxHeight: 560,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: ExteraSearchBar(
                  controller: _search,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  hintText: 'Search contacts & chats',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Expanded(
                child: candidates.isEmpty
                    ? _AdminEmptyState(
                        palette: p,
                        icon: 'contacts',
                        message: 'No matching users found.',
                        fontFamily: widget.fontFamily,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                        itemCount: candidates.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final c = candidates[index];
                          final alreadyInChat =
                              widget.existingMemberIds.contains(c.peerId);
                          final selected = _selectedIds.contains(c.peerId);
                          return Opacity(
                            opacity: alreadyInChat ? 0.55 : 1.0,
                            child: ExteraSettingsRow(
                              palette: p,
                              fontFamily: widget.fontFamily,
                              minHeight: 54,
                              leading: PeerAvatar(
                                size: 36,
                                colorIndex: c.colorIndex,
                                initials: c.initials,
                                avatarCorners: widget.config.avatarCorners,
                                store: widget.store,
                                peerId: c.peerId,
                                hasAvatar: c.hasAvatar,
                              ),
                              title: c.name.isNotEmpty
                                  ? c.name
                                  : 'User ${c.peerId}',
                              subtitle: alreadyInChat
                                  ? 'Already in chat'
                                  : (c.subtitle.isNotEmpty ? c.subtitle : null),
                              trailing: alreadyInChat
                                  ? null
                                  : (selected
                                      ? SolarIcon(
                                          'check_circle',
                                          size: 20,
                                          color: p.accent,
                                        )
                                      : Container(
                                          width: 18,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: p.iconSecondary
                                                  .withValues(alpha: 0.6),
                                              width: 1.5,
                                            ),
                                          ),
                                        )),
                              onTap: alreadyInChat
                                  ? null
                                  : () => setState(() {
                                        if (selected) {
                                          _selectedIds.remove(c.peerId);
                                        } else {
                                          _selectedIds.add(c.peerId);
                                        }
                                      }),
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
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
                        icon: 'add',
                        label: _selectedIds.isEmpty
                            ? 'Add'
                            : 'Add (${formatGroupedInt(_selectedIds.length)})',
                        onTap: _selectedIds.isEmpty
                            ? null
                            : () => Navigator.of(context)
                                .pop(_selectedIds.toList(growable: false)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ContactPickDialog extends StatefulWidget {
  const _ContactPickDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.title,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String title;

  @override
  State<_ContactPickDialog> createState() => _ContactPickDialogState();
}

class _ContactPickDialogState extends State<_ContactPickDialog> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final q = _query.trim().toLowerCase();
        final contacts = widget.store.contacts.where((c) {
          if (q.isEmpty) return true;
          return c.name.toLowerCase().contains(q) ||
              c.username.toLowerCase().contains(q);
        }).toList(growable: false);
        return ExteraDialogShell(
          palette: p,
          config: widget.config,
          title: widget.title,
          fontFamily: widget.fontFamily,
          width: 420,
          maxHeight: 520,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: ExteraSearchBar(
                  controller: _search,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  hintText: 'Search contacts',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Expanded(
                child: contacts.isEmpty
                    ? _AdminEmptyState(
                        palette: p,
                        icon: 'contacts',
                        message: 'No matching contacts.',
                        fontFamily: widget.fontFamily,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                        itemCount: contacts.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final c = contacts[index];
                          return ExteraSettingsRow(
                            palette: p,
                            fontFamily: widget.fontFamily,
                            minHeight: 54,
                            leading: PeerAvatar(
                              size: 36,
                              colorIndex: c.colorIndex,
                              initials: c.initials,
                              avatarCorners: widget.config.avatarCorners,
                              store: widget.store,
                              peerId: c.peerId,
                              hasAvatar: c.hasAvatar,
                            ),
                            title: c.name,
                            subtitle: c.username.isNotEmpty
                                ? '@${c.username}'
                                : (c.onlineText.isNotEmpty
                                    ? c.onlineText
                                    : null),
                            onTap: () => Navigator.of(context).pop(c),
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
