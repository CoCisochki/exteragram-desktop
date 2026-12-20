import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import 'settings_routes.dart';

class StoragePage extends StatefulWidget {
  const StoragePage({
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
  State<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<StoragePage> {
  @override
  void initState() {
    super.initState();
    widget.store.loadStorage();
    widget.store.requestAyuStats();
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) {
      return '0 B';
    }
    const kb = 1024.0;
    const mb = kb * 1024.0;
    const gb = mb * 1024.0;
    if (bytes < kb) {
      return '$bytes B';
    }
    if (bytes < mb) {
      return '${(bytes / kb).toStringAsFixed(1)} KB';
    }
    if (bytes < gb) {
      return '${(bytes / mb).toStringAsFixed(1)} MB';
    }
    return '${(bytes / gb).toStringAsFixed(2)} GB';
  }

  String _formatMb(double mb) {
    if (mb <= 0.0) {
      return '0 B';
    }
    return _formatBytes((mb * 1024.0 * 1024.0).round());
  }

  Future<void> _confirmClearLocalCache() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      title: 'Clear Local Cache',
      message: 'Remove all temporary cached files and thumbnails from this '
          'device? Cloud media will remain accessible in Telegram.',
      confirmLabel: 'Clear Cache',
      destructive: true,
      fontFamily: widget.fontFamily,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.clearStorage();
    widget.store.showToast('Local cache cleared');
  }

  Future<void> _confirmClearAyuMediaCache() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      title: 'Clear Deleted Media Cache',
      message: 'Remove locally archived media files saved by AyuGram '
          'anti-delete? Text history entries will be kept.',
      confirmLabel: 'Clear Media',
      destructive: true,
      fontFamily: widget.fontFamily,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.clearAyuMediaCache();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final st = widget.store.storageStats;
    final ayu = widget.store.ayuStats;
    final core = widget.store.coreSettings;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Disk and network usage',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 60,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: ExteraIconBadge(
                icon: 'settings_data',
                color: const Color(0xFF399EF3),
                palette: p,
                style: cfg.settingsIconStyle,
              ),
              title: 'Database Cache',
              subtitle: 'Local thumbnails and metadata',
              trailingText: _formatBytes(st.dbBytes),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: ExteraIconBadge(
                icon: 'settings_folders',
                color: const Color(0xFF4CAF50),
                palette: p,
                style: cfg.settingsIconStyle,
              ),
              title: 'Media Cache',
              subtitle: 'Photos, videos, and files',
              trailingText: _formatBytes(st.mediaBytes),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: ExteraIconBadge(
                icon: 'settings_advanced',
                color: const Color(0xFF7D7BE6),
                palette: p,
                style: cfg.settingsIconStyle,
              ),
              title: 'Total Cache',
              subtitle: st.itemCount > 0
                  ? '${st.itemCount} cached items'
                  : 'Combined local storage',
              trailingText: _formatBytes(st.totalBytes),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              leading: ExteraIconBadge(
                icon: 'ghost',
                color: const Color(0xFFEAA368),
                palette: p,
                style: cfg.settingsIconStyle,
              ),
              title: 'AyuGram Deleted Media Cache',
              subtitle: '${ayu.deletedCount} deleted · ${ayu.editCount} edits',
              trailingText: _formatMb(ayu.mediaCacheMb),
              onTap: ayu.mediaCacheMb > 0 ? _confirmClearAyuMediaCache : null,
            ),
            ExteraDestructiveRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'delete',
              title: 'Clear Local Cache',
              onTap: _confirmClearLocalCache,
            ),
          ],
        ),
        ExteraSectionCaption(
          text: ayu.mediaCacheMb > 0
              ? 'Tap AyuGram Deleted Media Cache to clear locally archived media files.'
              : 'All media will stay in the Telegram cloud and can be re-downloaded if needed.',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionHeader(
          title: 'Downloads',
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
              icon: 'download',
              title: 'Ask Download Path',
              subtitle: 'Prompt for destination folder when saving files',
              switchValue: core.askDownloadPath,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) =>
                  widget.store.setCoreBool('askDownloadPath', v),
            ),
          ],
        ),
      ],
    );
  }
}
