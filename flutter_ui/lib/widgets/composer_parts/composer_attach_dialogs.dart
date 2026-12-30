part of '../composer_bar.dart';

Future<void> _showCreateTodoDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required int topicRootId,
  required ExteraPalette palette,
  required ExteraConfig config,
  required String fontFamily,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _CreateTodoDialog(
      store: store,
      peerId: peerId,
      topicRootId: topicRootId,
      palette: palette,
      config: config,
      fontFamily: fontFamily,
    ),
  );
}

class _CreateTodoDialog extends StatefulWidget {
  const _CreateTodoDialog({
    required this.store,
    required this.peerId,
    required this.topicRootId,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final int peerId;
  final int topicRootId;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;

  @override
  State<_CreateTodoDialog> createState() => _CreateTodoDialogState();
}

class _CreateTodoDialogState extends State<_CreateTodoDialog> {
  static const int _kMaxItems = 32;
  final TextEditingController _titleCtrl = TextEditingController();
  final List<TextEditingController> _itemCtrls = <TextEditingController>[
    TextEditingController(),
    TextEditingController(),
  ];
  bool _othersCanAppend = false;
  bool _othersCanComplete = true;
  String? _error;

  @override
  void dispose() {
    _titleCtrl.dispose();
    for (final c in _itemCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  InputDecoration _inputDeco(String hint) {
    final p = widget.palette;
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: p.textMuted,
        fontFamily: widget.fontFamily,
        fontSize: 13.5,
      ),
      filled: true,
      fillColor: p.searchBg,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  void _submit() {
    final title = _titleCtrl.text.trim();
    final items = _itemCtrls
        .map((c) => c.text.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    if (title.isEmpty) {
      setState(() => _error = 'Enter a checklist title');
      return;
    }
    if (items.isEmpty) {
      setState(() => _error = 'Add at least one item');
      return;
    }
    widget.store.sendTodoList(
      widget.peerId,
      topicRootId: widget.topicRootId,
      title: title,
      items: items,
      othersCanAppend: _othersCanAppend,
      othersCanComplete: _othersCanComplete,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final surface = widget.config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : widget.config.glassSurfaceStyle;
    final style = TextStyle(
      color: p.textPrimary,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
      fontSize: 13.5,
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
        child: GlassSurface(
          palette: p,
          baseColor: p.settingsCanvas,
          surfaceStyle: surface,
          outlineStyle: widget.config.glassOutlineStyle,
          borderRadius: BorderRadius.circular(22),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  SolarIcon('check_circle', size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'New Checklist',
                      style: style.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: SolarIcon('close', size: 16, color: p.textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _titleCtrl,
                autofocus: true,
                style: style,
                decoration: _inputDeco('Title'),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (int i = 0; i < _itemCtrls.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: TextField(
                                  controller: _itemCtrls[i],
                                  style: style,
                                  decoration: _inputDeco('Item ${i + 1}'),
                                ),
                              ),
                              if (_itemCtrls.length > 1)
                                IconButton(
                                  tooltip: 'Remove item',
                                  icon: SolarIcon(
                                    'close',
                                    size: 14,
                                    color: p.textMuted,
                                  ),
                                  onPressed: () => setState(() {
                                    _itemCtrls.removeAt(i).dispose();
                                  }),
                                ),
                            ],
                          ),
                        ),
                      if (_itemCtrls.length < _kMaxItems)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => setState(() {
                              _itemCtrls.add(TextEditingController());
                            }),
                            icon: SolarIcon('add', size: 14, color: p.accent),
                            label: Text(
                              'Add Item',
                              style: style.copyWith(color: p.accent),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text('Others can append', style: style),
                  ),
                  ExteraM3Switch(
                    palette: p,
                    value: _othersCanAppend,
                    onChanged: (v) => setState(() => _othersCanAppend = v),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text('Others can complete', style: style),
                  ),
                  ExteraM3Switch(
                    palette: p,
                    value: _othersCanComplete,
                    onChanged: (v) => setState(() => _othersCanComplete = v),
                  ),
                ],
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: style.copyWith(color: p.danger, fontSize: 12.2),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'Cancel',
                      style: style.copyWith(color: p.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: p.accent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                    onPressed: _submit,
                    child: Text(
                      'Send',
                      style: style.copyWith(
                        color: p.onAccent,
                        fontWeight: FontWeight.w600,
                      ),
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

Future<void> _showShareContactDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required int topicRootId,
  required ExteraPalette palette,
  required ExteraConfig config,
  required String fontFamily,
}) {
  store.loadContacts();
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ShareContactDialog(
      store: store,
      peerId: peerId,
      topicRootId: topicRootId,
      palette: palette,
      config: config,
      fontFamily: fontFamily,
    ),
  );
}

class _ShareContactDialog extends StatefulWidget {
  const _ShareContactDialog({
    required this.store,
    required this.peerId,
    required this.topicRootId,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final int peerId;
  final int topicRootId;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;

  @override
  State<_ShareContactDialog> createState() => _ShareContactDialogState();
}

class _ShareContactDialogState extends State<_ShareContactDialog> {
  final TextEditingController _queryCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final surface = widget.config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : widget.config.glassSurfaceStyle;
    final style = TextStyle(
      color: p.textPrimary,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
      fontSize: 13.5,
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400, maxHeight: 520),
        child: GlassSurface(
          palette: p,
          baseColor: p.settingsCanvas,
          surfaceStyle: surface,
          outlineStyle: widget.config.glassOutlineStyle,
          borderRadius: BorderRadius.circular(22),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  SolarIcon('contacts', size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Share Contact',
                      style: style.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: SolarIcon('close', size: 16, color: p.textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _queryCtrl,
                autofocus: true,
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                style: style,
                decoration: InputDecoration(
                  hintText: 'Search contacts',
                  hintStyle: style.copyWith(color: p.textMuted),
                  filled: true,
                  fillColor: p.searchBg,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: AnimatedBuilder(
                  animation: widget.store,
                  builder: (_, __) {
                    final list = widget.store.contacts.where((c) {
                      if (_query.isEmpty) {
                        return true;
                      }
                      return c.name.toLowerCase().contains(_query) ||
                          c.username.toLowerCase().contains(_query);
                    }).toList(growable: false);
                    if (list.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Text(
                          _query.isEmpty
                              ? 'No contacts loaded'
                              : 'No matching contacts',
                          textAlign: TextAlign.center,
                          style: style.copyWith(color: p.textMuted),
                        ),
                      );
                    }
                    return ListView.builder(
                      shrinkWrap: true,
                      itemCount: list.length,
                      itemBuilder: (_, idx) {
                        final c = list[idx];
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            widget.store.sendContact(
                              widget.peerId,
                              topicRootId: widget.topicRootId,
                              targetUserId: c.peerId,
                            );
                            Navigator.of(context).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 7,
                            ),
                            child: Row(
                              children: <Widget>[
                                PeerAvatar(
                                  size: 36,
                                  colorIndex: c.colorIndex,
                                  initials: c.initials,
                                  store: widget.store,
                                  peerId: c.peerId,
                                  hasAvatar: c.hasAvatar,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        c.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: style.copyWith(
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      if (c.username.isNotEmpty)
                                        Text(
                                          '@${c.username}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: style.copyWith(
                                            color: p.textMuted,
                                            fontSize: 12,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
