import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

class AyuPreferencesPage extends StatefulWidget {
  const AyuPreferencesPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.onNavigate,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ValueChanged<SettingsPageId>? onNavigate;

  @override
  State<AyuPreferencesPage> createState() => _AyuPreferencesPageState();
}

class _AyuPreferencesPageState extends State<AyuPreferencesPage> {
  static int _exportPathSeq = 910000;
  int _pendingExportReqId = 0;

  @override
  void initState() {
    super.initState();
    widget.store.requestAyuStats();
    widget.store.ayuDbAction(
      const <String, dynamic>{'action': 'list_peer_overrides'},
    );
    widget.store.savePathPickedNotifier.addListener(_onSavePathPicked);
    widget.store.ayuDbActionNotifier.addListener(_onAyuDbResult);
  }

  @override
  void didUpdateWidget(covariant AyuPreferencesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.savePathPickedNotifier.removeListener(_onSavePathPicked);
      oldWidget.store.ayuDbActionNotifier.removeListener(_onAyuDbResult);
      widget.store.savePathPickedNotifier.addListener(_onSavePathPicked);
      widget.store.ayuDbActionNotifier.addListener(_onAyuDbResult);
    }
  }

  @override
  void dispose() {
    widget.store.savePathPickedNotifier.removeListener(_onSavePathPicked);
    widget.store.ayuDbActionNotifier.removeListener(_onAyuDbResult);
    super.dispose();
  }

  void _onSavePathPicked() {
    final res = widget.store.savePathPickedNotifier.value;
    if (!mounted || res == null || _pendingExportReqId == 0) {
      return;
    }
    final reqId = (res['requestId'] as num?)?.toInt() ?? 0;
    if (reqId != _pendingExportReqId) {
      return;
    }
    _pendingExportReqId = 0;
    final path = (res['path'] as String? ?? '').trim();
    if (path.isEmpty) {
      return;
    }
    widget.store.ayuDbAction(<String, dynamic>{
      'action': 'export',
      'path': path,
    });
  }

  void _onAyuDbResult() {
    final res = widget.store.ayuDbActionNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    if (!(res['ok'] as bool? ?? false)) {
      return;
    }
    final action = res['action'] as String? ?? '';
    if (action == 'vacuum') {
      widget.store.showToast('Database optimized');
    } else if (action == 'export') {
      widget.store.showToast('AyuStore database exported');
    }
  }

  void _exportAyuDb() {
    final reqId = _exportPathSeq++;
    _pendingExportReqId = reqId;
    widget.store.pickSavePath(reqId, suggestedName: 'ayu_store.db');
  }

  Widget _switchRow({
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return ExteraSettingsRow(
      palette: widget.palette,
      fontFamily: widget.fontFamily,
      title: title,
      subtitle: subtitle,
      switchValue: value,
      md3Controls: widget.config.md3Controls,
      transitionMode: widget.config.transitionMode,
      onSwitchChanged: onChanged,
    );
  }

  Future<void> _addRegexFilter(BuildContext context) async {
    final pattern = await showExteraTextInputDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Add Regex Filter',
      message: 'Incoming messages matching this regular expression will be hidden.',
      hintText: r'(?i)\badvertisement\b',
      confirmLabel: 'Add',
    );
    if (pattern == null) {
      return;
    }
    final trimmed = pattern.trim();
    if (trimmed.isEmpty) {
      return;
    }
    try {
      RegExp(trimmed, caseSensitive: false, multiLine: true);
    } catch (_) {
      widget.store.showToast('Invalid regular expression');
      return;
    }
    if (widget.config.ayuRegexFilters.contains(trimmed)) {
      widget.store.showToast('Filter already exists');
      return;
    }
    final next = List<String>.of(widget.config.ayuRegexFilters)..add(trimmed);
    widget.store.updateConfig(
      (c) => c.copyWith(ayuRegexFilters: List<String>.unmodifiable(next)),
    );
  }

  void _removeRegexFilter(int index) {
    final next = List<String>.of(widget.config.ayuRegexFilters)..removeAt(index);
    widget.store.updateConfig(
      (c) => c.copyWith(ayuRegexFilters: List<String>.unmodifiable(next)),
    );
  }

  Future<void> _confirmClearMediaCache(BuildContext context) async {
    final stats = widget.store.ayuStats;
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Clear Deleted Media Cache',
      message:
          'Remove ${stats.mediaCacheMb.toStringAsFixed(1)} MB of locally cached deleted media files? Deleted text history will be kept.',
      confirmLabel: 'Clear Cache',
      destructive: true,
    );
    if (!confirmed) {
      return;
    }
    widget.store.clearAyuMediaCache();
    widget.store.requestAyuStats();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final stats = widget.store.ayuStats;
    final filters = cfg.ayuRegexFilters;
    final radius = cfg.sectionRadius;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.ayuPreferences),
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        _AyuHeroHeader(
          palette: p,
          fontFamily: ff,
          ghostActive: cfg.ayuGhostEnabled,
        ),
        ExteraSectionHeader(
          title: 'Anti-Delete',
          palette: p,
          fontFamily: ff,
          padding: const EdgeInsets.fromLTRB(28, 8, 24, 6),
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16.0,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: const Color(0xFF7C5CFF).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Center(
                      child: SolarIcon(
                        'storage',
                        size: 18,
                        color: Color(0xFF8B5CF6),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          'Local History Database',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.2,
                            fontWeight: FontWeight.w500,
                            fontFamily: ff,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'SQLite WAL · ${stats.deletedCount} deleted · ${stats.editCount} edits · ${stats.mediaCacheMb.toStringAsFixed(1)} MB',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.2,
                            fontFamily: ff,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _switchRow(
              title: 'Save Deleted Messages',
              value: cfg.ayuSaveDeletedMessages,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(ayuSaveDeletedMessages: v),
              ),
            ),
            _switchRow(
              title: 'Save Deleted Media',
              value: cfg.ayuSaveDeletedMedia,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(ayuSaveDeletedMedia: v),
              ),
            ),
            _switchRow(
              title: 'Auto-Cache Media (<= 15 MB)',
              value: cfg.ayuMediaCacheAuto,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(ayuMediaCacheAuto: v),
              ),
            ),
            _switchRow(
              title: 'Auto-Cache Groups Media',
              subtitle: 'Cache incoming media in groups and channels',
              value: cfg.ayuMediaCacheAutoGroups,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(ayuMediaCacheAutoGroups: v),
              ),
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: ff,
              title: 'Media Cache Quota',
              valueLabel: '${cfg.ayuMediaQuotaMb} MB',
              value: cfg.ayuMediaQuotaMb.clamp(256, 8192).toDouble(),
              min: 256,
              max: 8192,
              divisions: 31,
              md3Controls: cfg.newSliderStyle,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(ayuMediaQuotaMb: (v / 128).round() * 128),
              ),
            ),
            _switchRow(
              title: 'Save Edit History',
              value: cfg.ayuSaveEditHistory,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(ayuSaveEditHistory: v),
              ),
            ),
          ],
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58.0,
          children: <Widget>[
            ExteraDestructiveRow(
              palette: p,
              fontFamily: ff,
              icon: 'delete',
              title: 'Clear Deleted Media Cache',
              subtitle: '${stats.mediaCacheMb.toStringAsFixed(1)} MB cached',
              onTap: () => _confirmClearMediaCache(context),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Ghost Mode',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16.0,
          children: <Widget>[
            _switchRow(
              title: 'Enable Ghost Mode',
              subtitle: 'Master toggle for read, typing and online suppression',
              value: cfg.ayuGhostEnabled,
              onChanged: (v) =>
                  widget.store.updateConfig((c) => c.copyWith(ayuGhostEnabled: v)),
            ),
            AnimatedOpacity(
              opacity: cfg.ayuGhostEnabled ? 1.0 : 0.52,
              duration: const Duration(milliseconds: 160),
              child: _switchRow(
                title: "Don't Read Messages",
                value: cfg.ayuDontReadMessages,
                onChanged: (v) => widget.store.updateConfig(
                  (c) => c.copyWith(ayuDontReadMessages: v),
                ),
              ),
            ),
            AnimatedOpacity(
              opacity: cfg.ayuGhostEnabled ? 1.0 : 0.52,
              duration: const Duration(milliseconds: 160),
              child: _switchRow(
                title: 'Mark Read on Send Reply',
                value: cfg.ayuReadOnSendReply,
                onChanged: (v) => widget.store.updateConfig(
                  (c) => c.copyWith(ayuReadOnSendReply: v),
                ),
              ),
            ),
            AnimatedOpacity(
              opacity: cfg.ayuGhostEnabled ? 1.0 : 0.52,
              duration: const Duration(milliseconds: 160),
              child: _switchRow(
                title: "Don't Send Typing",
                value: cfg.ayuDontSendTyping,
                onChanged: (v) => widget.store.updateConfig(
                  (c) => c.copyWith(ayuDontSendTyping: v),
                ),
              ),
            ),
            AnimatedOpacity(
              opacity: cfg.ayuGhostEnabled ? 1.0 : 0.52,
              duration: const Duration(milliseconds: 160),
              child: _switchRow(
                title: "Don't Send Online",
                value: cfg.ayuDontSendOnline,
                onChanged: (v) => widget.store.updateConfig(
                  (c) => c.copyWith(ayuDontSendOnline: v),
                ),
              ),
            ),
            AnimatedOpacity(
              opacity: cfg.ayuGhostEnabled ? 1.0 : 0.52,
              duration: const Duration(milliseconds: 160),
              child: _switchRow(
                title: 'Go Offline After Send',
                value: cfg.ayuOfflineAfterSend,
                onChanged: (v) => widget.store.updateConfig(
                  (c) => c.copyWith(ayuOfflineAfterSend: v),
                ),
              ),
            ),
            AnimatedOpacity(
              opacity: cfg.ayuGhostEnabled ? 1.0 : 0.52,
              duration: const Duration(milliseconds: 160),
              child: _switchRow(
                title: "Don't Read Stories",
                subtitle: 'View stories without sending seen receipts',
                value: cfg.ayuDontReadStories,
                onChanged: (v) => widget.store.updateConfig(
                  (c) => c.copyWith(ayuDontReadStories: v),
                ),
              ),
            ),
            AnimatedOpacity(
              opacity: cfg.ayuGhostEnabled ? 1.0 : 0.52,
              duration: const Duration(milliseconds: 160),
              child: _switchRow(
                title: "Don't Increment Views",
                subtitle: 'Avoid incrementing channel post view counters',
                value: cfg.ayuDontIncrementViews,
                onChanged: (v) => widget.store.updateConfig(
                  (c) => c.copyWith(ayuDontIncrementViews: v),
                ),
              ),
            ),
          ],
        ),
        ExteraSectionCaption(
          text:
              'Suppresses outgoing read receipts, typing indicators, and online status while Ghost Mode is enabled.',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionHeader(
          title: 'Streamer & Local Overrides',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16.0,
          children: <Widget>[
            _switchRow(
              title: 'Streamer Mode',
              subtitle: 'Mask sensitive peer metadata during screen capture',
              value: cfg.ayuStreamerMode,
              onChanged: (v) {
                widget.store.updateConfig(
                  (c) => c.copyWith(ayuStreamerMode: v),
                );
                widget.store.ayuDbAction(<String, dynamic>{
                  'action': 'set_streamer_mode',
                  'enabled': v,
                });
              },
            ),
            _switchRow(
              title: 'Hide Phone Number',
              subtitle: 'Hide your phone number in drawer and settings',
              value: cfg.hidePhoneNumber,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(hidePhoneNumber: v),
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              title: 'Local Hidden & Renamed Chats',
              subtitle: 'Manage local per-chat hide and custom name overrides',
              trailingText: widget.store.ayuPeerOverrides.isNotEmpty
                  ? '${widget.store.ayuPeerOverrides.length}'
                  : 'None',
              onTap: widget.onNavigate == null
                  ? null
                  : () => widget.onNavigate!(SettingsPageId.localHiddenChats),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Regex Filters',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16.0,
          children: <Widget>[
            _switchRow(
              title: 'Show Filtered Messages',
              subtitle: 'Temporarily reveal messages hidden by regex filters',
              value: widget.store.showFilteredMessages,
              onChanged: (_) => widget.store.toggleShowFilteredMessages(),
            ),
            for (var i = 0; i < filters.length; i++)
              _RegexFilterRow(
                palette: p,
                pattern: filters[i],
                onDelete: () => _removeRegexFilter(i),
              ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'add',
              iconColor: p.accent,
              title: 'Add Filter',
              titleColor: p.accent,
              onTap: () => _addRegexFilter(context),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Database Maintenance',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58.0,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'storage',
              iconColor: p.accent,
              title: 'Optimize Database (VACUUM)',
              subtitle: 'Compact SQLite storage and reclaim unused pages',
              onTap: () => widget.store.ayuDbAction(
                const <String, dynamic>{'action': 'vacuum'},
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'save',
              iconColor: p.accent,
              title: 'Export AyuStore DB',
              subtitle: 'Save a backup copy of your local history database',
              onTap: _exportAyuDb,
            ),
          ],
        ),
      ],
    );
  }
}

class _AyuHeroHeader extends StatelessWidget {
  const _AyuHeroHeader({
    required this.palette,
    required this.fontFamily,
    required this.ghostActive,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final bool ghostActive;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFF9061FF), Color(0xFF6B3EE8)],
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFF7C5CFF).withValues(
                    alpha: p.isDark ? 0.34 : 0.22,
                  ),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Center(
              child: SolarIcon(
                'ghost',
                size: 38,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'AyuGram Preferences',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 21.0,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            ghostActive
                ? 'Ghost Mode active · local history & anti-delete'
                : 'Anti-delete history, ghost mode & privacy overrides',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: ghostActive ? const Color(0xFF9D7BFF) : p.textSecondary,
              fontSize: 13.0,
              fontWeight: ghostActive ? FontWeight.w500 : FontWeight.w400,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
    );
  }
}

class LocalHiddenChatsPage extends StatefulWidget {
  const LocalHiddenChatsPage({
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
  State<LocalHiddenChatsPage> createState() => _LocalHiddenChatsPageState();
}

class _LocalHiddenChatsPageState extends State<LocalHiddenChatsPage> {
  @override
  void initState() {
    super.initState();
    widget.store.ayuDbAction(
      const <String, dynamic>{'action': 'list_peer_overrides'},
    );
  }

  String _resolveTitle(AyuPeerOverrideItem item) {
    if (item.customTitle.isNotEmpty) {
      return item.customTitle;
    }
    if (item.peerTitle.isNotEmpty) {
      return item.peerTitle;
    }
    for (final d in widget.store.dialogs) {
      if (d.peerId == item.peerId && d.title.isNotEmpty) {
        return d.title;
      }
    }
    return 'Chat ${item.peerId}';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final overrides = widget.store.ayuPeerOverrides
        .where((e) => e.peerId != 0)
        .toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Local Overrides (${overrides.length})',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58.0,
          children: overrides.isEmpty
              ? <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Row(
                      children: <Widget>[
                        SolarIcon('eye_off', size: 20, color: p.textSecondary),
                        const SizedBox(width: 12),
                        Text(
                          'No hidden or locally renamed chats.',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.8,
                            fontFamily: ff,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ]
              : <Widget>[
                  for (final item in overrides)
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: ff,
                      leading: ExteraIconBadge(
                        icon: 'eye_off',
                        color: p.accent,
                        palette: p,
                        style: cfg.settingsIconStyle,
                      ),
                      title: _resolveTitle(item),
                      subtitle: item.modeLabel.isNotEmpty
                          ? 'ID ${item.peerId} · ${item.modeLabel}'
                          : 'ID ${item.peerId}',
                      trailing: ExteraTonalButton(
                        palette: p,
                        fontFamily: ff,
                        label: 'Restore',
                        height: 30,
                        radius: 999,
                        expanded: false,
                        onTap: () {
                          widget.store.ayuDbAction(<String, dynamic>{
                            'action': 'clear_peer_override',
                            'peerId': item.peerId.toString(),
                          });
                          widget.store.showToast('Chat override cleared');
                        },
                      ),
                    ),
                ],
        ),
        ExteraSectionCaption(
          text:
              'Restoring a chat clears its local hidden flag and custom display title.',
          palette: p,
          fontFamily: ff,
        ),
      ],
    );
  }
}

class _RegexFilterRow extends StatefulWidget {
  const _RegexFilterRow({
    required this.palette,
    required this.pattern,
    required this.onDelete,
  });

  final ExteraPalette palette;
  final String pattern;
  final VoidCallback onDelete;

  @override
  State<_RegexFilterRow> createState() => _RegexFilterRowState();
}

class _RegexFilterRowState extends State<_RegexFilterRow> {
  bool _deleteHovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 30,
            height: 28,
            child: Center(
              child: SolarIcon('filter', size: 18, color: p.accent),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              widget.pattern,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13.5,
                fontFamily: ExteraTypography.monoFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Remove filter',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _deleteHovered = true),
              onExit: (_) => setState(() => _deleteHovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onDelete,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: _deleteHovered
                        ? p.danger.withValues(alpha: 0.14)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: SolarIcon('delete', size: 17, color: p.danger),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
