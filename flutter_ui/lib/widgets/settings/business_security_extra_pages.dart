import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../extera_m3_controls.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

String _formatUnixDate(int unixSeconds) {
  if (unixSeconds <= 0) {
    return 'Unknown';
  }
  final dt =
      DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000).toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
      '${two(dt.hour)}:${two(dt.minute)}';
}

String _formatBytesCompact(int bytes) {
  if (bytes <= 0) {
    return '0 B';
  }
  const kb = 1024.0;
  const mb = kb * 1024.0;
  if (bytes < kb) {
    return '$bytes B';
  }
  if (bytes < mb) {
    return '${(bytes / kb).toStringAsFixed(1)} KB';
  }
  return '${(bytes / mb).toStringAsFixed(1)} MB';
}

Future<void> showFullAccountExportModal(
  BuildContext context,
  ChatStore store,
) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _FullAccountExportDialog(store: store),
  );
}

class _FullAccountExportDialog extends StatefulWidget {
  const _FullAccountExportDialog({required this.store});

  final ChatStore store;

  @override
  State<_FullAccountExportDialog> createState() =>
      _FullAccountExportDialogState();
}

class _FullAccountExportDialogState extends State<_FullAccountExportDialog> {
  String _format = 'html';
  int _mediaLimitMb = 16;

  static const List<({String value, String label})> _formats =
      <({String value, String label})>[
    (value: 'html', label: 'HTML'),
    (value: 'json', label: 'JSON'),
    (value: 'both', label: 'Both'),
  ];

  static const List<({int value, String label})> _mediaLimits =
      <({int value, String label})>[
    (value: 8, label: '8 MB'),
    (value: 16, label: '16 MB'),
    (value: 64, label: '64 MB'),
    (value: 256, label: '256 MB'),
    (value: 1000, label: '1 GB'),
  ];

  void _startExport() {
    widget.store.exportAction(<String, dynamic>{
      'action': 'start',
      'fullAccount': true,
      'format': _format,
      'mediaSizeLimitMb': _mediaLimitMb,
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final cfg = store.config;
        final p = store.palette;
        final ff = ExteraTypography.fontFamily(cfg.fontMode);
        final prog = store.dataExportProgress;
        final st = prog.state;
        final isRunning = st == 'running' ||
            st == 'processing' ||
            st == 'password_check';
        final isDone = st == 'done' || st == 'finished';
        final isError = st == 'error' ||
            st == 'api_error' ||
            st == 'output_error';

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Export Telegram Data',
          fontFamily: ff,
          width: 440,
          maxHeight: 540,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSectionCard(
                  palette: p,
                  margin: EdgeInsets.zero,
                  radius: cfg.sectionRadius,
                  showDividers: false,
                  padding: const EdgeInsets.all(14),
                  children: <Widget>[
                    Text(
                      'Export a local copy of your account profile, contacts, '
                      'sessions, chats, and media using Telegram Desktop\'s '
                      'built-in exporter.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.8,
                        height: 1.35,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Format',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 8),
                    IgnorePointer(
                      ignoring: isRunning,
                      child: ExteraPillSelector<String>(
                        palette: p,
                        fontFamily: ff,
                        options: _formats,
                        value: _format,
                        onChanged: (v) => setState(() => _format = v),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Media File Size Limit',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 8),
                    IgnorePointer(
                      ignoring: isRunning,
                      child: ExteraPillSelector<int>(
                        palette: p,
                        fontFamily: ff,
                        options: _mediaLimits,
                        value: _mediaLimitMb,
                        onChanged: (v) => setState(() => _mediaLimitMb = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (isRunning) ...<Widget>[
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: cfg.sectionRadius,
                    showDividers: false,
                    padding: const EdgeInsets.all(14),
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              prog.step.isNotEmpty
                                  ? 'Exporting: ${prog.step}'
                                  : 'Exporting Telegram data...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13.4,
                                fontWeight: FontWeight.w500,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          if (prog.total > 0)
                            Text(
                              '${prog.done}/${prog.total}',
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                        ],
                      ),
                      if (prog.currentItem.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          prog.currentItem,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.0,
                            fontFamily: ff,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: Container(
                          height: 8,
                          color: p.accent.withValues(alpha: 0.16),
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: prog.total > 0
                                ? prog.progress
                                : 0.35,
                            heightFactor: 1.0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: p.accent,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ExteraDangerButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'close',
                    label: 'Cancel Export',
                    onTap: () => store.exportAction(
                      const <String, dynamic>{'action': 'cancel'},
                    ),
                  ),
                ] else if (isDone) ...<Widget>[
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: cfg.sectionRadius,
                    showDividers: false,
                    padding: const EdgeInsets.all(14),
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          SolarIcon('check_circle', size: 20, color: p.accent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Export finished',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13.8,
                                fontWeight: FontWeight.w500,
                                fontFamily: ff,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (prog.outputPath.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          prog.outputPath,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.0,
                            fontFamily: ExteraTypography.monoFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          icon: 'copy',
                          label: 'Copy Output Path',
                          onTap: () {
                            Clipboard.setData(
                              ClipboardData(text: prog.outputPath),
                            );
                            store.showToast('Path copied');
                          },
                        ),
                      ],
                    ],
                  ),
                ] else ...<Widget>[
                  if (isError && prog.error.isNotEmpty) ...<Widget>[
                    Text(
                      prog.error,
                      style: TextStyle(
                        color: p.danger,
                        fontSize: 12.5,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    icon: 'download',
                    label: 'Start Export',
                    onTap: _startExport,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class WebsitesPage extends StatefulWidget {
  const WebsitesPage({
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
  State<WebsitesPage> createState() => _WebsitesPageState();
}

class _WebsitesPageState extends State<WebsitesPage> {
  @override
  void initState() {
    super.initState();
    widget.store.loadWebsites();
  }

  Future<void> _confirmDisconnect(ConnectedWebsiteItem item) async {
    if (item.hash == 0) {
      return;
    }
    var blockBot = false;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ExteraDialogShell(
          palette: widget.palette,
          config: widget.config,
          title: 'Disconnect Website',
          fontFamily: widget.fontFamily,
          width: 400,
          maxHeight: 340,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Log out from ${item.domain.isNotEmpty ? item.domain : item.botName}?',
                  style: TextStyle(
                    color: widget.palette.textSecondary,
                    fontSize: 13.5,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                if (item.botId != 0) ...<Widget>[
                  const SizedBox(height: 12),
                  ExteraSettingsRow(
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    title: 'Block bot from messaging me',
                    switchValue: blockBot,
                    md3Controls: widget.config.md3Controls,
                    transitionMode: widget.config.transitionMode,
                    padding: EdgeInsets.zero,
                    onSwitchChanged: (v) => setModalState(() => blockBot = v),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: widget.palette,
                        fontFamily: widget.fontFamily,
                        label: 'Cancel',
                        onTap: () => Navigator.of(ctx).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraDangerButton(
                        palette: widget.palette,
                        fontFamily: widget.fontFamily,
                        label: 'Disconnect',
                        onTap: () => Navigator.of(ctx).pop(true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    widget.store.terminateWebsite(item.hash, blockBot: blockBot);
    widget.store.showToast('Website disconnected');
  }

  Future<void> _confirmDisconnectAll(List<ConnectedWebsiteItem> items) async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Disconnect All Websites',
      message: 'Terminate Telegram login sessions on all connected websites?',
      confirmLabel: 'Disconnect All',
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }
    for (final item in items) {
      if (item.hash != 0) {
        widget.store.terminateWebsite(item.hash);
      }
    }
    widget.store.showToast('All websites disconnected');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final sites = widget.store.connectedWebsites;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Logged-In Websites',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: sites.isEmpty
              ? <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Row(
                      children: <Widget>[
                        SolarIcon('link', size: 20, color: p.textSecondary),
                        const SizedBox(width: 12),
                        Text(
                          'No connected websites.',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.8,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ]
              : <Widget>[
                  for (final s in sites)
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      leading: ExteraIconBadge(
                        icon: 'link',
                        color: p.accent,
                        palette: p,
                        style: cfg.settingsIconStyle,
                      ),
                      title: s.domain.isNotEmpty
                          ? s.domain
                          : (s.botName.isNotEmpty ? s.botName : 'Website'),
                      subtitle: <String>[
                        if (s.botUsername.isNotEmpty) '@${s.botUsername}',
                        if (s.browser.isNotEmpty || s.platform.isNotEmpty)
                          '${s.browser} ${s.platform}'.trim(),
                        if (s.region.isNotEmpty || s.ip.isNotEmpty)
                          '${s.region} ${s.ip}'.trim(),
                      ].join(' · '),
                      trailing: ExteraTonalButton(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        label: 'Disconnect',
                        height: 30,
                        radius: 999,
                        expanded: false,
                        onTap: () => _confirmDisconnect(s),
                      ),
                    ),
                  ExteraDestructiveRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    icon: 'close',
                    title: 'Disconnect All Websites',
                    onTap: () => _confirmDisconnectAll(sites),
                  ),
                ],
        ),
        ExteraSectionCaption(
          text:
              'Websites where you signed in using your Telegram account.',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
      ],
    );
  }
}

class PasskeysPage extends StatefulWidget {
  const PasskeysPage({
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
  State<PasskeysPage> createState() => _PasskeysPageState();
}

class _PasskeysPageState extends State<PasskeysPage> {
  @override
  void initState() {
    super.initState();
    widget.store.passkeysAction(const <String, dynamic>{'action': 'load'});
  }

  Future<void> _confirmDelete(PasskeyEntryItem item) async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Delete Passkey',
      message:
          'Remove passkey "${item.name.isNotEmpty ? item.name : item.id}"? '
          'You will no longer be able to sign in with it.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.passkeysAction(<String, dynamic>{
      'action': 'delete',
      'id': item.id,
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final st = widget.store.passkeysState;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        if (st.error.isNotEmpty)
          ExteraSectionCaption(
            text: st.error,
            palette: p,
            fontFamily: widget.fontFamily,
          ),
        ExteraSectionHeader(
          title: 'Passkeys',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            if (st.loading && st.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: ExteraM3Loader(
                    color: p.accent,
                    enabled: cfg.md3Controls,
                  ),
                ),
              )
            else if (st.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 18,
                ),
                child: Row(
                  children: <Widget>[
                    SolarIcon('two_step', size: 20, color: p.textSecondary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        st.possible
                            ? 'No passkeys registered for this account.'
                            : 'Passkeys are not available for this account.',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.6,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final item in st.items)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  leading: ExteraIconBadge(
                    icon: 'two_step',
                    color: p.accent,
                    palette: p,
                    style: cfg.settingsIconStyle,
                  ),
                  title: item.name.isNotEmpty ? item.name : 'Passkey',
                  subtitle: item.lastUsageDate > 0
                      ? 'Last used ${_formatUnixDate(item.lastUsageDate)}'
                      : 'Created ${_formatUnixDate(item.date)}',
                  trailing: ExteraTonalButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Delete',
                    height: 30,
                    radius: 999,
                    expanded: false,
                    onTap: () => _confirmDelete(item),
                  ),
                ),
            if (!st.canRegister)
              ExteraSettingsRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'info',
                iconColor: p.textSecondary,
                title: 'Passkey Registration Unavailable',
                subtitle:
                    'Platform WebAuthn registration is not supported on Linux GTK. Register passkeys on mobile or desktop platforms with WebAuthn support.',
              ),
          ],
        ),
        ExteraSectionCaption(
          text:
              'Passkeys let you sign in securely without SMS or two-step passwords.',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
      ],
    );
  }
}

class BusinessSettingsPage extends StatefulWidget {
  const BusinessSettingsPage({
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
  State<BusinessSettingsPage> createState() => _BusinessSettingsPageState();
}

class _BusinessSettingsPageState extends State<BusinessSettingsPage> {
  @override
  void initState() {
    super.initState();
    widget.store.businessActionNotifier.addListener(_onBusinessAction);
    widget.store.businessAction(const <String, dynamic>{'action': 'load'});
  }

  @override
  void didUpdateWidget(covariant BusinessSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.businessActionNotifier.removeListener(_onBusinessAction);
      widget.store.businessActionNotifier.addListener(_onBusinessAction);
    }
  }

  @override
  void dispose() {
    widget.store.businessActionNotifier.removeListener(_onBusinessAction);
    super.dispose();
  }

  void _onBusinessAction() {
    final res = widget.store.businessActionNotifier.value;
    if (!mounted || res == null) {
      return;
    }
    if (res['ok'] as bool? ?? false) {
      widget.store.showToast('Business settings updated');
      widget.store.businessAction(const <String, dynamic>{'action': 'load'});
    }
  }

  Future<void> _editHours(BusinessStateData b) async {
    final tzCtrl = TextEditingController(
      text: b.hoursTimezoneId.isNotEmpty ? b.hoursTimezoneId : 'UTC',
    );
    final res = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: widget.palette,
        config: widget.config,
        title: 'Work Hours',
        fontFamily: widget.fontFamily,
        width: 400,
        maxHeight: 310,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraTextField(
                controller: tzCtrl,
                palette: widget.palette,
                fontFamily: widget.fontFamily,
                labelText: 'Timezone ID',
                hintText: 'e.g. America/New_York or UTC',
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraDangerButton(
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      label: 'Clear',
                      onTap: () {
                        widget.store.businessAction(const <String, dynamic>{
                          'action': 'save_hours',
                          'timezoneId': '',
                          'intervals': <Map<String, dynamic>>[],
                        });
                        Navigator.of(ctx).pop(false);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      label: 'Save',
                      onTap: () => Navigator.of(ctx).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    final tz = tzCtrl.text.trim();
    tzCtrl.dispose();
    if (res == true && mounted) {
      widget.store.businessAction(<String, dynamic>{
        'action': 'save_hours',
        'timezoneId': tz.isEmpty ? 'UTC' : tz,
        'intervals': b.hoursWeekly,
      });
    }
  }

  Future<void> _editLocation(BusinessStateData b) async {
    final addrCtrl = TextEditingController(text: b.locationAddress);
    final latCtrl = TextEditingController(
      text: b.locationHasPoint ? b.locationLat.toString() : '',
    );
    final lonCtrl = TextEditingController(
      text: b.locationHasPoint ? b.locationLon.toString() : '',
    );
    final res = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: widget.palette,
        config: widget.config,
        title: 'Business Location',
        fontFamily: widget.fontFamily,
        width: 410,
        maxHeight: 400,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraTextField(
                controller: addrCtrl,
                palette: widget.palette,
                fontFamily: widget.fontFamily,
                labelText: 'Address',
                hintText: '123 Main St, City',
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTextField(
                      controller: latCtrl,
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      labelText: 'Latitude',
                      hintText: '0.0',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraTextField(
                      controller: lonCtrl,
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      labelText: 'Longitude',
                      hintText: '0.0',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraDangerButton(
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      label: 'Clear',
                      onTap: () {
                        widget.store.businessAction(const <String, dynamic>{
                          'action': 'save_location',
                          'address': '',
                          'hasPoint': false,
                        });
                        Navigator.of(ctx).pop(false);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      label: 'Save',
                      onTap: () => Navigator.of(ctx).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    final addr = addrCtrl.text.trim();
    final lat = double.tryParse(latCtrl.text.trim());
    final lon = double.tryParse(lonCtrl.text.trim());
    addrCtrl.dispose();
    latCtrl.dispose();
    lonCtrl.dispose();
    if (res == true && mounted) {
      final hasPoint = lat != null && lon != null;
      widget.store.businessAction(<String, dynamic>{
        'action': 'save_location',
        'address': addr,
        'hasPoint': hasPoint,
        if (hasPoint) 'lat': lat,
        if (hasPoint) 'lon': lon,
      });
    }
  }

  Future<void> _editIntro(BusinessStateData b) async {
    final titleCtrl = TextEditingController(text: b.introTitle);
    final descCtrl = TextEditingController(text: b.introDescription);
    final res = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: widget.palette,
        config: widget.config,
        title: 'Chat Intro',
        fontFamily: widget.fontFamily,
        width: 410,
        maxHeight: 380,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraTextField(
                controller: titleCtrl,
                palette: widget.palette,
                fontFamily: widget.fontFamily,
                labelText: 'Title',
                hintText: 'Welcome to our business',
              ),
              const SizedBox(height: 10),
              ExteraTextField(
                controller: descCtrl,
                palette: widget.palette,
                fontFamily: widget.fontFamily,
                labelText: 'Description',
                hintText: 'How can we help you today?',
                maxLines: 3,
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraDangerButton(
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      label: 'Clear',
                      onTap: () {
                        widget.store.businessAction(const <String, dynamic>{
                          'action': 'save_intro',
                          'title': '',
                          'description': '',
                          'stickerDocId': '0',
                        });
                        Navigator.of(ctx).pop(false);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      label: 'Save',
                      onTap: () => Navigator.of(ctx).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    final title = titleCtrl.text.trim();
    final desc = descCtrl.text.trim();
    titleCtrl.dispose();
    descCtrl.dispose();
    if (res == true && mounted) {
      widget.store.businessAction(<String, dynamic>{
        'action': 'save_intro',
        'title': title,
        'description': desc,
        'stickerDocId': '${b.introStickerDocId}',
      });
    }
  }

  String _shortcutLabelById(BusinessStateData b, int id) {
    if (id == 0) {
      return 'None';
    }
    for (final qr in b.quickReplies) {
      final qid = (qr['id'] as num?)?.toInt() ?? 0;
      if (qid == id) {
        final name = (qr['name'] as String?) ?? (qr['shortcut'] as String?) ?? '';
        return name.isNotEmpty ? '/$name' : 'Shortcut #$id';
      }
    }
    return 'Shortcut #$id';
  }

  Future<void> _editGreeting(BusinessStateData b) async {
    var enabled = b.greetingEnabled;
    var days = b.greetingNoActivityDays > 0 ? b.greetingNoActivityDays : 7;
    var shortcutId = b.greetingShortcutId;
    if (shortcutId == 0 && b.quickReplies.isNotEmpty) {
      shortcutId = (b.quickReplies.first['id'] as num?)?.toInt() ?? 0;
    }
    final shortcutOptions = b.quickReplies
        .map((qr) {
          final id = (qr['id'] as num?)?.toInt() ?? 0;
          final name = (qr['name'] as String?) ?? (qr['shortcut'] as String?) ?? '';
          return (value: id, label: name.isNotEmpty ? '/$name' : '#$id');
        })
        .where((e) => e.value != 0)
        .toList(growable: false);

    final res = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ExteraDialogShell(
          palette: widget.palette,
          config: widget.config,
          title: 'Greeting Message',
          fontFamily: widget.fontFamily,
          width: 420,
          maxHeight: 430,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: widget.palette,
                  fontFamily: widget.fontFamily,
                  title: 'Send Greeting Message',
                  switchValue: enabled,
                  md3Controls: widget.config.md3Controls,
                  transitionMode: widget.config.transitionMode,
                  padding: EdgeInsets.zero,
                  onSwitchChanged: (v) => setModalState(() => enabled = v),
                ),
                const SizedBox(height: 10),
                if (shortcutOptions.isNotEmpty) ...<Widget>[
                  Text(
                    'Quick Reply Shortcut',
                    style: TextStyle(
                      color: widget.palette.textSecondary,
                      fontSize: 12.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ExteraPillSelector<int>(
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    value: shortcutOptions.any((e) => e.value == shortcutId)
                        ? shortcutId
                        : shortcutOptions.first.value,
                    options: shortcutOptions,
                    onChanged: (v) => setModalState(() => shortcutId = v),
                  ),
                  const SizedBox(height: 12),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Create a Quick Reply shortcut first to attach a greeting message.',
                      style: TextStyle(
                        color: widget.palette.textSecondary,
                        fontSize: 12.4,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ExteraPillSelector<int>(
                  palette: widget.palette,
                  fontFamily: widget.fontFamily,
                  value: days,
                  options: const <({int value, String label})>[
                    (value: 7, label: '7d'),
                    (value: 14, label: '14d'),
                    (value: 21, label: '21d'),
                    (value: 28, label: '28d'),
                  ],
                  onChanged: (v) => setModalState(() => days = v),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: widget.palette,
                        fontFamily: widget.fontFamily,
                        label: 'Cancel',
                        onTap: () => Navigator.of(ctx).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: widget.palette,
                        fontFamily: widget.fontFamily,
                        label: 'Save',
                        onTap: () => Navigator.of(ctx).pop(true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (res == true && mounted) {
      widget.store.businessAction(<String, dynamic>{
        'action': 'save_greeting',
        'enabled': enabled,
        'noActivityDays': days,
        'shortcutId': shortcutId,
        'recipients': b.greetingRecipients,
      });
    }
  }

  Future<void> _editAway(BusinessStateData b) async {
    var enabled = b.awayEnabled;
    var offlineOnly = b.awayOfflineOnly;
    var mode = (b.awayScheduleMode.isNotEmpty && b.awayScheduleMode != 'never')
        ? b.awayScheduleMode
        : 'always';
    var shortcutId = b.awayShortcutId;
    if (shortcutId == 0 && b.quickReplies.isNotEmpty) {
      shortcutId = (b.quickReplies.first['id'] as num?)?.toInt() ?? 0;
    }
    final shortcutOptions = b.quickReplies
        .map((qr) {
          final id = (qr['id'] as num?)?.toInt() ?? 0;
          final name = (qr['name'] as String?) ?? (qr['shortcut'] as String?) ?? '';
          return (value: id, label: name.isNotEmpty ? '/$name' : '#$id');
        })
        .where((e) => e.value != 0)
        .toList(growable: false);

    final res = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ExteraDialogShell(
          palette: widget.palette,
          config: widget.config,
          title: 'Away Message',
          fontFamily: widget.fontFamily,
          width: 420,
          maxHeight: 470,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: widget.palette,
                  fontFamily: widget.fontFamily,
                  title: 'Send Away Message',
                  switchValue: enabled,
                  md3Controls: widget.config.md3Controls,
                  transitionMode: widget.config.transitionMode,
                  padding: EdgeInsets.zero,
                  onSwitchChanged: (v) => setModalState(() => enabled = v),
                ),
                ExteraSettingsRow(
                  palette: widget.palette,
                  fontFamily: widget.fontFamily,
                  title: 'Only When Offline',
                  switchValue: offlineOnly,
                  md3Controls: widget.config.md3Controls,
                  transitionMode: widget.config.transitionMode,
                  padding: EdgeInsets.zero,
                  onSwitchChanged: (v) => setModalState(() => offlineOnly = v),
                ),
                const SizedBox(height: 10),
                if (shortcutOptions.isNotEmpty) ...<Widget>[
                  Text(
                    'Quick Reply Shortcut',
                    style: TextStyle(
                      color: widget.palette.textSecondary,
                      fontSize: 12.0,
                      fontWeight: FontWeight.w500,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ExteraPillSelector<int>(
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    value: shortcutOptions.any((e) => e.value == shortcutId)
                        ? shortcutId
                        : shortcutOptions.first.value,
                    options: shortcutOptions,
                    onChanged: (v) => setModalState(() => shortcutId = v),
                  ),
                  const SizedBox(height: 12),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Create a Quick Reply shortcut first to attach an away message.',
                      style: TextStyle(
                        color: widget.palette.textSecondary,
                        fontSize: 12.4,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ExteraPillSelector<String>(
                  palette: widget.palette,
                  fontFamily: widget.fontFamily,
                  value: mode,
                  options: const <({String value, String label})>[
                    (value: 'always', label: 'Always'),
                    (value: 'outside_hours', label: 'Outside Hours'),
                    (value: 'custom', label: 'Custom'),
                  ],
                  onChanged: (v) => setModalState(() => mode = v),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: widget.palette,
                        fontFamily: widget.fontFamily,
                        label: 'Cancel',
                        onTap: () => Navigator.of(ctx).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: widget.palette,
                        fontFamily: widget.fontFamily,
                        label: 'Save',
                        onTap: () => Navigator.of(ctx).pop(true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (res == true && mounted) {
      final scheduleType = !enabled
          ? 0
          : switch (mode) {
              'outside_hours' => 2,
              'custom' => 3,
              _ => 1,
            };
      widget.store.businessAction(<String, dynamic>{
        'action': 'save_away',
        'enabled': enabled,
        'scheduleType': scheduleType,
        'customStart': b.awayStartDate,
        'customEnd': b.awayEndDate,
        'shortcutId': shortcutId,
        'offlineOnly': offlineOnly,
        'recipients': b.awayRecipients,
      });
    }
  }

  Future<void> _addQuickReply() async {
    final name = await showExteraTextInputDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Add Quick Reply Shortcut',
      message: 'Enter a shortcut keyword (e.g. thanks).',
      hintText: 'thanks',
      confirmLabel: 'Create',
    );
    if (name == null || !mounted) {
      return;
    }
    final shortcut = name.trim().replaceFirst(RegExp(r'^/+'), '');
    if (shortcut.isEmpty) {
      return;
    }
    widget.store.businessAction(<String, dynamic>{
      'action': 'add_shortcut',
      'name': shortcut,
    });
  }

  Future<void> _editQuickReply(Map<String, dynamic> qr) async {
    final id = (qr['id'] as num?)?.toInt() ?? 0;
    if (id == 0) {
      return;
    }
    final current = (qr['name'] as String?) ?? (qr['shortcut'] as String?) ?? '';
    final name = await showExteraTextInputDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Rename Shortcut',
      initialValue: current,
      hintText: 'thanks',
      confirmLabel: 'Save',
    );
    if (name == null || !mounted) {
      return;
    }
    final shortcut = name.trim().replaceFirst(RegExp(r'^/+'), '');
    if (shortcut.isEmpty) {
      return;
    }
    widget.store.businessAction(<String, dynamic>{
      'action': 'edit_shortcut',
      'id': id,
      'name': shortcut,
    });
  }

  Future<void> _createChatLink() async {
    final titleCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    final res = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: widget.palette,
        config: widget.config,
        title: 'Create Business Link',
        fontFamily: widget.fontFamily,
        width: 410,
        maxHeight: 380,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraTextField(
                controller: titleCtrl,
                palette: widget.palette,
                fontFamily: widget.fontFamily,
                labelText: 'Link Title (Optional)',
                hintText: 'Support',
              ),
              const SizedBox(height: 10),
              ExteraTextField(
                controller: msgCtrl,
                palette: widget.palette,
                fontFamily: widget.fontFamily,
                labelText: 'Pre-filled Message (Optional)',
                hintText: 'Hi! I have a question about...',
                maxLines: 2,
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      label: 'Cancel',
                      onTap: () => Navigator.of(ctx).pop(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      label: 'Create',
                      onTap: () => Navigator.of(ctx).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    final title = titleCtrl.text.trim();
    final msg = msgCtrl.text.trim();
    titleCtrl.dispose();
    msgCtrl.dispose();
    if (res == true && mounted) {
      widget.store.businessAction(<String, dynamic>{
        'action': 'create_link',
        'title': title,
        'message': msg,
      });
    }
  }

  Future<void> _editChatLink(Map<String, dynamic> lnk) async {
    final linkUrl = (lnk['link'] as String?) ?? (lnk['url'] as String?) ?? '';
    if (linkUrl.isEmpty) {
      return;
    }
    final titleCtrl = TextEditingController(text: lnk['title'] as String? ?? '');
    final msgCtrl = TextEditingController(text: lnk['message'] as String? ?? '');
    final res = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: widget.palette,
        config: widget.config,
        title: 'Edit Business Link',
        fontFamily: widget.fontFamily,
        width: 410,
        maxHeight: 380,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExteraTextField(
                controller: titleCtrl,
                palette: widget.palette,
                fontFamily: widget.fontFamily,
                labelText: 'Link Title (Optional)',
                hintText: 'Support',
              ),
              const SizedBox(height: 10),
              ExteraTextField(
                controller: msgCtrl,
                palette: widget.palette,
                fontFamily: widget.fontFamily,
                labelText: 'Pre-filled Message (Optional)',
                hintText: 'Hi! I have a question about...',
                maxLines: 2,
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      label: 'Cancel',
                      onTap: () => Navigator.of(ctx).pop(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: widget.palette,
                      fontFamily: widget.fontFamily,
                      label: 'Save',
                      onTap: () => Navigator.of(ctx).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    final title = titleCtrl.text.trim();
    final msg = msgCtrl.text.trim();
    titleCtrl.dispose();
    msgCtrl.dispose();
    if (res == true && mounted) {
      widget.store.businessAction(<String, dynamic>{
        'action': 'edit_link',
        'link': linkUrl,
        'title': title,
        'message': msg,
      });
    }
  }

  Future<void> _connectChatbot(BusinessStateData b) async {
    final username = await showExteraTextInputDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Connect Chatbot',
      message: 'Enter the @username of the Telegram bot to manage business chats.',
      hintText: '@my_business_bot',
      confirmLabel: 'Connect',
    );
    if (username == null || !mounted) {
      return;
    }
    final clean = username.trim().replaceFirst(RegExp(r'^@+'), '');
    if (clean.isEmpty) {
      return;
    }
    final perms = (b.chatbots['permissionsMask'] as num?)?.toInt() ?? 0xFFFF;
    widget.store.businessAction(<String, dynamic>{
      'action': 'save_chatbots',
      'botUsername': clean,
      'permissionsMask': perms,
      if (b.chatbots['recipients'] is Map)
        'recipients': b.chatbots['recipients'],
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final b = widget.store.businessState;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        if (!b.isPremium)
          ExteraSectionCaption(
            text:
                'Telegram Business features require an active Telegram Premium subscription.',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
        ExteraSectionHeader(
          title: 'Business Profile',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'autodelete',
              title: 'Work Hours',
              subtitle: b.hoursTimezoneId.isNotEmpty
                  ? '${b.hoursTimezoneId} · ${b.hoursWeekly.length} interval(s)'
                  : 'Not configured',
              trailingText: b.hoursWeekly.isNotEmpty
                  ? '${b.hoursWeekly.length}'
                  : null,
              onTap: () => _editHours(b),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'settings_business',
              title: 'Location',
              subtitle: b.locationAddress.isNotEmpty
                  ? b.locationAddress
                  : 'Not set',
              onTap: () => _editLocation(b),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'chat_bubble',
              title: 'Chat Intro',
              subtitle: b.introTitle.isNotEmpty
                  ? b.introTitle
                  : (b.introDescription.isNotEmpty
                      ? b.introDescription
                      : 'Not set'),
              onTap: () => _editIntro(b),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Automated Messages',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'send',
              title: 'Greeting Message',
              subtitle: b.greetingEnabled
                  ? '${_shortcutLabelById(b, b.greetingShortcutId)} · ${b.greetingNoActivityDays}d'
                  : 'Auto-reply to new conversations',
              trailingText: b.greetingEnabled ? 'On' : 'Off',
              onTap: () => _editGreeting(b),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'moon',
              title: 'Away Message',
              subtitle: b.awayEnabled
                  ? '${_shortcutLabelById(b, b.awayShortcutId)} · ${b.awayScheduleMode}'
                  : 'Auto-reply when outside working hours',
              trailingText: b.awayEnabled ? 'On' : 'Off',
              onTap: () => _editAway(b),
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Quick Replies (${b.quickReplies.length})',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            for (final qr in b.quickReplies)
              ExteraSettingsRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'reply',
                title: '/${qr['name'] ?? qr['shortcut'] ?? ''}',
                subtitle: '${qr['count'] ?? qr['messageCount'] ?? 0} message(s)',
                onTap: () => _editQuickReply(qr),
                trailing: ExteraTonalButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: 'Remove',
                  height: 28,
                  radius: 999,
                  expanded: false,
                  onTap: () => widget.store.businessAction(<String, dynamic>{
                    'action': 'remove_shortcut',
                    'id': qr['id'],
                  }),
                ),
              ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'add',
              iconColor: p.accent,
              title: 'Add Quick Reply',
              titleColor: p.accent,
              onTap: _addQuickReply,
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Business Chat Links (${b.chatLinks.length})',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            for (final lnk in b.chatLinks)
              Builder(
                builder: (context) {
                  final url = (lnk['link'] as String?) ??
                      (lnk['url'] as String?) ??
                      '';
                  final title = (lnk['title'] as String?)?.isNotEmpty == true
                      ? lnk['title'] as String
                      : url;
                  final clicks = (lnk['clicks'] as num?)?.toInt() ?? 0;
                  return ExteraSettingsRow(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    icon: 'link',
                    title: title,
                    subtitle: '$url · $clicks clicks',
                    onTap: () => _editChatLink(lnk),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ExteraTonalButton(
                          palette: p,
                          fontFamily: widget.fontFamily,
                          label: 'Copy',
                          height: 28,
                          radius: 999,
                          expanded: false,
                          onTap: () {
                            if (url.isNotEmpty) {
                              Clipboard.setData(ClipboardData(text: url));
                              widget.store.showToast('Business link copied');
                            }
                          },
                        ),
                        const SizedBox(width: 6),
                        ExteraTonalButton(
                          palette: p,
                          fontFamily: widget.fontFamily,
                          label: 'Delete',
                          height: 28,
                          radius: 999,
                          expanded: false,
                          onTap: () =>
                              widget.store.businessAction(<String, dynamic>{
                            'action': 'delete_link',
                            'link': url,
                          }),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'add',
              iconColor: p.accent,
              title: 'Create Chat Link',
              titleColor: p.accent,
              onTap: _createChatLink,
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Connected Chatbots (${b.bots.length})',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 58,
          children: <Widget>[
            for (final bot in b.bots)
              ExteraSettingsRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'bot',
                title: (bot['title'] as String?)?.isNotEmpty == true
                    ? bot['title'] as String
                    : '@${bot['username'] ?? 'bot'}',
                subtitle: (bot['username'] as String?)?.isNotEmpty == true
                    ? '@${bot['username']}'
                    : null,
                trailing: ExteraTonalButton(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  label: 'Disconnect',
                  height: 28,
                  radius: 999,
                  expanded: false,
                  onTap: () => widget.store.businessAction(const <String, dynamic>{
                    'action': 'save_chatbots',
                    'botId': '0',
                    'botUsername': '',
                  }),
                ),
              ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'add',
              iconColor: p.accent,
              title: 'Connect Chatbot',
              titleColor: p.accent,
              onTap: () => _connectChatbot(b),
            ),
          ],
        ),
      ],
    );
  }
}

class SpellcheckDictionariesPage extends StatefulWidget {
  const SpellcheckDictionariesPage({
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
  State<SpellcheckDictionariesPage> createState() =>
      _SpellcheckDictionariesPageState();
}

class _SpellcheckDictionariesPageState
    extends State<SpellcheckDictionariesPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.store.spellcheckAction(const <String, dynamic>{'action': 'load'});
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final st = widget.store.spellcheckState;
    final q = _query.trim().toLowerCase();
    final filtered = st.dicts.where((d) {
      if (q.isEmpty) {
        return true;
      }
      return d.name.toLowerCase().contains(q) ||
          d.locale.toLowerCase().contains(q);
    }).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Spellchecker',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: 'Check Spelling',
              switchValue: st.enabled,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) => widget.store.spellcheckAction(
                <String, dynamic>{
                  'action': 'toggle_auto_download',
                  'spellcheckerEnabled': v,
                },
              ),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: 'Auto-Download Dictionaries',
              subtitle: 'Download dictionaries automatically for typed languages',
              switchValue: st.autoDownload,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) {
                widget.store.spellcheckAction(<String, dynamic>{
                  'action': 'toggle_auto_download',
                  'enabled': v,
                });
              },
            ),
          ],
        ),
        ExteraSectionHeader(
          title: 'Languages (${st.dicts.length})',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: ExteraSearchBar(
            controller: _searchCtrl,
            palette: p,
            fontFamily: widget.fontFamily,
            hintText: 'Filter languages...',
            onChanged: (v) => setState(() => _query = v),
            onClear: () => setState(() => _query = ''),
          ),
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: filtered.isEmpty
              ? <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Text(
                      st.loading
                          ? 'Loading dictionaries...'
                          : 'No dictionaries found.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.6,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ]
              : <Widget>[
                  for (final d in filtered)
                    _buildDictRow(p, cfg, st, d),
                ],
        ),
      ],
    );
  }

  Widget _buildDictRow(
    ExteraPalette p,
    ExteraConfig cfg,
    SpellcheckStateData st,
    SpellcheckDictItem d,
  ) {
    final isActive = st.enabledLangs.contains(d.id) || d.enabled;
    final sizeStr = d.sizeBytes > 0 ? _formatBytesCompact(d.sizeBytes) : '';
    final sub = sizeStr.isNotEmpty ? '${d.locale} · $sizeStr' : d.locale;

    Widget trailing;
    if (d.downloading) {
      trailing = SizedBox(
        width: 24,
        height: 24,
        child: ExteraM3Loader(color: p.accent, enabled: cfg.md3Controls),
      );
    } else if (d.installed || d.downloaded || d.isSystem) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExteraTonalButton(
            palette: p,
            fontFamily: widget.fontFamily,
            label: isActive ? 'Enabled' : 'Enable',
            height: 30,
            radius: 999,
            expanded: false,
            onTap: () => widget.store.spellcheckAction(<String, dynamic>{
              'action': 'toggle_lang',
              'langId': d.id,
              'enabled': !isActive,
            }),
          ),
          if (!d.isSystem) ...<Widget>[
            const SizedBox(width: 6),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => widget.store.spellcheckAction(<String, dynamic>{
                  'action': 'remove_dict',
                  'langId': d.id,
                }),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: p.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: SolarIcon('delete', size: 15, color: p.danger),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    } else {
      trailing = ExteraTonalButton(
        palette: p,
        fontFamily: widget.fontFamily,
        label: 'Download',
        height: 30,
        radius: 999,
        expanded: false,
        onTap: () => widget.store.spellcheckAction(<String, dynamic>{
          'action': 'download_dict',
          'langId': d.id,
        }),
      );
    }

    return ExteraSettingsRow(
      palette: p,
      fontFamily: widget.fontFamily,
      title: d.name.isNotEmpty ? d.name : d.locale,
      subtitle: sub,
      trailing: trailing,
    );
  }
}

class HotkeysSettingsPage extends StatefulWidget {
  const HotkeysSettingsPage({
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
  State<HotkeysSettingsPage> createState() => _HotkeysSettingsPageState();
}

class _HotkeysSettingsPageState extends State<HotkeysSettingsPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.store.hotkeysAction(const <String, dynamic>{'action': 'load'});
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _recordHotkey(HotkeyItem item) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _HotkeyRecorderDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        item: item,
      ),
    );
  }

  Future<void> _confirmResetAll() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Reset All Shortcuts',
      message: 'Restore all keyboard shortcuts to their default bindings?',
      confirmLabel: 'Reset All',
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.hotkeysAction(const <String, dynamic>{'action': 'reset_all'});
    widget.store.showToast('All shortcuts reset');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final items = widget.store.hotkeysList;
    final q = _query.trim().toLowerCase();
    final filtered = items.where((h) {
      if (q.isEmpty) {
        return true;
      }
      return h.label.toLowerCase().contains(q) ||
          h.command.toLowerCase().contains(q) ||
          h.keys.any((k) => k.toLowerCase().contains(q));
    }).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: ExteraSearchBar(
            controller: _searchCtrl,
            palette: p,
            fontFamily: widget.fontFamily,
            hintText: 'Search shortcuts...',
            onChanged: (v) => setState(() => _query = v),
            onClear: () => setState(() => _query = ''),
          ),
        ),
        ExteraSectionHeader(
          title: 'Shortcuts (${filtered.length})',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: filtered.isEmpty
              ? <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Text(
                      items.isEmpty
                          ? 'No keyboard shortcuts reported by backend.'
                          : 'No matching shortcuts.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.6,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ]
              : <Widget>[
                  for (final h in filtered)
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      title: h.label.isNotEmpty ? h.label : h.command,
                      subtitle: h.isCustom && h.defaultKeysText.isNotEmpty
                          ? 'Default: ${h.defaultKeysText}'
                          : null,
                      onTap: () => _recordHotkey(h),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: h.isCustom
                                  ? p.accentSoft
                                  : p.textSecondary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              h.keysText.isNotEmpty
                                  ? h.keysText
                                  : 'Unassigned',
                              style: TextStyle(
                                color: h.isCustom ? p.accent : p.textPrimary,
                                fontSize: 12.0,
                                fontWeight: FontWeight.w500,
                                fontFamily: ExteraTypography.monoFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          if (h.isCustom) ...<Widget>[
                            const SizedBox(width: 6),
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () => widget.store.hotkeysAction(
                                  <String, dynamic>{
                                    'action': 'reset_one',
                                    'command': h.command,
                                    'was': h.primaryKey,
                                  },
                                ),
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: p.textSecondary
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: SolarIcon(
                                      'close',
                                      size: 14,
                                      color: p.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
        ),
        if (items.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          ExteraSectionCard(
            palette: p,
            radius: cfg.sectionRadius,
            dividerIndent: 58,
            children: <Widget>[
              ExteraDestructiveRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'delete',
                title: 'Reset All Shortcuts',
                onTap: _confirmResetAll,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _HotkeyRecorderDialog extends StatefulWidget {
  const _HotkeyRecorderDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.item,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final HotkeyItem item;

  @override
  State<_HotkeyRecorderDialog> createState() => _HotkeyRecorderDialogState();
}

class _HotkeyRecorderDialogState extends State<_HotkeyRecorderDialog> {
  final FocusNode _focusNode = FocusNode();
  late String _captured;

  static final Set<LogicalKeyboardKey> _modifierKeys = <LogicalKeyboardKey>{
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.superKey,
  };

  @override
  void initState() {
    super.initState();
    _captured = widget.item.primaryKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.handled;
    }
    final key = event.logicalKey;
    if (_modifierKeys.contains(key)) {
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }

    final kb = HardwareKeyboard.instance;
    final parts = <String>[
      if (kb.isControlPressed) 'Ctrl',
      if (kb.isAltPressed) 'Alt',
      if (kb.isShiftPressed) 'Shift',
      if (kb.isMetaPressed) 'Meta',
      _formatLogicalKey(key),
    ];
    setState(() => _captured = parts.join('+'));
    return KeyEventResult.handled;
  }

  String _formatLogicalKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.space) return 'Space';
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return 'Return';
    }
    if (key == LogicalKeyboardKey.backspace) return 'Backspace';
    if (key == LogicalKeyboardKey.delete) return 'Del';
    if (key == LogicalKeyboardKey.tab) return 'Tab';
    if (key == LogicalKeyboardKey.arrowLeft) return 'Left';
    if (key == LogicalKeyboardKey.arrowRight) return 'Right';
    if (key == LogicalKeyboardKey.arrowUp) return 'Up';
    if (key == LogicalKeyboardKey.arrowDown) return 'Down';
    final label = key.keyLabel.trim();
    if (label.isEmpty) {
      return 'Key';
    }
    if (label.length == 1) {
      return label.toUpperCase();
    }
    return label;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: widget.item.label.isNotEmpty
          ? widget.item.label
          : widget.item.command,
      fontFamily: widget.fontFamily,
      width: 400,
      maxHeight: 320,
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKey,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Press the desired key combination (Esc to cancel).',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.0,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: p.accent.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  _captured.isNotEmpty ? _captured : 'Waiting for key press...',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 16.0,
                    fontWeight: FontWeight.w600,
                    fontFamily: ExteraTypography.monoFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      label: 'Reset',
                      onTap: () {
                        widget.store.hotkeysAction(<String, dynamic>{
                          'action': 'reset_one',
                          'command': widget.item.command,
                          'was': widget.item.primaryKey,
                        });
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ExteraTonalButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      label: 'Clear',
                      onTap: () {
                        setState(() => _captured = '');
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ExteraPrimaryButton(
                      palette: p,
                      fontFamily: widget.fontFamily,
                      label: 'Save',
                      onTap: () {
                        widget.store.hotkeysAction(<String, dynamic>{
                          'action': 'change',
                          'command': widget.item.command,
                          'was': widget.item.primaryKey,
                          'now': _captured,
                        });
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
