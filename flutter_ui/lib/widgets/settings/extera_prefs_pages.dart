import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../chat_wallpaper.dart';
import '../extera_m3_controls.dart';
import '../extera_preview_cells.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

const EdgeInsets _kPagePadding = EdgeInsets.fromLTRB(0, 66, 0, 24);
const String _kSourceCodeUrl = 'https://github.com/exteraSquad/exteraGram';

ExteraSettingsRow _switchRow({
  required ExteraPalette palette,
  required ExteraConfig config,
  required String? fontFamily,
  required String title,
  String? subtitle,
  required bool value,
  required ValueChanged<bool> onChanged,
}) {
  return ExteraSettingsRow(
    palette: palette,
    fontFamily: fontFamily,
    title: title,
    subtitle: subtitle,
    switchValue: value,
    md3Controls: config.md3Controls,
    transitionMode: config.transitionMode,
    onSwitchChanged: onChanged,
  );
}

class ExteraMenuPage extends StatelessWidget {
  const ExteraMenuPage({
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

  Future<void> _copySourceUrl() async {
    await Clipboard.setData(const ClipboardData(text: _kSourceCodeUrl));
    store.showToast('Source code link copied');
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final radius = config.sectionRadius;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.exteraMenu),
      padding: _kPagePadding,
      children: <Widget>[
        HeaderSettingsCell(
          palette: p,
          config: config,
          fontFamily: fontFamily,
        ),
        ExteraSectionHeader(
          title: 'Categories',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'settings',
              iconColor: p.textSecondary,
              title: 'General',
              onTap: () => onNavigate(SettingsPageId.exteraGeneral),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'palette',
              iconColor: p.textSecondary,
              title: 'Appearance',
              onTap: () => onNavigate(SettingsPageId.exteraAppearance),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'chat_bubble',
              iconColor: p.textSecondary,
              title: 'Chats',
              onTap: () => onNavigate(SettingsPageId.exteraChats),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'star',
              iconColor: p.textSecondary,
              title: 'Other',
              onTap: () => onNavigate(SettingsPageId.exteraOther),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Links',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              leading: ExteraIconBadge(
                icon: 'ghost',
                color: const Color(0xFF7C5CFF),
                palette: p,
                style: SettingsIconStyle.m3Circles,
                iconSize: 19,
              ),
              title: 'AyuGram Preferences',
              subtitle: 'Anti-delete, edit history and ghost mode',
              trailing: SolarIcon(
                'chevron_right',
                size: 17,
                color: p.textMuted,
              ),
              onTap: () => onNavigate(SettingsPageId.ayuPreferences),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'code',
              iconColor: p.textSecondary,
              title: 'Source Code',
              trailingText: 'GitHub',
              onTap: _copySourceUrl,
            ),
          ],
        ),
      ],
    );
  }
}

class ExteraGeneralPage extends StatelessWidget {
  const ExteraGeneralPage({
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
  Widget build(BuildContext context) {
    final p = palette;
    final radius = config.sectionRadius;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.exteraGeneral),
      padding: _kPagePadding,
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Profile & Formatting',
          palette: p,
          fontFamily: fontFamily,
          padding: const EdgeInsets.fromLTRB(28, 6, 24, 6),
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsPickerRow<ShowIdMode>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Show ID',
              value: config.showIdMode,
              options: const <ExteraPickerOption<ShowIdMode>>[
                ExteraPickerOption(value: ShowIdMode.hidden, label: 'Hidden'),
                ExteraPickerOption(
                  value: ShowIdMode.telegramApi,
                  label: 'Telegram API',
                ),
                ExteraPickerOption(value: ShowIdMode.botApi, label: 'Bot API'),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(showIdMode: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Hide Phone Number',
              value: config.hidePhoneNumber,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(hidePhoneNumber: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Disable Number Rounding',
              subtitle: '1.23K \u2192 1,234',
              value: config.disableNumberRounding,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(disableNumberRounding: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Format Time with Seconds',
              subtitle: '12:34 \u2192 12:34:56',
              value: config.formatTimeWithSeconds,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(formatTimeWithSeconds: v),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Window & Motion',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Show Window Buttons',
              subtitle: 'Minimize, maximize and close in client chrome',
              value: config.showWindowButtons,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(showWindowButtons: v)),
            ),
            ExteraSettingsPickerRow<TransitionMode>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Transition',
              value: config.transitionMode,
              options: const <ExteraPickerOption<TransitionMode>>[
                ExteraPickerOption(
                  value: TransitionMode.spring,
                  label: 'Spring',
                ),
                ExteraPickerOption(
                  value: TransitionMode.standard,
                  label: 'Standard',
                ),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(transitionMode: v)),
            ),
          ],
        ),
      ],
    );
  }
}

class ExteraAppearancePage extends StatelessWidget {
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

  Future<void> _editCustomWallpaperPath(BuildContext context) async {
    final result = await showExteraTextInputDialog(
      context,
      palette: palette,
      config: config,
      fontFamily: fontFamily,
      title: 'Custom Wallpaper Path',
      message: 'Enter a local image path or leave empty to clear.',
      hintText: '/path/to/wallpaper.jpg',
      initialValue: config.customWallpaperPath,
      confirmLabel: 'Apply',
    );
    if (result != null) {
      store.updateConfig(
        (c) => c.copyWith(customWallpaperPath: result.trim()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final radius = config.sectionRadius;
    final customPath = config.customWallpaperPath;
    final customLabel = customPath.isEmpty
        ? 'None'
        : customPath.split(RegExp(r'[/\\]')).last;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(
        SettingsPageId.exteraAppearance,
      ),
      padding: _kPagePadding,
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Theme',
          palette: p,
          fontFamily: fontFamily,
          padding: const EdgeInsets.fromLTRB(28, 6, 24, 6),
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ThemesHorizontalListCell(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              embedded: true,
              onSelectTheme: store.setThemeMode,
            ),
            _MonetSeedRow(
              palette: p,
              fontFamily: fontFamily,
              selectedIndex: config.monetSeedIndex,
              onSelect: (idx) =>
                  store.updateConfig((c) => c.copyWith(monetSeedIndex: idx)),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Avatars & Corners',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            AvatarCornersPreviewCell(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              embedded: true,
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Avatar Corners',
              valueLabel: '${config.avatarCorners.round()} dp',
              value: config.avatarCorners,
              min: 0,
              max: 28,
              divisions: 28,
              md3Controls: config.newSliderStyle,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(avatarCorners: v)),
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Section Radius',
              valueLabel: '${config.sectionRadius.round()} dp',
              value: config.sectionRadius,
              min: 0,
              max: 28,
              divisions: 28,
              md3Controls: config.newSliderStyle,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(sectionRadius: v)),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Folders & Tabs',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            FilterTabsPreviewCell(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              embedded: true,
            ),
            ExteraSettingsPickerRow<TabIconsMode>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Tab Icons',
              value: config.tabIcons,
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
                  label: 'Titles Only',
                ),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(tabIcons: v)),
            ),
            ExteraSettingsPickerRow<TabCounterMode>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Tab Counter',
              value: config.tabCounterMode,
              options: const <ExteraPickerOption<TabCounterMode>>[
                ExteraPickerOption(value: TabCounterMode.all, label: 'All'),
                ExteraPickerOption(
                  value: TabCounterMode.unmuted,
                  label: 'Unmuted',
                ),
                ExteraPickerOption(
                  value: TabCounterMode.hidden,
                  label: 'Hidden',
                ),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(tabCounterMode: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Hide All Chats Tab',
              value: config.hideAllChats,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(hideAllChats: v)),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Wallpaper',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            _WallpaperPresetStrip(
              palette: p,
              fontFamily: fontFamily,
              selectedPresetId: config.wallpaperPresetId,
              onSelect: (id) =>
                  store.updateConfig((c) => c.copyWith(wallpaperPresetId: id)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Wallpaper Pattern',
              value: config.showWallpaperPattern,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(showWallpaperPattern: v),
              ),
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Wallpaper Intensity',
              valueLabel: '${(config.wallpaperPatternIntensity * 100).round()}%',
              value: config.wallpaperPatternIntensity,
              min: 0.0,
              max: 0.65,
              divisions: 26,
              md3Controls: config.newSliderStyle,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(wallpaperPatternIntensity: v),
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Custom Wallpaper Image',
              subtitle: customPath.isEmpty
                  ? 'Set a local image file path'
                  : customPath,
              trailingText: customLabel,
              onTap: () => _editCustomWallpaperPath(context),
            ),
            if (customPath.isNotEmpty)
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: 'Clear Custom Wallpaper',
                titleColor: p.danger,
                onTap: () => store.updateConfig(
                  (c) => c.copyWith(customWallpaperPath: ''),
                ),
              ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Glass & Chrome',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsPickerRow<GlassSurfaceStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Glass Style',
              value: config.glassSurfaceStyle,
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
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(glassSurfaceStyle: v)),
            ),
            ExteraSettingsPickerRow<GlassOutlineStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Glass Outline',
              value: config.glassOutlineStyle,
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
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(glassOutlineStyle: v)),
            ),
            ExteraSettingsPickerRow<ChatHeaderStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Header Style',
              value: config.chatHeaderStyle,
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
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(chatHeaderStyle: v)),
            ),
            ExteraSettingsPickerRow<HeaderBlurStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Header Blur',
              value: config.headerBlurStyle,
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
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(headerBlurStyle: v)),
            ),
            ExteraSettingsPickerRow<DividerStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Divider Style',
              value: config.dividerStyle,
              options: const <ExteraPickerOption<DividerStyle>>[
                ExteraPickerOption(value: DividerStyle.line, label: 'Line'),
                ExteraPickerOption(
                  value: DividerStyle.segments,
                  label: 'Segments',
                ),
                ExteraPickerOption(value: DividerStyle.hidden, label: 'Hidden'),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(dividerStyle: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Separated Section Headers',
              value: config.sectionsSeparatedHeaders,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(sectionsSeparatedHeaders: v),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Icons, Typography & Controls',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsPickerRow<IconPack>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Icon Pack',
              value: config.iconPack,
              options: const <ExteraPickerOption<IconPack>>[
                ExteraPickerOption(value: IconPack.solar, label: 'Solar'),
                ExteraPickerOption(value: IconPack.remix, label: 'Remix'),
                ExteraPickerOption(
                  value: IconPack.defaultPack,
                  label: 'Default',
                ),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(iconPack: v)),
            ),
            ExteraSettingsPickerRow<SettingsIconStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Settings Icons',
              value: config.settingsIconStyle,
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
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(settingsIconStyle: v)),
            ),
            ExteraSettingsPickerRow<ProfileActionsStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Profile Actions',
              value: config.profileActionsStyle,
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
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(profileActionsStyle: v),
              ),
            ),
            ExteraSettingsPickerRow<FontMode>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Font',
              value: config.fontMode,
              options: const <ExteraPickerOption<FontMode>>[
                ExteraPickerOption(value: FontMode.system, label: 'System'),
                ExteraPickerOption(value: FontMode.builtIn, label: 'Roboto'),
                ExteraPickerOption(value: FontMode.inter, label: 'Inter'),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(fontMode: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Material 3 Switches',
              value: config.md3Controls,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(md3Controls: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Material 3 Sliders',
              value: config.newSliderStyle,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(newSliderStyle: v)),
            ),
            _LoadingPreviewSwitchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              value: config.newLoadingStyle,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(newLoadingStyle: v)),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Chat List & Header',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsPickerRow<SelectedRowStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Selected Row',
              value: config.selectedRowStyle,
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
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(selectedRowStyle: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Three-Line Dialogs',
              value: config.useThreeLinesLayout,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(useThreeLinesLayout: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Sender Mini Avatars',
              value: config.senderMiniAvatars,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(senderMiniAvatars: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Hide Dialogs Search Bar',
              value: config.hideDialogsSearchBar,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(hideDialogsSearchBar: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Show Stories',
              value: config.showStories,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(showStories: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Hide Archive Folder',
              value: config.hideArchiveFolder,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(hideArchiveFolder: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Show Chat Header Avatar',
              value: config.showChatHeaderAvatar,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(showChatHeaderAvatar: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Center Header Title',
              value: config.centerTitle,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(centerTitle: v)),
            ),
          ],
        ),
      ],
    );
  }
}

class ExteraChatsPage extends StatelessWidget {
  const ExteraChatsPage({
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
  Widget build(BuildContext context) {
    final p = palette;
    final radius = config.sectionRadius;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.exteraChats),
      padding: _kPagePadding,
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Messages',
          palette: p,
          fontFamily: fontFamily,
          padding: const EdgeInsets.fromLTRB(28, 6, 24, 6),
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            MessagesPreviewCell(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              embedded: true,
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Bubble Radius',
              valueLabel: '${config.bubbleRadius.round()} dp',
              value: config.bubbleRadius,
              min: 0,
              max: 17,
              divisions: 17,
              md3Controls: config.newSliderStyle,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(bubbleRadius: v)),
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Font Size',
              valueLabel: '${config.messageFontSize.toStringAsFixed(1)} sp',
              value: config.messageFontSize,
              min: 12.0,
              max: 20.0,
              divisions: 16,
              md3Controls: config.newSliderStyle,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(messageFontSize: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Remove Tail',
              value: config.removeMessageTail,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(removeMessageTail: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Photo Border',
              value: config.photoBorder,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(photoBorder: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Wide Chat',
              value: config.wideChat,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(wideChat: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Left-Aligned Messages (Desktop)',
              subtitle: 'Align outgoing messages to the left side',
              value: config.desktopLeftAlign,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(desktopLeftAlign: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Reply Colors',
              value: config.replyColors,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(replyColors: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Reply Background',
              value: config.replyBackground,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(replyBackground: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Replace Edited With Icon',
              value: config.replaceEditedWithIcon,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(replaceEditedWithIcon: v),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Interactions & Composer',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsPickerRow<DoubleTapAction>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Double Tap',
              value: config.doubleTapAction,
              options: const <ExteraPickerOption<DoubleTapAction>>[
                ExteraPickerOption(value: DoubleTapAction.reply, label: 'Reply'),
                ExteraPickerOption(value: DoubleTapAction.copy, label: 'Copy'),
                ExteraPickerOption(
                  value: DoubleTapAction.reactions,
                  label: 'Reactions',
                ),
                ExteraPickerOption(
                  value: DoubleTapAction.delete,
                  label: 'Delete',
                ),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(doubleTapAction: v)),
            ),
            ExteraSettingsPickerRow<MessageMenuStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Message Menu',
              value: config.messageMenuStyle,
              options: const <ExteraPickerOption<MessageMenuStyle>>[
                ExteraPickerOption(value: MessageMenuStyle.glass, label: 'Glass'),
                ExteraPickerOption(
                  value: MessageMenuStyle.frosted,
                  label: 'Frosted',
                ),
                ExteraPickerOption(
                  value: MessageMenuStyle.defaultSolid,
                  label: 'Solid',
                ),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(messageMenuStyle: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Elevated Message Menu',
              value: config.elevatedMessageMenu,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(elevatedMessageMenu: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Group Message Menu Actions',
              value: config.groupMessageMenu,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(groupMessageMenu: v)),
            ),
            ExteraSettingsPickerRow<ComposerStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Composer Style',
              value: config.composerStyle,
              options: const <ExteraPickerOption<ComposerStyle>>[
                ExteraPickerOption(
                  value: ComposerStyle.classic,
                  label: 'Classic',
                ),
                ExteraPickerOption(
                  value: ComposerStyle.floating,
                  label: 'Floating',
                ),
                ExteraPickerOption(
                  value: ComposerStyle.floatingOverBlur,
                  label: 'Floating Over Blur',
                ),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(composerStyle: v)),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Stickers & FAB',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            StickerAndFabPreviewCell(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              embedded: true,
            ),
            ExteraSettingsPickerRow<StickerShape>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Sticker Shape',
              value: config.stickerShape,
              options: const <ExteraPickerOption<StickerShape>>[
                ExteraPickerOption(value: StickerShape.sharp, label: 'Sharp'),
                ExteraPickerOption(
                  value: StickerShape.rounded,
                  label: 'Rounded',
                ),
                ExteraPickerOption(value: StickerShape.bubble, label: 'Bubble'),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(stickerShape: v)),
            ),
            ExteraSliderRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Sticker Size',
              valueLabel: '${config.stickerSize.round()}',
              value: config.stickerSize,
              min: 4,
              max: 20,
              divisions: 16,
              md3Controls: config.newSliderStyle,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(stickerSize: v)),
            ),
            ExteraSettingsPickerRow<StickerTimeMode>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Sticker Time',
              value: config.stickerTimeMode,
              options: const <ExteraPickerOption<StickerTimeMode>>[
                ExteraPickerOption(
                  value: StickerTimeMode.standard,
                  label: 'Standard',
                ),
                ExteraPickerOption(value: StickerTimeMode.side, label: 'Side'),
                ExteraPickerOption(
                  value: StickerTimeMode.hidden,
                  label: 'Hidden',
                ),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(stickerTimeMode: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Square FAB',
              value: config.squareFab,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(squareFab: v)),
            ),
          ],
        ),
      ],
    );
  }
}

class ExteraOtherPage extends StatelessWidget {
  const ExteraOtherPage({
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

  (String icon, String label) _drawerItemMeta(DrawerMenuItemId id) {
    return switch (id) {
      DrawerMenuItemId.profile => ('profile', 'My Profile'),
      DrawerMenuItemId.newGroup => ('group', 'New Group'),
      DrawerMenuItemId.newChannel => ('channel', 'New Channel'),
      DrawerMenuItemId.contacts => ('contacts', 'Contacts'),
      DrawerMenuItemId.calls => ('calls', 'Calls'),
      DrawerMenuItemId.saved => ('saved', 'Saved Messages'),
      DrawerMenuItemId.ghostMode => ('ghost', 'Ghost Mode'),
      DrawerMenuItemId.settings => ('settings', 'Settings'),
    };
  }

  void _moveDrawerItem(int index, int delta) {
    final nextIndex = index + delta;
    if (nextIndex < 0 || nextIndex >= config.drawerItems.length) {
      return;
    }
    final list = List<DrawerMenuItemId>.of(config.drawerItems);
    final item = list.removeAt(index);
    list.insert(nextIndex, item);
    store.updateConfig(
      (c) => c.copyWith(drawerItems: List<DrawerMenuItemId>.unmodifiable(list)),
    );
  }

  void _toggleDrawerItem(DrawerMenuItemId id, bool visible) {
    if (id == DrawerMenuItemId.settings && !visible) {
      return;
    }
    final next = Set<DrawerMenuItemId>.of(config.hiddenDrawerItems);
    if (visible) {
      next.remove(id);
    } else {
      next.add(id);
    }
    store.updateConfig(
      (c) => c.copyWith(
        hiddenDrawerItems: Set<DrawerMenuItemId>.unmodifiable(next),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: palette,
      config: config,
      fontFamily: fontFamily,
      title: 'Reset UI Defaults',
      message:
          'Reset all exteraGram appearance, layout, and drawer settings to their default values?',
      confirmLabel: 'Reset',
      destructive: true,
    );
    if (confirmed) {
      store.resetConfig();
      store.showToast('UI defaults restored');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final radius = config.sectionRadius;
    final items = config.drawerItems;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.exteraOther),
      padding: _kPagePadding,
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Drawer & Badges',
          palette: p,
          fontFamily: fontFamily,
          padding: const EdgeInsets.fromLTRB(28, 6, 24, 6),
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Drawer Blur',
              value: config.drawerBlur,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(drawerBlur: v)),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Show Chat Type Icons',
              value: config.showChatTypeIcons,
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(showChatTypeIcons: v)),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Drawer Menu Items',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58,
          children: <Widget>[
            for (var i = 0; i < items.length; i++)
              _DrawerItemRow(
                palette: p,
                config: config,
                fontFamily: fontFamily,
                icon: _drawerItemMeta(items[i]).$1,
                label: _drawerItemMeta(items[i]).$2,
                visible: !config.hiddenDrawerItems.contains(items[i]),
                canDisable: items[i] != DrawerMenuItemId.settings,
                canMoveUp: i > 0,
                canMoveDown: i < items.length - 1,
                onMoveUp: () => _moveDrawerItem(i, -1),
                onMoveDown: () => _moveDrawerItem(i, 1),
                onToggle: (v) => _toggleDrawerItem(items[i], v),
              ),
          ],
        ),
        ExteraSectionCaption(
          text: 'Reorder or hide entries displayed in the navigation drawer.',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionHeader(
          title: 'Reset',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraDestructiveRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'delete',
              title: 'Reset UI Defaults',
              subtitle: 'Restore default theme, layout and exteraGram options',
              onTap: () => _confirmReset(context),
            ),
          ],
        ),
      ],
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
                            : Border.all(
                                color: p.divider.withValues(alpha: 0.5),
                                width: 1.0,
                              ),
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

class _DrawerItemRow extends StatelessWidget {
  const _DrawerItemRow({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.visible,
    required this.canDisable,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onToggle,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String icon;
  final String label;
  final bool visible;
  final bool canDisable;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 30,
            height: 30,
            child: Center(
              child: SolarIcon(
                icon,
                size: 20,
                color: visible ? p.textSecondary : p.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: visible ? p.textPrimary : p.textMuted,
                fontSize: 14.5,
                fontWeight: FontWeight.w400,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          _ReorderIconButton(
            palette: p,
            enabled: canMoveUp,
            onTap: onMoveUp,
            child: Transform.rotate(
              angle: math.pi,
              child: SolarIcon(
                'arrow_down',
                size: 16,
                color: canMoveUp
                    ? p.textSecondary
                    : p.textMuted.withValues(alpha: 0.35),
              ),
            ),
          ),
          const SizedBox(width: 2),
          _ReorderIconButton(
            palette: p,
            enabled: canMoveDown,
            onTap: onMoveDown,
            child: SolarIcon(
              'arrow_down',
              size: 16,
              color: canMoveDown
                  ? p.textSecondary
                  : p.textMuted.withValues(alpha: 0.35),
            ),
          ),
          const SizedBox(width: 8),
          ExteraM3Switch(
            palette: p,
            value: visible,
            md3: config.md3Controls,
            transitionMode: config.transitionMode,
            onChanged: canDisable ? onToggle : null,
          ),
        ],
      ),
    );
  }
}

class _ReorderIconButton extends StatefulWidget {
  const _ReorderIconButton({
    required this.palette,
    required this.enabled,
    required this.onTap,
    required this.child,
  });

  final ExteraPalette palette;
  final bool enabled;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_ReorderIconButton> createState() => _ReorderIconButtonState();
}

class _ReorderIconButtonState extends State<_ReorderIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: (widget.enabled && _hovered)
                ? widget.palette.hoverRow
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Center(child: widget.child),
        ),
      ),
    );
  }
}
