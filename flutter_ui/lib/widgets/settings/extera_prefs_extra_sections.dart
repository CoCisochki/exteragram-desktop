import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../bridge/native_bridge.dart';
import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

typedef _SwItem = (String title, String? sub, bool val, ValueChanged<bool> fn);

bool get _isDesktop => Platform.isLinux || Platform.isWindows;

ExteraSettingsRow _sw(
  ExteraPalette p,
  ExteraConfig c,
  String? ff,
  String title,
  bool val,
  ValueChanged<bool> fn, {
  String? sub,
}) =>
    ExteraSettingsRow(
      palette: p, fontFamily: ff, title: title, subtitle: sub,
      switchValue: val, md3Controls: c.md3Controls,
      transitionMode: c.transitionMode, onSwitchChanged: fn,
    );

List<Widget> _swList(ExteraPalette p, ExteraConfig c, String? ff, List<_SwItem> items) =>
    items.map((e) => _sw(p, c, ff, e.$1, e.$3, e.$4, sub: e.$2)).toList(growable: false);

List<Widget> _card(
  ExteraPalette p,
  double radius,
  String? ff,
  String title,
  List<Widget> children, {
  double indent = 16,
}) =>
    <Widget>[
      ExteraSectionHeader(title: title, palette: p, fontFamily: ff),
      ExteraSectionCard(palette: p, radius: radius, dividerIndent: indent, children: children),
    ];

List<Widget> buildExteraGeneralProfileExtras({
  required ChatStore store, required ExteraPalette palette,
  required ExteraConfig config, required String? fontFamily,
}) {
  final api = config.idFormatApi == 'bot' ? 'Bot API' : 'Telegram API';
  return _swList(palette, config, fontFamily, <_SwItem>[
    ('Show ID and DC', 'Show datacenter badge with $api IDs', config.showIdAndDc,
        (v) => store.updateConfig((c) => c.copyWith(showIdAndDc: v))),
    ('Relative Last Seen', 'Show elapsed time instead of exact clock timestamp', config.relativeLastSeen,
        (v) => store.updateConfig((c) => c.copyWith(relativeLastSeen: v))),
  ]);
}

class ExteraGeneralBehaviorSection extends StatelessWidget {
  const ExteraGeneralBehaviorSection({
    super.key, required this.store, required this.palette,
    required this.config, required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  Future<void> _editSaveFolder(BuildContext context) async {
    final next = await showExteraTextInputDialog(
      context,
      palette: palette, config: config, fontFamily: fontFamily,
      title: 'Custom Save Folder',
      message: 'Leave empty to use the system downloads folder.',
      initialValue: config.customSaveFolder,
      hintText: '/path/to/downloads', confirmLabel: 'Save',
    );
    if (next != null) {
      store.updateConfig((c) => c.copyWith(customSaveFolder: next.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final c = config;
    final folder = c.customSaveFolder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: _card(p, c.sectionRadius, fontFamily, 'Behavior & Storage', <Widget>[
        ..._swList(p, c, fontFamily, <_SwItem>[
          if (!_isDesktop)
            ('In-App Vibration', 'Haptic feedback on supported hardware', c.inAppVibration,
                (v) => store.updateConfig((x) => x.copyWith(inAppVibration: v))),
          ('Disable "Unarchive" Swipe', 'Prevent accidental pull-down unarchive gestures', c.disableUnarchiveSwipe,
              (v) => store.updateConfig((x) => x.copyWith(disableUnarchiveSwipe: v))),
        ]),
        if (!_isDesktop)
          ExteraSettingsPickerRow<int>(
            palette: p, config: c, fontFamily: fontFamily,
            title: 'Upload Speed Boost',
            subtitle: 'Increase parallel MTProto upload connections',
            value: c.uploadSpeedBoost.clamp(0, 2),
            options: const <ExteraPickerOption<int>>[
              ExteraPickerOption(value: 0, label: 'Off'),
              ExteraPickerOption(value: 1, label: 'Fast'),
              ExteraPickerOption(value: 2, label: 'Extreme'),
            ],
            onChanged: (v) => store.updateConfig((x) => x.copyWith(uploadSpeedBoost: v)),
          ),
        if (!_isDesktop)
          ExteraSettingsRow(
            palette: p, fontFamily: fontFamily,
            title: 'Custom Save Folder',
            subtitle: folder.isEmpty ? 'Default downloads folder' : folder,
            trailing: folder.isEmpty
                ? SolarIcon('chevron_right', size: 16, color: p.textMuted)
                : GestureDetector(
                    onTap: () => store.updateConfig((x) => x.copyWith(customSaveFolder: '')),
                    child: SolarIcon('close', size: 16, color: p.textMuted),
                  ),
            onTap: () => _editSaveFolder(context),
          ),
      ]),
    );
  }
}

List<Widget> buildExteraGeneralTranslateExtras({
  required BuildContext context, required ChatStore store,
  required ExteraPalette palette, required ExteraConfig config,
  required String? fontFamily,
}) {
  const providers = <ExteraPickerOption<String>>[
    ExteraPickerOption(value: 'telegram', label: 'Telegram'), ExteraPickerOption(value: 'google', label: 'Google'),
    ExteraPickerOption(value: 'yandex', label: 'Yandex'), ExteraPickerOption(value: 'deepl', label: 'DeepL'),
    ExteraPickerOption(value: 'lingva', label: 'Lingva'),
  ];
  const langs = <ExteraPickerOption<String>>[
    ExteraPickerOption(value: 'follow', label: 'Follow App'),
    ExteraPickerOption(value: 'en', label: 'English'), ExteraPickerOption(value: 'ru', label: 'Russian'),
    ExteraPickerOption(value: 'uk', label: 'Ukrainian'), ExteraPickerOption(value: 'es', label: 'Spanish'),
    ExteraPickerOption(value: 'de', label: 'German'), ExteraPickerOption(value: 'fr', label: 'French'),
    ExteraPickerOption(value: 'it', label: 'Italian'), ExteraPickerOption(value: 'pt', label: 'Portuguese'),
    ExteraPickerOption(value: 'tr', label: 'Turkish'), ExteraPickerOption(value: 'zh', label: 'Chinese'),
    ExteraPickerOption(value: 'ja', label: 'Japanese'),
  ];
  final excluded = config.doNotTranslate;
  return <Widget>[
    ExteraSettingsPickerRow<String>(
      palette: palette, config: config, fontFamily: fontFamily,
      icon: 'translate', iconColor: palette.textSecondary,
      title: 'Translation Provider', value: config.translationProvider, options: providers,
      onChanged: (v) => store.updateConfig((c) => c.copyWith(translationProvider: v)),
    ),
    ExteraSettingsPickerRow<String>(
      palette: palette, config: config, fontFamily: fontFamily,
      icon: 'language', iconColor: palette.textSecondary,
      title: 'Target Language', value: config.targetLanguage, options: langs,
      onChanged: (v) => store.updateConfig((c) => c.copyWith(targetLanguage: v)),
    ),
    ExteraSettingsRow(
      palette: palette, fontFamily: fontFamily,
      icon: 'eye_off', iconColor: palette.textSecondary,
      title: 'Do Not Translate',
      trailingText: excluded.isEmpty ? 'None' : excluded.join(', ').toUpperCase(),
      onTap: () async {
        final raw = await showExteraTextInputDialog(
          context,
          palette: palette, config: config, fontFamily: fontFamily,
          title: 'Do Not Translate',
          message: 'Comma-separated ISO language codes (e.g. en, ru, de).',
          initialValue: excluded.join(', '), hintText: 'en, ru', confirmLabel: 'Save',
        );
        if (raw == null) return;
        final next = raw
            .split(',')
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList(growable: false);
        store.updateConfig((c) => c.copyWith(doNotTranslate: next));
      },
    ),
  ];
}

class ExteraAppearanceExtrasSection extends StatelessWidget {
  const ExteraAppearanceExtrasSection({
    super.key, required this.store, required this.palette,
    required this.config, required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final c = config;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: _card(palette, c.sectionRadius, fontFamily, 'Interface & Animations',
          _swList(palette, c, fontFamily, <_SwItem>[
            ('Pill Stack', 'Stacked interactive filter pills in search', c.pillStack,
                (v) => store.updateConfig((x) => x.copyWith(pillStack: v))),
            if (!_isDesktop)
              ('Gooey Avatar Animation', 'Elastic deformation when opening profiles', c.gooeyAvatarAnimation,
                  (v) => store.updateConfig((x) => x.copyWith(gooeyAvatarAnimation: v))),
            ('Custom Themes in Chats', 'Apply per-chat theme accents and wallpapers', c.customThemesInChats,
                (v) => store.updateConfig((x) => x.copyWith(customThemesInChats: v))),
            ('Hide Floating Button', 'Hide the scroll-to-bottom button in chats', c.hideFloatingButton,
                (v) => store.updateConfig((x) => x.copyWith(hideFloatingButton: v))),
            ('Hide Status', 'Hide custom emoji status badge in chat header', c.hideStatusInHeader,
                (v) => store.updateConfig((x) => x.copyWith(hideStatusInHeader: v))),
          ])),
    );
  }
}

class ExteraChatsExtrasSections extends StatelessWidget {
  const ExteraChatsExtrasSections({
    super.key, required this.store, required this.palette,
    required this.config, required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final c = config;
    final r = c.sectionRadius;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ..._card(p, r, fontFamily, 'Chat Features', _swList(p, c, fontFamily, <_SwItem>[
          ('Always Send in HD', null, c.alwaysSendInHd, (v) => store.updateConfig((x) => x.copyWith(alwaysSendInHd: v))),
          ('Hide "Send as…" Button', null, c.hideSendAsButton, (v) => store.updateConfig((x) => x.copyWith(hideSendAsButton: v))),
          ('Add Comma after Mention', null, c.addCommaAfterMention, (v) => store.updateConfig((x) => x.copyWith(addCommaAfterMention: v))),
          if (!_isDesktop)
            ('Disable Greeting Sticker', null, c.disableGreetingSticker, (v) => store.updateConfig((x) => x.copyWith(disableGreetingSticker: v))),
          if (!_isDesktop)
            ('Run Widgets Automatically', null, c.runWidgetsAutomatically, (v) => store.updateConfig((x) => x.copyWith(runWidgetsAutomatically: v))),
          ('Quick Admin Shortcuts', null, c.quickAdminShortcuts, (v) => store.updateConfig((x) => x.copyWith(quickAdminShortcuts: v))),
          ('Wide Posts', null, c.widePosts, (v) => store.updateConfig((x) => x.copyWith(widePosts: v))),
          if (!_isDesktop)
            ('Quick Swipe Transition', null, c.quickSwipeTransition, (v) => store.updateConfig((x) => x.copyWith(quickSwipeTransition: v))),
          ('Inline Results', 'Calculator, currencies, units and time zones', c.inlineResults, (v) => store.updateConfig((x) => x.copyWith(inlineResults: v))),
        ])),
        ..._card(p, r, fontFamily, 'Video & Playback', <Widget>[
          ExteraSettingsPickerRow<int>(
            palette: p, config: c, fontFamily: fontFamily,
            title: 'Double Tap Skip Time', value: c.videoDoubleTapSkipSec,
            options: const <ExteraPickerOption<int>>[
              ExteraPickerOption(value: 5, label: '5 s'),
              ExteraPickerOption(value: 10, label: '10 s'),
              ExteraPickerOption(value: 15, label: '15 s'),
              ExteraPickerOption(value: 30, label: '30 s'),
            ],
            onChanged: (v) => store.updateConfig((x) => x.copyWith(videoDoubleTapSkipSec: v)),
          ),
          ..._swList(p, c, fontFamily, <_SwItem>[
            ('Prefer Original Quality', null, c.preferOriginalQuality, (v) => store.updateConfig((x) => x.copyWith(preferOriginalQuality: v))),
            if (!_isDesktop)
              ('Swipe to PiP', null, c.swipeToPip, (v) => store.updateConfig((x) => x.copyWith(swipeToPip: v))),
            ('Auto-Pause', 'Pause video when minimizing the app', c.autoPauseOnMinimize, (v) => store.updateConfig((x) => x.copyWith(autoPauseOnMinimize: v))),
          ]),
        ]),
        if (!_isDesktop)
          ..._card(p, r, fontFamily, 'Video Messages', _swList(p, c, fontFamily, <_SwItem>[
            ('Remember Last Used Camera', null, c.cameraRememberLast, (v) => store.updateConfig((x) => x.copyWith(cameraRememberLast: v))),
            ('Zoom Slider', null, c.cameraZoomSlider, (v) => store.updateConfig((x) => x.copyWith(cameraZoomSlider: v))),
            ('Static Zoom', null, c.cameraStaticZoom, (v) => store.updateConfig((x) => x.copyWith(cameraStaticZoom: v))),
          ])),
      ],
    );
  }
}

class ExteraOtherBackupSection extends StatefulWidget {
  const ExteraOtherBackupSection({
    super.key, required this.store, required this.palette,
    required this.config, required this.fontFamily,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  State<ExteraOtherBackupSection> createState() => _ExteraOtherBackupSectionState();
}

class _ExteraOtherBackupSectionState extends State<ExteraOtherBackupSection> {
  static int _reqSeq = 940000;
  StreamSubscription<BridgeJsonEvent>? _pickSub;
  int _pickId = 0, _readId = 0, _saveId = 0, _writeId = 0;

  @override
  void initState() {
    super.initState();
    _pickSub = widget.store.bridge.jsonStream.listen(_onBridgeEvent);
    widget.store.textFileLoadedNotifier.addListener(_onTextFileLoaded);
    widget.store.savePathPickedNotifier.addListener(_onSavePathPicked);
    widget.store.textFileSavedNotifier.addListener(_onTextFileSaved);
  }

  @override
  void dispose() {
    _pickSub?.cancel();
    widget.store.textFileLoadedNotifier.removeListener(_onTextFileLoaded);
    widget.store.savePathPickedNotifier.removeListener(_onSavePathPicked);
    widget.store.textFileSavedNotifier.removeListener(_onTextFileSaved);
    super.dispose();
  }

  void _onBridgeEvent(BridgeJsonEvent event) {
    if (!mounted || event.kind != 'file_picked' || _pickId == 0) return;
    if (((event.payload['requestId'] as num?)?.toInt() ?? 0) != _pickId) return;
    _pickId = 0;
    final paths = (event.payload['paths'] as List<dynamic>? ?? const []).whereType<String>().toList();
    if (paths.isNotEmpty && paths.first.trim().isNotEmpty) {
      widget.store.readTextFile(_readId = _reqSeq++, paths.first.trim());
    }
  }

  void _onTextFileLoaded() {
    final res = widget.store.textFileLoadedNotifier.value;
    if (!mounted || res == null || _readId == 0) return;
    if (((res['requestId'] as num?)?.toInt() ?? 0) != _readId) return;
    _readId = 0;
    if (!(res['ok'] as bool? ?? false)) {
      widget.store.showToast(res['error'] as String? ?? 'Failed to read settings file');
      return;
    }
    try {
      final decoded = jsonDecode(res['content'] as String? ?? '');
      if (decoded is! Map<String, dynamic>) {
        widget.store.showToast('Invalid settings file');
        return;
      }
      widget.store.updateConfig((_) => ExteraConfig.fromJson(decoded));
      widget.store.showToast('Settings imported');
    } catch (_) {
      widget.store.showToast('Invalid settings file');
    }
  }

  void _onSavePathPicked() {
    final res = widget.store.savePathPickedNotifier.value;
    if (!mounted || res == null || _saveId == 0) return;
    if (((res['requestId'] as num?)?.toInt() ?? 0) != _saveId) return;
    _saveId = 0;
    final path = (res['path'] as String? ?? '').trim();
    if (path.isEmpty) return;
    final encoded = const JsonEncoder.withIndent('  ').convert(widget.config.toJson());
    widget.store.writeTextFile(_writeId = _reqSeq++, path, encoded);
  }

  void _onTextFileSaved() {
    final res = widget.store.textFileSavedNotifier.value;
    if (!mounted || res == null || _writeId == 0) return;
    if (((res['requestId'] as num?)?.toInt() ?? 0) != _writeId) return;
    _writeId = 0;
    widget.store.showToast(
      (res['ok'] as bool? ?? false)
          ? 'Settings exported'
          : (res['error'] as String? ?? 'Failed to export settings'),
    );
  }

  Future<void> _confirmReset() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette, config: widget.config, fontFamily: widget.fontFamily,
      title: 'Reset Settings',
      message: 'Reset all exteraGram preferences, layout, and drawer settings to default values?',
      confirmLabel: 'Reset', destructive: true,
    );
    if (confirmed && mounted) {
      widget.store.resetConfig();
      widget.store.showToast('Settings reset to defaults');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final r = widget.config.sectionRadius;
    final ff = widget.fontFamily;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ExteraSectionHeader(title: 'Supporter', palette: p, fontFamily: ff),
        ValueListenableBuilder<int>(
          valueListenable: widget.store.badgesTick,
          builder: (_, __, ___) {
            final badge = widget.store.exteraBadges.badgeForPeer(widget.store.session.selfId);
            final sub = badge == null
                ? 'No active supporter badge on this account'
                : (badge.number != null ? '${badge.title} (#${badge.number})' : badge.title);
            return ExteraSectionCard(
              palette: p, radius: r, dividerIndent: 58,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p, fontFamily: ff, icon: 'star',
                  iconColor: badge != null ? p.accent : p.textSecondary,
                  title: 'Supporter Badge', subtitle: sub,
                  trailingText: badge != null ? 'Active' : null,
                ),
              ],
            );
          },
        ),
        ..._card(p, r, ff, 'Settings Backup', <Widget>[
          ExteraSettingsRow(
            palette: p, fontFamily: ff, icon: 'save', iconColor: p.accent,
            title: 'Export Settings', subtitle: 'Save current preferences as JSON',
            onTap: () => widget.store.pickSavePath(_saveId = _reqSeq++, suggestedName: 'exteragram_settings.json'),
          ),
          ExteraSettingsRow(
            palette: p, fontFamily: ff, icon: 'download', iconColor: p.accent,
            title: 'Import Settings', subtitle: 'Load preferences from a JSON backup',
            onTap: () => widget.store.bridge.pickFile(_pickId = _reqSeq++, mediaOnly: false),
          ),
          ExteraDestructiveRow(
            palette: p, fontFamily: ff, icon: 'delete',
            title: 'Reset Settings', subtitle: 'Restore default theme, layout and exteraGram options',
            onTap: _confirmReset,
          ),
        ], indent: 58),
      ],
    );
  }
}
