part of '../extera_prefs_pages.dart';

class _AvatarCornerSkeletonPreview extends StatelessWidget {
  const _AvatarCornerSkeletonPreview({
    required this.palette,
    required this.config,
  });

  final ExteraPalette palette;
  final ExteraConfig config;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final boxBg = p.isDark
        ? Colors.white.withValues(alpha: 0.045)
        : Colors.black.withValues(alpha: 0.035);
    final skeleton = p.textMuted.withValues(alpha: p.isDark ? 0.25 : 0.20);
    final radiusValue =
        (config.avatarCorners * (52.0 / 56.0)).clamp(0.0, 26.0);
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 180,
      standardMs: 110,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: boxBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 56,
            height: 56,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Center(
                  child: AnimatedContainer(
                    duration: duration,
                    curve: curve,
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: p.textMuted.withValues(alpha: 0.32),
                      borderRadius: BorderRadius.circular(radiusValue),
                    ),
                  ),
                ),
                Positioned(
                  right: 1,
                  bottom: 1,
                  child: Container(
                    width: 15,
                    height: 15,
                    padding: const EdgeInsets.all(2.2),
                    decoration: BoxDecoration(
                      color: p.settingsCard,
                      shape: BoxShape.circle,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: p.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: 0.65,
                        child: Container(
                          height: 7,
                          decoration: BoxDecoration(
                            color: skeleton,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 34,
                      height: 7,
                      decoration: BoxDecoration(
                        color: skeleton.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: 0.88,
                  child: Container(
                    height: 6.5,
                    decoration: BoxDecoration(
                      color: skeleton.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: 0.56,
                  child: Container(
                    height: 6.5,
                    decoration: BoxDecoration(
                      color: skeleton.withValues(alpha: 0.64),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatListHeaderPreview extends StatelessWidget {
  const _ChatListHeaderPreview({
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final boxBg = p.isDark
        ? Colors.white.withValues(alpha: 0.045)
        : Colors.black.withValues(alpha: 0.035);

    final previewTitle = switch (config.actionBarTitle) {
      ActionBarTitleMode.appName => 'exteraGram',
      ActionBarTitleMode.firstName => 'First Name',
      ActionBarTitleMode.username => '@username',
      ActionBarTitleMode.chats => 'Chats',
    };
    final titleRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          previewTitle,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 17.5,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
        const SizedBox(width: 8),
        SolarIcon(
          'extera_filled',
          size: 16,
          color: p.accent,
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: boxBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Align(
              alignment: config.centerTitle
                  ? Alignment.center
                  : Alignment.centerLeft,
              child: titleRow,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: SolarIcon(
                'more',
                size: 18,
                color: p.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatFoldersBarPreview extends StatefulWidget {
  const _ChatFoldersBarPreview({
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  State<_ChatFoldersBarPreview> createState() => _ChatFoldersBarPreviewState();
}

class _ChatFoldersBarPreviewState extends State<_ChatFoldersBarPreview> {
  String _selected = 'all';

  static const List<(String id, String title, String icon, int all, int unmuted)>
      _tabs = <(String, String, String, int, int)>[
        ('all', 'All Chats', 'all_chats_active', 25, 9),
        ('personal', 'Personal', 'contacts', 12, 5),
        ('groups', 'Groups', 'group', 7, 0),
        ('channels', 'Channels', 'channel', 4, 0),
      ];

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final visible = cfg.hideAllChats
        ? _tabs.where((t) => t.$1 != 'all').toList(growable: false)
        : _tabs;
    final activeId = visible.any((t) => t.$1 == _selected)
        ? _selected
        : visible.first.$1;
    final showIcon = cfg.tabIcons != TabIconsMode.titlesOnly;
    final showTitle = cfg.tabIcons != TabIconsMode.iconsOnly;
    final pillBg = p.isDark
        ? Colors.white.withValues(alpha: 0.045)
        : Colors.black.withValues(alpha: 0.035);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: pillBg,
          borderRadius: BorderRadius.circular(22),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              for (final tab in visible) ...<Widget>[
                Builder(
                  builder: (context) {
                    final selected = tab.$1 == activeId;
                    final count = switch (cfg.tabCounterMode) {
                      TabCounterMode.all => tab.$4 > 0 ? tab.$4 : null,
                      TabCounterMode.unmuted => tab.$5 > 0 ? tab.$5 : null,
                      TabCounterMode.hidden => null,
                    };
                    final fg = selected ? p.accent : p.textSecondary;
                    final tabRadius = switch (cfg.tabStyle) {
                      TabStyle.rounded => 14.0,
                      TabStyle.chips => 10.0,
                      TabStyle.pills => 18.0,
                      TabStyle.textOnly => 8.0,
                      TabStyle.defaultStyle => 6.0,
                    };
                    final tabBg = !selected
                        ? Colors.transparent
                        : (cfg.tabStyle == TabStyle.textOnly
                            ? Colors.transparent
                            : (cfg.tabStyle == TabStyle.pills
                                ? p.accent.withValues(alpha: 0.22)
                                : p.accentSoft));
                    return MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _selected = tab.$1),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6.5,
                          ),
                          decoration: BoxDecoration(
                            color: tabBg,
                            borderRadius: BorderRadius.circular(tabRadius),
                            border: cfg.tabStyle == TabStyle.chips && selected
                                ? Border.all(
                                    color: p.accent.withValues(alpha: 0.45),
                                  )
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (showIcon)
                                SolarIcon(tab.$3, size: 15, color: fg),
                              if (showIcon && showTitle)
                                const SizedBox(width: 5),
                              if (showTitle)
                                Text(
                                  tab.$2,
                                  style: TextStyle(
                                    color: fg,
                                    fontSize: 13.0,
                                    fontWeight: selected
                                        ? FontWeight.w500
                                        : FontWeight.w400,
                                    fontFamily: widget.fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              if (count != null) ...<Widget>[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? p.accent
                                        : p.mutedBadge.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '$count',
                                    style: TextStyle(
                                      color: selected
                                          ? (ThemeData.estimateBrightnessForColor(
                                                    p.accent,
                                                  ) ==
                                                  Brightness.dark
                                              ? Colors.white
                                              : const Color(0xFF101418))
                                          : p.textPrimary,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: widget.fontFamily,
                                      fontFamilyFallback:
                                          ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MonetSeedRow extends StatelessWidget {
  const _MonetSeedRow({
    required this.palette,
    required this.fontFamily,
    required this.selectedIndex,
    required this.onSelect,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final seeds = ExteraTokens.monetSeedColors;
    final activeIdx = selectedIndex.abs() % seeds.length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'Monet Accent Seed',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w400,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (var i = 0; i < seeds.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => onSelect(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: seeds[i],
                        border: i == activeIdx
                            ? Border.all(color: p.textPrimary, width: 2.0)
                            : null,
                      ),
                      child: i == activeIdx
                          ? const Center(
                              child: SolarIcon(
                                'check',
                                size: 13,
                                color: Colors.white,
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _WallpaperPresetStrip extends StatelessWidget {
  const _WallpaperPresetStrip({
    required this.palette,
    required this.fontFamily,
    required this.selectedPresetId,
    required this.onSelect,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final int selectedPresetId;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final presets = ExteraWallpaperPresets.presets;

    return SizedBox(
      height: 102,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        itemCount: presets.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final preset = presets[index];
          final selected = preset.id == selectedPresetId;
          final colors = preset.id != 0 ? preset.colors : p.wallpaperColors;
          final bg = (preset.id != 0 ? preset.canvas : null) ?? p.chatCanvas;
          final gradColors = colors.length >= 2
              ? colors
              : <Color>[bg, p.accent.withValues(alpha: 0.45)];

          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelect(preset.id),
              child: SizedBox(
                width: 64,
                child: Column(
                  children: <Widget>[
                    Container(
                      width: 56,
                      height: 56,
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: selected
                            ? Border.all(color: p.accent, width: 2.0)
                            : null,
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: gradColors,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      preset.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: selected ? p.accent : p.textSecondary,
                        fontSize: 11,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LoadingPreviewSwitchRow extends StatefulWidget {
  const _LoadingPreviewSwitchRow({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.value,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<_LoadingPreviewSwitchRow> createState() =>
      _LoadingPreviewSwitchRowState();
}

class _LoadingPreviewSwitchRowState extends State<_LoadingPreviewSwitchRow> {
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
          color: _hovered ? p.hoverRow : Colors.transparent,
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Material 3 Loading',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w400,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ExteraM3Loader(
                color: p.accent,
                size: 18,
                enabled: widget.value,
              ),
              const SizedBox(width: 12),
              ExteraM3Switch(
                palette: p,
                value: widget.value,
                md3: widget.config.md3Controls,
                transitionMode: widget.config.transitionMode,
                onChanged: widget.onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
