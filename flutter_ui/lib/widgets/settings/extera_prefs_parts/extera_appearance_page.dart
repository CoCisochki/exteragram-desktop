part of '../extera_prefs_pages.dart';

class ExteraAppearancePage extends StatefulWidget {
  const ExteraAppearancePage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onNavigate,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ValueChanged<SettingsPageId> onNavigate;

  @override
  State<ExteraAppearancePage> createState() => _ExteraAppearancePageState();
}

class _ExteraAppearancePageState extends State<ExteraAppearancePage> {
  StreamSubscription<BridgeJsonEvent>? _wallpaperPickSub;
  int _wallpaperPickSeq = 1000;

  @override
  void dispose() {
    _wallpaperPickSub?.cancel();
    super.dispose();
  }

  void _pickCustomWallpaper(BuildContext context) {
    _wallpaperPickSub?.cancel();
    final reqId = ++_wallpaperPickSeq;
    _wallpaperPickSub = widget.store.bridge.jsonStream.listen((event) {
      if (!mounted || event.kind != 'file_picked') {
        return;
      }
      final payloadReqId = (event.payload['requestId'] as num?)?.toInt() ?? 0;
      if (payloadReqId != reqId) {
        return;
      }
      _wallpaperPickSub?.cancel();
      _wallpaperPickSub = null;
      final rawPaths = event.payload['paths'] as List<dynamic>? ?? const [];
      final paths = rawPaths.whereType<String>().toList(growable: false);
      if (paths.isNotEmpty && paths.first.trim().isNotEmpty) {
        widget.store.updateConfig(
          (c) => c.copyWith(customWallpaperPath: paths.first.trim()),
        );
      }
    });
    widget.store.bridge.pickFile(reqId, mediaOnly: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final radius = cfg.sectionRadius;
    final customPath = cfg.customWallpaperPath;
    final customLabel = customPath.isEmpty
        ? 'None'
        : customPath.split(RegExp(r'[/\\]')).last;
    final cornersBadge = cfg.avatarCorners >= 26.5
        ? 'CIRCLE'
        : '${cfg.avatarCorners.round()}dp';

    return ListView(
      key: const PageStorageKey<SettingsPageId>(
        SettingsPageId.exteraAppearance,
      ),
      padding: _kPagePadding,
      children: <Widget>[
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        'Avatar Corners',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: ff,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          cornersBadge,
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                            fontFamily: ff,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'Square',
                        style: TextStyle(
                          color: cfg.avatarCorners < 6
                              ? p.accent
                              : p.textSecondary,
                          fontSize: 12.5,
                          fontWeight: cfg.avatarCorners < 6
                              ? FontWeight.w500
                              : FontWeight.w400,
                          fontFamily: ff,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      Text(
                        'Circle',
                        style: TextStyle(
                          color: cfg.avatarCorners >= 22
                              ? p.accent
                              : p.textSecondary,
                          fontSize: 12.5,
                          fontWeight: cfg.avatarCorners >= 22
                              ? FontWeight.w500
                              : FontWeight.w400,
                          fontFamily: ff,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  ExteraM3Slider(
                    palette: p,
                    value: cfg.avatarCorners.clamp(0.0, 28.0),
                    min: 0.0,
                    max: 28.0,
                    divisions: 28,
                    md3: cfg.newSliderStyle,
                    onChanged: (v) {
                      widget.store.updateConfig(
                        (c) => c.copyWith(
                          avatarCorners: v,
                          sectionRadius: c.singleCornerRadius
                              ? v.clamp(0.0, 28.0)
                              : c.sectionRadius,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  _AvatarCornerSkeletonPreview(
                    palette: p,
                    config: cfg,
                  ),
                ],
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Single Corner Radius',
              value: cfg.singleCornerRadius,
              onChanged: (v) {
                widget.store.updateConfig(
                  (c) => c.copyWith(
                    singleCornerRadius: v,
                    sectionRadius: v
                        ? c.avatarCorners.clamp(0.0, 28.0)
                        : c.sectionRadius,
                  ),
                );
              },
            ),
            if (!cfg.singleCornerRadius)
              ExteraSliderRow(
                palette: p,
                fontFamily: ff,
                title: 'Section Radius',
                valueLabel: '${cfg.sectionRadius.round()} dp',
                value: cfg.sectionRadius.clamp(0.0, 28.0),
                min: 0,
                max: 28,
                divisions: 28,
                md3Controls: cfg.newSliderStyle,
                onChanged: (v) => widget.store.updateConfig(
                  (c) => c.copyWith(sectionRadius: v),
                ),
              ),
          ],
        ),
        ExteraSectionCaption(
          text: 'Forums will have the same avatar shape as chats.',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionHeader(
          title: 'Chat List',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            _ChatListHeaderPreview(
              palette: p,
              config: cfg,
              fontFamily: ff,
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Center Title',
              value: cfg.centerTitle,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(centerTitle: v),
              ),
            ),
            ExteraSettingsPickerRow<ActionBarTitleMode>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Action Bar Title',
              value: cfg.actionBarTitle,
              options: const <ExteraPickerOption<ActionBarTitleMode>>[
                ExteraPickerOption(
                  value: ActionBarTitleMode.appName,
                  label: 'App Name',
                ),
                ExteraPickerOption(
                  value: ActionBarTitleMode.firstName,
                  label: 'First Name',
                ),
                ExteraPickerOption(
                  value: ActionBarTitleMode.username,
                  label: 'Username',
                ),
                ExteraPickerOption(
                  value: ActionBarTitleMode.chats,
                  label: 'Chats',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(actionBarTitle: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Hide Stories',
              value: !cfg.showStories,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(showStories: !v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Hide Search Bar',
              value: cfg.hideDialogsSearchBar,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(hideDialogsSearchBar: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Hide Archive Folder',
              value: cfg.hideArchiveFolder,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(hideArchiveFolder: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Show Chat Header Avatar',
              value: cfg.showChatHeaderAvatar,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(showChatHeaderAvatar: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Three-Line Dialogs',
              value: cfg.useThreeLinesLayout,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(useThreeLinesLayout: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Sender Mini Avatars',
              value: cfg.senderMiniAvatars,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(senderMiniAvatars: v),
              ),
            ),
            ExteraSettingsPickerRow<SelectedRowStyle>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Selected Row',
              value: cfg.selectedRowStyle,
              options: const <ExteraPickerOption<SelectedRowStyle>>[
                ExteraPickerOption(
                  value: SelectedRowStyle.exteraSoft,
                  label: 'exteraSoft',
                ),
                ExteraPickerOption(
                  value: SelectedRowStyle.telegramSolid,
                  label: 'Telegram Solid',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(selectedRowStyle: v),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Chat Folders',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            _ChatFoldersBarPreview(
              palette: p,
              config: cfg,
              fontFamily: ff,
            ),
            ExteraSettingsPickerRow<TabIconsMode>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Folder Title',
              value: cfg.tabIcons,
              options: const <ExteraPickerOption<TabIconsMode>>[
                ExteraPickerOption(
                  value: TabIconsMode.iconsAndTitles,
                  label: 'Icons & Titles',
                ),
                ExteraPickerOption(
                  value: TabIconsMode.iconsOnly,
                  label: 'Icons Only',
                ),
                ExteraPickerOption(
                  value: TabIconsMode.titlesOnly,
                  label: 'Names only',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(tabIcons: v),
              ),
            ),
            ExteraSettingsPickerRow<TabStyle>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Tab Style',
              value: cfg.tabStyle,
              options: const <ExteraPickerOption<TabStyle>>[
                ExteraPickerOption(value: TabStyle.rounded, label: 'Rounded'),
                ExteraPickerOption(value: TabStyle.chips, label: 'Chips'),
                ExteraPickerOption(value: TabStyle.pills, label: 'Pills'),
                ExteraPickerOption(
                  value: TabStyle.textOnly,
                  label: 'Text Only',
                ),
                ExteraPickerOption(
                  value: TabStyle.defaultStyle,
                  label: 'Default',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(tabStyle: v),
              ),
            ),
            ExteraSettingsPickerRow<TabCounterMode>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Notification Counter',
              value: cfg.tabCounterMode,
              options: const <ExteraPickerOption<TabCounterMode>>[
                ExteraPickerOption(
                  value: TabCounterMode.all,
                  label: 'All Chats',
                ),
                ExteraPickerOption(
                  value: TabCounterMode.unmuted,
                  label: 'Unmuted',
                ),
                ExteraPickerOption(
                  value: TabCounterMode.hidden,
                  label: 'Hidden',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(tabCounterMode: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Hide "All Chats" Tab',
              value: cfg.hideAllChats,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(hideAllChats: v),
              ),
            ),
          ],
        ),
        ExteraSectionCaption(
          text: 'Icons are synchronized with your account.',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsPickerRow<IconPack>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              icon: 'sticker',
              iconColor: p.textSecondary,
              title: 'Icon Packs',
              subtitle: 'Customize icons across the app',
              value: cfg.iconPack,
              options: const <ExteraPickerOption<IconPack>>[
                ExteraPickerOption(value: IconPack.solar, label: 'Solar'),
                ExteraPickerOption(value: IconPack.remix, label: 'Remix'),
                ExteraPickerOption(
                  value: IconPack.defaultPack,
                  label: 'Default',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(iconPack: v),
              ),
            ),
            ExteraSettingsPickerRow<SettingsIconStyle>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              icon: 'palette',
              iconColor: p.textSecondary,
              title: 'Settings Icons',
              value: cfg.settingsIconStyle,
              options: const <ExteraPickerOption<SettingsIconStyle>>[
                ExteraPickerOption(
                  value: SettingsIconStyle.classicSquircle,
                  label: 'Squircle',
                ),
                ExteraPickerOption(
                  value: SettingsIconStyle.m3Circles,
                  label: 'M3 Circles',
                ),
                ExteraPickerOption(
                  value: SettingsIconStyle.monochrome,
                  label: 'Monochrome',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(settingsIconStyle: v),
              ),
            ),
            ExteraSettingsPickerRow<FontMode>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              leading: SizedBox(
                width: 30,
                height: 30,
                child: Center(
                  child: Text(
                    'Aa',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 16.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              ),
              title: 'Fonts',
              value: cfg.fontMode,
              options: const <ExteraPickerOption<FontMode>>[
                ExteraPickerOption(value: FontMode.system, label: 'System'),
                ExteraPickerOption(value: FontMode.builtIn, label: 'Roboto'),
                ExteraPickerOption(value: FontMode.inter, label: 'Inter'),
              ],
              onChanged: (picked) => widget.store.updateConfig(
                (c) => c.copyWith(fontMode: picked),
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'palette',
              iconColor: p.textSecondary,
              title: 'Theme Editor',
              subtitle: cfg.customThemeColors.isNotEmpty
                  ? (cfg.customThemeName.isNotEmpty
                      ? '${cfg.customThemeName} (${cfg.customThemeColors.length} tokens)'
                      : '${cfg.customThemeColors.length} custom tokens')
                  : 'Edit color tokens or import .attheme',
              trailingText: cfg.customThemeColors.isNotEmpty ? 'Custom' : null,
              onTap: () => widget.onNavigate(SettingsPageId.themeEditor),
            ),
            ExteraSettingsPickerRow<ProfileActionsStyle>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              icon: 'profile',
              iconColor: p.textSecondary,
              title: 'Profile Actions',
              value: cfg.profileActionsStyle,
              options: const <ExteraPickerOption<ProfileActionsStyle>>[
                ExteraPickerOption(
                  value: ProfileActionsStyle.m3Expressive,
                  label: 'M3 Expressive',
                ),
                ExteraPickerOption(
                  value: ProfileActionsStyle.classicTiles,
                  label: 'Classic Tiles',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(profileActionsStyle: v),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Theme & Wallpaper',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ThemesHorizontalListCell(
              palette: p,
              config: cfg,
              fontFamily: ff,
              embedded: true,
              onSelectTheme: widget.store.setThemeMode,
            ),
            _MonetSeedRow(
              palette: p,
              fontFamily: ff,
              selectedIndex: cfg.monetSeedIndex,
              onSelect: (idx) => widget.store.updateConfig(
                (c) => c.copyWith(monetSeedIndex: idx),
              ),
            ),
            _WallpaperPresetStrip(
              palette: p,
              fontFamily: ff,
              selectedPresetId: cfg.wallpaperPresetId,
              onSelect: (id) => widget.store.updateConfig(
                (c) => c.copyWith(wallpaperPresetId: id),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Wallpaper Pattern',
              value: cfg.showWallpaperPattern,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(showWallpaperPattern: v),
              ),
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: ff,
              title: 'Wallpaper Intensity',
              valueLabel: '${(cfg.wallpaperPatternIntensity * 100).round()}%',
              value: cfg.wallpaperPatternIntensity,
              min: 0.0,
              max: 0.65,
              divisions: 26,
              md3Controls: cfg.newSliderStyle,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(wallpaperPatternIntensity: v),
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              title: 'Custom Wallpaper Image',
              subtitle: customPath.isEmpty
                  ? 'Set a local image file path'
                  : customPath,
              trailing: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  customLabel,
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
              onTap: () => _pickCustomWallpaper(context),
            ),
            if (customPath.isNotEmpty)
              ExteraSettingsRow(
                palette: p,
                fontFamily: ff,
                title: 'Clear Custom Wallpaper',
                titleColor: p.danger,
                onTap: () => widget.store.updateConfig(
                  (c) => c.copyWith(customWallpaperPath: ''),
                ),
              ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Blur & Glass',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsPickerRow<GlassSurfaceStyle>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Glass Style',
              value: cfg.glassSurfaceStyle,
              options: const <ExteraPickerOption<GlassSurfaceStyle>>[
                ExteraPickerOption(
                  value: GlassSurfaceStyle.frosted,
                  label: 'Frosted',
                ),
                ExteraPickerOption(
                  value: GlassSurfaceStyle.liquid,
                  label: 'Liquid',
                ),
                ExteraPickerOption(
                  value: GlassSurfaceStyle.macosSubtle,
                  label: 'Subtle',
                ),
                ExteraPickerOption(
                  value: GlassSurfaceStyle.solid,
                  label: 'Solid',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(glassSurfaceStyle: v),
              ),
            ),
            ExteraSettingsPickerRow<GlassOutlineStyle>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Glass Outline',
              value: cfg.glassOutlineStyle,
              options: const <ExteraPickerOption<GlassOutlineStyle>>[
                ExteraPickerOption(
                  value: GlassOutlineStyle.glare,
                  label: 'Glare',
                ),
                ExteraPickerOption(
                  value: GlassOutlineStyle.solid,
                  label: 'Solid',
                ),
                ExteraPickerOption(
                  value: GlassOutlineStyle.hidden,
                  label: 'Hidden',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(glassOutlineStyle: v),
              ),
            ),
            ExteraSettingsPickerRow<ChatHeaderStyle>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Header Style',
              value: cfg.chatHeaderStyle,
              options: const <ExteraPickerOption<ChatHeaderStyle>>[
                ExteraPickerOption(
                  value: ChatHeaderStyle.classicBar,
                  label: 'Classic Bar',
                ),
                ExteraPickerOption(
                  value: ChatHeaderStyle.floatingPills,
                  label: 'Floating Pills',
                ),
                ExteraPickerOption(
                  value: ChatHeaderStyle.m3Minimal,
                  label: 'M3 Minimal',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(chatHeaderStyle: v),
              ),
            ),
            ExteraSettingsPickerRow<HeaderBlurStyle>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Header Blur',
              value: cfg.headerBlurStyle,
              options: const <ExteraPickerOption<HeaderBlurStyle>>[
                ExteraPickerOption(
                  value: HeaderBlurStyle.progressive,
                  label: 'Progressive',
                ),
                ExteraPickerOption(
                  value: HeaderBlurStyle.defaultBlur,
                  label: 'Default Blur',
                ),
                ExteraPickerOption(value: HeaderBlurStyle.fade, label: 'Fade'),
                ExteraPickerOption(
                  value: HeaderBlurStyle.solid,
                  label: 'Solid',
                ),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(headerBlurStyle: v),
              ),
            ),
            ExteraSettingsPickerRow<DividerStyle>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Divider Style',
              value: cfg.dividerStyle,
              options: const <ExteraPickerOption<DividerStyle>>[
                ExteraPickerOption(value: DividerStyle.line, label: 'Line'),
                ExteraPickerOption(
                  value: DividerStyle.segments,
                  label: 'Segments',
                ),
                ExteraPickerOption(value: DividerStyle.hidden, label: 'Hidden'),
              ],
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(dividerStyle: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Separated Section Headers',
              value: cfg.sectionsSeparatedHeaders,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(sectionsSeparatedHeaders: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Material 3 Switches',
              value: cfg.md3Controls,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(md3Controls: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Material 3 Sliders',
              value: cfg.newSliderStyle,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(newSliderStyle: v),
              ),
            ),
            _LoadingPreviewSwitchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              value: cfg.newLoadingStyle,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(newLoadingStyle: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfg,
              fontFamily: ff,
              title: 'Force Snowflakes',
              subtitle: 'Render subtle falling snow across the app window',
              value: cfg.forceSnowflakes,
              onChanged: (v) => widget.store.updateConfig(
                (c) => c.copyWith(forceSnowflakes: v),
              ),
            ),
          ],
        ),
        ExteraAppearanceExtrasSection(
          store: widget.store,
          palette: p,
          config: cfg,
          fontFamily: ff,
        ),
      ],
    );
  }
}
