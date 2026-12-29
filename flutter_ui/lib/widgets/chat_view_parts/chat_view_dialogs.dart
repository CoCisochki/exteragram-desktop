part of '../chat_view.dart';

Future<({int id, String name})?> _showSearchSenderPickerDialog(
  BuildContext context,
  ChatStore store,
  List<({int id, String name, int colorIndex, bool hasAvatar})> senders,
  int selectedId,
) {
  final p = store.palette;
  final config = store.config;
  final fontFamily = ExteraTypography.fontFamily(config.fontMode);
  return showExteraDialog<({int id, String name})>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return ExteraDialogShell(
        palette: p,
        config: config,
        title: 'Filter by Sender',
        width: 360,
        maxHeight: 460,
        fontFamily: fontFamily,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          children: <Widget>[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(dialogCtx).pop((id: 0, name: '')),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: selectedId == 0 ? p.accentSoft : p.searchBg.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'All Senders',
                  style: TextStyle(
                    color: selectedId == 0 ? p.accent : p.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            for (final s in senders) ...<Widget>[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    Navigator.of(dialogCtx).pop((id: s.id, name: s.name)),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: selectedId == s.id ? p.accentSoft : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: <Widget>[
                      PeerAvatar(
                        size: 30,
                        colorIndex: s.colorIndex,
                        initials: s.name.isNotEmpty
                            ? s.name.characters.first.toUpperCase()
                            : '?',
                        store: store,
                        peerId: s.id,
                        hasAvatar: s.hasAvatar,
                        avatarCorners: config.avatarCorners,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          config.ayuStreamerMode
                              ? store.redactForStreamer(s.name)
                              : s.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selectedId == s.id ? p.accent : p.textPrimary,
                            fontSize: 13.2,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}

Future<({int minDate, int maxDate, String label})?> _showSearchDatePickerDialog(
  BuildContext context,
  ExteraPalette palette,
  ExteraConfig config, {
  int initialMinDate = 0,
}) {
  final fontFamily = ExteraTypography.fontFamily(config.fontMode);
  final now = DateTime.now();
  var displayMonth = initialMinDate > 0
      ? DateTime.fromMillisecondsSinceEpoch(initialMinDate * 1000).toLocal()
      : now;
  displayMonth = DateTime(displayMonth.year, displayMonth.month, 1);

  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  ({int minDate, int maxDate, String label}) rangeForDay(DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day, 23, 59, 59);
    return (
      minDate: start.millisecondsSinceEpoch ~/ 1000,
      maxDate: end.millisecondsSinceEpoch ~/ 1000,
      label: '${months[day.month - 1]} ${day.day}',
    );
  }

  return showExteraDialog<({int minDate, int maxDate, String label})>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          final daysInMonth =
              DateTime(displayMonth.year, displayMonth.month + 1, 0).day;
          final firstWeekday =
              DateTime(displayMonth.year, displayMonth.month, 1).weekday; // 1=Mon
          final leadingEmpty = firstWeekday - 1;

          return ExteraDialogShell(
            palette: palette,
            config: config,
            title: 'Filter by Date',
            width: 340,
            maxHeight: 420,
            fontFamily: fontFamily,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setDialogState(() {
                          displayMonth = DateTime(
                            displayMonth.year,
                            displayMonth.month - 1,
                            1,
                          );
                        }),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: SolarIcon(
                            'back',
                            size: 16,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${months[displayMonth.month - 1]} ${displayMonth.year}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setDialogState(() {
                          displayMonth = DateTime(
                            displayMonth.year,
                            displayMonth.month + 1,
                            1,
                          );
                        }),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: SolarIcon(
                            'chevron_right',
                            size: 16,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      for (final w in const <String>[
                        'M',
                        'T',
                        'W',
                        'T',
                        'F',
                        'S',
                        'S',
                      ])
                        Expanded(
                          child: Text(
                            w,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: palette.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                    ),
                    itemCount: leadingEmpty + daysInMonth,
                    itemBuilder: (context, idx) {
                      if (idx < leadingEmpty) {
                        return const SizedBox.shrink();
                      }
                      final dayNum = idx - leadingEmpty + 1;
                      final date = DateTime(
                        displayMonth.year,
                        displayMonth.month,
                        dayNum,
                      );
                      final isFuture = date.isAfter(now);
                      final isToday = date.year == now.year &&
                          date.month == now.month &&
                          date.day == now.day;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: isFuture
                            ? null
                            : () =>
                                Navigator.of(dialogCtx).pop(rangeForDay(date)),
                        child: Container(
                          decoration: BoxDecoration(
                            color: isToday
                                ? palette.accentSoft
                                : palette.searchBg.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$dayNum',
                            style: TextStyle(
                              color: isFuture
                                  ? palette.textMuted.withValues(alpha: 0.4)
                                  : (isToday
                                      ? palette.accent
                                      : palette.textPrimary),
                              fontSize: 12,
                              fontWeight:
                                  isToday ? FontWeight.w700 : FontWeight.w500,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(dialogCtx)
                            .pop((minDate: 0, maxDate: 0, label: '')),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Text(
                            'Clear Date',
                            style: TextStyle(
                              color: palette.danger,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                            ),
                          ),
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

({int presetId, String customPath, bool showPattern, double intensity})
    _resolveWallpaperForPeer(
  ExteraConfig config,
  CoreSettingsState core,
  int peerId,
) {
  final bgEffectsEnabled =
      core.isAnimationEnabled(PowerSavingBits.chatBackground);
  final raw = (config.customThemesInChats && peerId != 0)
      ? config.perChatWallpapers[peerId]
      : null;
  if (raw == null || raw.isEmpty) {
    return (
      presetId: config.wallpaperPresetId,
      customPath: config.customWallpaperPath,
      showPattern: config.showWallpaperPattern && bgEffectsEnabled,
      intensity: config.wallpaperPatternIntensity,
    );
  }
  final presetId = (raw['presetId'] as num?)?.toInt() ?? config.wallpaperPresetId;
  final customPath =
      (raw['customWallpaperPath'] as String?) ?? config.customWallpaperPath;
  final showPattern =
      (raw['showPattern'] as bool?) ?? config.showWallpaperPattern;
  final intensity = (raw['patternIntensity'] as num?)?.toDouble() ??
      config.wallpaperPatternIntensity;
  return (
    presetId: presetId,
    customPath: customPath,
    showPattern: showPattern && bgEffectsEnabled,
    intensity: intensity.clamp(0.0, 1.0),
  );
}

Future<void> _showPerChatWallpaperDialog(
  BuildContext context,
  ChatStore store,
  int peerId,
  String peerTitle,
) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => _PerChatWallpaperDialog(
      store: store,
      peerId: peerId,
      peerTitle: peerTitle,
    ),
  );
}

class _PerChatWallpaperDialog extends StatefulWidget {
  const _PerChatWallpaperDialog({
    required this.store,
    required this.peerId,
    required this.peerTitle,
  });

  final ChatStore store;
  final int peerId;
  final String peerTitle;

  @override
  State<_PerChatWallpaperDialog> createState() =>
      _PerChatWallpaperDialogState();
}

class _PerChatWallpaperDialogState extends State<_PerChatWallpaperDialog> {
  late int _presetId;
  late bool _showPattern;

  @override
  void initState() {
    super.initState();
    final cfg = widget.store.config;
    final current = cfg.perChatWallpapers[widget.peerId];
    _presetId = (current?['presetId'] as num?)?.toInt() ?? cfg.wallpaperPresetId;
    _showPattern =
        (current?['showPattern'] as bool?) ?? cfg.showWallpaperPattern;
  }

  void _applyOverride() {
    widget.store.updateConfig((c) {
      final next = Map<int, Map<String, dynamic>>.from(c.perChatWallpapers);
      next[widget.peerId] = <String, dynamic>{
        'presetId': _presetId,
        'showPattern': _showPattern,
      };
      return c.copyWith(perChatWallpapers: next);
    });
    Navigator.of(context).pop();
  }

  void _resetToGlobal() {
    widget.store.updateConfig((c) {
      final next = Map<int, Map<String, dynamic>>.from(c.perChatWallpapers);
      next.remove(widget.peerId);
      return c.copyWith(perChatWallpapers: next);
    });
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.palette;
    final cfg = widget.store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final hasOverride = cfg.perChatWallpapers.containsKey(widget.peerId);

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Chat Wallpaper',
      fontFamily: ff,
      width: 440,
      maxHeight: 540,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.peerTitle.isNotEmpty
                  ? 'Custom wallpaper for ${widget.peerTitle}'
                  : 'Custom chat wallpaper',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.6,
                fontFamily: ff,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 126,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ChatWallpaper(
                  palette: p,
                  showPattern: _showPattern,
                  patternIntensity: cfg.wallpaperPatternIntensity,
                  presetId: _presetId,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final preset in ExteraWallpaperPresets.presets)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => setState(() => _presetId = preset.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _presetId == preset.id
                              ? p.accentSoft
                              : p.settingsCard,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _presetId == preset.id
                                ? p.accent
                                : p.divider,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: preset.canvas ?? p.chatCanvas,
                                shape: BoxShape.circle,
                                border: Border.all(color: p.divider),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              preset.name,
                              style: TextStyle(
                                color: _presetId == preset.id
                                    ? p.accent
                                    : p.textPrimary,
                                fontSize: 12.2,
                                fontWeight: _presetId == preset.id
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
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
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'palette',
              title: 'Show Wallpaper Pattern',
              switchValue: _showPattern,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) => setState(() => _showPattern = v),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                if (hasOverride) ...<Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: ff,
                      label: 'Use Global',
                      onTap: _resetToGlobal,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Apply Wallpaper',
                    onTap: _applyOverride,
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
