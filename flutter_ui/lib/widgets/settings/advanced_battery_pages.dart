import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../extera_m3_controls.dart';
import '../solar_icon.dart';
import 'performance_mode_section.dart';
import 'settings_routes.dart';

class AdvancedPage extends StatelessWidget {
  const AdvancedPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onNavigate,
    this.onExportData,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ValueChanged<SettingsPageId> onNavigate;
  final VoidCallback? onExportData;

  String _proxyModeLabel(String mode) {
    switch (mode) {
      case 'disabled':
        return 'Disabled';
      case 'enabled':
        return 'Custom';
      default:
        return 'System';
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final core = store.coreSettings;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Network & Storage',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: config.sectionRadius,
          dividerIndent: 60,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              leading: ExteraIconBadge(
                icon: 'settings_devices',
                color: const Color(0xFF399EF3),
                palette: p,
                style: config.settingsIconStyle,
              ),
              title: 'Connection Type',
              trailingText: _proxyModeLabel(store.proxies.mode),
              onTap: () => onNavigate(SettingsPageId.proxy),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              leading: ExteraIconBadge(
                icon: 'mic',
                color: const Color(0xFF22B8CF),
                palette: p,
                style: config.settingsIconStyle,
              ),
              title: 'Speakers and Camera',
              trailing:
                  SolarIcon('chevron_right', size: 17, color: p.textSecondary),
              onTap: () => onNavigate(SettingsPageId.speakersAndCamera),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              leading: ExteraIconBadge(
                icon: 'settings_data',
                color: const Color(0xFF4CAF50),
                palette: p,
                style: config.settingsIconStyle,
              ),
              title: 'Data and Storage',
              trailing:
                  SolarIcon('chevron_right', size: 17, color: p.textSecondary),
              onTap: () => onNavigate(SettingsPageId.localStorage),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              leading: ExteraIconBadge(
                icon: 'settings_power',
                color: const Color(0xFFEAA368),
                palette: p,
                style: config.settingsIconStyle,
              ),
              title: 'Power Saving',
              trailing:
                  SolarIcon('chevron_right', size: 17, color: p.textSecondary),
              onTap: () => onNavigate(SettingsPageId.battery),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              leading: ExteraIconBadge(
                icon: 'settings_features',
                color: const Color(0xFF7D7BE6),
                palette: p,
                style: config.settingsIconStyle,
              ),
              title: 'Experimental Settings',
              trailing:
                  SolarIcon('chevron_right', size: 17, color: p.textSecondary),
              onTap: () => onNavigate(SettingsPageId.experimental),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Performance',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: config.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'video',
              title: 'Hardware-Accelerated Video',
              switchValue: core.hardwareAcceleratedVideo,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) =>
                  store.setCoreBool('hardwareAcceleratedVideo', v),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'sidebar',
              title: 'Adaptive Wide Layout',
              switchValue: core.adaptiveForWide,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) => store.setCoreBool('adaptiveForWide', v),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'download',
              title: 'Ask Download Path',
              switchValue: core.askDownloadPath,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) => store.setCoreBool('askDownloadPath', v),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'edit',
              title: 'Spell Checker',
              switchValue: core.spellcheckerEnabled,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) =>
                  store.setCoreBool('spellcheckerEnabled', v),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'maximize',
              title: 'Show Window Buttons',
              subtitle: 'Hide on tiling window managers',
              switchValue: config.showWindowButtons,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(showWindowButtons: v)),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'System & Data',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: config.sectionRadius,
          dividerIndent: 60,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              leading: ExteraIconBadge(
                icon: 'code',
                color: const Color(0xFF5C7CFA),
                palette: p,
                style: config.settingsIconStyle,
              ),
              title: 'Keyboard Shortcuts',
              trailing:
                  SolarIcon('chevron_right', size: 17, color: p.textSecondary),
              onTap: () => onNavigate(SettingsPageId.hotkeys),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              leading: ExteraIconBadge(
                icon: 'translate',
                color: const Color(0xFF20C997),
                palette: p,
                style: config.settingsIconStyle,
              ),
              title: 'Spellcheck Dictionaries',
              trailing:
                  SolarIcon('chevron_right', size: 17, color: p.textSecondary),
              onTap: () => onNavigate(SettingsPageId.spellcheckDictionaries),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              leading: ExteraIconBadge(
                icon: 'download',
                color: const Color(0xFF0EA5E9),
                palette: p,
                style: config.settingsIconStyle,
              ),
              title: 'Downloads',
              trailing:
                  SolarIcon('chevron_right', size: 17, color: p.textSecondary),
              onTap: () => showDownloadsModal(
                context,
                store,
                p,
                config,
                fontFamily,
              ),
            ),
            if (onExportData != null)
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                leading: ExteraIconBadge(
                  icon: 'download',
                  color: const Color(0xFF399EF3),
                  palette: p,
                  style: config.settingsIconStyle,
                ),
                title: 'Export Telegram Data',
                trailing: SolarIcon(
                  'chevron_right',
                  size: 17,
                  color: p.textSecondary,
                ),
                onTap: onExportData,
              ),
          ],
        ),
      ],
    );
  }
}

class BatteryPage extends StatelessWidget {
  const BatteryPage({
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

  static const List<({String title, int bit})> _powerFlags =
      <({String title, int bit})>[
    (title: 'Interface Animations', bit: PowerSavingBits.animations),
    (title: 'Stickers in Panel', bit: PowerSavingBits.stickersPanel),
    (title: 'Stickers in Chat', bit: PowerSavingBits.stickersChat),
    (title: 'Emoji in Panel', bit: PowerSavingBits.emojiPanel),
    (title: 'Emoji Reactions', bit: PowerSavingBits.emojiReactions),
    (title: 'Animated Emoji in Chat', bit: PowerSavingBits.emojiChat),
    (title: 'Animated Emoji Status', bit: PowerSavingBits.emojiStatus),
    (title: 'Chat Background Effects', bit: PowerSavingBits.chatBackground),
    (title: 'Spoiler Particle Effect', bit: PowerSavingBits.chatSpoiler),
    (title: 'Message Effects', bit: PowerSavingBits.chatEffects),
    (title: 'Animated Userpics', bit: PowerSavingBits.chatUserpics),
    (title: 'Call Interface Animations', bit: PowerSavingBits.calls),
  ];

  String _headerBlurLabel(HeaderBlurStyle v) => switch (v) {
        HeaderBlurStyle.solid => 'Solid',
        HeaderBlurStyle.defaultBlur => 'Default Blur',
        HeaderBlurStyle.progressive => 'Progressive',
        HeaderBlurStyle.fade => 'Fade',
      };

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final core = store.coreSettings;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        PerformanceModeSection(
          store: store,
          palette: p,
          config: config,
          fontFamily: fontFamily,
        ),
        ExteraSectionHeader(
          title: 'Animated Elements',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: config.sectionRadius,
          dividerIndent: 16,
          children: _powerFlags
              .map(
                (entry) => ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  title: entry.title,
                  switchValue: core.isAnimationEnabled(entry.bit),
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: (v) =>
                      store.setPowerSavingFlag(entry.bit, v),
                ),
              )
              .toList(growable: false),
        ),
        ExteraSectionCaption(
          text: 'Turn off animations and visual effects to reduce power usage '
              'and GPU load.',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionHeader(
          title: 'UI Motion & Blur',
          palette: p,
          fontFamily: fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: config.sectionRadius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              title: 'Spring Animations',
              switchValue: config.transitionMode == TransitionMode.spring,
              md3Controls: config.md3Controls,
              transitionMode: config.transitionMode,
              onSwitchChanged: (v) => store.updateConfig(
                (c) => c.copyWith(
                  transitionMode:
                      v ? TransitionMode.spring : TransitionMode.standard,
                ),
              ),
            ),
            ExteraSettingsPickerRow<HeaderBlurStyle>(
              palette: p,
              config: config,
              fontFamily: fontFamily,
              title: 'Header Blur',
              value: config.headerBlurStyle,
              valueLabel: _headerBlurLabel(config.headerBlurStyle),
              options: const <ExteraPickerOption<HeaderBlurStyle>>[
                ExteraPickerOption(
                  value: HeaderBlurStyle.progressive,
                  label: 'Progressive',
                ),
                ExteraPickerOption(
                  value: HeaderBlurStyle.defaultBlur,
                  label: 'Default Blur',
                ),
                ExteraPickerOption(
                  value: HeaderBlurStyle.fade,
                  label: 'Fade',
                ),
                ExteraPickerOption(
                  value: HeaderBlurStyle.solid,
                  label: 'Solid',
                ),
              ],
              onChanged: (v) =>
                  store.updateConfig((c) => c.copyWith(headerBlurStyle: v)),
            ),
          ],
        ),
      ],
    );
  }
}

class ExperimentalPage extends StatefulWidget {
  const ExperimentalPage({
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
  State<ExperimentalPage> createState() => _ExperimentalPageState();
}

class _ExperimentalPageState extends State<ExperimentalPage> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.store.loadExperimental();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String? _optionSubtitle(ExperimentalOptionItem opt) {
    final desc = opt.description.trim();
    if (desc.isEmpty && !opt.restartRequired) {
      return null;
    }
    if (desc.isEmpty) {
      return 'Requires restart';
    }
    if (opt.restartRequired) {
      final cleanDesc = desc.replaceFirst(RegExp(r'\.+$'), '');
      return '$cleanDesc · Requires restart';
    }
    return desc;
  }

  Future<void> _confirmReset() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      title: 'Reset Experimental Settings',
      message: 'Restore all experimental options to their default values?',
      confirmLabel: 'Reset',
      destructive: true,
      fontFamily: widget.fontFamily,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.resetExperimentalOptions();
    widget.store.showToast('Experimental settings reset');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final allOpts = widget.store.experimentalOptions;
    final q = _query.trim().toLowerCase();

    final grouped = <String, List<ExperimentalOptionItem>>{};
    for (final opt in allOpts) {
      if (q.isNotEmpty) {
        final matches = opt.name.toLowerCase().contains(q) ||
            opt.description.toLowerCase().contains(q) ||
            opt.category.toLowerCase().contains(q) ||
            opt.id.toLowerCase().contains(q);
        if (!matches) {
          continue;
        }
      }
      final category =
          opt.category.trim().isNotEmpty ? opt.category.trim() : 'Other';
      grouped.putIfAbsent(category, () => <ExperimentalOptionItem>[]).add(opt);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: ExteraSearchBar(
            controller: _search,
            palette: p,
            fontFamily: widget.fontFamily,
            hintText: 'Search experimental options',
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        if (allOpts.isEmpty)
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            children: <Widget>[
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Text(
                  'Loading experimental options...',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.5,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          )
        else if (grouped.isEmpty)
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            children: <Widget>[
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Text(
                  'No matching experimental options.',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.5,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          )
        else
          for (final entry in grouped.entries) ...<Widget>[
            ExteraSectionHeader(
              title: entry.key,
              palette: p,
              fontFamily: widget.fontFamily,
            ),
            ExteraSectionCard(
              palette: p,
              radius: cfg.sectionRadius,
              dividerIndent: 16,
              children: entry.value
                  .map(
                    (opt) => ExteraSettingsRow(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      title: opt.name,
                      subtitle: _optionSubtitle(opt),
                      switchValue: opt.value,
                      md3Controls: cfg.md3Controls,
                      transitionMode: cfg.transitionMode,
                      onSwitchChanged: (v) =>
                          widget.store.setExperimentalOption(opt.id, v),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        if (widget.store.experimentalChanged) ...<Widget>[
          const SizedBox(height: 8),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            children: <Widget>[
              ExteraDestructiveRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'clear',
                title: 'Reset Experimental Settings',
                onTap: _confirmReset,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

Future<void> showDownloadsModal(
  BuildContext context,
  ChatStore store,
  ExteraPalette palette,
  ExteraConfig config,
  String? fontFamily,
) {
  store.loadDownloads();
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => _DownloadsManagerDialog(
      dialogCtx: dialogCtx,
      store: store,
      palette: palette,
      config: config,
      fontFamily: fontFamily,
    ),
  );
}

class _DownloadsManagerDialog extends StatelessWidget {
  const _DownloadsManagerDialog({
    required this.dialogCtx,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final BuildContext dialogCtx;
  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return ListenableBuilder(
      listenable: store,
      builder: (_, __) {
        final items = store.downloads;
        final hasFinished = items.any((d) => d.done);
        return ExteraDialogShell(
          palette: p,
          config: config,
          fontFamily: fontFamily,
          title: 'Downloads',
          width: 440,
          maxHeight: 540,
          headerActions: hasFinished
              ? <Widget>[
                  ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    label: 'Clear Finished',
                    height: 30,
                    radius: 999,
                    expanded: false,
                    onTap: () => store.loadDownloads(clearFinished: true),
                  ),
                ]
              : const <Widget>[],
          child: items.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(24, 34, 24, 38),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon(
                        'download',
                        size: 36,
                        color: p.iconSecondary,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No downloads yet',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Downloaded media and files appear here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.6,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final d = items[idx];
                    final sizeStr = d.done
                        ? _formatBytes(d.total > 0 ? d.total : d.ready)
                        : '${_formatBytes(d.ready)} / ${_formatBytes(d.total)}';
                    final sub = d.peerTitle.isNotEmpty
                        ? '${d.peerTitle} · $sizeStr'
                        : sizeStr;
                    return MouseRegion(
                      cursor: d.peerId != 0
                          ? SystemMouseCursors.click
                          : SystemMouseCursors.basic,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: d.peerId == 0
                            ? null
                            : () {
                                Navigator.of(dialogCtx).pop();
                                if (d.msgId != 0) {
                                  store.jumpToMessage(d.peerId, d.msgId);
                                } else {
                                  store.openChat(d.peerId);
                                }
                              },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: p.hoverRow.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: p.accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Center(
                                  child: SolarIcon(
                                    d.done ? 'file' : 'download',
                                    size: 17,
                                    color: p.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Text(
                                      d.fileName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 13.4,
                                        fontWeight: FontWeight.w500,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      sub,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 12.0,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ],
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
      },
    );
  }
}
