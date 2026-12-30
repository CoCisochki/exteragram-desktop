import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../ayu_history_modal.dart';
import '../extera_m3_controls.dart';
import '../peer_avatar.dart';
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
  int _lastAyuDbSeq = 0;
  Map<String, dynamic>? _lastAyuDbRes;
  bool _expectingVacuum = false;
  bool _expectingExport = false;

  @override
  void initState() {
    super.initState();
    _lastAyuDbRes = widget.store.ayuDbActionNotifier.value;
    _lastAyuDbSeq = (_lastAyuDbRes?['seq'] as num?)?.toInt() ?? 0;
    widget.store.requestAyuStats();
    widget.store.loadAyuRegexFilters();
    widget.store.loadAyuSpyLog();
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
      _lastAyuDbRes = widget.store.ayuDbActionNotifier.value;
      _lastAyuDbSeq = (_lastAyuDbRes?['seq'] as num?)?.toInt() ?? 0;
      _expectingVacuum = false;
      _expectingExport = false;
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
    _expectingExport = true;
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
    final seq = (res['seq'] as num?)?.toInt() ?? 0;
    if (seq > 0) {
      if (seq <= _lastAyuDbSeq) {
        return;
      }
      _lastAyuDbSeq = seq;
    } else if (identical(res, _lastAyuDbRes)) {
      return;
    }
    _lastAyuDbRes = res;
    final action = res['action'] as String? ?? '';
    final ok = res['ok'] as bool? ?? false;
    final err = (res['error'] as String? ?? '').trim();
    if (action == 'vacuum') {
      if (!_expectingVacuum) {
        return;
      }
      _expectingVacuum = false;
      if (ok) {
        widget.store.showToast('Database optimized');
      } else {
        widget.store.showToast(err.isNotEmpty ? err : 'Database vacuum failed');
      }
    } else if (action == 'export') {
      if (!_expectingExport) {
        return;
      }
      _expectingExport = false;
      if (ok) {
        widget.store.showToast('AyuStore database exported');
      } else {
        widget.store.showToast(err.isNotEmpty ? err : 'Database export failed');
      }
    } else if (!ok && err.isNotEmpty) {
      widget.store.showToast(err);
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

  Future<void> _openAddPersistentFilterDialog(BuildContext context) async {
    await showExteraDialog<void>(
      context: context,
      builder: (_) => _AddAyuFilterDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
      ),
    );
  }

  Future<void> _openSpyLogDialog(BuildContext context) async {
    widget.store.loadAyuSpyLog();
    await showExteraDialog<void>(
      context: context,
      builder: (_) => _AyuSpyLogDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
      ),
    );
  }

  String _peerLabelForFilter(int peerId) {
    if (peerId == 0) {
      return 'Global (All Chats)';
    }
    for (final d in widget.store.dialogs) {
      if (d.peerId == peerId && d.title.trim().isNotEmpty) {
        return d.title.trim();
      }
    }
    final prof = widget.store.profileFor(peerId);
    if (prof != null && prof.title.trim().isNotEmpty) {
      return prof.title.trim();
    }
    return 'Chat $peerId';
  }

  void _removeLegacyRegexFilter(int index) {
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
    final persistentFilters = widget.store.ayuRegexFilters;
    final legacyFilters = cfg.ayuRegexFilters;
    final spyLog = widget.store.ayuSpyLog;
    final radius = cfg.sectionRadius;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.ayuPreferences),
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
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
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'history',
              iconColor: const Color(0xFF8B5CF6),
              title: 'Deleted & Edited Archive',
              subtitle: 'Browse and export local message history',
              trailingText:
                  formatGroupedInt(stats.deletedCount + stats.editCount),
              showChevron: true,
              onTap: () => showAyuHistoryModal(
                context,
                widget.store,
                fontFamily: ff,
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
          title: 'Regex Filters & Shadow-Ban',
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
            for (final item in persistentFilters)
              _PersistentRegexFilterRow(
                palette: p,
                config: cfg,
                fontFamily: ff,
                item: item,
                scopeLabel: _peerLabelForFilter(item.peerId),
                onToggle: (v) => widget.store.toggleAyuRegexFilter(item.id, v),
                onDelete: () => widget.store.deleteAyuRegexFilter(item.id),
              ),
            for (var i = 0; i < legacyFilters.length; i++)
              _RegexFilterRow(
                palette: p,
                pattern: legacyFilters[i],
                onDelete: () => _removeLegacyRegexFilter(i),
              ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'add',
              iconColor: p.accent,
              title: 'Add Filter or Shadow-Ban',
              titleColor: p.accent,
              subtitle: 'Global or per-chat regex, or shadow-ban a user ID',
              onTap: () => _openAddPersistentFilterDialog(context),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Online Activity Log (Spy)',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            _switchRow(
              title: 'Log Online / Offline Activity',
              subtitle: 'Record observed user online and offline transitions locally',
              value: widget.store.ayuSpyEnabled,
              onChanged: widget.store.setAyuSpyEnabled,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'history',
              iconColor: p.accent,
              title: 'Activity Log',
              subtitle: spyLog.isEmpty
                  ? 'No online/offline events logged yet'
                  : 'Latest: ${spyLog.first.peerName.isNotEmpty ? spyLog.first.peerName : 'User ${spyLog.first.peerId}'} (${spyLog.first.online ? 'online' : 'offline'})',
              trailingText: '${spyLog.length}',
              showChevron: true,
              onTap: () => _openSpyLogDialog(context),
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
              onTap: () {
                _expectingVacuum = true;
                widget.store.ayuDbAction(
                  const <String, dynamic>{'action': 'vacuum'},
                );
              },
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
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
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


class _PersistentRegexFilterRow extends StatefulWidget {
  const _PersistentRegexFilterRow({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.item,
    required this.scopeLabel,
    required this.onToggle,
    required this.onDelete,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final AyuRegexFilterItem item;
  final String scopeLabel;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  State<_PersistentRegexFilterRow> createState() =>
      _PersistentRegexFilterRowState();
}

class _PersistentRegexFilterRowState extends State<_PersistentRegexFilterRow> {
  bool _deleteHovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final item = widget.item;
    final title = item.isShadowBanUser
        ? 'Shadow-ban User ${item.targetUserId}'
        : item.pattern;
    final details = item.isShadowBanUser
        ? widget.scopeLabel
        : '${widget.scopeLabel} • ${item.caseInsensitive ? 'Case-insensitive' : 'Case-sensitive'}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 30,
            height: 28,
            child: Center(
              child: SolarIcon(
                item.isShadowBanUser ? 'block' : 'filter',
                size: 18,
                color: item.isShadowBanUser ? p.danger : p.accent,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: item.enabled ? p.textPrimary : p.textMuted,
                    fontSize: 13.5,
                    fontFamily: item.isShadowBanUser
                        ? ff
                        : ExteraTypography.monoFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  details,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.0,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ExteraM3Switch(
            palette: p,
            value: item.enabled,
            md3: widget.config.md3Controls,
            transitionMode: widget.config.transitionMode,
            onChanged: widget.onToggle,
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: 'Remove',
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

class _AddAyuFilterDialog extends StatefulWidget {
  const _AddAyuFilterDialog({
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
  State<_AddAyuFilterDialog> createState() => _AddAyuFilterDialogState();
}

class _AddAyuFilterDialogState extends State<_AddAyuFilterDialog> {
  final TextEditingController _patternCtrl = TextEditingController();
  final TextEditingController _userIdCtrl = TextEditingController();
  bool _isShadowBan = false;
  bool _caseInsensitive = true;
  bool _perChatScope = false;
  int _selectedPeerId = 0;
  String? _errorText;

  @override
  void dispose() {
    _patternCtrl.dispose();
    _userIdCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final scopePeerId = _perChatScope ? _selectedPeerId : 0;
    if (_perChatScope && scopePeerId == 0) {
      setState(() => _errorText = 'Select a target chat for per-chat scope.');
      return;
    }
    if (_isShadowBan) {
      final uid = parseUint64Id(_userIdCtrl.text.trim());
      if (uid == 0) {
        setState(() => _errorText = 'Enter a valid numeric user ID.');
        return;
      }
      widget.store.addAyuRegexFilter(
        '',
        peerId: scopePeerId,
        isShadowBanUser: true,
        targetUserId: uid,
      );
      Navigator.of(context).pop();
      return;
    }
    final pattern = _patternCtrl.text.trim();
    if (pattern.isEmpty) {
      setState(() => _errorText = 'Enter a regular expression pattern.');
      return;
    }
    try {
      RegExp(pattern, caseSensitive: !_caseInsensitive, multiLine: true);
    } catch (_) {
      setState(() => _errorText = 'Invalid regular expression syntax.');
      return;
    }
    widget.store.addAyuRegexFilter(
      pattern,
      peerId: scopePeerId,
      caseInsensitive: _caseInsensitive,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final dialogs = widget.store.dialogs;
    final userDialogs = dialogs
        .where((d) => d.peerKind == 'user' && d.peerId != 0)
        .take(20)
        .toList(growable: false);

    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Add Filter or Shadow-Ban',
      fontFamily: ff,
      width: 440,
      maxHeight: 590,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraPillSelector<bool>(
              palette: p,
              fontFamily: ff,
              value: _isShadowBan,
              options: const <({bool value, String label})>[
                (value: false, label: 'Regex Filter'),
                (value: true, label: 'Shadow-Ban User'),
              ],
              onChanged: (v) => setState(() {
                _isShadowBan = v;
                _errorText = null;
              }),
            ),
            const SizedBox(height: 12),
            if (!_isShadowBan) ...<Widget>[
              ExteraTextField(
                controller: _patternCtrl,
                palette: p,
                fontFamily: ExteraTypography.monoFamily,
                prefixIcon: 'filter',
                labelText: 'Regex Pattern',
                hintText: r'\badvertisement\b',
                autofocus: true,
              ),
              const SizedBox(height: 10),
              ExteraSectionCard(
                palette: p,
                margin: EdgeInsets.zero,
                radius: 14,
                showDividers: false,
                children: <Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: ff,
                    title: 'Case Insensitive',
                    switchValue: _caseInsensitive,
                    md3Controls: widget.config.md3Controls,
                    transitionMode: widget.config.transitionMode,
                    onSwitchChanged: (v) => setState(() => _caseInsensitive = v),
                  ),
                ],
              ),
            ] else ...<Widget>[
              ExteraTextField(
                controller: _userIdCtrl,
                palette: p,
                fontFamily: ff,
                prefixIcon: 'block',
                labelText: 'Target User ID',
                hintText: 'Numeric Telegram user ID',
                keyboardType: TextInputType.number,
                autofocus: true,
              ),
              if (userDialogs.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  'Quick Select User',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: userDialogs.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (ctx, i) {
                      final u = userDialogs[i];
                      return ExteraSpringTap(
                        onTap: () => setState(() {
                          _userIdCtrl.text = '${u.peerId}';
                          _errorText = null;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: p.accentSoft.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              PeerAvatar(
                                size: 22,
                                colorIndex: u.colorIndex,
                                initials: u.initials,
                                store: widget.store,
                                peerId: u.peerId,
                                hasAvatar: u.hasAvatar,
                                avatarCorners: widget.config.avatarCorners,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                u.title,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 12.5,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
            ExteraPillSelector<bool>(
              palette: p,
              fontFamily: ff,
              value: _perChatScope,
              options: const <({bool value, String label})>[
                (value: false, label: 'Global (All Chats)'),
                (value: true, label: 'Specific Chat'),
              ],
              onChanged: (v) => setState(() {
                _perChatScope = v;
                if (v && _selectedPeerId == 0 && dialogs.isNotEmpty) {
                  _selectedPeerId = dialogs.first.peerId;
                }
                _errorText = null;
              }),
            ),
            if (_perChatScope) ...<Widget>[
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 165),
                child: ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: 14,
                  dividerIndent: 52,
                  children: <Widget>[
                    SizedBox(
                      height: 160,
                      child: ListView.builder(
                        itemCount: dialogs.length,
                        itemBuilder: (ctx, i) {
                          final d = dialogs[i];
                          final selected = d.peerId == _selectedPeerId;
                          return ExteraSettingsRow(
                            palette: p,
                            fontFamily: ff,
                            minHeight: 44,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            leading: PeerAvatar(
                              size: 28,
                              colorIndex: d.colorIndex,
                              initials: d.initials,
                              store: widget.store,
                              peerId: d.peerId,
                              hasAvatar: d.hasAvatar,
                              avatarCorners: widget.config.avatarCorners,
                            ),
                            title: d.title,
                            trailing: selected
                                ? SolarIcon(
                                    'check_circle',
                                    size: 18,
                                    color: p.accent,
                                  )
                                : null,
                            onTap: () =>
                                setState(() => _selectedPeerId = d.peerId),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: 10),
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
                    label: 'Add',
                    icon: 'check',
                    onTap: _submit,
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

class _AyuSpyLogDialog extends StatefulWidget {
  const _AyuSpyLogDialog({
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
  State<_AyuSpyLogDialog> createState() => _AyuSpyLogDialogState();
}

class _AyuSpyLogDialogState extends State<_AyuSpyLogDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _formatTs(int unixSec) {
    if (unixSec <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)} · '
        '${two(dt.day)}/${two(dt.month)}';
  }

  Future<void> _confirmClear() async {
    final ok = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Clear Activity Log',
      message: 'Delete all recorded online and offline transitions?',
      confirmLabel: 'Clear Log',
      destructive: true,
    );
    if (!mounted || !ok) {
      return;
    }
    widget.store.clearAyuSpyLog();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final q = _query.trim().toLowerCase();
        final entries = widget.store.ayuSpyLog.where((e) {
          if (q.isEmpty) {
            return true;
          }
          return e.peerName.toLowerCase().contains(q) ||
              '${e.peerId}'.contains(q);
        }).toList(growable: false);

        return ExteraDialogShell(
          palette: p,
          config: widget.config,
          title: 'Online Activity Log',
          fontFamily: ff,
          width: 470,
          maxHeight: 600,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: ExteraSearchBar(
                  controller: _searchCtrl,
                  palette: p,
                  fontFamily: ff,
                  hintText: 'Filter by user name or ID',
                  onChanged: (v) => setState(() => _query = v),
                  onClear: () {
                    _searchCtrl.clear();
                    setState(() => _query = '');
                  },
                ),
              ),
              Flexible(
                child: entries.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          widget.store.ayuSpyEnabled
                              ? 'No matching activity events recorded yet.'
                              : 'Online activity logging is currently off.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.5,
                            fontFamily: ff,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => ColoredBox(
                          color: (p.isDark ? Colors.white : Colors.black)
                              .withValues(alpha: 0.05),
                          child: const SizedBox(
                            width: double.infinity,
                            height: 0.75,
                          ),
                        ),
                        itemBuilder: (ctx, i) {
                          final item = entries[i];
                          final name = item.peerName.trim().isNotEmpty
                              ? item.peerName.trim()
                              : 'User ${item.peerId}';
                          final statusColor = item.online
                              ? const Color(0xFF34C759)
                              : p.textMuted;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Row(
                              children: <Widget>[
                                Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: statusColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Text(
                                        name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 13.8,
                                          fontWeight: FontWeight.w500,
                                          fontFamily: ff,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        item.online ? 'Online' : 'Offline',
                                        style: TextStyle(
                                          color: statusColor,
                                          fontSize: 12.0,
                                          fontWeight: FontWeight.w500,
                                          fontFamily: ff,
                                          fontFamilyFallback:
                                              ExteraTypography.fallbackChain,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  _formatTs(item.ts),
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12.0,
                                    fontFamily: ff,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: ff,
                        label: 'Refresh',
                        onTap: () => widget.store.loadAyuSpyLog(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraDangerButton(
                        palette: p,
                        fontFamily: ff,
                        icon: 'delete',
                        label: 'Clear Log',
                        onTap: entries.isEmpty ? null : _confirmClear,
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
