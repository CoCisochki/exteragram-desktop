part of 'story_composer_modal.dart';

class _CloseFriendEntry {
  const _CloseFriendEntry({
    required this.peerId,
    required this.name,
    required this.username,
    required this.initials,
    required this.colorIndex,
    required this.hasAvatar,
  });

  factory _CloseFriendEntry.fromJson(Map<String, dynamic> j) =>
      _CloseFriendEntry(
        peerId: parseUint64Id(j['peerId']),
        name: j['name'] as String? ?? '',
        username: j['username'] as String? ?? '',
        initials: j['initials'] as String? ?? '?',
        colorIndex: (j['colorIndex'] as num?)?.toInt() ?? 0,
        hasAvatar: j['hasAvatar'] as bool? ?? false,
      );

  final int peerId;
  final String name;
  final String username;
  final String initials;
  final int colorIndex;
  final bool hasAvatar;
}

class _CloseFriendsPickerDialog extends StatefulWidget {
  const _CloseFriendsPickerDialog({required this.store});
  final ChatStore store;

  @override
  State<_CloseFriendsPickerDialog> createState() =>
      _CloseFriendsPickerDialogState();
}

class _CloseFriendsPickerDialogState extends State<_CloseFriendsPickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<int> _selected = <int>{};
  List<_CloseFriendEntry> _entries = const <_CloseFriendEntry>[];
  StreamSubscription<dynamic>? _sub;
  Timer? _loadTimer;
  bool _loading = true;
  bool _saving = false;
  String? _errorText;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      final next = _searchCtrl.text.trim().toLowerCase();
      if (next != _query) setState(() => _query = next);
    });
    _sub = widget.store.bridge.jsonStream.listen((event) {
      if (!mounted) return;
      if (event.kind == 'close_friends_list') {
        _loadTimer?.cancel();
        final raw = event.payload['users'] as List<dynamic>? ?? const [];
        final parsed = <_CloseFriendEntry>[];
        final picked = <int>{};
        for (final item in raw.whereType<Map<String, dynamic>>()) {
          final e = _CloseFriendEntry.fromJson(item);
          if (e.peerId == 0) continue;
          parsed.add(e);
          if (item['isCloseFriend'] as bool? ?? false) picked.add(e.peerId);
        }
        setState(() {
          _entries = parsed;
          _selected
            ..clear()
            ..addAll(picked);
          _loading = false;
          _errorText = null;
        });
      } else if (event.kind == 'wave4_action_result') {
        final action = event.payload['action'] as String? ?? '';
        if (_saving && action == 'save_close_friends') {
          if (event.payload['ok'] as bool? ?? false) {
            Navigator.of(context).pop();
          } else {
            setState(() => _saving = false);
          }
        } else if (_loading &&
            action == 'get_close_friends' &&
            !(event.payload['ok'] as bool? ?? false)) {
          _loadTimer?.cancel();
          final err = (event.payload['error'] as String?) ?? '';
          setState(() {
            _loading = false;
            _errorText =
                err.isNotEmpty ? err : 'Failed to load close friends.';
          });
        }
      }
    }, onError: (_) {
      _loadTimer?.cancel();
      if (mounted && _loading) {
        setState(() {
          _loading = false;
          _errorText = 'Failed to load close friends.';
        });
      }
    });
    final selfId = widget.store.session.selfId;
    if (selfId != 0) {
      _loadTimer = Timer(const Duration(seconds: 6), () {
        if (mounted && _loading) {
          setState(() {
            _loading = false;
            _errorText = 'Timed out loading close friends.';
          });
        }
      });
      widget.store.bridge.storyAction(
        selfId,
        1,
        jsonEncode(const <String, dynamic>{'op': 'get_close_friends'}),
      );
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    _sub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final selfId = widget.store.session.selfId;
    if (selfId == 0 || _saving) return;
    setState(() => _saving = true);
    widget.store.bridge.storyAction(
      selfId,
      1,
      jsonEncode(<String, dynamic>{
        'op': 'save_close_friends',
        'peerIds': _selected.map((id) => id.toString()).toList(growable: false),
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final filtered = _query.isEmpty
        ? _entries
        : _entries
            .where((e) =>
                e.name.toLowerCase().contains(_query) ||
                e.username.toLowerCase().contains(_query))
            .toList(growable: false);
    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Close Friends',
      width: 420,
      maxHeight: 540,
      fontFamily: fontFamily,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _searchCtrl,
              palette: p,
              fontFamily: fontFamily,
              hintText: 'Search contacts...',
            ),
            const SizedBox(height: 10),
            Flexible(
              child: _loading
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      child: Center(
                        child: ExteraM3Loader(
                          color: p.accent,
                          size: 26,
                          enabled: cfg.newLoadingStyle,
                        ),
                      ),
                    )
                  : filtered.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: Text(
                              _errorText ?? 'No contacts found.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _errorText != null
                                    ? p.danger
                                    : p.textSecondary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final e = filtered[i];
                            final on = _selected.contains(e.peerId);
                            return InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: _saving
                                  ? null
                                  : () => setState(() => on
                                      ? _selected.remove(e.peerId)
                                      : _selected.add(e.peerId)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 6,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    PeerAvatar(
                                      size: 36,
                                      colorIndex: e.colorIndex,
                                      initials: e.initials,
                                      store: widget.store,
                                      peerId: e.peerId,
                                      hasAvatar: e.hasAvatar,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            e.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w500,
                                              fontFamily: fontFamily,
                                            ),
                                          ),
                                          if (e.username.isNotEmpty)
                                            Text(
                                              '@${e.username}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 11.8,
                                                fontFamily: fontFamily,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: on
                                            ? p.accent
                                            : Colors.transparent,
                                        border: Border.all(
                                          color: on
                                              ? p.accent
                                              : p.textMuted
                                                  .withValues(alpha: 0.6),
                                          width: 1.5,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: on
                                          ? SolarIcon(
                                              'check',
                                              size: 13,
                                              color: p.onAccent,
                                            )
                                          : null,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Cancel',
                    onTap: _saving ? null : () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: _saving ? 'Saving...' : 'Save (${_selected.length})',
                    onTap: (_loading || _saving) ? null : _save,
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
