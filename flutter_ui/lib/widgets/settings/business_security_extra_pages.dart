import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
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
  return showExteraDialog<void>(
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
                  radius: 20.0,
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
                    radius: 20.0,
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
                            widthFactor:
                                prog.total > 0 ? prog.progress : 0.35,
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
                    radius: 20.0,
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
    final confirmed = await showExteraDialog<bool>(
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
          radius: 20.0,
          dividerIndent: 62,
          children: sites.isEmpty
              ? <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Row(
                      children: <Widget>[
                        SolarIcon('link', size: 22, color: p.iconSecondary),
                        const SizedBox(width: 14),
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
                        size: 32,
                        iconSize: 20,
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
          text: 'Websites where you signed in using your Telegram account.',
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
          radius: 20.0,
          dividerIndent: 62,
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
                    SolarIcon(
                      'settings_privacy',
                      size: 22,
                      color: p.iconSecondary,
                    ),
                    const SizedBox(width: 14),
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
                    icon: 'settings_privacy',
                    color: p.accent,
                    palette: p,
                    style: cfg.settingsIconStyle,
                    size: 32,
                    iconSize: 20,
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
                    danger: true,
                    expanded: false,
                    onTap: () => _confirmDelete(item),
                  ),
                ),
            if (!st.canRegister)
              ExteraSettingsRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'info',
                iconColor: p.iconSecondary,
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

  static const List<String> _kWeekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static String _fmtMin(int minutes) {
    final clamped = minutes.clamp(0, 1440);
    final h = clamped ~/ 60;
    final m = clamped % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  Future<int?> _pickMinuteOfDay({
    required String title,
    required int currentMin,
    required bool allow24hEnd,
  }) {
    final options = <int>[
      for (var m = 0; m < 1440; m += 30) m,
      if (allow24hEnd) 1440,
    ];
    return showExteraDialog<int>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: widget.palette,
        config: widget.config,
        title: title,
        fontFamily: widget.fontFamily,
        width: 340,
        maxHeight: 420,
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.0,
          ),
          itemCount: options.length,
          itemBuilder: (context, index) {
            final min = options[index];
            final active = min == currentMin;
            final p = widget.palette;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(ctx).pop(min),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active
                        ? p.accent
                        : (p.isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.05)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    min == 1440 ? '24:00' : _fmtMin(min),
                    style: TextStyle(
                      color: active ? p.onAccent : p.textPrimary,
                      fontSize: 12.2,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      fontFamily: widget.fontFamily,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _editHours(BusinessStateData b) async {
    final tzCtrl = TextEditingController(
      text: b.hoursTimezoneId.isNotEmpty ? b.hoursTimezoneId : 'UTC',
    );
    const daySec = 86400;
    final dayEnabled = List<bool>.filled(7, false);
    final openMin = List<int>.filled(7, 9 * 60);
    final closeMin = List<int>.filled(7, 18 * 60);

    for (final iv in b.hoursWeekly) {
      final start = (iv['start'] as num?)?.toInt() ?? 0;
      final end = (iv['end'] as num?)?.toInt() ?? 0;
      if (end <= start) continue;
      for (var d = 0; d < 7; d++) {
        final ds = d * daySec;
        final de = (d + 1) * daySec;
        final ovS = math.max(start, ds);
        final ovE = math.min(end, de);
        if (ovE > ovS) {
          dayEnabled[d] = true;
          openMin[d] = (ovS - ds) ~/ 60;
          closeMin[d] = ((ovE - ds) ~/ 60).clamp(30, 1440);
        }
      }
    }

    Widget timeChip({
      required String label,
      required VoidCallback onTap,
    }) {
      final p = widget.palette;
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: p.accent,
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
                fontFamily: widget.fontFamily,
              ),
            ),
          ),
        ),
      );
    }

    final res = await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final p = widget.palette;
          final cfg = widget.config;
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            title: 'Opening Hours',
            fontFamily: widget.fontFamily,
            width: 440,
            maxHeight: 620,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        ExteraTextField(
                          controller: tzCtrl,
                          palette: p,
                          fontFamily: widget.fontFamily,
                          labelText: 'Timezone ID',
                          hintText: 'e.g. America/New_York or UTC',
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: <Widget>[
                            timeChip(
                              label: 'Mon–Fri 09:00–18:00',
                              onTap: () => setDlgState(() {
                                for (var d = 0; d < 7; d++) {
                                  dayEnabled[d] = d < 5;
                                  openMin[d] = 9 * 60;
                                  closeMin[d] = 18 * 60;
                                }
                              }),
                            ),
                            timeChip(
                              label: 'Open 24/7',
                              onTap: () => setDlgState(() {
                                for (var d = 0; d < 7; d++) {
                                  dayEnabled[d] = true;
                                  openMin[d] = 0;
                                  closeMin[d] = 1440;
                                }
                              }),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ExteraSectionCard(
                          palette: p,
                          radius: 18,
                          margin: EdgeInsets.zero,
                          dividerIndent: 14,
                          children: <Widget>[
                            for (var d = 0; d < 7; d++)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: Text(
                                            _kWeekdays[d],
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 13.8,
                                              fontWeight: FontWeight.w500,
                                              fontFamily: widget.fontFamily,
                                            ),
                                          ),
                                        ),
                                        if (!dayEnabled[d])
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(right: 10),
                                            child: Text(
                                              'Closed',
                                              style: TextStyle(
                                                color: p.textMuted,
                                                fontSize: 12.2,
                                                fontFamily: widget.fontFamily,
                                              ),
                                            ),
                                          ),
                                        ExteraM3Switch(
                                          palette: p,
                                          value: dayEnabled[d],
                                          md3: cfg.md3Controls,
                                          transitionMode: cfg.transitionMode,
                                          onChanged: (v) => setDlgState(
                                            () => dayEnabled[d] = v,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (dayEnabled[d]) ...<Widget>[
                                      const SizedBox(height: 8),
                                      Row(
                                        children: <Widget>[
                                          timeChip(
                                            label: _fmtMin(openMin[d]),
                                            onTap: () async {
                                              final picked =
                                                  await _pickMinuteOfDay(
                                                title: '${_kWeekdays[d]} Open',
                                                currentMin: openMin[d],
                                                allow24hEnd: false,
                                              );
                                              if (picked != null) {
                                                setDlgState(() {
                                                  openMin[d] = picked;
                                                  if (closeMin[d] <= picked) {
                                                    closeMin[d] =
                                                        math.min(1440, picked + 60);
                                                  }
                                                });
                                              }
                                            },
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            child: Text(
                                              'to',
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 12.2,
                                                fontFamily: widget.fontFamily,
                                              ),
                                            ),
                                          ),
                                          timeChip(
                                            label: closeMin[d] == 1440
                                                ? '24:00'
                                                : _fmtMin(closeMin[d]),
                                            onTap: () async {
                                              final picked =
                                                  await _pickMinuteOfDay(
                                                title: '${_kWeekdays[d]} Close',
                                                currentMin: closeMin[d],
                                                allow24hEnd: true,
                                              );
                                              if (picked != null) {
                                                setDlgState(
                                                  () => closeMin[d] = picked,
                                                );
                                              }
                                            },
                                          ),
                                          const Spacer(),
                                          timeChip(
                                            label: '24h',
                                            onTap: () => setDlgState(() {
                                              openMin[d] = 0;
                                              closeMin[d] = 1440;
                                            }),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraDangerButton(
                          palette: p,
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
                          palette: p,
                          fontFamily: widget.fontFamily,
                          label: 'Save',
                          onTap: () => Navigator.of(ctx).pop(true),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    final tz = tzCtrl.text.trim();
    tzCtrl.dispose();
    if (res == true && mounted) {
      final intervals = <Map<String, dynamic>>[];
      for (var d = 0; d < 7; d++) {
        if (!dayEnabled[d]) continue;
        final s = d * daySec + openMin[d] * 60;
        var e = d * daySec + closeMin[d] * 60;
        if (e <= s) {
          e += daySec;
        }
        intervals.add(<String, dynamic>{'start': s, 'end': e});
      }
      widget.store.businessAction(<String, dynamic>{
        'action': 'save_hours',
        'timezoneId': tz.isEmpty ? 'UTC' : tz,
        'intervals': intervals,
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
    final res = await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: widget.palette,
        config: widget.config,
        title: 'Location',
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
    final res = await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ExteraDialogShell(
        palette: widget.palette,
        config: widget.config,
        title: 'Start Page',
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
        final name =
            (qr['name'] as String?) ?? (qr['shortcut'] as String?) ?? '';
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
          final name =
              (qr['name'] as String?) ?? (qr['shortcut'] as String?) ?? '';
          return (value: id, label: name.isNotEmpty ? '/$name' : '#$id');
        })
        .where((e) => e.value != 0)
        .toList(growable: false);

    final res = await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ExteraDialogShell(
          palette: widget.palette,
          config: widget.config,
          title: 'Greeting Messages',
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
          final name =
              (qr['name'] as String?) ?? (qr['shortcut'] as String?) ?? '';
          return (value: id, label: name.isNotEmpty ? '/$name' : '#$id');
        })
        .where((e) => e.value != 0)
        .toList(growable: false);

    final res = await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ExteraDialogShell(
          palette: widget.palette,
          config: widget.config,
          title: 'Away Messages',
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
    final current =
        (qr['name'] as String?) ?? (qr['shortcut'] as String?) ?? '';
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

  Future<void> _openQuickRepliesDialog() async {
    final p = widget.palette;
    final cfg = widget.config;
    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ListenableBuilder(
        listenable: widget.store,
        builder: (ctx, _) {
          final b = widget.store.businessState;
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            title: 'Quick Replies (${b.quickReplies.length})',
            fontFamily: widget.fontFamily,
            width: 430,
            maxHeight: 500,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: 20.0,
                    dividerIndent: 58,
                    children: <Widget>[
                      if (b.quickReplies.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 16,
                          ),
                          child: Text(
                            'No quick reply shortcuts yet.',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.4,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        )
                      else
                        for (final qr in b.quickReplies)
                          ExteraSettingsRow(
                            palette: p,
                            fontFamily: widget.fontFamily,
                            icon: 'reply',
                            title: '/${qr['name'] ?? qr['shortcut'] ?? ''}',
                            subtitle:
                                '${qr['count'] ?? qr['messageCount'] ?? 0} message(s)',
                            onTap: () => _editQuickReply(qr),
                            trailing: ExteraTonalButton(
                              palette: p,
                              fontFamily: widget.fontFamily,
                              label: 'Remove',
                              height: 28,
                              radius: 999,
                              danger: true,
                              expanded: false,
                              onTap: () => widget.store.businessAction(
                                <String, dynamic>{
                                  'action': 'remove_shortcut',
                                  'id': qr['id'],
                                },
                              ),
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
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _createChatLink() async {
    final titleCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    final res = await showExteraDialog<bool>(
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
    final res = await showExteraDialog<bool>(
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

  Future<void> _openChatLinksDialog() async {
    final p = widget.palette;
    final cfg = widget.config;
    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ListenableBuilder(
        listenable: widget.store,
        builder: (ctx, _) {
          final b = widget.store.businessState;
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            title: 'Links to Chat (${b.chatLinks.length})',
            fontFamily: widget.fontFamily,
            width: 450,
            maxHeight: 520,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              child: ExteraSectionCard(
                palette: p,
                margin: EdgeInsets.zero,
                radius: 20.0,
                dividerIndent: 58,
                children: <Widget>[
                  if (b.chatLinks.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                      child: Text(
                        'No business chat links created yet.',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.4,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    )
                  else
                    for (final lnk in b.chatLinks)
                      Builder(
                        builder: (context) {
                          final url = (lnk['link'] as String?) ??
                              (lnk['url'] as String?) ??
                              '';
                          final title =
                              (lnk['title'] as String?)?.isNotEmpty == true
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
                                      Clipboard.setData(
                                        ClipboardData(text: url),
                                      );
                                      widget.store
                                          .showToast('Business link copied');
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
                                  danger: true,
                                  expanded: false,
                                  onTap: () => widget.store.businessAction(
                                    <String, dynamic>{
                                      'action': 'delete_link',
                                      'link': url,
                                    },
                                  ),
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
            ),
          );
        },
      ),
    );
  }

  Future<void> _connectChatbot(BusinessStateData b) async {
    final username = await showExteraTextInputDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Connect Chatbot',
      message:
          'Enter the @username of the Telegram bot to manage business chats.',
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

  Future<void> _openChatbotsDialog() async {
    final p = widget.palette;
    final cfg = widget.config;
    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => ListenableBuilder(
        listenable: widget.store,
        builder: (ctx, _) {
          final b = widget.store.businessState;
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            title: 'Chatbots (${b.bots.length})',
            fontFamily: widget.fontFamily,
            width: 430,
            maxHeight: 460,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              child: ExteraSectionCard(
                palette: p,
                margin: EdgeInsets.zero,
                radius: 20.0,
                dividerIndent: 58,
                children: <Widget>[
                  if (b.bots.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                      child: Text(
                        'No chatbots connected.',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.4,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    )
                  else
                    for (final bot in b.bots)
                      ExteraSettingsRow(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        icon: 'bot',
                        title: (bot['title'] as String?)?.isNotEmpty == true
                            ? bot['title'] as String
                            : '@${bot['username'] ?? 'bot'}',
                        subtitle:
                            (bot['username'] as String?)?.isNotEmpty == true
                                ? '@${bot['username']}'
                                : null,
                        trailing: ExteraTonalButton(
                          palette: p,
                          fontFamily: widget.fontFamily,
                          label: 'Disconnect',
                          height: 28,
                          radius: 999,
                          danger: true,
                          expanded: false,
                          onTap: () => widget.store.businessAction(
                            const <String, dynamic>{
                              'action': 'save_chatbots',
                              'botId': '0',
                              'botUsername': '',
                            },
                          ),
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
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final b = widget.store.businessState;

    final locationSub = b.locationAddress.isNotEmpty
        ? b.locationAddress
        : 'Display the location of your business on your account.';
    final hoursSub = b.hoursTimezoneId.isNotEmpty
        ? '${b.hoursOpenNow ? 'Open now' : 'Closed'} · ${b.hoursTimezoneId} · ${b.hoursWeekly.length} interval(s)'
        : 'Show to your customers when you are open for business.';
    final quickSub = b.quickReplies.isNotEmpty
        ? '${b.quickReplies.length} shortcut(s) configured.'
        : 'Set up shortcuts with rich text and media to respond to messages faster.';
    final greetingSub = b.greetingEnabled
        ? '${_shortcutLabelById(b, b.greetingShortcutId)} · ${b.greetingNoActivityDays}d'
        : 'Create greetings that will be automatically sent to new customers.';
    final awaySub = b.awayEnabled
        ? '${_shortcutLabelById(b, b.awayShortcutId)} · ${b.awayScheduleMode}'
        : 'Define messages that are automatically sent when you are off.';
    final linksSub = b.chatLinks.isNotEmpty
        ? '${b.chatLinks.length} active link(s).'
        : 'Create links that start a chat with you, suggesting the first message.';
    final botsSub = b.bots.isNotEmpty
        ? '${b.bots.length} connected bot(s).'
        : 'Connect bots to automate replies and handle customer chats.';
    final introSub = b.introTitle.isNotEmpty
        ? b.introTitle
        : (b.introDescription.isNotEmpty
            ? b.introDescription
            : 'Customize the message people see before they start a chat with you.');

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
      children: <Widget>[
        _BusinessHeroSection(
          palette: p,
          fontFamily: widget.fontFamily,
          animate: cfg.transitionMode == TransitionMode.spring,
          isPremium: b.isPremium,
        ),
        ExteraSectionCard(
          palette: p,
          radius: 20.0,
          dividerIndent: 64,
          children: <Widget>[
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFFF5821F),
              icon: 'settings_business',
              title: 'Location',
              subtitle: locationSub,
              onTap: () => _editLocation(b),
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFFF06A38),
              icon: 'autodelete',
              title: 'Opening Hours',
              subtitle: hoursSub,
              onTap: () => _editHours(b),
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFFEE5456),
              icon: 'reply',
              title: 'Quick Replies',
              subtitle: quickSub,
              onTap: _openQuickRepliesDialog,
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFFE6447D),
              icon: 'chat_bubble',
              title: 'Greeting Messages',
              subtitle: greetingSub,
              onTap: () => _editGreeting(b),
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFFC242C9),
              icon: 'moon',
              title: 'Away Messages',
              subtitle: awaySub,
              onTap: () => _editAway(b),
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFF9B51E0),
              icon: 'link',
              title: 'Links to Chat',
              subtitle: linksSub,
              onTap: _openChatLinksDialog,
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFF6C63FF),
              icon: 'info',
              title: 'Start Page',
              subtitle: introSub,
              onTap: () => _editIntro(b),
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFF4E7DF9),
              icon: 'bot',
              title: 'Chatbots',
              subtitle: botsSub,
              onTap: _openChatbotsDialog,
            ),
            _BusinessMenuRow(
              palette: p,
              fontFamily: widget.fontFamily,
              color: const Color(0xFF389FF6),
              icon: 'folder',
              title: 'Tags for Chats',
              subtitle:
                  'Label your chats using colored tags based on their chat folders.',
              trailing: ExteraM3Switch(
                palette: p,
                value: b.folderTags,
                md3: cfg.md3Controls,
                transitionMode: cfg.transitionMode,
                onChanged: (val) => widget.store.toggleBusinessFolderTags(val),
              ),
              onTap: () => widget.store.toggleBusinessFolderTags(!b.folderTags),
            ),
          ],
        ),
        if (!b.isPremium)
          ExteraSectionCaption(
            text:
                'Telegram Business features require an active Telegram Premium subscription.',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
      ],
    );
  }
}

class _BusinessHeroSection extends StatefulWidget {
  const _BusinessHeroSection({
    required this.palette,
    required this.fontFamily,
    required this.animate,
    required this.isPremium,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final bool animate;
  final bool isPremium;

  @override
  State<_BusinessHeroSection> createState() => _BusinessHeroSectionState();
}

class _BusinessHeroSectionState extends State<_BusinessHeroSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _twinkleCtrl;

  @override
  void initState() {
    super.initState();
    _twinkleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
    if (widget.animate) {
      _twinkleCtrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _BusinessHeroSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) {
      if (widget.animate) {
        _twinkleCtrl.repeat();
      } else {
        _twinkleCtrl.stop();
      }
    }
  }

  @override
  void dispose() {
    _twinkleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final topBg = p.isDark
        ? const Color(0xFF070713)
        : Color.lerp(p.settingsCanvas, const Color(0xFFEDE8FF), 0.55)!;

    return SizedBox(
      height: 282,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const <double>[0.0, 0.72, 1.0],
                colors: <Color>[
                  topBg,
                  Color.lerp(topBg, p.settingsCanvas, 0.55)!,
                  p.settingsCanvas,
                ],
              ),
            ),
          ),
          AnimatedBuilder(
            animation: _twinkleCtrl,
            builder: (context, _) {
              return CustomPaint(
                painter: _BusinessStarryPainter(
                  phase: _twinkleCtrl.value,
                  isDark: p.isDark,
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 56, 28, 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                _BusinessEmblemBadge(isDark: p.isDark),
                const SizedBox(height: 16),
                Text(
                  'Telegram Business',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 23.0,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 7),
                Text.rich(
                  TextSpan(
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.5,
                      height: 1.35,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                    children: widget.isPremium
                        ? const <InlineSpan>[
                            TextSpan(
                              text:
                                  'You have now unlocked Telegram Business features. These features are ',
                            ),
                            TextSpan(
                              text: 'temporarily included',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            TextSpan(text: ' with your Premium Subscription.'),
                          ]
                        : const <InlineSpan>[
                            TextSpan(
                              text:
                                  'Upgrade your account with business features such as location, opening hours and quick replies.',
                            ),
                          ],
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BusinessEmblemBadge extends StatelessWidget {
  const _BusinessEmblemBadge({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 90,
      height: 90,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFFF472B6),
            Color(0xFFC084FC),
            Color(0xFF7DD3FC),
          ],
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFFA855F7).withValues(alpha: isDark ? 0.50 : 0.30),
            blurRadius: 34,
            spreadRadius: 3,
          ),
        ],
      ),
      padding: const EdgeInsets.all(3.0),
      child: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              Color(0xFFEC4899),
              Color(0xFFA855F7),
              Color(0xFF6366F1),
            ],
          ),
        ),
        child: CustomPaint(
          painter: const _BusinessBadgeSparklePainter(),
          child: const Center(
            child: Text(
              '\$',
              style: TextStyle(
                color: Colors.white,
                fontSize: 48.0,
                fontWeight: FontWeight.w800,
                height: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BusinessBadgeSparklePainter extends CustomPainter {
  const _BusinessBadgeSparklePainter();

  void _drawStar(Canvas canvas, Offset c, double r, Paint paint) {
    final inner = r * 0.28;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + inner, c.dy - inner)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx + inner, c.dy + inner)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - inner, c.dy + inner)
      ..lineTo(c.dx - r, c.dy)
      ..lineTo(c.dx - inner, c.dy - inner)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..isAntiAlias = true;
    _drawStar(canvas, Offset(size.width * 0.24, size.height * 0.27), 4.0, paint);
    _drawStar(canvas, Offset(size.width * 0.77, size.height * 0.28), 3.6, paint);
    _drawStar(canvas, Offset(size.width * 0.22, size.height * 0.72), 3.4, paint);
    _drawStar(canvas, Offset(size.width * 0.75, size.height * 0.75), 4.0, paint);
  }

  @override
  bool shouldRepaint(covariant _BusinessBadgeSparklePainter oldDelegate) =>
      false;
}

class _BusinessStarryPainter extends CustomPainter {
  const _BusinessStarryPainter({
    required this.phase,
    required this.isDark,
  });

  final double phase;
  final bool isDark;

  static const List<({double nx, double ny, double r, double speed, double offset})>
      _stars = <({double nx, double ny, double r, double speed, double offset})>[
    (nx: 0.08, ny: 0.18, r: 5.5, speed: 1.0, offset: 0.2),
    (nx: 0.14, ny: 0.42, r: 4.0, speed: 1.4, offset: 1.1),
    (nx: 0.19, ny: 0.24, r: 6.5, speed: 0.8, offset: 2.3),
    (nx: 0.25, ny: 0.62, r: 4.8, speed: 1.2, offset: 3.4),
    (nx: 0.30, ny: 0.15, r: 4.2, speed: 1.5, offset: 0.8),
    (nx: 0.34, ny: 0.48, r: 3.6, speed: 1.1, offset: 4.2),
    (nx: 0.66, ny: 0.16, r: 5.0, speed: 1.3, offset: 1.7),
    (nx: 0.71, ny: 0.44, r: 4.4, speed: 0.9, offset: 2.9),
    (nx: 0.76, ny: 0.25, r: 6.2, speed: 1.2, offset: 0.5),
    (nx: 0.82, ny: 0.58, r: 4.8, speed: 1.4, offset: 3.9),
    (nx: 0.87, ny: 0.22, r: 4.0, speed: 1.0, offset: 5.1),
    (nx: 0.92, ny: 0.41, r: 5.5, speed: 1.3, offset: 2.0),
    (nx: 0.12, ny: 0.74, r: 3.8, speed: 1.1, offset: 1.5),
    (nx: 0.88, ny: 0.72, r: 4.2, speed: 1.0, offset: 4.7),
    (nx: 0.42, ny: 0.12, r: 3.5, speed: 1.6, offset: 3.0),
    (nx: 0.58, ny: 0.13, r: 3.8, speed: 1.2, offset: 0.9),
  ];

  static const List<({double nx, double ny, double r, double speed, double offset})>
      _coins = <({double nx, double ny, double r, double speed, double offset})>[
    (nx: 0.35, ny: 0.14, r: 9.0, speed: 1.0, offset: 0.0),
    (nx: 0.40, ny: 0.25, r: 7.5, speed: 1.2, offset: 1.4),
    (nx: 0.28, ny: 0.30, r: 6.0, speed: 0.9, offset: 2.8),
    (nx: 0.62, ny: 0.12, r: 8.5, speed: 1.1, offset: 0.9),
    (nx: 0.68, ny: 0.26, r: 7.0, speed: 1.3, offset: 2.1),
    (nx: 0.34, ny: 0.46, r: 6.5, speed: 1.0, offset: 3.6),
    (nx: 0.65, ny: 0.44, r: 6.0, speed: 0.8, offset: 4.5),
  ];

  void _drawFourPointStar(Canvas canvas, Offset c, double r, Paint paint) {
    final inner = r * 0.26;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + inner, c.dy - inner)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx + inner, c.dy + inner)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - inner, c.dy + inner)
      ..lineTo(c.dx - r, c.dy)
      ..lineTo(c.dx - inner, c.dy - inner)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, 108.0);
    final glowRect = Rect.fromCircle(center: center, radius: 138.0);
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          const Color(0xFFEC4899).withValues(alpha: isDark ? 0.30 : 0.18),
          const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.18 : 0.10),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.48, 1.0],
      ).createShader(glowRect);
    canvas.drawCircle(center, 138.0, glowPaint);

    final baseColor = isDark
        ? const Color(0xFFC4B5FD)
        : const Color(0xFF7C3AED);
    for (final s in _stars) {
      final pulse =
          0.45 + 0.55 * (0.5 + 0.5 * math.sin(phase * 2.0 * math.pi * s.speed + s.offset));
      final alpha = (isDark ? 0.65 : 0.38) * pulse;
      final paint = Paint()
        ..color = baseColor.withValues(alpha: alpha)
        ..isAntiAlias = true;
      _drawFourPointStar(
        canvas,
        Offset(size.width * s.nx, size.height * s.ny),
        s.r * (0.82 + 0.18 * pulse),
        paint,
      );
    }

    for (final coin in _coins) {
      final drift = math.sin(phase * 2.0 * math.pi * coin.speed + coin.offset);
      final pos = Offset(
        size.width * coin.nx,
        size.height * coin.ny + drift * 3.5,
      );
      final coinAlpha = isDark ? (0.34 + 0.18 * drift.abs()) : 0.22;
      canvas.drawCircle(
        pos,
        coin.r,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              const Color(0xFFC084FC).withValues(alpha: coinAlpha),
              const Color(0xFF6366F1).withValues(alpha: coinAlpha),
            ],
          ).createShader(Rect.fromCircle(center: pos, radius: coin.r)),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '\$',
          style: TextStyle(
            color: (isDark ? Colors.white : const Color(0xFF312E81))
                .withValues(alpha: coinAlpha + 0.28),
            fontSize: coin.r * 1.18,
            fontWeight: FontWeight.w800,
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width * 0.5, tp.height * 0.5));
    }
  }

  @override
  bool shouldRepaint(covariant _BusinessStarryPainter oldDelegate) {
    return oldDelegate.phase != phase || oldDelegate.isDark != isDark;
  }
}

class _BusinessMenuRow extends StatefulWidget {
  const _BusinessMenuRow({
    required this.palette,
    required this.fontFamily,
    required this.color,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final Color color;
  final String icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  State<_BusinessMenuRow> createState() => _BusinessMenuRowState();
}

class _BusinessMenuRowState extends State<_BusinessMenuRow> {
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
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          color: _hovered ? p.hoverRow : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color.lerp(widget.color, Colors.white, 0.14) ??
                          widget.color,
                      widget.color,
                    ],
                  ),
                ),
                child: Center(
                  child: SolarIcon(
                    widget.icon,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        height: 1.24,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                        height: 1.28,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              widget.trailing ??
                  SolarIcon(
                    'chevron_right',
                    size: 17,
                    color: p.textSecondary.withValues(alpha: 0.65),
                  ),
            ],
          ),
        ),
      ),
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
          radius: 20.0,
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
              subtitle:
                  'Download dictionaries automatically for typed languages',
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
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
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
          radius: 20.0,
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
                  for (final d in filtered) _buildDictRow(p, cfg, st, d),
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
          ExteraM3Switch(
            palette: p,
            value: isActive,
            md3: cfg.md3Controls,
            transitionMode: cfg.transitionMode,
            onChanged: (v) => widget.store.spellcheckAction(<String, dynamic>{
              'action': 'toggle_lang',
              'langId': d.id,
              'enabled': v,
            }),
          ),
          if (!d.isSystem) ...<Widget>[
            const SizedBox(width: 8),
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
    await showExteraDialog<void>(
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
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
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
          radius: 20.0,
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
                              borderRadius: BorderRadius.circular(999),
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
            radius: 20.0,
            dividerIndent: 60,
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
                  borderRadius: BorderRadius.circular(16),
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
