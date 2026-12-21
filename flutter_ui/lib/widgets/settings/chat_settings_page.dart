import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../apple_emoji_atlas.dart';
import '../chat_wallpaper.dart';
import '../extera_m3_controls.dart';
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
    String? subtitle,
    String? icon,
    required String settingKey,
    required bool value,
  }) {
    return ExteraSettingsRow(
      palette: palette,
      fontFamily: fontFamily,
      icon: icon,
      iconColor: palette.textSecondary,
      title: title,
      subtitle: subtitle,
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

  Future<void> _showWallpaperDialog(BuildContext context) async {
    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _WallpaperQuickDialog(
        store: store,
        palette: palette,
        config: config,
        fontFamily: fontFamily,
      ),
    );
  }

  Future<void> _showNameColorDialog(BuildContext context) async {
    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _NameColorQuickDialog(
        store: store,
        palette: palette,
        config: config,
        fontFamily: fontFamily,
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
    final seeds = ExteraTokens.monetSeedColors;
    final activeSeed = seeds[cfg.monetSeedIndex.abs() % seeds.length];
    final altSeed = seeds[(cfg.monetSeedIndex.abs() + 3) % seeds.length];

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.chat),
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Message text size',
          palette: p,
          fontFamily: ff,
          padding: const EdgeInsets.fromLTRB(28, 6, 24, 6),
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          showDividers: false,
          children: <Widget>[
            _InlineSliderRow(
              palette: p,
              fontFamily: resolvedFont,
              value: cfg.messageFontSize.clamp(12.0, 24.0),
              min: 12.0,
              max: 24.0,
              divisions: 12,
              md3: cfg.newSliderStyle,
              valueLabel: '${cfg.messageFontSize.round()}',
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(messageFontSize: v.roundToDouble()),
              ),
            ),
            _ChatTextSizePreview(
              palette: p,
              config: cfg,
              fontFamily: resolvedFont,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'photo',
              iconColor: p.accent,
              title: 'Change Chat Wallpaper',
              titleColor: p.accent,
              onTap: () => _showWallpaperDialog(context),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 58.0),
              child: ColoredBox(
                color: (p.isDark ? Colors.white : Colors.black)
                    .withValues(alpha: 0.05),
                child: const SizedBox(width: double.infinity, height: 0.75),
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'palette',
              iconColor: p.accent,
              title: 'Change Name Color',
              titleColor: p.accent,
              trailing: SizedBox(
                width: 40,
                height: 24,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Positioned(
                      left: 0,
                      top: 1,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: activeSeed,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 1,
                      child: Container(
                        width: 22,
                        height: 22,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: p.settingsCard,
                          shape: BoxShape.circle,
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: altSeed,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              onTap: () => _showNameColorDialog(context),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Color theme',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58.0,
          children: <Widget>[
            _ChatSettingsThemeCarousel(
              palette: p,
              config: cfg,
              fontFamily: resolvedFont,
              onSelectTheme: store.setThemeMode,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: p.isDark ? 'sun' : 'moon',
              iconColor: p.accent,
              title: p.isDark ? 'Switch to Day Mode' : 'Switch to Night Mode',
              titleColor: p.accent,
              onTap: store.toggleNightMode,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'palette',
              iconColor: p.accent,
              title: 'Browse Themes',
              subtitle: 'Theme Editor & .attheme',
              titleColor: p.accent,
              onTap: () => onNavigate(SettingsPageId.themeEditor),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Message corners',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          showDividers: false,
          children: <Widget>[
            _InlineSliderRow(
              palette: p,
              fontFamily: resolvedFont,
              value: cfg.bubbleRadius.clamp(0.0, 17.0),
              min: 0.0,
              max: 17.0,
              divisions: 17,
              md3: cfg.newSliderStyle,
              valueLabel: '${cfg.bubbleRadius.round()}',
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(bubbleRadius: v.roundToDouble()),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Chat list view',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          showDividers: false,
          children: <Widget>[
            _ChatListViewSelector(
              palette: p,
              config: cfg,
              fontFamily: resolvedFont,
              useThreeLines: cfg.useThreeLinesLayout,
              onChanged: (three) => store.updateConfig(
                (c) => c.copyWith(useThreeLinesLayout: three),
              ),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Chat list swipe gesture',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          showDividers: false,
          children: <Widget>[
            _ChatListSwipeGesturePreview(
              palette: p,
              config: cfg,
              fontFamily: resolvedFont,
              selectedAction: cfg.swipeChatAction,
              onChanged: (action) => store.updateConfig(
                (c) => c.copyWith(swipeChatAction: action),
              ),
            ),
          ],
        ),
        ExteraSectionCaption(
          text:
              'Choose which action you want to perform when you swipe to the left in the chat list.',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58.0,
          children: <Widget>[
            ExteraSettingsPickerRow<ExteraThemeMode>(
              palette: p,
              config: cfg,
              fontFamily: ff,
              icon: 'moon',
              iconColor: p.textSecondary,
              title: 'Theme Mode',
              subtitle: 'Switch between light, dark, and AMOLED palettes',
              value: cfg.themeMode,
              options: const <ExteraPickerOption<ExteraThemeMode>>[
                ExteraPickerOption(value: ExteraThemeMode.day, label: 'Day'),
                ExteraPickerOption(
                  value: ExteraThemeMode.arcticBlue,
                  label: 'Arctic Blue',
                ),
                ExteraPickerOption(
                  value: ExteraThemeMode.darkBlue,
                  label: 'Dark Blue',
                ),
                ExteraPickerOption(
                  value: ExteraThemeMode.night,
                  label: 'Night',
                ),
                ExteraPickerOption(
                  value: ExteraThemeMode.amoled,
                  label: 'AMOLED',
                ),
                ExteraPickerOption(
                  value: ExteraThemeMode.monetLight,
                  label: 'Monet Light',
                ),
                ExteraPickerOption(
                  value: ExteraThemeMode.monetDark,
                  label: 'Monet Dark',
                ),
                ExteraPickerOption(
                  value: ExteraThemeMode.monetBlack,
                  label: 'Monet Black',
                ),
              ],
              onChanged: store.setThemeMode,
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'play',
              iconColor: p.textSecondary,
              title: 'Animations',
              subtitle: 'Power saving and motion effects',
              splitSwitch: true,
              switchValue: core.isAnimationEnabled(PowerSavingBits.animations),
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onTap: () => onNavigate(SettingsPageId.battery),
              onSwitchChanged: (v) =>
                  store.setPowerSavingFlag(PowerSavingBits.animations, v),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'sticker',
              iconColor: p.textSecondary,
              title: 'Stickers and Emoji',
              subtitle: 'Manage stickers, emoji and reactions',
              trailing: SolarIcon(
                'chevron_right',
                size: 16,
                color: p.textMuted,
              ),
              onTap: () => onNavigate(SettingsPageId.stickersManager),
            ),
            _coreSwitchRow(
              icon: 'check_circle',
              title: 'Spellchecker',
              settingKey: 'spellcheckerEnabled',
              value: core.spellcheckerEnabled,
            ),
            _coreSwitchRow(
              icon: 'send',
              title: 'Send with Ctrl+Enter',
              settingKey: 'sendWithCtrlEnter',
              value: core.sendWithCtrlEnter,
            ),
            _coreSwitchRow(
              icon: 'mute',
              title: 'Send Silent by Default',
              settingKey: 'sendSilentByDefault',
              value: core.sendSilentByDefault,
            ),
            _coreSwitchRow(
              icon: 'sidebar',
              title: 'Adaptive Layout for Wide Screens',
              settingKey: 'adaptiveForWide',
              value: core.adaptiveForWide,
            ),
            ExteraSettingsPickerRow<String>(
              palette: p,
              config: config,
              fontFamily: ff,
              icon: 'archive',
              iconColor: p.textSecondary,
              title: 'Chat List Quick Action',
              subtitle: 'Swipe left or middle-click on a chat row',
              value: config.swipeChatAction,
              options: const <ExteraPickerOption<String>>[
                ExteraPickerOption(value: 'archive', label: 'Archive'),
                ExteraPickerOption(value: 'mute', label: 'Mute / Unmute'),
                ExteraPickerOption(value: 'pin', label: 'Pin / Unpin'),
                ExteraPickerOption(value: 'read', label: 'Read / Unread'),
                ExteraPickerOption(value: 'none', label: 'Off'),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(swipeChatAction: v)),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Stickers, Emoji & Translation',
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
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              title: 'Customize Keyboard Shortcuts',
              subtitle: 'View and rebind global and chat hotkeys',
              trailing: SolarIcon(
                'chevron_right',
                size: 16,
                color: p.textMuted,
              ),
              onTap: () => onNavigate(SettingsPageId.hotkeys),
            ),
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

class _InlineSliderRow extends StatelessWidget {
  const _InlineSliderRow({
    required this.palette,
    required this.fontFamily,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.md3,
    required this.valueLabel,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final bool md3;
  final String valueLabel;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 18, 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: ExteraM3Slider(
              palette: palette,
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              md3: md3,
              onChanged: onChanged,
            ),
          ),
          const SizedBox(width: 14),
          SizedBox(
            width: 28,
            child: Text(
              valueLabel,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: palette.accent,
                fontSize: 15.0,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatTextSizePreview extends StatelessWidget {
  const _ChatTextSizePreview({
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final liveFont = config.messageFontSize.clamp(12.0, 24.0);
    final bubbleR = config.bubbleRadius.clamp(0.0, 24.0);
    final tailR = config.removeMessageTail ? bubbleR : math.min(bubbleR, 6.0);
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 200,
      standardMs: 130,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);
    final replyAccent = config.replyColors ? p.inReplyLine : p.textSecondary;
    final replyBg = config.replyBackground
        ? replyAccent.withValues(alpha: 0.14)
        : Colors.transparent;

    final inRadius = BorderRadius.only(
      topLeft: Radius.circular(bubbleR),
      topRight: Radius.circular(bubbleR),
      bottomRight: Radius.circular(bubbleR),
      bottomLeft: Radius.circular(tailR),
    );
    final outRadius = BorderRadius.only(
      topLeft: Radius.circular(bubbleR),
      topRight: Radius.circular(bubbleR),
      bottomLeft: Radius.circular(bubbleR),
      bottomRight: Radius.circular(tailR),
    );

    final inBodyStyle = TextStyle(
      color: p.textPrimary,
      fontSize: liveFont,
      height: 1.24,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    final outBodyStyle = TextStyle(
      color: p.outText,
      fontSize: liveFont,
      height: 1.24,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    final replyTitleStyle = TextStyle(
      color: replyAccent,
      fontSize: (liveFont * 0.84).clamp(11.0, 18.0),
      fontWeight: FontWeight.w600,
      height: 1.18,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    final replyBodyStyle = TextStyle(
      color: p.textPrimary,
      fontSize: (liveFont * 0.84).clamp(11.0, 18.0),
      height: 1.18,
      fontFamily: fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );

    return SizedBox(
      width: double.infinity,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: ChatWallpaper(
              palette: p,
              showPattern: config.showWallpaperPattern,
              patternIntensity: config.wallpaperPatternIntensity,
              presetId: config.wallpaperPresetId,
              customWallpaperPath: config.customWallpaperPath,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedContainer(
                    duration: duration,
                    curve: curve,
                    constraints: const BoxConstraints(maxWidth: 360),
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 7),
                    decoration: BoxDecoration(
                      color: p.inBubble,
                      borderRadius: inRadius,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(0, 4, 8, 4),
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
                                  width: 3,
                                  decoration: BoxDecoration(
                                    color: replyAccent,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Flexible(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      RichText(
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        text: TextSpan(
                                          children: buildAppleEmojiSpans(
                                            '\u{1f633} Alex',
                                            style: replyTitleStyle,
                                            emojiSize:
                                                (liveFont * 0.92).clamp(12, 20),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 1),
                                      RichText(
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        text: TextSpan(
                                          children: buildAppleEmojiSpans(
                                            'Good morning! \u{1f44b}',
                                            style: replyBodyStyle,
                                            emojiSize:
                                                (liveFont * 0.95).clamp(12, 20),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.end,
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          runSpacing: 2,
                          children: <Widget>[
                            Text(
                              'Do you know what time it is?',
                              style: inBodyStyle,
                            ),
                            Text(
                              '11:14 PM',
                              style: TextStyle(
                                color: p.inTime,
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
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: AnimatedContainer(
                    duration: duration,
                    curve: curve,
                    constraints: const BoxConstraints(maxWidth: 360),
                    padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                    decoration: BoxDecoration(
                      color: p.outBubble,
                      gradient: p.outBubbleGradientTop != null
                          ? LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                p.outBubbleGradientTop!,
                                p.outBubble,
                              ],
                            )
                          : null,
                      borderRadius: outRadius,
                    ),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 7,
                      runSpacing: 2,
                      children: <Widget>[
                        RichText(
                          text: TextSpan(
                            children: buildAppleEmojiSpans(
                              "It's morning in Tokyo \u{1f60e}",
                              style: outBodyStyle,
                              emojiSize: (liveFont * 1.08).clamp(14, 24),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              '11:29 PM',
                              style: TextStyle(
                                color: p.outTime,
                                fontSize: 11.0,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            const SizedBox(width: 3),
                            SolarIcon(
                              'check_double',
                              size: 13,
                              color: p.outCheck,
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

class _ChatSettingsThemeCarousel extends StatelessWidget {
  const _ChatSettingsThemeCarousel({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onSelectTheme,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final ValueChanged<ExteraThemeMode> onSelectTheme;

  static (String label, String emoji) _themeMeta(ExteraThemeMode mode) {
    return switch (mode) {
      ExteraThemeMode.darkBlue => ('Dark Blue', '\u{1f3e0}'),
      ExteraThemeMode.night => ('Night', '\u{1f425}'),
      ExteraThemeMode.amoled => ('AMOLED', '\u{26c4}'),
      ExteraThemeMode.day => ('Day', '\u{1f3e0}'),
      ExteraThemeMode.arcticBlue => ('Arctic Blue', '\u{1f48e}'),
      ExteraThemeMode.monetDark => ('Monet Dark', '\u{1f48e}'),
      ExteraThemeMode.monetBlack => ('Monet Black', '\u{26c4}'),
      ExteraThemeMode.monetLight => ('Monet Light', '\u{1f425}'),
    };
  }

  @override
  Widget build(BuildContext context) {
    const modes = ExteraThemeMode.values;
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 220,
      standardMs: 140,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);

    return SizedBox(
      height: 158,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        itemCount: modes.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final mode = modes[index];
          final tp = ExteraPalette.of(
            mode,
            monetSeedIndex: config.monetSeedIndex,
          );
          final meta = _themeMeta(mode);
          final selected = config.themeMode == mode;

          return _ThemeTile94x128(
            hostPalette: palette,
            themePalette: tp,
            label: meta.$1,
            emoji: meta.$2,
            fontFamily: fontFamily,
            selected: selected,
            duration: duration,
            curve: curve,
            onTap: () => onSelectTheme(mode),
          );
        },
      ),
    );
  }
}

class _ThemeTile94x128 extends StatefulWidget {
  const _ThemeTile94x128({
    required this.hostPalette,
    required this.themePalette,
    required this.label,
    required this.emoji,
    required this.fontFamily,
    required this.selected,
    required this.duration,
    required this.curve,
    required this.onTap,
  });

  final ExteraPalette hostPalette;
  final ExteraPalette themePalette;
  final String label;
  final String emoji;
  final String fontFamily;
  final bool selected;
  final Duration duration;
  final Curve curve;
  final VoidCallback onTap;

  @override
  State<_ThemeTile94x128> createState() => _ThemeTile94x128State();
}

class _ThemeTile94x128State extends State<_ThemeTile94x128> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final host = widget.hostPalette;
    final tp = widget.themePalette;
    final selected = widget.selected;
    final wpColors = tp.wallpaperColors.isNotEmpty
        ? tp.wallpaperColors
        : <Color>[tp.chatCanvas, tp.windowBg];

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          width: 94,
          child: Column(
            children: <Widget>[
              AnimatedContainer(
                duration: widget.duration,
                curve: widget.curve,
                width: 94,
                height: 112,
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: selected
                      ? Border.all(color: host.accent, width: 2.0)
                      : (_hovered
                          ? Border.all(
                              color: host.textMuted.withValues(alpha: 0.45),
                              width: 1.5,
                            )
                          : null),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11.5),
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: tp.chatCanvas,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: tp.isDark
                                ? <Color>[
                                    Color.lerp(
                                      tp.chatCanvas,
                                      wpColors.first,
                                      0.30,
                                    )!,
                                    tp.chatCanvas,
                                    Color.lerp(
                                      tp.chatCanvas,
                                      wpColors.last,
                                      0.24,
                                    )!,
                                  ]
                                : wpColors,
                          ),
                        ),
                      ),
                      CustomPaint(
                        painter: _MiniThemePatternPainter(
                          color: tp.isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.05),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(9, 12, 9, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Align(
                              alignment: Alignment.centerRight,
                              child: Container(
                                width: 48,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: tp.outBubble,
                                  gradient: tp.outBubbleGradientTop != null
                                      ? LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: <Color>[
                                            tp.outBubbleGradientTop!,
                                            tp.outBubble,
                                          ],
                                        )
                                      : null,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                width: 48,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: tp.inBubble,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                            ),
                            const Spacer(),
                            Center(
                              child: AppleEmojiGlyph(
                                emoji: widget.emoji,
                                size: 22,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: selected ? host.accent : host.textSecondary,
                  fontSize: 11.2,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniThemePatternPainter extends CustomPainter {
  const _MiniThemePatternPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(Offset(size.width * 0.2, size.height * 0.2), 6, p);
    canvas.drawCircle(Offset(size.width * 0.8, size.height * 0.52), 7, p);
    canvas.drawCircle(Offset(size.width * 0.22, size.height * 0.78), 5, p);
    canvas.drawCircle(Offset(size.width * 0.76, size.height * 0.86), 4, p);
  }

  @override
  bool shouldRepaint(covariant _MiniThemePatternPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ChatListViewSelector extends StatelessWidget {
  const _ChatListViewSelector({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.useThreeLines,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final bool useThreeLines;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _ChatListViewCard(
              palette: palette,
              config: config,
              fontFamily: fontFamily,
              label: 'Two lines',
              threeLines: false,
              selected: !useThreeLines,
              onTap: () => onChanged(false),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _ChatListViewCard(
              palette: palette,
              config: config,
              fontFamily: fontFamily,
              label: 'Three lines',
              threeLines: true,
              selected: useThreeLines,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatListViewCard extends StatelessWidget {
  const _ChatListViewCard({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.label,
    required this.threeLines,
    required this.selected,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final String label;
  final bool threeLines;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final boxBg = p.isDark
        ? Colors.white.withValues(alpha: 0.045)
        : Colors.black.withValues(alpha: 0.035);
    final barColor = p.textMuted.withValues(alpha: p.isDark ? 0.24 : 0.20);
    final avatarColor = p.textMuted.withValues(alpha: p.isDark ? 0.28 : 0.24);

    Widget skeletonRow(double w1, double w2, double w3) {
      return Row(
        children: <Widget>[
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: avatarColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: w1,
                  child: Container(
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: barColor,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: w2,
                  child: Container(
                    height: 4.0,
                    decoration: BoxDecoration(
                      color: barColor.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                if (threeLines) ...<Widget>[
                  const SizedBox(height: 3.5),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: w3,
                    child: Container(
                      height: 4.0,
                      decoration: BoxDecoration(
                        color: barColor.withValues(alpha: 0.56),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: <Widget>[
            Container(
              height: 82,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: boxBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: <Widget>[
                        skeletonRow(0.55, 0.88, 0.62),
                        skeletonRow(0.46, 0.78, 0.50),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _ExteraRadioRing(palette: p, selected: selected),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                color: selected ? p.textPrimary : p.textSecondary,
                fontSize: 13.0,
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

class _ExteraRadioRing extends StatelessWidget {
  const _ExteraRadioRing({
    required this.palette,
    required this.selected,
  });

  final ExteraPalette palette;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected
              ? palette.accent
              : palette.textMuted.withValues(alpha: 0.55),
          width: 2.0,
        ),
      ),
      child: Center(
        child: AnimatedScale(
          scale: selected ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 160),
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: palette.accent,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatListSwipeGesturePreview extends StatelessWidget {
  const _ChatListSwipeGesturePreview({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.selectedAction,
    required this.onChanged,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final String selectedAction;
  final ValueChanged<String> onChanged;

  static const List<(String id, String label, String icon)> _actions =
      <(String, String, String)>[
        ('delete', 'Delete', 'delete'),
        ('pin', 'Pin', 'pin'),
        ('archive', 'Archive', 'archive'),
        ('mute', 'Mute', 'mute'),
        ('read', 'Read', 'check_double'),
        ('none', 'Change Folder', 'folder'),
      ];

  @override
  Widget build(BuildContext context) {
    final p = palette;
    var activeIdx = _actions.indexWhere((a) => a.$1 == selectedAction);
    if (activeIdx < 0) {
      activeIdx = 2;
    }
    final prevIdx = (activeIdx - 1 + _actions.length) % _actions.length;
    final nextIdx = (activeIdx + 1) % _actions.length;
    final active = _actions[activeIdx];

    final rowBg = p.isDark
        ? Colors.white.withValues(alpha: 0.05)
        : Colors.black.withValues(alpha: 0.04);
    final actionBg = p.isDark
        ? Colors.white.withValues(alpha: 0.11)
        : Colors.black.withValues(alpha: 0.08);
    final skeleton = p.textMuted.withValues(alpha: p.isDark ? 0.25 : 0.22);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: 11,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 66,
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Container(
                        color: rowBg,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 14,
                        ),
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 24,
                              height: 36,
                              decoration: BoxDecoration(
                                color: skeleton,
                                borderRadius: const BorderRadius.horizontal(
                                  right: Radius.circular(18),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: 0.62,
                                    child: Container(
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: skeleton,
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: 0.90,
                                    child: Container(
                                      height: 5.5,
                                      decoration: BoxDecoration(
                                        color: skeleton.withValues(alpha: 0.72),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: 68,
                      color: actionBg,
                      child: Center(
                        child: SolarIcon(
                          active.$3,
                          size: 24,
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            flex: 9,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _SwipeActionWheelItem(
                  label: _actions[prevIdx].$2,
                  color: p.textMuted,
                  fontFamily: fontFamily,
                  onTap: () => onChanged(_actions[prevIdx].$1),
                ),
                Container(
                  height: 1.5,
                  color: p.accent,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    active.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 14.2,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                Container(
                  height: 1.5,
                  color: p.accent,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                ),
                _SwipeActionWheelItem(
                  label: _actions[nextIdx].$2,
                  color: p.textMuted,
                  fontFamily: fontFamily,
                  onTap: () => onChanged(_actions[nextIdx].$1),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SwipeActionWheelItem extends StatelessWidget {
  const _SwipeActionWheelItem({
    required this.label,
    required this.color,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final Color color;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 13.0,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}

class _WallpaperQuickDialog extends StatelessWidget {
  const _WallpaperQuickDialog({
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
  Widget build(BuildContext context) {
    final p = palette;
    final presets = ExteraWallpaperPresets.presets;
    return ExteraDialogShell(
      palette: p,
      config: config,
      title: 'Chat Wallpaper',
      fontFamily: fontFamily,
      width: 400,
      maxHeight: 420,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                for (final preset in presets)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {
                        store.updateConfig(
                          (c) => c.copyWith(wallpaperPresetId: preset.id),
                        );
                        Navigator.of(context).pop();
                      },
                      child: SizedBox(
                        width: 82,
                        child: Column(
                          children: <Widget>[
                            Container(
                              width: 78,
                              height: 54,
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: preset.id == config.wallpaperPresetId
                                    ? Border.all(color: p.accent, width: 2.0)
                                    : null,
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: ChatWallpaper(
                                  palette: p,
                                  showPattern: config.showWallpaperPattern,
                                  patternIntensity:
                                      config.wallpaperPatternIntensity,
                                  presetId: preset.id,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              preset.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: preset.id == config.wallpaperPresetId
                                    ? p.accent
                                    : p.textSecondary,
                                fontSize: 11.2,
                                fontFamily: fontFamily,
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
            const SizedBox(height: 16),
            ExteraTonalButton(
              palette: p,
              fontFamily: fontFamily,
              label: 'Close',
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class _NameColorQuickDialog extends StatelessWidget {
  const _NameColorQuickDialog({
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
  Widget build(BuildContext context) {
    final p = palette;
    final seeds = ExteraTokens.monetSeedColors;
    final activeIdx = config.monetSeedIndex.abs() % seeds.length;

    return ExteraDialogShell(
      palette: p,
      config: config,
      title: 'Name & Accent Color',
      fontFamily: fontFamily,
      width: 360,
      maxHeight: 280,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Choose the accent color used for your reply headers and theme tint.',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.8,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: <Widget>[
                for (var i = 0; i < seeds.length; i++)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {
                        store.updateConfig(
                          (c) => c.copyWith(monetSeedIndex: i),
                        );
                        Navigator.of(context).pop();
                      },
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: seeds[i],
                          shape: BoxShape.circle,
                          border: i == activeIdx
                              ? Border.all(color: p.textPrimary, width: 2.5)
                              : null,
                        ),
                        child: i == activeIdx
                            ? const Center(
                                child: SolarIcon(
                                  'check',
                                  size: 16,
                                  color: Colors.white,
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            ExteraTonalButton(
              palette: p,
              fontFamily: fontFamily,
              label: 'Close',
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
