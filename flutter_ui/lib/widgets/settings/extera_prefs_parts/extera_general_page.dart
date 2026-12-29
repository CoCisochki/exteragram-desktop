part of '../extera_prefs_pages.dart';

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
              onChanged: (v) => store.updateConfig(
                (c) => c.copyWith(
                  showIdMode: v,
                  idFormatApi: v == ShowIdMode.botApi ? 'bot' : 'telegram',
                ),
              ),
            ),
            ...buildExteraGeneralProfileExtras(
              store: store,
              palette: p,
              config: config,
              fontFamily: fontFamily,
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
        ExteraGeneralBehaviorSection(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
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
            ...buildExteraGeneralTranslateExtras(
              context: context,
              store: store,
              palette: p,
              config: config,
              fontFamily: fontFamily,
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
