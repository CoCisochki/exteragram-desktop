import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../bridge/native_bridge.dart';
import '../../kit/extera_kit.dart';
import '../../services/currency_converter_service.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/attheme_codec.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../chat_wallpaper.dart';
import '../extera_m3_controls.dart';
import '../extera_preview_cells.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

const EdgeInsets _kPagePadding = EdgeInsets.fromLTRB(0, 76, 0, 24);
const String _kSourceCodeUrl = 'https://github.com/exteraSquad/exteraGram';
const String _kCommunityUrl = 'https://t.me/exteraGram';
const String _kCrowdinUrl = 'https://crowdin.com/project/exteragram';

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

  Future<void> _copyLink(String url, String toast) async {
    await Clipboard.setData(ClipboardData(text: url));
    store.showToast(toast);
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final radius = config.sectionRadius;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.exteraMenu),
      padding: _kPagePadding,
      children: <Widget>[
        _ExteraMenuHeroHeader(
          palette: p,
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
              icon: 'palette',
              iconColor: p.textSecondary,
              title: 'Theme Editor (.attheme)',
              trailingText: config.customThemeColors.isNotEmpty
                  ? 'Custom'
                  : null,
              trailing: config.customThemeColors.isEmpty
                  ? SolarIcon(
                      'chevron_right',
                      size: 17,
                      color: p.textMuted,
                    )
                  : null,
              onTap: () => onNavigate(SettingsPageId.themeEditor),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'group',
              iconColor: p.textSecondary,
              title: 'exteraCommunity',
              trailingText: '@exteraGram',
              onTap: () => _copyLink(
                _kCommunityUrl,
                'Community link copied',
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'translate',
              iconColor: p.textSecondary,
              title: 'Translate (Crowdin)',
              trailingText: 'Crowdin',
              onTap: () => _copyLink(
                _kCrowdinUrl,
                'Crowdin link copied',
              ),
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

class _ExteraMenuHeroHeader extends StatelessWidget {
  const _ExteraMenuHeroHeader({
    required this.palette,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFFEF473D), Color(0xFFE53935)],
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFFE53935).withValues(
                    alpha: p.isDark ? 0.34 : 0.22,
                  ),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Center(
              child: SolarIcon(
                'extera_filled',
                size: 44,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'exteraGram',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 22.0,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.35,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '13.4.6 (Desktop)',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ],
      ),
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
              subtitle: '1.23K as 1,234',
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
              subtitle: '12:34 as 12:34:56',
              value: config.formatTimeWithSeconds,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(formatTimeWithSeconds: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Filter "Zalgo"',
              subtitle: 'Strip stacked diacritic spam from messages and titles',
              value: config.filterZalgo,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(filterZalgo: v),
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
        ExteraSectionHeader(
          title: 'Network & Downloads',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsPickerRow<int>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Download Speed Boost',
              subtitle: 'Increase parallel MTProto download connections',
              value: config.downloadBoostLevel.clamp(0, 2),
              options: const <ExteraPickerOption<int>>[
                ExteraPickerOption(value: 0, label: 'Off'),
                ExteraPickerOption(value: 1, label: 'Fast'),
                ExteraPickerOption(value: 2, label: 'Extreme'),
              ],
              onChanged: (level) {
                store.updateConfig((c) => c.copyWith(downloadBoostLevel: level));
                store.setDownloadBoost(level);
              },
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Notifications',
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
              title: 'Disable Notification Delay',
              subtitle: 'Show incoming message banners immediately',
              value: config.disableNotificationDelay,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(disableNotificationDelay: v),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Translate Messages',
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
              icon: 'translate',
              iconColor: p.textSecondary,
              title: 'Show Translate Button',
              switchValue: store.coreSettings.translateButtonEnabled,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) =>
                  store.setCoreBool('translateButtonEnabled', v),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'translate',
              iconColor: p.textSecondary,
              title: 'Translate Entire Chats',
              switchValue: store.coreSettings.translateChatEnabled,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) =>
                  store.setCoreBool('translateChatEnabled', v),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'language',
              iconColor: p.textSecondary,
              title: 'Language & Translation',
              trailing: SolarIcon(
                'chevron_right',
                size: 16,
                color: p.textMuted,
              ),
              onTap: () => onNavigate(SettingsPageId.language),
            ),
          ],
        ),
      ],
    );
  }
}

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
      ],
    );
  }
}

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
        ExteraSectionCard(
          palette: p,
          radius: radius,
          showDividers: false,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        'Sticker Size',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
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
                          '${config.stickerSize.round()}',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 11.0,
                            fontWeight: FontWeight.w700,
                            fontFamily: fontFamily,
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
                        'Small',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      Text(
                        'Large',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  ExteraM3Slider(
                    palette: p,
                    value: config.stickerSize.clamp(4.0, 20.0),
                    min: 4,
                    max: 20,
                    divisions: 16,
                    md3: config.newSliderStyle,
                    onChanged: (v) => store.updateConfig(
                      (c) => c.copyWith(stickerSize: v),
                    ),
                  ),
                ],
              ),
            ),
            _StickerLiveWallpaperPreview(
              palette: p,
              config: config,
              fontFamily: fontFamily,
            ),
            ExteraSettingsPickerRow<StickerTimeMode>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Time on Stickers',
              value: config.stickerTimeMode,
              options: const <ExteraPickerOption<StickerTimeMode>>[
                ExteraPickerOption(
                  value: StickerTimeMode.standard,
                  label: 'Default',
                ),
                ExteraPickerOption(value: StickerTimeMode.side, label: 'Side'),
                ExteraPickerOption(
                  value: StickerTimeMode.hidden,
                  label: 'Hidden',
                ),
              ],
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(stickerTimeMode: v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: ColoredBox(
                color: (p.isDark ? Colors.white : Colors.black)
                    .withValues(alpha: 0.05),
                child: const SizedBox(width: double.infinity, height: 0.75),
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Replies',
              subtitle: config.replyColors && config.replyBackground
                  ? 'Colors & background'
                  : (config.replyColors ? 'Colors only' : 'Standard'),
              splitSwitch: true,
              switchValue: config.replyBackground,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onTap: () => store.updateConfig(
                (c) => c.copyWith(replyColors: !c.replyColors),
              ),
              onSwitchChanged: (v) => store.updateConfig(
                (c) => c.copyWith(replyBackground: v),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Sticker Shape',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          showDividers: false,
          children: <Widget>[
            _StickerShapeSelector(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              selected: config.stickerShape,
              onSelect: (shape) => store.updateConfig(
                (c) => c.copyWith(stickerShape: shape),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Messages',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          showDividers: false,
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
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(bubbleRadius: v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: ColoredBox(
                color: (p.isDark ? Colors.white : Colors.black)
                    .withValues(alpha: 0.05),
                child: const SizedBox(width: double.infinity, height: 0.75),
              ),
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
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(messageFontSize: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Remove Tail',
              value: config.removeMessageTail,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(removeMessageTail: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: cfgOrDefault(config),
              fontFamily: fontFamily,
              title: 'Photo Border',
              value: config.photoBorder,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(photoBorder: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Wide Chat',
              value: config.wideChat,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(wideChat: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Left-Aligned Messages (Desktop)',
              subtitle: 'Align outgoing messages to the left side',
              value: config.desktopLeftAlign,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(desktopLeftAlign: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Reply Colors',
              value: config.replyColors,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(replyColors: v),
              ),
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
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(doubleTapAction: v),
              ),
            ),
            ExteraSettingsPickerRow<MessageMenuStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Message Menu',
              value: config.messageMenuStyle,
              options: const <ExteraPickerOption<MessageMenuStyle>>[
                ExteraPickerOption(
                  value: MessageMenuStyle.glass,
                  label: 'Glass',
                ),
                ExteraPickerOption(
                  value: MessageMenuStyle.frosted,
                  label: 'Frosted',
                ),
                ExteraPickerOption(
                  value: MessageMenuStyle.defaultSolid,
                  label: 'Solid',
                ),
              ],
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(messageMenuStyle: v),
              ),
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
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(groupMessageMenu: v),
              ),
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
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(composerStyle: v),
              ),
            ),
            ExteraSettingsPickerRow<String>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Message Swipe Right',
              value: config.swipeRightAction,
              options: const <ExteraPickerOption<String>>[
                ExteraPickerOption(value: 'reply', label: 'Reply'),
                ExteraPickerOption(value: 'forward', label: 'Forward'),
                ExteraPickerOption(value: 'none', label: 'None'),
              ],
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(swipeRightAction: v),
              ),
            ),
            ExteraSettingsPickerRow<String>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Chat List Swipe',
              value: config.swipeChatAction,
              options: const <ExteraPickerOption<String>>[
                ExteraPickerOption(value: 'archive', label: 'Archive'),
                ExteraPickerOption(value: 'mute', label: 'Mute'),
                ExteraPickerOption(value: 'pin', label: 'Pin'),
                ExteraPickerOption(value: 'read', label: 'Read'),
                ExteraPickerOption(value: 'none', label: 'None'),
              ],
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(swipeChatAction: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Square FAB',
              value: config.squareFab,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(squareFab: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Hide Keyboard on Scroll',
              subtitle: 'Unfocus input box when scrolling message history',
              value: config.hideKeyboardOnScroll,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(hideKeyboardOnScroll: v),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Media & Downloads',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsPickerRow<int>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Download Speed Boost',
              subtitle: 'Increase parallel MTProto download connections',
              value: config.downloadBoostLevel.clamp(0, 2),
              options: const <ExteraPickerOption<int>>[
                ExteraPickerOption(value: 0, label: 'Off'),
                ExteraPickerOption(value: 1, label: 'Fast'),
                ExteraPickerOption(value: 2, label: 'Extreme'),
              ],
              onChanged: (level) {
                store.updateConfig(
                  (c) => c.copyWith(downloadBoostLevel: level),
                );
                store.setDownloadBoost(level);
              },
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Inline Currencies & Calculator',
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
              title: 'Currency & Math Converter',
              subtitle: "Show live conversion after '=' in input box",
              value: config.inlineCurrencyEnabled,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(inlineCurrencyEnabled: v),
              ),
            ),
            _switchRow(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Highlight Prices in Messages',
              subtitle: 'Tap any price to convert & copy',
              value: config.inlineHighlightMessages,
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(inlineHighlightMessages: v),
              ),
            ),
            Builder(
              builder: (context) {
                const codes = CurrencyConverterService.defaultCurrencyOptions;
                final currentValue = codes.contains(config.inlineDefaultCurrency)
                    ? config.inlineDefaultCurrency
                    : 'auto';
                final resolved =
                    CurrencyConverterService.instance.resolveTargetCurrency(
                  config,
                  selfPhone: store.session.selfPhone,
                );
                return ExteraSettingsPickerRow<String>(
                  palette: p,
                  config: config,
                  fontFamily: fontFamily,
                  title: 'Default Currency',
                  subtitle: currentValue == 'auto'
                      ? 'Auto ($resolved)'
                      : 'Target currency for inline & tapped prices',
                  value: currentValue,
                  valueLabel: currentValue == 'auto' ? 'Auto' : currentValue,
                  options: codes
                      .map(
                        (code) => ExteraPickerOption<String>(
                          value: code,
                          label: code == 'auto' ? 'Auto' : code,
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (next) => store.updateConfig(
                    (c) => c.copyWith(inlineDefaultCurrency: next),
                  ),
                );
              },
            ),
            _CurrencyRatesStatusRow(
              store: store,
              palette: p,
              config: config,
              fontFamily: fontFamily,
            ),
          ],
        ),
        ExteraSectionCaption(
          text:
              "Type an amount or expression ending with '=' in the composer (e.g. 100 usd =), or tap highlighted prices in messages.",
          palette: p,
          fontFamily: fontFamily,
        ),
      ],
    );
  }

  static ExteraConfig cfgOrDefault(ExteraConfig c) => c;
}

class _CurrencyRatesStatusRow extends StatefulWidget {
  const _CurrencyRatesStatusRow({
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
  State<_CurrencyRatesStatusRow> createState() =>
      _CurrencyRatesStatusRowState();
}

class _CurrencyRatesStatusRowState extends State<_CurrencyRatesStatusRow> {
  Timer? _pollTimer;

  double? get _tonUsd {
    final rate = widget.store.walletState.tonUsdRate;
    return rate > 0 ? rate : null;
  }

  @override
  void initState() {
    super.initState();
    final svc = CurrencyConverterService.instance;
    if (svc.lastUpdatedAt == null && !svc.isRefreshing) {
      svc.ensureFresh(tonUsd: _tonUsd);
    }
    if (svc.isRefreshing) {
      _startPolling();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    var ticks = 0;
    _pollTimer = Timer.periodic(const Duration(milliseconds: 220), (timer) {
      ticks++;
      if (!mounted) {
        timer.cancel();
        return;
      }
      final svc = CurrencyConverterService.instance;
      if (!svc.isRefreshing || ticks >= 45) {
        timer.cancel();
        if (!svc.isRefreshing && svc.lastUpdatedAt != null) {
          widget.store.showToast('Exchange rates updated');
        }
      }
      setState(() {});
    });
  }

  void _triggerRefresh() {
    final svc = CurrencyConverterService.instance;
    svc.ensureFresh(tonUsd: _tonUsd, force: true);
    setState(() {});
    _startPolling();
  }

  static String _formatUpdated(DateTime? dt) {
    if (dt == null) {
      return 'Rates not yet synced · Tap to fetch';
    }
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) {
      return 'Updated just now';
    }
    if (diff.inMinutes < 60) {
      return 'Updated ${diff.inMinutes}m ago';
    }
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return 'Updated $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final svc = CurrencyConverterService.instance;
    final refreshing = svc.isRefreshing;
    return ExteraSettingsRow(
      palette: p,
      fontFamily: widget.fontFamily,
      title: 'Refresh Rates',
      subtitle: refreshing
          ? 'Updating live fiat & TON/Stars rates…'
          : _formatUpdated(svc.lastUpdatedAt),
      trailing: refreshing
          ? ExteraM3Loader(
              color: p.accent,
              size: 18,
              enabled: widget.config.newLoadingStyle,
            )
          : Text(
              'Refresh',
              style: TextStyle(
                color: p.accent,
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                fontFamily: widget.fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
      onTap: refreshing ? null : _triggerRefresh,
    );
  }
}

class _StickerLiveWallpaperPreview extends StatelessWidget {
  const _StickerLiveWallpaperPreview({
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
    final sizeNorm = ((config.stickerSize - 4.0) / 16.0).clamp(0.0, 1.0);
    final stickerDim = 68.0 + sizeNorm * 58.0;
    final stickerRadius = switch (config.stickerShape) {
      StickerShape.sharp => 4.0,
      StickerShape.rounded => 16.0,
      StickerShape.bubble => (config.bubbleRadius - 2.0).clamp(6.0, 16.0),
    };
    final inBubble = config.stickerShape == StickerShape.bubble;
    final replyAccent = config.replyColors ? p.inReplyLine : p.textSecondary;
    final replyBg = config.replyBackground
        ? replyAccent.withValues(alpha: 0.14)
        : Colors.transparent;
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 200,
      standardMs: 130,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);

    final timePill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: p.serviceBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '11:13 PM',
            style: TextStyle(
              color: p.serviceText,
              fontSize: 10.0,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(width: 3),
          SolarIcon('check_double', size: 11, color: p.serviceText),
        ],
      ),
    );

    final stickerArt = AnimatedContainer(
      duration: duration,
      curve: curve,
      width: stickerDim,
      height: stickerDim,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(stickerRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color.lerp(p.accent, const Color(0xFF4F6D7A), 0.45)!,
            Color.lerp(p.outBubble, const Color(0xFF1F2A36), 0.45)!,
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Center(
            child: SolarIcon(
              'sticker',
              size: (stickerDim * 0.48).clamp(28.0, 56.0),
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
          if (config.stickerTimeMode == StickerTimeMode.standard)
            Positioned(
              right: 6,
              bottom: 6,
              child: timePill,
            ),
        ],
      ),
    );

    return SizedBox(
      width: double.infinity,
      height: 224,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ChatWallpaper(
            palette: p,
            showPattern: config.showWallpaperPattern,
            patternIntensity: config.wallpaperPatternIntensity,
            presetId: config.wallpaperPresetId,
            customWallpaperPath: config.customWallpaperPath,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
                      decoration: BoxDecoration(
                        color: p.inBubble,
                        borderRadius: BorderRadius.circular(
                          config.bubbleRadius.clamp(6.0, 16.0),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            'immat0x1',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 12.0,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'wow',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 12.5,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        if (config.stickerTimeMode ==
                            StickerTimeMode.side) ...<Widget>[
                          timePill,
                          const SizedBox(width: 6),
                        ],
                        AnimatedContainer(
                          duration: duration,
                          curve: curve,
                          padding: EdgeInsets.all(inBubble ? 6.0 : 0.0),
                          decoration: BoxDecoration(
                            color: inBubble ? p.outBubble : Colors.transparent,
                            borderRadius: BorderRadius.circular(
                              inBubble
                                  ? config.bubbleRadius.clamp(6.0, 18.0)
                                  : stickerRadius,
                            ),
                          ),
                          child: stickerArt,
                        ),
                      ],
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 230),
                    padding: const EdgeInsets.fromLTRB(9, 7, 10, 6),
                    decoration: BoxDecoration(
                      color: p.inBubble,
                      borderRadius: BorderRadius.circular(
                        config.bubbleRadius.clamp(6.0, 17.0),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.fromLTRB(0, 3, 8, 3),
                          decoration: BoxDecoration(
                            color: replyBg,
                            borderRadius: BorderRadius.circular(
                              ExteraTokens.replyRadius,
                            ),
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  width: 2.5,
                                  decoration: BoxDecoration(
                                    color: replyAccent,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: p.accentSoft,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Center(
                                    child: SolarIcon(
                                      'sticker',
                                      size: 14,
                                      color: p.accent,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Text(
                                      '8055',
                                      style: TextStyle(
                                        color: replyAccent,
                                        fontSize: 11.0,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                    Text(
                                      'Sticker',
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 11.0,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Text(
                              'woah, so cute!',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Text(
                              '11:15 PM',
                              style: TextStyle(
                                color: p.inTime,
                                fontSize: 10.0,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        ),
                      ],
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

class _StickerShapeSelector extends StatelessWidget {
  const _StickerShapeSelector({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.selected,
    required this.onSelect,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final StickerShape selected;
  final ValueChanged<StickerShape> onSelect;

  @override
  Widget build(BuildContext context) {
    final items = <(StickerShape, String, BorderRadius)>[
      (StickerShape.sharp, 'Default', BorderRadius.circular(3)),
      (StickerShape.rounded, 'Rounded', BorderRadius.circular(11)),
      (
        StickerShape.bubble,
        'Message',
        const BorderRadius.only(
          topLeft: Radius.circular(14),
          topRight: Radius.circular(14),
          bottomRight: Radius.circular(14),
          bottomLeft: Radius.circular(4),
        ),
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: _StickerShapeTile(
                palette: palette,
                fontFamily: fontFamily,
                label: items[i].$2,
                shapeRadius: items[i].$3,
                selected: selected == items[i].$1,
                onTap: () => onSelect(items[i].$1),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StickerShapeTile extends StatelessWidget {
  const _StickerShapeTile({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.shapeRadius,
    required this.selected,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String label;
  final BorderRadius shapeRadius;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final boxBg = p.isDark
        ? Colors.white.withValues(alpha: 0.045)
        : Colors.black.withValues(alpha: 0.035);
    final fill = p.textMuted.withValues(alpha: p.isDark ? 0.28 : 0.22);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: <Widget>[
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 66,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: boxBg,
                borderRadius: BorderRadius.circular(14),
                border: selected
                    ? Border.all(color: p.accent, width: 2.0)
                    : null,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: shapeRadius,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? p.accent : p.textSecondary,
                fontSize: 12.8,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      ),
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
    final cleaned = raw.trim().replaceFirst('#', '');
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
