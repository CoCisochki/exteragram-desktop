part of '../message_context_menu.dart';

String _formatFullTimestamp(int unixSec) {
  if (unixSec <= 0) {
    return 'Unknown';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final ss = dt.second.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm:$ss';
}

String _formatBytesCompact(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

Future<void> _showMessageDetailsDialog(
  BuildContext context,
  ChatStore store,
  ChatMessage msg,
) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);

  final rows = <({String label, String value})>[
    (label: 'Message ID', value: '${msg.msgId}'),
    (label: 'Peer ID', value: '${msg.peerId}'),
    if (msg.fromId != 0) (label: 'Sender ID', value: '${msg.fromId}'),
    if (msg.fromName.isNotEmpty) (label: 'Sender', value: msg.fromName),
    (label: 'Date', value: _formatFullTimestamp(msg.date)),
    if (msg.editDate > 0)
      (
        label: 'Edited',
        value: msg.editHistoryCount > 0
            ? '${_formatFullTimestamp(msg.editDate)} (${msg.editHistoryCount} revisions)'
            : _formatFullTimestamp(msg.editDate),
      ),
    (
      label: 'AyuGram State',
      value: msg.isDeletedLocally
          ? (msg.deletedAt > 0
              ? 'Deleted locally (${_formatFullTimestamp(msg.deletedAt)})'
              : 'Deleted locally (preserved)')
          : 'Active',
    ),
    if (msg.mediaType != 'none')
      (label: 'Media Type', value: msg.mediaType),
    if (msg.fileName.isNotEmpty) (label: 'File Name', value: msg.fileName),
    if (msg.fileSize > 0)
      (label: 'File Size', value: _formatBytesCompact(msg.fileSize)),
    if (msg.mimeType.isNotEmpty) (label: 'MIME Type', value: msg.mimeType),
    if (msg.groupedId != 0)
      (label: 'Album ID', value: '${msg.groupedId}'),
    if (msg.dcId > 0) (label: 'Datacenter', value: 'DC ${msg.dcId}'),
    if (msg.effectId != 0) ...<({String label, String value})>[
      () {
        MessageEffectItem? match;
        for (final e in store.availableEffects) {
          if (e.effectId == msg.effectId) {
            match = e;
            break;
          }
        }
        final emojiPrefix = (match != null && match.emoticon.isNotEmpty)
            ? '${match.emoticon} '
            : '';
        return (
          label: 'Effect',
          value: '${emojiPrefix}Effect #${msg.effectId}',
        );
      }(),
    ],
    if (msg.localFilePath.isNotEmpty)
      (label: 'Local Path', value: msg.localFilePath),
  ];

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return ExteraDialogShell(
        palette: p,
        config: cfg,
        fontFamily: ff,
        title: 'Message Details',
        width: 410,
        maxHeight: 580,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraSectionCard(
                palette: p,
                radius: cfg.sectionRadius,
                dividerIndent: 16.0,
                children: <Widget>[
                  for (final r in rows)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: r.value));
                          store.showToast('${r.label} copied');
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: <Widget>[
                              Text(
                                r.label,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.8,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  r.value,
                                  textAlign: TextAlign.right,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12.8,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: ff,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: ff,
                label: 'Close',
                onTap: () => Navigator.of(dialogCtx).pop(),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _showReportMessageDialog(
  BuildContext context,
  ChatStore store,
  ChatMessage msg,
  String? messageLink,
) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ReportMessageDialog(store: store, msg: msg),
  );
}

class _ReportMessageDialog extends StatefulWidget {
  const _ReportMessageDialog({
    required this.store,
    required this.msg,
  });

  final ChatStore store;
  final ChatMessage msg;

  @override
  State<_ReportMessageDialog> createState() => _ReportMessageDialogState();
}

class _ReportMessageDialogState extends State<_ReportMessageDialog> {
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
      if (kind != 'message' ||
          parseUint64Id(payload['peerId']) != widget.msg.peerId ||
          parseUint64Id(payload['msgId']) != widget.msg.msgId) {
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
      'kind': 'message',
      'peerId': '${widget.msg.peerId}',
      'msgId': widget.msg.msgId,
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
      title: _stepTitle ?? 'Report Message',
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

Future<void> showDeleteMessageConfirmDialog(
  BuildContext context,
  ChatStore store,
  ChatMessage message, {
  bool? initialRevoke,
}) {
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);
  final info = (store.peerInfo?.peerId == message.peerId)
      ? store.peerInfo
      : store.profileFor(message.peerId);
  DialogItem? dialog;
  for (final d in store.dialogs) {
    if (d.peerId == message.peerId) {
      dialog = d;
      break;
    }
  }
  final peerKind = info?.peerKind ?? dialog?.peerKind ?? '';
  final peerTitle = (info != null && info.title.trim().isNotEmpty)
      ? info.title.trim()
      : (dialog != null && dialog.title.trim().isNotEmpty)
          ? dialog.title.trim()
          : 'this user';
  final isSavedMessages = message.peerId == store.session.selfId;
  final isPrivateChat = peerKind == 'user' && !isSavedMessages;
  final isChannel = peerKind == 'channel';
  final admin = (store.chatAdmin?.peerId == message.peerId)
      ? store.chatAdmin
      : null;
  final canAdminDelete = admin != null && admin.canDeleteMessages;
  final canRevoke =
      !isSavedMessages && (message.isOut || isPrivateChat || canAdminDelete);
  final revokeLabel = isPrivateChat
      ? 'Also delete for $peerTitle'
      : (isChannel
          ? 'Delete for all subscribers'
          : 'Delete for all members');
  var revoke = canRevoke ? (initialRevoke ?? canRevoke) : false;
  final snippet = message.text.replaceAll('\n', ' ').trim();

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            fontFamily: ff,
            title: 'Delete message?',
            width: 390,
            maxHeight: 420,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: p.danger.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        alignment: Alignment.center,
                        child: SolarIcon(
                          'delete',
                          size: 18,
                          color: p.danger,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Do you want to delete this message?',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.8,
                              height: 1.35,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (snippet.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: p.settingsCard,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text.rich(
                        TextSpan(
                          children: buildAppleEmojiSpans(
                            snippet,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.8,
                              height: 1.32,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  if (canRevoke) ...<Widget>[
                    const SizedBox(height: 12),
                    _DeleteRevokeToggleRow(
                      palette: p,
                      fontFamily: ff,
                      label: revokeLabel,
                      value: revoke,
                      onChanged: (next) => setModalState(() => revoke = next),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _DeleteDialogActionButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Cancel',
                          destructive: false,
                          onTap: () => Navigator.of(dialogCtx).pop(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DeleteDialogActionButton(
                          palette: p,
                          fontFamily: ff,
                          label: 'Delete',
                          destructive: true,
                          onTap: () {
                            Navigator.of(dialogCtx).pop();
                            store.deleteMessage(message, revoke: revoke);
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
      );
    },
  );
}

class _DeleteRevokeToggleRow extends StatefulWidget {
  const _DeleteRevokeToggleRow({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<_DeleteRevokeToggleRow> createState() => _DeleteRevokeToggleRowState();
}

class _DeleteRevokeToggleRowState extends State<_DeleteRevokeToggleRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onChanged(!widget.value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _hovered
                ? p.hoverRow
                : p.settingsCard.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 19,
                height: 19,
                decoration: BoxDecoration(
                  color: widget.value ? p.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: widget.value
                        ? p.accent
                        : p.textSecondary.withValues(alpha: 0.55),
                    width: 1.6,
                  ),
                ),
                alignment: Alignment.center,
                child: widget.value
                    ? SolarIcon('check', size: 13, color: p.onAccent)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeleteDialogActionButton extends StatefulWidget {
  const _DeleteDialogActionButton({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.destructive,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String label;
  final bool destructive;
  final VoidCallback onTap;

  @override
  State<_DeleteDialogActionButton> createState() =>
      _DeleteDialogActionButtonState();
}

class _DeleteDialogActionButtonState extends State<_DeleteDialogActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.destructive
        ? (_hovered ? p.danger.withValues(alpha: 0.88) : p.danger)
        : (_hovered
            ? p.hoverRow
            : p.settingsCard.withValues(alpha: 0.85));
    final fg = widget.destructive ? Colors.white : p.textPrimary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 40,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(
              color: fg,
              fontSize: 13.6,
              fontWeight: FontWeight.w600,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}
