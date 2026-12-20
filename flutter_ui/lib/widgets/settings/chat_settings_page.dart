import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../extera_preview_cells.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

class ChatSettingsPage extends StatelessWidget {
  const ChatSettingsPage({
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

  Widget _coreSwitchRow({
    required String title,
    required String settingKey,
    required bool value,
  }) {
    return ExteraSettingsRow(
      palette: palette,
      fontFamily: fontFamily,
      title: title,
      switchValue: value,
      md3Controls: config.md3Controls,
      transitionMode: config.transitionMode,
      onSwitchChanged: (v) => store.setCoreBool(settingKey, v),
    );
  }

  Widget _shortcutRow({
    required String label,
    required List<String> keys,
    String? subtitle,
  }) {
    final p = palette;
    final capBg = p.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
    final capBorder = p.divider.withValues(alpha: p.isDark ? 0.55 : 0.85);

    final pills = <Widget>[];
    for (var i = 0; i < keys.length; i++) {
      if (i > 0) {
        pills.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '+',
              style: TextStyle(
                color: p.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
            ),
          ),
        );
      }
      pills.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
          decoration: BoxDecoration(
            color: capBg,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: capBorder, width: 0.75),
          ),
          child: Text(
            keys[i],
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 11.8,
              fontWeight: FontWeight.w500,
              fontFamily: ExteraTypography.monoFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      );
    }

    return ExteraSettingsRow(
      palette: p,
      fontFamily: fontFamily,
      title: label,
      subtitle: subtitle,
      minHeight: 46.0,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: pills,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final cfg = config;
    final ff = fontFamily;
    final core = store.coreSettings;
    final radius = cfg.sectionRadius;
    final resolvedFont = ff ?? ExteraTypography.fontFamily(cfg.fontMode);

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.chat),
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Themes & Visuals',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58.0,
          children: <Widget>[
            ThemesHorizontalListCell(
              palette: p,
              config: cfg,
              fontFamily: resolvedFont,
              onSelectTheme: store.setThemeMode,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'palette',
              iconColor: p.accent,
              title: 'Appearance',
              subtitle: 'Theme palette, wallpaper and glass styling',
              trailing: SolarIcon(
                'chevron_right',
                size: 16,
                color: p.textMuted,
              ),
              onTap: () => onNavigate(SettingsPageId.exteraAppearance),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'chat_bubble',
              iconColor: p.accent,
              title: 'Chats & Bubbles',
              subtitle: 'Bubble radius, composer layout and sticker sizing',
              trailing: SolarIcon(
                'chevron_right',
                size: 16,
                color: p.textMuted,
              ),
              onTap: () => onNavigate(SettingsPageId.exteraChats),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Messages & Input',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16.0,
          children: <Widget>[
            _coreSwitchRow(
              title: 'Send with Ctrl+Enter',
              settingKey: 'sendWithCtrlEnter',
              value: core.sendWithCtrlEnter,
            ),
            _coreSwitchRow(
              title: 'Send Silent by Default',
              settingKey: 'sendSilentByDefault',
              value: core.sendSilentByDefault,
            ),
            _coreSwitchRow(
              title: 'Adaptive Layout for Wide Screens',
              settingKey: 'adaptiveForWide',
              value: core.adaptiveForWide,
            ),
            _coreSwitchRow(
              title: 'Spellchecker',
              settingKey: 'spellcheckerEnabled',
              value: core.spellcheckerEnabled,
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Stickers & Emoji',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16.0,
          children: <Widget>[
            _coreSwitchRow(
              title: 'Loop Animated Stickers',
              settingKey: 'loopAnimatedStickers',
              value: core.loopAnimatedStickers,
            ),
            _coreSwitchRow(
              title: 'Large Emoji',
              settingKey: 'largeEmoji',
              value: core.largeEmoji,
            ),
            _coreSwitchRow(
              title: 'Replace Emoji Automatically',
              settingKey: 'replaceEmoji',
              value: core.replaceEmoji,
            ),
            _coreSwitchRow(
              title: 'Suggest Emoji by Keyword',
              settingKey: 'suggestEmoji',
              value: core.suggestEmoji,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'sticker',
              iconColor: p.accent,
              title: 'Stickers and Emoji',
              subtitle: 'Manage installed, archived, and trending packs',
              trailing: SolarIcon(
                'chevron_right',
                size: 16,
                color: p.textMuted,
              ),
              onTap: () => onNavigate(SettingsPageId.stickersManager),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Translation',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16.0,
          children: <Widget>[
            _coreSwitchRow(
              title: 'Show Translate Button',
              settingKey: 'translateButtonEnabled',
              value: core.translateButtonEnabled,
            ),
            _coreSwitchRow(
              title: 'Translate Entire Chats',
              settingKey: 'translateChatEnabled',
              value: core.translateChatEnabled,
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Keyboard Shortcuts',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16.0,
          children: <Widget>[
            _shortcutRow(
              label: 'Global Search',
              keys: const <String>['Ctrl', 'K'],
            ),
            _shortcutRow(
              label: 'Search in Chat',
              keys: const <String>['Ctrl', 'F'],
            ),
            _shortcutRow(
              label: 'Paste Image',
              keys: const <String>['Ctrl', 'V'],
            ),
            _shortcutRow(
              label: 'Edit Last Message',
              keys: const <String>['Up'],
            ),
            _shortcutRow(
              label: 'Close Panel / Cancel Reply',
              keys: const <String>['Esc'],
            ),
            _shortcutRow(
              label: 'Send Message',
              subtitle: core.sendWithCtrlEnter
                  ? 'New line: Enter'
                  : 'New line: Shift + Enter',
              keys: core.sendWithCtrlEnter
                  ? const <String>['Ctrl', 'Enter']
                  : const <String>['Enter'],
            ),
          ],
        ),
      ],
    );
  }
}
