part of '../business_security_extra_pages.dart';

class SpellcheckDictionariesPage extends StatefulWidget {
  const SpellcheckDictionariesPage({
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
  State<SpellcheckDictionariesPage> createState() =>
      _SpellcheckDictionariesPageState();
}

class _SpellcheckDictionariesPageState
    extends State<SpellcheckDictionariesPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.store.spellcheckAction(const <String, dynamic>{'action': 'load'});
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final st = widget.store.spellcheckState;
    final q = _query.trim().toLowerCase();
    final filtered = st.dicts.where((d) {
      if (q.isEmpty) {
        return true;
      }
      return d.name.toLowerCase().contains(q) ||
          d.locale.toLowerCase().contains(q);
    }).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Spellchecker',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: 'Check Spelling',
              switchValue: st.enabled,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) => widget.store.spellcheckAction(
                <String, dynamic>{
                  'action': 'toggle_auto_download',
                  'spellcheckerEnabled': v,
                },
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: 'Auto-Download Dictionaries',
              subtitle:
                  'Download dictionaries automatically for typed languages',
              switchValue: st.autoDownload,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) {
                widget.store.spellcheckAction(<String, dynamic>{
                  'action': 'toggle_auto_download',
                  'enabled': v,
                });
              },
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Languages (${st.dicts.length})',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
          child: ExteraSearchBar(
            controller: _searchCtrl,
            palette: p,
            fontFamily: widget.fontFamily,
            hintText: 'Filter languages...',
            onChanged: (v) => setState(() => _query = v),
            onClear: () => setState(() => _query = ''),
          ),
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: filtered.isEmpty
              ? <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Text(
                      st.loading
                          ? 'Loading dictionaries...'
                          : 'No dictionaries found.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.6,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ]
              : <Widget>[
                  for (final d in filtered) _buildDictRow(p, cfg, st, d),
                ],
        ),
      ],
    );
  }

  Widget _buildDictRow(
    ExteraPalette p,
    ExteraConfig cfg,
    SpellcheckStateData st,
    SpellcheckDictItem d,
  ) {
    final isActive = st.enabledLangs.contains(d.id) || d.enabled;
    final sizeStr = d.sizeBytes > 0 ? _formatBytesCompact(d.sizeBytes) : '';
    final sub = sizeStr.isNotEmpty ? '${d.locale} · $sizeStr' : d.locale;

    Widget trailing;
    if (d.downloading) {
      trailing = SizedBox(
        width: 24,
        height: 24,
        child: ExteraM3Loader(color: p.accent, enabled: cfg.md3Controls),
      );
    } else if (d.installed || d.downloaded || d.isSystem) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExteraM3Switch(
            palette: p,
            value: isActive,
            md3: cfg.md3Controls,
            transitionMode: cfg.transitionMode,
            onChanged: (v) => widget.store.spellcheckAction(<String, dynamic>{
              'action': 'toggle_lang',
              'langId': d.id,
              'enabled': v,
            }),
          ),
          if (!d.isSystem) ...<Widget>[
            const SizedBox(width: 8),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => widget.store.spellcheckAction(<String, dynamic>{
                  'action': 'remove_dict',
                  'langId': d.id,
                }),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: p.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: SolarIcon('delete', size: 15, color: p.danger),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    } else {
      trailing = ExteraTonalButton(
        palette: p,
        fontFamily: widget.fontFamily,
        label: 'Download',
        height: 30,
        radius: 999,
        expanded: false,
        onTap: () => widget.store.spellcheckAction(<String, dynamic>{
          'action': 'download_dict',
          'langId': d.id,
        }),
      );
    }

    return ExteraSettingsRow(
      palette: p,
      fontFamily: widget.fontFamily,
      title: d.name.isNotEmpty ? d.name : d.locale,
      subtitle: sub,
      trailing: trailing,
    );
  }
}

class HotkeysSettingsPage extends StatefulWidget {
  const HotkeysSettingsPage({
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
  State<HotkeysSettingsPage> createState() => _HotkeysSettingsPageState();
}

class _HotkeysSettingsPageState extends State<HotkeysSettingsPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.store.hotkeysAction(const <String, dynamic>{'action': 'load'});
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _recordHotkey(HotkeyItem item) async {
    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _HotkeyRecorderDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        item: item,
      ),
    );
  }

  Future<void> _confirmResetAll() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Reset All Shortcuts',
      message: 'Restore all keyboard shortcuts to their default bindings?',
      confirmLabel: 'Reset All',
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.hotkeysAction(const <String, dynamic>{'action': 'reset_all'});
    widget.store.showToast('All shortcuts reset');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final items = widget.store.hotkeysList;
    final q = _query.trim().toLowerCase();
    final filtered = items.where((h) {
      if (q.isEmpty) {
        return true;
      }
      return h.label.toLowerCase().contains(q) ||
          h.command.toLowerCase().contains(q) ||
          h.keys.any((k) => k.toLowerCase().contains(q));
    }).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: ExteraSearchBar(
            controller: _searchCtrl,
            palette: p,
            fontFamily: widget.fontFamily,
            hintText: 'Search shortcuts...',
            onChanged: (v) => setState(() => _query = v),
            onClear: () => setState(() => _query = ''),
          ),
        ),
        ExteraSectionHeader(
          title: 'Shortcuts (${filtered.length})',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: widget.config.sectionRadius,
          dividerIndent: 16,
          children: filtered.isEmpty
              ? <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Text(
                      items.isEmpty
                          ? 'No keyboard shortcuts reported by backend.'
                          : 'No matching shortcuts.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.6,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ]
              : <Widget>[
                  for (final h in filtered)
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      title: h.label.isNotEmpty ? h.label : h.command,
                      subtitle: h.isCustom && h.defaultKeysText.isNotEmpty
                          ? 'Default: ${h.defaultKeysText}'
                          : null,
                      onTap: () => _recordHotkey(h),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: h.isCustom
                                  ? p.accentSoft
                                  : p.textSecondary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              h.keysText.isNotEmpty
                                  ? h.keysText
                                  : 'Unassigned',
                              style: TextStyle(
                                color: h.isCustom ? p.accent : p.textPrimary,
                                fontSize: 12.0,
                                fontWeight: FontWeight.w500,
                                fontFamily: ExteraTypography.monoFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          if (h.isCustom) ...<Widget>[
                            const SizedBox(width: 6),
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () => widget.store.hotkeysAction(
                                  <String, dynamic>{
                                    'action': 'reset_one',
                                    'command': h.command,
                                    'was': h.primaryKey,
                                  },
                                ),
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: p.textSecondary
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: SolarIcon(
                                      'close',
                                      size: 14,
                                      color: p.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
        ),
        if (items.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          ExteraSectionCard(
            palette: p,
            radius: widget.config.sectionRadius,
            dividerIndent: 60,
            children: <Widget>[
              ExteraDestructiveRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'delete',
                title: 'Reset All Shortcuts',
                onTap: _confirmResetAll,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _HotkeyRecorderDialog extends StatefulWidget {
  const _HotkeyRecorderDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.item,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final HotkeyItem item;

  @override
  State<_HotkeyRecorderDialog> createState() => _HotkeyRecorderDialogState();
}

class _HotkeyRecorderDialogState extends State<_HotkeyRecorderDialog> {
  final FocusNode _focusNode = FocusNode();
  late String _captured;

  static final Set<LogicalKeyboardKey> _modifierKeys = <LogicalKeyboardKey>{
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.superKey,
  };

  @override
  void initState() {
    super.initState();
    _captured = widget.item.primaryKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.handled;
    }
    final key = event.logicalKey;
    if (_modifierKeys.contains(key)) {
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }

    final kb = HardwareKeyboard.instance;
    final parts = <String>[
      if (kb.isControlPressed) 'Ctrl',
      if (kb.isAltPressed) 'Alt',
      if (kb.isShiftPressed) 'Shift',
      if (kb.isMetaPressed) 'Meta',
      _formatLogicalKey(key),
    ];
    setState(() => _captured = parts.join('+'));
    return KeyEventResult.handled;
  }

  String _formatLogicalKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.space) return 'Space';
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return 'Return';
    }
    if (key == LogicalKeyboardKey.backspace) return 'Backspace';
    if (key == LogicalKeyboardKey.delete) return 'Del';
    if (key == LogicalKeyboardKey.tab) return 'Tab';
    if (key == LogicalKeyboardKey.arrowLeft) return 'Left';
    if (key == LogicalKeyboardKey.arrowRight) return 'Right';
    if (key == LogicalKeyboardKey.arrowUp) return 'Up';
    if (key == LogicalKeyboardKey.arrowDown) return 'Down';
    final label = key.keyLabel.trim();
    if (label.isEmpty) {
      return 'Key';
    }
    if (label.length == 1) {
      return label.toUpperCase();
    }
    return label;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: widget.item.label.isNotEmpty
          ? widget.item.label
          : widget.item.command,
      fontFamily: widget.fontFamily,
      width: 400,
      maxHeight: 320,
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKey,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Press the desired key combination (Esc to cancel).',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  _captured.isNotEmpty ? _captured : 'Waiting for key press...',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 16.0,
                    fontWeight: FontWeight.w600,
                    fontFamily: ExteraTypography.monoFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      label: 'Reset',
                      onTap: () {
                        widget.store.hotkeysAction(<String, dynamic>{
                          'action': 'reset_one',
                          'command': widget.item.command,
                          'was': widget.item.primaryKey,
                        });
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      label: 'Clear',
                      onTap: () {
                        setState(() => _captured = '');
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      label: 'Save',
                      onTap: () {
                        widget.store.hotkeysAction(<String, dynamic>{
                          'action': 'change',
                          'command': widget.item.command,
                          'was': widget.item.primaryKey,
                          'now': _captured,
                        });
                        Navigator.of(context).pop();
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
