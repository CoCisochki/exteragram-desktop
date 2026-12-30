part of '../extera_prefs_pages.dart';

class ThemeEditorPage extends StatefulWidget {
  const ThemeEditorPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  State<ThemeEditorPage> createState() => _ThemeEditorPageState();
}

class _ThemeEditorPageState extends State<ThemeEditorPage> {
  static int _reqSeq = 920000;
  StreamSubscription<BridgeJsonEvent>? _bridgeSub;
  int _pendingPickReqId = 0;
  int _pendingReadReqId = 0;
  int _pendingSavePathReqId = 0;
  int _pendingWriteReqId = 0;

  static const Map<String, String> _tokenLabels = <String, String>{
    'accent': 'Accent Color',
    'windowBg': 'Window Background',
    'chatBg': 'Chat Canvas',
    'bubbleOut': 'Outgoing Bubble',
    'bubbleIn': 'Incoming Bubble',
    'panelBg': 'Header & Composer Panel',
    'textPrimary': 'Primary Text',
    'textSecondary': 'Secondary Text',
    'glassSurface': 'Glass Surface',
  };

  @override
  void initState() {
    super.initState();
    _bridgeSub = widget.store.bridge.jsonStream.listen(_onBridgeEvent);
    widget.store.textFileLoadedNotifier.addListener(_onTextFileLoaded);
    widget.store.savePathPickedNotifier.addListener(_onSavePathPicked);
    widget.store.textFileSavedNotifier.addListener(_onTextFileSaved);
  }

  @override
  void didUpdateWidget(covariant ThemeEditorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      _bridgeSub?.cancel();
      oldWidget.store.textFileLoadedNotifier.removeListener(_onTextFileLoaded);
      oldWidget.store.savePathPickedNotifier.removeListener(_onSavePathPicked);
      oldWidget.store.textFileSavedNotifier.removeListener(_onTextFileSaved);
      _bridgeSub = widget.store.bridge.jsonStream.listen(_onBridgeEvent);
      widget.store.textFileLoadedNotifier.addListener(_onTextFileLoaded);
      widget.store.savePathPickedNotifier.addListener(_onSavePathPicked);
      widget.store.textFileSavedNotifier.addListener(_onTextFileSaved);
    }
  }

  @override
  void dispose() {
    _bridgeSub?.cancel();
    widget.store.textFileLoadedNotifier.removeListener(_onTextFileLoaded);
    widget.store.savePathPickedNotifier.removeListener(_onSavePathPicked);
    widget.store.textFileSavedNotifier.removeListener(_onTextFileSaved);
    super.dispose();
  }

  void _onBridgeEvent(BridgeJsonEvent event) {
    if (!mounted || event.kind != 'file_picked' || _pendingPickReqId == 0) {
      return;
    }
    final reqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
    if (reqId != _pendingPickReqId) {
      return;
    }
    _pendingPickReqId = 0;
    final raw = event.payload['paths'] as List<dynamic>? ?? const [];
    final paths = raw.whereType<String>().toList(growable: false);
    if (paths.isEmpty || paths.first.trim().isEmpty) {
      return;
    }
    final readId = _reqSeq++;
    _pendingReadReqId = readId;
    widget.store.readTextFile(readId, paths.first.trim());
  }

  void _onTextFileLoaded() {
    final res = widget.store.textFileLoadedNotifier.value;
    if (!mounted || res == null || _pendingReadReqId == 0) {
      return;
    }
    final reqId = (res['requestId'] as num?)?.toInt() ?? 0;
    if (reqId != _pendingReadReqId) {
      return;
    }
    _pendingReadReqId = 0;
    if (!(res['ok'] as bool? ?? false)) {
      final err = res['error'] as String? ?? 'Failed to read theme file';
      widget.store.showToast(err);
      return;
    }
    final content = res['content'] as String? ?? '';
    final parsed = AtThemeCodec.parse(content);
    if (parsed.isEmpty) {
      widget.store.showToast('No supported theme tokens found in file');
      return;
    }
    var name = AtThemeCodec.parseName(content);
    if (name.isEmpty) {
      final path = res['path'] as String? ?? '';
      if (path.isNotEmpty) {
        name = path
            .split(RegExp(r'[/\\]'))
            .last
            .replaceAll(RegExp(r'\.(attheme|tdesktop-theme)$'), '');
      }
    }
    widget.store.updateConfig(
      (c) => c.copyWith(
        customThemeName: name,
        customThemeColors: parsed,
      ),
    );
    widget.store.showToast('Imported ${parsed.length} theme tokens');
  }

  void _onSavePathPicked() {
    final res = widget.store.savePathPickedNotifier.value;
    if (!mounted || res == null || _pendingSavePathReqId == 0) {
      return;
    }
    final reqId = (res['requestId'] as num?)?.toInt() ?? 0;
    if (reqId != _pendingSavePathReqId) {
      return;
    }
    _pendingSavePathReqId = 0;
    final path = (res['path'] as String? ?? '').trim();
    if (path.isEmpty) {
      return;
    }
    final name = widget.config.customThemeName.trim().isNotEmpty
        ? widget.config.customThemeName.trim()
        : 'exteraGram Custom';
    final serialized = AtThemeCodec.serialize(
      name,
      widget.config.customThemeColors,
      widget.palette,
    );
    final writeId = _reqSeq++;
    _pendingWriteReqId = writeId;
    widget.store.writeTextFile(writeId, path, serialized);
  }

  void _onTextFileSaved() {
    final res = widget.store.textFileSavedNotifier.value;
    if (!mounted || res == null || _pendingWriteReqId == 0) {
      return;
    }
    final reqId = (res['requestId'] as num?)?.toInt() ?? 0;
    if (reqId != _pendingWriteReqId) {
      return;
    }
    _pendingWriteReqId = 0;
    if (res['ok'] as bool? ?? false) {
      widget.store.showToast('Theme exported');
    } else {
      final err = res['error'] as String? ?? 'Failed to save theme file';
      widget.store.showToast(err);
    }
  }

  void _importTheme() {
    final reqId = _reqSeq++;
    _pendingPickReqId = reqId;
    widget.store.bridge.pickFile(reqId, mediaOnly: false);
  }

  void _exportTheme() {
    final rawName = widget.config.customThemeName.trim().isNotEmpty
        ? widget.config.customThemeName.trim()
        : 'extera_custom';
    final safeFile = rawName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_');
    final reqId = _reqSeq++;
    _pendingSavePathReqId = reqId;
    widget.store.pickSavePath(reqId, suggestedName: '$safeFile.attheme');
  }

  Future<void> _editThemeName() async {
    final name = await showExteraTextInputDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Custom Theme Name',
      initialValue: widget.config.customThemeName,
      hintText: 'My Custom Theme',
      confirmLabel: 'Save',
    );
    if (name == null || !mounted) {
      return;
    }
    widget.store.updateConfig(
      (c) => c.copyWith(customThemeName: name.trim()),
    );
  }

  Color _defaultColorForToken(String key, ExteraPalette p) {
    return switch (key) {
      'accent' => p.accent,
      'windowBg' => p.windowBg,
      'chatBg' => p.chatCanvas,
      'bubbleOut' => p.outBubble,
      'bubbleIn' => p.inBubble,
      'panelBg' => p.headerBg,
      'textPrimary' => p.textPrimary,
      'textSecondary' => p.textSecondary,
      'glassSurface' => p.serviceBg,
      _ => p.accent,
    };
  }

  String _formatHex(Color c) {
    final argb = c.toARGB32() & 0xFFFFFFFF;
    return '#${argb.toRadixString(16).padLeft(8, '0').toUpperCase()}';
  }

  Future<void> _pickTokenColor(String key, Color initial) async {
    final chosen = await showExteraDialog<int?>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _ColorTokenPickerDialog(
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        title: _tokenLabels[key] ?? key,
        initialColor: initial,
        hasOverride: widget.config.customThemeColors.containsKey(key),
      ),
    );
    if (!mounted || chosen == null) {
      return;
    }
    final next = Map<String, int>.of(widget.config.customThemeColors);
    if (chosen < 0) {
      next.remove(key);
    } else {
      next[key] = chosen & 0xFFFFFFFF;
    }
    widget.store.updateConfig(
      (c) => c.copyWith(customThemeColors: next),
    );
  }

  Future<void> _confirmResetTheme() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Reset Custom Theme',
      message: 'Clear all custom theme colors and revert to the active preset?',
      confirmLabel: 'Reset',
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.updateConfig(
      (c) => c.copyWith(
        customThemeName: '',
        customThemeColors: const <String, int>{},
      ),
    );
    widget.store.showToast('Custom theme reset');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final custom = cfg.customThemeColors;

    return ListView(
      padding: _kPagePadding,
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Theme File (.attheme / .tdesktop-theme)',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'edit',
              title: 'Theme Name',
              trailing: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  cfg.customThemeName.isNotEmpty
                      ? cfg.customThemeName
                      : 'Unnamed',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              onTap: _editThemeName,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'download',
              iconColor: p.accent,
              title: 'Import Theme File',
              subtitle: 'Load colors from .attheme or .tdesktop-theme',
              onTap: _importTheme,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'save',
              iconColor: p.accent,
              title: 'Export .attheme',
              subtitle: 'Save current palette as a Telegram .attheme file',
              onTap: _exportTheme,
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Color Tokens',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            for (final key in AtThemeCodec.tokenKeys)
              Builder(
                builder: (context) {
                  final raw = custom[key];
                  final color = raw != null
                      ? Color(raw & 0xFFFFFFFF)
                      : _defaultColorForToken(key, p);
                  final isOverridden = raw != null;
                  return ExteraSettingsRow(
                    palette: p,
                    fontFamily: ff,
                    leading: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: p.divider,
                          width: 1.5,
                        ),
                      ),
                    ),
                    title: _tokenLabels[key] ?? key,
                    subtitle: isOverridden ? 'Custom override' : 'From preset',
                    trailingText: _formatHex(color),
                    onTap: () => _pickTokenColor(key, color),
                  );
                },
              ),
          ],
        ),
        if (custom.isNotEmpty || cfg.customThemeName.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            dividerIndent: 58,
            children: <Widget>[
              ExteraDestructiveRow(
                palette: p,
                fontFamily: ff,
                icon: 'delete',
                title: 'Reset Custom Theme',
                onTap: _confirmResetTheme,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ColorTokenPickerDialog extends StatefulWidget {
  const _ColorTokenPickerDialog({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.title,
    required this.initialColor,
    required this.hasOverride,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String title;
  final Color initialColor;
  final bool hasOverride;

  @override
  State<_ColorTokenPickerDialog> createState() =>
      _ColorTokenPickerDialogState();
}

class _ColorTokenPickerDialogState extends State<_ColorTokenPickerDialog> {
  static const List<int> _swatches = <int>[
    0xFF399EF3,
    0xFF2EA6FF,
    0xFF0098EA,
    0xFF7C5CFF,
    0xFF8B5CF6,
    0xFFE5484D,
    0xFFFF4D6D,
    0xFFF59E0B,
    0xFF34C759,
    0xFF22B8CF,
    0xFF0E1621,
    0xFF17212B,
    0xFF182533,
    0xFF2B5278,
    0xFF1F2937,
    0xFF000000,
    0xFFFFFFFF,
    0xFFF1F5F9,
    0xFF94A3B8,
    0xFF64748B,
  ];

  late TextEditingController _hexCtrl;
  late int _argb;

  @override
  void initState() {
    super.initState();
    _argb = widget.initialColor.toARGB32() & 0xFFFFFFFF;
    _hexCtrl = TextEditingController(
      text: '#${_argb.toRadixString(16).padLeft(8, '0').toUpperCase()}',
    );
  }

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  void _applyHexInput(String raw) {
    final trimmed = raw.trim();
    if (!RegExp(r'^#?[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$').hasMatch(trimmed)) {
      return;
    }
    final cleaned = trimmed.replaceFirst('#', '');
    if (cleaned.length == 6) {
      final rgb = int.tryParse(cleaned, radix: 16);
      if (rgb != null) {
        setState(() => _argb = (0xFF000000 | rgb) & 0xFFFFFFFF);
      }
    } else if (cleaned.length == 8) {
      final val = int.tryParse(cleaned, radix: 16);
      if (val != null) {
        setState(() => _argb = val & 0xFFFFFFFF);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: widget.title,
      fontFamily: widget.fontFamily,
      width: 400,
      maxHeight: 430,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Color(_argb),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.divider, width: 1.5),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ExteraTextField(
                    controller: _hexCtrl,
                    palette: p,
                    fontFamily: widget.fontFamily,
                    labelText: 'Hex (#RRGGBB or #AARRGGBB)',
                    hintText: '#FF399EF3',
                    onChanged: _applyHexInput,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                for (final sw in _swatches)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _argb = sw;
                          _hexCtrl.text =
                              '#${sw.toRadixString(16).padLeft(8, '0').toUpperCase()}';
                        });
                      },
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Color(sw),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _argb == sw ? p.accent : p.divider,
                            width: _argb == sw ? 2.5 : 1.0,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                if (widget.hasOverride) ...<Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      label: 'Reset',
                      onTap: () => Navigator.of(context).pop(-1),
                    ),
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
                    label: 'Apply',
                    onTap: () => Navigator.of(context).pop(_argb),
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
