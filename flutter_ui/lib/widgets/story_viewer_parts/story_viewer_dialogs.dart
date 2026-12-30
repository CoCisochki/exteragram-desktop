part of '../story_viewer_dialog.dart';

Future<void> _showReportStoryDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required int storyId,
  required String storyLink,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ReportStoryDialog(
      store: store,
      peerId: peerId,
      storyId: storyId,
    ),
  );
}

class _ReportStoryDialog extends StatefulWidget {
  const _ReportStoryDialog({
    required this.store,
    required this.peerId,
    required this.storyId,
  });

  final ChatStore store;
  final int peerId;
  final int storyId;

  @override
  State<_ReportStoryDialog> createState() => _ReportStoryDialogState();
}

class _ReportStoryDialogState extends State<_ReportStoryDialog> {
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
      if (kind != 'story' ||
          parseUint64Id(payload['peerId']) != widget.peerId ||
          parseUint64Id(payload['storyId']) != widget.storyId) {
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
      'kind': 'story',
      'peerId': '${widget.peerId}',
      'msgId': 0,
      'storyId': widget.storyId,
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
      title: _stepTitle ?? 'Report Story',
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

class _StoryRepostDialog extends StatefulWidget {
  const _StoryRepostDialog({
    required this.store,
    required this.fromPeerId,
    required this.storyId,
    required this.peerName,
  });

  final ChatStore store;
  final int fromPeerId;
  final int storyId;
  final String peerName;

  static Future<void> show(
    BuildContext context,
    ChatStore store, {
    required int fromPeerId,
    required int storyId,
    required String peerName,
  }) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _StoryRepostDialog(
        store: store,
        fromPeerId: fromPeerId,
        storyId: storyId,
        peerName: peerName,
      ),
    );
  }

  @override
  State<_StoryRepostDialog> createState() => _StoryRepostDialogState();
}

class _StoryRepostDialogState extends State<_StoryRepostDialog> {
  final TextEditingController _captionCtrl = TextEditingController();
  String _privacy = 'everyone';
  int _period = 86400;
  bool _pinned = false;
  bool _submitting = false;
  String? _errorText;
  Map<String, dynamic>? _lastHandledResult;

  @override
  void initState() {
    super.initState();
    _lastHandledResult = widget.store.storySendResultNotifier.value;
    widget.store.storySendResultNotifier.addListener(_onResult);
  }

  @override
  void dispose() {
    widget.store.storySendResultNotifier.removeListener(_onResult);
    _captionCtrl.dispose();
    super.dispose();
  }

  void _onResult() {
    if (!mounted || !_submitting) {
      return;
    }
    final res = widget.store.storySendResultNotifier.value;
    if (res == null || identical(res, _lastHandledResult)) {
      return;
    }
    _lastHandledResult = res;
    final ok =
        (res['ok'] as bool? ?? false) || (res['success'] as bool? ?? false);
    if (ok) {
      widget.store.loadStories();
      widget.store.showToast('Story reposted');
      Navigator.of(context).pop();
      return;
    }
    final err = (res['error'] as String?) ??
        (res['message'] as String?) ??
        'Failed to repost story.';
    setState(() {
      _submitting = false;
      _errorText = err.isNotEmpty ? err : 'Failed to repost story.';
    });
  }

  void _submit() {
    if (_submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    widget.store.repostStory(
      widget.fromPeerId,
      widget.storyId,
      caption: _captionCtrl.text.trim(),
      privacyJson: '{"option":"$_privacy"}',
      periodSec: _period,
      pinned: _pinned,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
    final sourceLabel = widget.peerName.trim().isNotEmpty
        ? 'Repost story from ${widget.peerName.trim()}'
        : 'Repost story to your profile';

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Repost Story',
      width: 420,
      fontFamily: fontFamily,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              sourceLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.6,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _captionCtrl,
              palette: p,
              fontFamily: fontFamily,
              hintText: 'Add a caption (optional)',
              maxLines: 3,
              autofocus: true,
            ),
            const SizedBox(height: 12),
            Text(
              'Who can view this story',
              style: TextStyle(
                color: p.accent,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
            const SizedBox(height: 6),
            ExteraPillSelector<String>(
              palette: p,
              fontFamily: fontFamily,
              value: _privacy,
              onChanged: (v) => setState(() => _privacy = v),
              options: const <({String value, String label})>[
                (value: 'everyone', label: 'Everyone'),
                (value: 'contacts', label: 'Contacts'),
                (value: 'close_friends', label: 'Close'),
                (value: 'nobody', label: 'Nobody'),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Duration',
              style: TextStyle(
                color: p.accent,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
            const SizedBox(height: 6),
            ExteraPillSelector<int>(
              palette: p,
              fontFamily: fontFamily,
              value: _period,
              onChanged: (v) => setState(() => _period = v),
              options: const <({int value, String label})>[
                (value: 21600, label: '6h'),
                (value: 43200, label: '12h'),
                (value: 86400, label: '24h'),
                (value: 172800, label: '48h'),
              ],
            ),
            const SizedBox(height: 10),
            ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: cfg.sectionRadius,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'pin',
                  title: 'Pin to Profile',
                  subtitle: 'Keep visible on your profile after expiry',
                  switchValue: _pinned,
                  md3Controls: cfg.md3Controls,
                  transitionMode: cfg.transitionMode,
                  onSwitchChanged: (v) => setState(() => _pinned = v),
                ),
              ],
            ),
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: p.danger.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _errorText!,
                  style: TextStyle(
                    color: p.danger,
                    fontSize: 12.5,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Cancel',
                    height: 38,
                    onTap: _submitting ? null : () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'forward',
                    label: _submitting ? 'Reposting...' : 'Repost',
                    height: 38,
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

class _StoryViewsDialog extends StatefulWidget {
  const _StoryViewsDialog({
    required this.store,
    required this.peerId,
    required this.storyId,
    required this.onCloseParentViewer,
  });

  final ChatStore store;
  final int peerId;
  final int storyId;
  final VoidCallback onCloseParentViewer;

  static Future<void> show(
    BuildContext context,
    ChatStore store, {
    required int peerId,
    required int storyId,
    required VoidCallback onCloseParentViewer,
  }) {
    return showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _StoryViewsDialog(
        store: store,
        peerId: peerId,
        storyId: storyId,
        onCloseParentViewer: onCloseParentViewer,
      ),
    );
  }

  @override
  State<_StoryViewsDialog> createState() => _StoryViewsDialogState();
}

class _StoryViewsDialogState extends State<_StoryViewsDialog> {
  @override
  void initState() {
    super.initState();
    widget.store.loadStoryViews(widget.peerId, widget.storyId);
  }

  String _formatTime(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000);
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) {
      return 'Just now';
    }
    if (diff.inHours < 1) {
      return '${diff.inMinutes}m ago';
    }
    if (diff.inDays < 1) {
      return '${diff.inHours}h ago';
    }
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final cfg = store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final raw = store.storyViews;
        final data = (raw != null &&
                raw.peerId == widget.peerId &&
                raw.storyId == widget.storyId)
            ? raw
            : null;

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Story Views',
          width: 420,
          maxHeight: 560,
          fontFamily: fontFamily,
          child: data == null
              ? Padding(
                  padding: const EdgeInsets.all(36),
                  child: Center(
                    child: ExteraM3Loader(
                      color: p.accent,
                      size: 34,
                      enabled: cfg.newLoadingStyle,
                    ),
                  ),
                )
              : Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          _StatChip(
                            icon: 'eye',
                            label: '${formatGroupedInt(data.viewsCount)} views',
                            palette: p,
                            fontFamily: fontFamily,
                          ),
                          _StatChip(
                            icon: 'reactions',
                            label: formatGroupedInt(data.reactionsCount),
                            palette: p,
                            fontFamily: fontFamily,
                          ),
                          _StatChip(
                            icon: 'forward',
                            label: formatGroupedInt(data.forwardsCount),
                            palette: p,
                            fontFamily: fontFamily,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: data.viewers.isEmpty
                          ? Center(
                              child: Text(
                                'No viewer details available',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13.5,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            )
                          : ListView(
                              padding: const EdgeInsets.only(bottom: 14),
                              children: <Widget>[
                                ExteraSectionCard(
                                  palette: p,
                                  radius: cfg.sectionRadius,
                                  dividerIndent: 66,
                                  margin:
                                      const EdgeInsets.fromLTRB(14, 0, 14, 10),
                                  children: data.viewers.map((v) {
                                    Widget? trailing;
                                    if (v.reactionCustomId != 0) {
                                      trailing = AnimatedCustomEmoji(
                                        store: store,
                                        docId: v.reactionCustomId,
                                        fallbackEmoji: v.reactionEmoji,
                                        size: 22,
                                      );
                                    } else if (v.reactionEmoji.isNotEmpty) {
                                      trailing = AppleEmojiGlyph(
                                        emoji: v.reactionEmoji,
                                        size: 20,
                                      );
                                    }
                                    return ExteraSettingsRow(
                                      palette: p,
                                      fontFamily: fontFamily,
                                      minHeight: 54,
                                      leading: PeerAvatar(
                                        size: 36,
                                        colorIndex: v.colorIndex,
                                        initials: v.initials,
                                        store: store,
                                        peerId: v.peerId,
                                        hasAvatar: v.hasAvatar,
                                        avatarCorners: cfg.avatarCorners,
                                      ),
                                      title: v.name.isNotEmpty
                                          ? v.name
                                          : 'User',
                                      subtitle: _formatTime(v.date),
                                      trailing: trailing,
                                      onTap: () {
                                        final viewerId = v.peerId;
                                        final hostCtx =
                                            Navigator.of(context)
                                                    .overlay
                                                    ?.context ??
                                                context;
                                        Navigator.of(context).pop();
                                        widget.onCloseParentViewer();
                                        if (viewerId != 0 && hostCtx.mounted) {
                                          showPeerProfileModal(
                                            hostCtx,
                                            store,
                                            peerId: viewerId,
                                          );
                                        }
                                      },
                                    );
                                  }).toList(growable: false),
                                ),
                                if (data.nextOffset.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    child: ExteraTonalButton(
                                      palette: p,
                                      fontFamily: fontFamily,
                                      label: 'Load More',
                                      height: 38,
                                      onTap: () => store.loadStoryViews(
                                        widget.peerId,
                                        widget.storyId,
                                        offset: data.nextOffset,
                                      ),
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

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.icon,
    required this.label,
    required this.palette,
    required this.fontFamily,
  });

  final String icon;
  final String label;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: palette.isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SolarIcon(icon, size: 14, color: palette.accent),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 12.2,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
            ),
          ),
        ],
      ),
    );
  }
}
