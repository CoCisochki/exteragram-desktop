import 'dart:async';

import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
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
  static const List<
      ({
        String tag,
        String label,
        String icon,
        Color color,
        List<String> aliases,
      })> _kCategories = <({
    String tag,
    String label,
    String icon,
    Color color,
    List<String> aliases,
  })>[
    (
      tag: 'images',
      label: 'Images',
      icon: 'photo',
      color: Color(0xFF399EF3),
      aliases: <String>['images', 'image', 'photos', 'photo'],
    ),
    (
      tag: 'stickers',
      label: 'Stickers',
      icon: 'sticker',
      color: Color(0xFFF5A623),
      aliases: <String>['stickers', 'sticker'],
    ),
    (
      tag: 'voice',
      label: 'Voice Messages',
      icon: 'mic',
      color: Color(0xFF34C759),
      aliases: <String>['voice', 'voice_messages', 'voices', 'audio'],
    ),
    (
      tag: 'video_messages',
      label: 'Video Messages',
      icon: 'video',
      color: Color(0xFF7D7BE6),
      aliases: <String>[
        'video_messages',
        'round_videos',
        'videomessages',
        'video',
      ],
    ),
    (
      tag: 'animations',
      label: 'Animations',
      icon: 'gif',
      color: Color(0xFF22B8CF),
      aliases: <String>['animations', 'animation', 'gifs', 'gif'],
    ),
    (
      tag: 'other',
      label: 'Other',
      icon: 'file',
      color: Color(0xFF6B7B8C),
      aliases: <String>['other', 'files', 'documents'],
    ),
    (
      tag: 'big_files',
      label: 'Large Files',
      icon: 'storage',
      color: Color(0xFFE5484D),
      aliases: <String>['big_files', 'large_files', 'bigfiles', 'media'],
    ),
  ];

  // Bytes: 1GB, 2GB, 4GB, 8GB, 16GB, 32GB, 0 (No Limit).
  static const List<({int bytes, String label})> _kSizeSteps =
      <({int bytes, String label})>[
    (bytes: 1 * 1024 * 1024 * 1024, label: '1 GB'),
    (bytes: 2 * 1024 * 1024 * 1024, label: '2 GB'),
    (bytes: 4 * 1024 * 1024 * 1024, label: '4 GB'),
    (bytes: 8 * 1024 * 1024 * 1024, label: '8 GB'),
    (bytes: 16 * 1024 * 1024 * 1024, label: '16 GB'),
    (bytes: 32 * 1024 * 1024 * 1024, label: '32 GB'),
    (bytes: 0, label: 'No Limit'),
  ];

  // Seconds: 3 days, 1 week, 1 month, 0 (Forever).
  static const List<({int seconds, String label})> _kTtlSteps =
      <({int seconds, String label})>[
    (seconds: 3 * 86400, label: '3 Days'),
    (seconds: 7 * 86400, label: '1 Week'),
    (seconds: 30 * 86400, label: '1 Month'),
    (seconds: 0, label: 'Forever'),
  ];

  int? _pendingSizeIdx;
  int? _pendingTtlIdx;
  int? _pendingCommitSizeIdx;
  int? _pendingCommitTtlIdx;
  Timer? _limitsDebounce;

  @override
  void initState() {
    super.initState();
    widget.store.loadStorage();
    widget.store.storageAction(const <String, dynamic>{'action': 'load'});
    widget.store.requestAyuStats();
  }

  @override
  void dispose() {
    _limitsDebounce?.cancel();
    final sizeIdx = _pendingCommitSizeIdx;
    final ttlIdx = _pendingCommitTtlIdx;
    if (sizeIdx != null && ttlIdx != null) {
      _pendingCommitSizeIdx = null;
      _pendingCommitTtlIdx = null;
      widget.store.storageAction(<String, dynamic>{
        'action': 'set_limits',
        'sizeLimitBytes': _kSizeSteps[sizeIdx].bytes,
        'timeLimitSeconds': _kTtlSteps[ttlIdx].seconds,
      });
    }
    super.dispose();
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

  int _sizeIndexFromBytes(int bytes) {
    if (bytes <= 0) {
      return _kSizeSteps.length - 1;
    }
    var best = 0;
    var bestDiff = (bytes - _kSizeSteps.first.bytes).abs();
    for (var i = 1; i < _kSizeSteps.length - 1; i++) {
      final diff = (bytes - _kSizeSteps[i].bytes).abs();
      if (diff < bestDiff) {
        best = i;
        bestDiff = diff;
      }
    }
    return best;
  }

  int _ttlIndexFromSeconds(int seconds) {
    if (seconds <= 0) {
      return _kTtlSteps.length - 1;
    }
    var best = 0;
    var bestDiff = (seconds - _kTtlSteps.first.seconds).abs();
    for (var i = 1; i < _kTtlSteps.length - 1; i++) {
      final diff = (seconds - _kTtlSteps[i].seconds).abs();
      if (diff < bestDiff) {
        best = i;
        bestDiff = diff;
      }
    }
    return best;
  }

  void _scheduleCommitLimits(int sizeIdx, int ttlIdx) {
    _limitsDebounce?.cancel();
    _pendingCommitSizeIdx = sizeIdx;
    _pendingCommitTtlIdx = ttlIdx;
    _limitsDebounce = Timer(const Duration(milliseconds: 280), () {
      _pendingCommitSizeIdx = null;
      _pendingCommitTtlIdx = null;
      if (!mounted) {
        return;
      }
      widget.store.storageAction(<String, dynamic>{
        'action': 'set_limits',
        'sizeLimitBytes': _kSizeSteps[sizeIdx].bytes,
        'timeLimitSeconds': _kTtlSteps[ttlIdx].seconds,
      });
    });
  }

  StorageCategoryStat? _findCategoryStat(
    StorageStatsData detailed,
    List<String> aliases,
  ) {
    for (final stat in detailed.categories) {
      final key = stat.category.trim().toLowerCase();
      if (aliases.contains(key)) {
        return stat;
      }
    }
    return null;
  }

  int _numericTagForCategory(String tag, int? statTag) {
    if (statTag != null && statTag > 0) {
      return statTag;
    }
    return switch (tag) {
      'images' => 1,
      'stickers' => 2,
      'voice' => 3,
      'video_messages' => 4,
      'animations' => 5,
      _ => 0,
    };
  }

  Future<void> _clearCategory({
    required String tag,
    required int numericTag,
    required String label,
    required bool isBigFiles,
  }) async {
    widget.store.storageAction(
      isBigFiles
          ? const <String, dynamic>{'action': 'clear_big_files'}
          : <String, dynamic>{
              'action': 'clear_tag',
              'tag': numericTag,
              'category': tag,
            },
    );
    widget.store.showToast('$label cache cleared');
  }

  Future<void> _confirmClearLocalCache() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      title: 'Clear All Cache',
      message: 'Remove all temporary cached files and thumbnails from this '
          'device? Cloud media will remain accessible in Telegram.',
      confirmLabel: 'Clear All',
      destructive: true,
      fontFamily: widget.fontFamily,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.storageAction(const <String, dynamic>{'action': 'clear_all'});
    widget.store.storageAction(const <String, dynamic>{'action': 'load'});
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

  Widget _buildDistributionBar(
    ExteraPalette p,
    StorageStatsData detailed,
    int ayuBytes,
  ) {
    final segments = <({Color color, int bytes})>[];
    for (final cat in _kCategories) {
      final stat = _findCategoryStat(detailed, cat.aliases);
      final bytes = stat?.bytes ?? 0;
      if (bytes > 0) {
        segments.add((color: cat.color, bytes: bytes));
      }
    }
    if (ayuBytes > 0) {
      segments.add((color: const Color(0xFFEAA368), bytes: ayuBytes));
    }

    final total = segments.fold<int>(0, (acc, s) => acc + s.bytes);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: SizedBox(
          height: 8,
          child: total <= 0
              ? ColoredBox(
                  color: p.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.07),
                )
              : Row(
                  children: <Widget>[
                    for (var i = 0; i < segments.length; i++) ...<Widget>[
                      Expanded(
                        flex: (segments[i].bytes * 1000 ~/ total).clamp(1, 1000),
                        child: ColoredBox(
                          color: segments[i].color,
                          child: const SizedBox.expand(),
                        ),
                      ),
                      if (i < segments.length - 1) const SizedBox(width: 2),
                    ],
                  ],
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final st = widget.store.storageStats;
    final detailed = widget.store.detailedStorageStats;
    final ayu = widget.store.ayuStats;
    final core = widget.store.coreSettings;

    final totalBytes =
        detailed.totalBytes > 0 ? detailed.totalBytes : st.totalBytes;
    final itemCount =
        detailed.filesCount > 0 ? detailed.filesCount : st.itemCount;
    final ayuBytes = detailed.ayuCacheBytes > 0
        ? detailed.ayuCacheBytes
        : (ayu.mediaCacheMb * 1024 * 1024).round();
    final sizeIdx =
        _pendingSizeIdx ?? _sizeIndexFromBytes(detailed.cacheSizeLimitBytes);
    final ttlIdx =
        _pendingTtlIdx ?? _ttlIndexFromSeconds(detailed.timeLimitSeconds);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Disk and Network Usage',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          showDividers: false,
          children: <Widget>[
            _buildDistributionBar(p, detailed, ayuBytes),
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
              subtitle: itemCount > 0
                  ? '$itemCount cached ${itemCount == 1 ? 'item' : 'items'} · DB ${_formatBytes(st.dbBytes)}'
                  : 'Combined local storage',
              trailingText: _formatBytes(totalBytes),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 60),
              child: ColoredBox(
                color: (p.isDark ? Colors.white : Colors.black)
                    .withValues(alpha: 0.05),
                child: const SizedBox(width: double.infinity, height: 0.75),
              ),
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
              subtitle:
                  '${formatGroupedInt(ayu.deletedCount)} deleted · ${formatGroupedInt(ayu.editCount)} edits',
              trailingText: detailed.ayuCacheBytes > 0
                  ? _formatBytes(detailed.ayuCacheBytes)
                  : _formatMb(ayu.mediaCacheMb),
              onTap: (ayu.mediaCacheMb > 0 || detailed.ayuCacheBytes > 0)
                  ? _confirmClearAyuMediaCache
                  : null,
            ),
            Padding(
              padding: const EdgeInsets.only(left: 60),
              child: ColoredBox(
                color: (p.isDark ? Colors.white : Colors.black)
                    .withValues(alpha: 0.05),
                child: const SizedBox(width: double.infinity, height: 0.75),
              ),
            ),
            ExteraDestructiveRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'delete',
              title: 'Clear All Cache',
              onTap: _confirmClearLocalCache,
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Cache Breakdown',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 60,
          children: <Widget>[
            for (final cat in _kCategories)
              Builder(
                builder: (context) {
                  final stat = _findCategoryStat(detailed, cat.aliases);
                  final bytes = stat?.bytes ?? 0;
                  final count = stat?.count ?? 0;
                  final effectiveTag = (stat != null && stat.category.isNotEmpty)
                      ? stat.category
                      : cat.tag;
                  final isBig = cat.tag == 'big_files';
                  final sub = count > 0
                      ? '$count ${count == 1 ? 'item' : 'items'} · ${_formatBytes(bytes)}'
                      : _formatBytes(bytes);
                  return ExteraSettingsRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    leading: ExteraIconBadge(
                      icon: cat.icon,
                      color: cat.color,
                      palette: p,
                      style: cfg.settingsIconStyle,
                    ),
                    title: cat.label,
                    subtitle: sub,
                    trailing: _ClearPill(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      enabled:
                          detailed.categories.isNotEmpty && (bytes > 0 || count > 0),
                      onTap: () => _clearCategory(
                        tag: effectiveTag,
                        numericTag: _numericTagForCategory(
                          effectiveTag,
                          stat?.tag,
                        ),
                        label: cat.label,
                        isBigFiles: isBig,
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Cache Limits',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSliderRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: 'Max Cache Size',
              valueLabel: _kSizeSteps[sizeIdx].label,
              value: sizeIdx.toDouble(),
              min: 0,
              max: (_kSizeSteps.length - 1).toDouble(),
              divisions: _kSizeSteps.length - 1,
              md3Controls: cfg.newSliderStyle,
              onChanged: (v) {
                final next = v.round().clamp(0, _kSizeSteps.length - 1);
                setState(() => _pendingSizeIdx = next);
                _scheduleCommitLimits(next, ttlIdx);
              },
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: 'Keep Media',
              valueLabel: _kTtlSteps[ttlIdx].label,
              value: ttlIdx.toDouble(),
              min: 0,
              max: (_kTtlSteps.length - 1).toDouble(),
              divisions: _kTtlSteps.length - 1,
              md3Controls: cfg.newSliderStyle,
              onChanged: (v) {
                final next = v.round().clamp(0, _kTtlSteps.length - 1);
                setState(() => _pendingTtlIdx = next);
                _scheduleCommitLimits(sizeIdx, next);
              },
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
          title: 'Automatic Media Download',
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
              icon: 'profile',
              title: 'In Private Chats',
              switchValue: core.autoDownloadPrivate,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) =>
                  widget.store.setCoreBool('autoDownloadPrivate', v),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'group',
              title: 'In Groups',
              switchValue: core.autoDownloadGroups,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) =>
                  widget.store.setCoreBool('autoDownloadGroups', v),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'channel',
              title: 'In Channels',
              switchValue: core.autoDownloadChannels,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) =>
                  widget.store.setCoreBool('autoDownloadChannels', v),
            ),
            ExteraSettingsPickerRow<int>(
              palette: p,
              config: cfg,
              fontFamily: widget.fontFamily,
              icon: 'speed',
              iconColor: p.textSecondary,
              title: 'Download Speed Boost',
              subtitle: 'Parallel MTProto download connections for media',
              value: cfg.downloadBoostLevel.clamp(0, 2),
              options: const <ExteraPickerOption<int>>[
                ExteraPickerOption(value: 0, label: 'Off'),
                ExteraPickerOption(value: 1, label: 'Fast'),
                ExteraPickerOption(value: 2, label: 'Extreme'),
              ],
              onChanged: (level) {
                widget.store.updateConfig(
                  (c) => c.copyWith(downloadBoostLevel: level),
                );
                widget.store.setDownloadBoost(level);
              },
            ),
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

class _ClearPill extends StatelessWidget {
  const _ClearPill({
    required this.palette,
    required this.fontFamily,
    required this.enabled,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ExteraTonalButton(
      palette: palette,
      fontFamily: fontFamily,
      label: 'Clear',
      height: 30,
      radius: 999,
      expanded: false,
      onTap: enabled ? onTap : null,
    );
  }
}
