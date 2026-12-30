import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

class DevicesPage extends StatefulWidget {
  const DevicesPage({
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
  State<DevicesPage> createState() => _DevicesPageState();
}

class _DevicesPageState extends State<DevicesPage> {
  @override
  void initState() {
    super.initState();
    widget.store.loadPrivacy();
  }

  ({String? assetPath, String? solarIcon, Color color}) _platformStyle(
    SessionEntryItem session,
  ) {
    final combined =
        '${session.info} ${session.platform} ${session.system} ${session.name}'
            .toLowerCase();
    if (combined.contains('exteragram')) {
      return (
        assetPath: null,
        solarIcon: 'extera_filled',
        color: const Color(0xFFE5484D),
      );
    }
    if (combined.contains('android')) {
      final isTablet =
          combined.contains('tablet') || combined.contains('tab');
      return (
        assetPath: isTablet
            ? 'assets/icons/devices/device_tablet_android.webp'
            : 'assets/icons/devices/device_phone_android.webp',
        solarIcon: null,
        color: const Color(0xFF4CAF50),
      );
    }
    if (combined.contains('chrome')) {
      return (
        assetPath: 'assets/icons/devices/device_web_chrome.webp',
        solarIcon: null,
        color: const Color(0xFF4A78F5),
      );
    }
    if (combined.contains('firefox')) {
      return (
        assetPath: 'assets/icons/devices/device_web_firefox.webp',
        solarIcon: null,
        color: const Color(0xFFFF7A2F),
      );
    }
    if (combined.contains('safari')) {
      return (
        assetPath: 'assets/icons/devices/device_web_safari.webp',
        solarIcon: null,
        color: const Color(0xFF2EA6FF),
      );
    }
    if (combined.contains('edge')) {
      return (
        assetPath: 'assets/icons/devices/device_web_edge.webp',
        solarIcon: null,
        color: const Color(0xFF22B8CF),
      );
    }
    if (combined.contains('opera')) {
      return (
        assetPath: 'assets/icons/devices/device_web_opera.webp',
        solarIcon: null,
        color: const Color(0xFFE5484D),
      );
    }
    if (combined.contains('web')) {
      return (
        assetPath: 'assets/icons/devices/device_web_other.webp',
        solarIcon: null,
        color: const Color(0xFF7D7BE6),
      );
    }
    if (combined.contains('ipad')) {
      return (
        assetPath: 'assets/icons/devices/device_tablet_ios.webp',
        solarIcon: null,
        color: const Color(0xFF607D8B),
      );
    }
    if (combined.contains('ios') || combined.contains('iphone')) {
      return (
        assetPath: 'assets/icons/devices/device_phone_ios.webp',
        solarIcon: null,
        color: const Color(0xFF607D8B),
      );
    }
    if (combined.contains('macos') || combined.contains('os x')) {
      return (
        assetPath: 'assets/icons/devices/device_desktop_osx.webp',
        solarIcon: null,
        color: const Color(0xFF399EF3),
      );
    }
    if (combined.contains('windows')) {
      return (
        assetPath: 'assets/icons/devices/device_desktop_win.webp',
        solarIcon: null,
        color: const Color(0xFF399EF3),
      );
    }
    if (combined.contains('desktop') || combined.contains('linux')) {
      return (
        assetPath: 'assets/icons/devices/device_desktop_other.webp',
        solarIcon: null,
        color: const Color(0xFF399EF3),
      );
    }
    return (
      assetPath: 'assets/icons/devices/device_desktop_other.webp',
      solarIcon: null,
      color: widget.palette.accent,
    );
  }

  Widget _buildBadge(
    ({String? assetPath, String? solarIcon, Color color}) style,
    double size,
  ) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color.lerp(style.color, Colors.white, 0.14) ?? style.color,
            style.color,
          ],
        ),
      ),
      child: Center(
        child: style.solarIcon != null
            ? SolarIcon(
                style.solarIcon!,
                size: size * 0.58,
                color: Colors.white,
              )
            : Image.asset(
                style.assetPath!,
                width: size * 0.62,
                height: size * 0.62,
                color: Colors.white,
                colorBlendMode: BlendMode.srcIn,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => SolarIcon(
                  'settings_devices',
                  size: size * 0.58,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }

  Future<void> _confirmTerminateAll() async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      title: 'Terminate All Other Sessions',
      message: 'Logs out all devices except for this one. '
          'You will need to sign in again on those devices.',
      confirmLabel: 'Terminate',
      destructive: true,
      fontFamily: widget.fontFamily,
    );
    if (!confirmed || !mounted) {
      return;
    }
    widget.store.terminateSession('0');
  }

  Future<void> _showSessionDetails(SessionEntryItem session) async {
    final p = widget.palette;
    final cfg = widget.config;

    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogCtx) {
        return ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            final live = widget.store.sessions.firstWhere(
              (s) => s.hash == session.hash,
              orElse: () => session,
            );
            final style = _platformStyle(live);
            return ExteraDialogShell(
              palette: p,
              config: cfg,
              title: live.isCurrent ? 'This Device' : 'Session Details',
              fontFamily: widget.fontFamily,
              width: 410,
              maxHeight: 580,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Column(
                      children: <Widget>[
                        _buildBadge(style, 54),
                        const SizedBox(height: 10),
                        Text(
                          live.name.isNotEmpty ? live.name : 'Unknown Device',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        if (live.info.isNotEmpty ||
                            live.platform.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 3),
                          Text(
                            live.info.isNotEmpty ? live.info : live.platform,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.0,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    ExteraSectionCard(
                      palette: p,
                      margin: EdgeInsets.zero,
                      radius: cfg.sectionRadius,
                      dividerIndent: 16,
                      children: <Widget>[
                        if (live.info.isNotEmpty)
                          _DetailRow(
                            palette: p,
                            fontFamily: widget.fontFamily,
                            label: 'App',
                            value: live.info,
                          ),
                        if (live.platform.isNotEmpty ||
                            live.system.isNotEmpty)
                          _DetailRow(
                            palette: p,
                            fontFamily: widget.fontFamily,
                            label: 'Platform',
                            value: live.platform.isNotEmpty
                                ? live.platform
                                : live.system,
                          ),
                        if (live.ip.isNotEmpty)
                          _DetailRow(
                            palette: p,
                            fontFamily: widget.fontFamily,
                            label: 'IP Address',
                            value: live.ip,
                          ),
                        if (live.location.isNotEmpty)
                          _DetailRow(
                            palette: p,
                            fontFamily: widget.fontFamily,
                            label: 'Location',
                            value: live.location,
                          ),
                        _DetailRow(
                          palette: p,
                          fontFamily: widget.fontFamily,
                          label: 'Last Active',
                          value: live.isCurrent
                              ? 'Online'
                              : (live.active.isNotEmpty
                                  ? live.active
                                  : 'Unknown'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ExteraSectionCard(
                      palette: p,
                      margin: EdgeInsets.zero,
                      radius: cfg.sectionRadius,
                      dividerIndent: 16,
                      children: <Widget>[
                        ExteraSettingsRow(
                          palette: p,
                          fontFamily: widget.fontFamily,
                          title: 'Accept calls',
                          switchValue: !live.callsDisabled,
                          md3Controls: cfg.md3Controls,
                          transitionMode: cfg.transitionMode,
                          onSwitchChanged: (accept) =>
                              widget.store.changeSessionSettings(
                            live.hash,
                            callsDisabled: !accept,
                          ),
                        ),
                        ExteraSettingsRow(
                          palette: p,
                          fontFamily: widget.fontFamily,
                          title: 'Accept secret chats',
                          switchValue: !live.encryptedDisabled,
                          md3Controls: cfg.md3Controls,
                          transitionMode: cfg.transitionMode,
                          onSwitchChanged: (accept) =>
                              widget.store.changeSessionSettings(
                            live.hash,
                            encryptedDisabled: !accept,
                          ),
                        ),
                      ],
                    ),
                    if (!live.isCurrent) ...<Widget>[
                      const SizedBox(height: 16),
                      ExteraDangerButton(
                        palette: p,
                        fontFamily: widget.fontFamily,
                        icon: 'logout',
                        label: 'Terminate Session',
                        onTap: () {
                          widget.store.terminateSession(live.hash);
                          Navigator.of(dialogCtx).pop();
                        },
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final sessions = widget.store.sessions;
    final current =
        sessions.where((s) => s.isCurrent).toList(growable: false);
    final others =
        sessions.where((s) => !s.isCurrent).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'This device',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: widget.config.sectionRadius,
          dividerIndent: 68,
          children: <Widget>[
            if (current.isEmpty)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Text(
                  'Loading active sessions...',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.5,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              )
            else
              for (final s in current)
                _SessionRow(
                  session: s,
                  palette: p,
                  fontFamily: widget.fontFamily,
                  badgeStyle: _platformStyle(s),
                  onTap: () => _showSessionDetails(s),
                ),
            if (others.isNotEmpty)
              ExteraDestructiveRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'stop_hand',
                title: 'Terminate All Other Sessions',
                onTap: _confirmTerminateAll,
              ),
          ],
        ),
        if (others.isNotEmpty)
          ExteraSectionCaption(
            text: 'Logs out all devices except for this one.',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
        if (others.isNotEmpty) ...<Widget>[
          ExteraSectionHeader(
            title: 'Active sessions',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
          ExteraSectionCard(
            palette: p,
            radius: widget.config.sectionRadius,
            dividerIndent: 68,
            children: others
                .map(
                  (s) => _SessionRow(
                    session: s,
                    palette: p,
                    fontFamily: widget.fontFamily,
                    badgeStyle: _platformStyle(s),
                    onTap: () => _showSessionDetails(s),
                  ),
                )
                .toList(growable: false),
          ),
        ],
      ],
    );
  }
}

class _SessionRow extends StatefulWidget {
  const _SessionRow({
    required this.session,
    required this.palette,
    required this.fontFamily,
    required this.badgeStyle,
    required this.onTap,
  });

  final SessionEntryItem session;
  final ExteraPalette palette;
  final String? fontFamily;
  final ({String? assetPath, String? solarIcon, Color color}) badgeStyle;
  final VoidCallback onTap;

  @override
  State<_SessionRow> createState() => _SessionRowState();
}

class _SessionRowState extends State<_SessionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final s = widget.session;
    final appLine = s.info.trim().isNotEmpty
        ? s.info.trim()
        : (s.platform.trim().isNotEmpty ? s.platform.trim() : s.system.trim());
    final statusText = s.isCurrent ? 'online' : s.active;
    final metaLine = [
      s.location,
      statusText,
      if (s.callsDisabled) 'Calls off',
      if (s.encryptedDisabled) 'Secret chats off',
    ].where((e) => e.trim().isNotEmpty).join(' · ');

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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color.lerp(
                            widget.badgeStyle.color,
                            Colors.white,
                            0.14,
                          ) ??
                          widget.badgeStyle.color,
                      widget.badgeStyle.color,
                    ],
                  ),
                ),
                child: Center(
                  child: widget.badgeStyle.solarIcon != null
                      ? SolarIcon(
                          widget.badgeStyle.solarIcon!,
                          size: 22,
                          color: Colors.white,
                        )
                      : Image.asset(
                          widget.badgeStyle.assetPath!,
                          width: 24,
                          height: 24,
                          color: Colors.white,
                          colorBlendMode: BlendMode.srcIn,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, __, ___) => const SolarIcon(
                            'settings_devices',
                            size: 22,
                            color: Colors.white,
                          ),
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
                      s.name.isNotEmpty ? s.name : 'Unknown Device',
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
                    if (appLine.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        appLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary.withValues(alpha: 0.86),
                          fontSize: 13.0,
                          height: 1.24,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                    if (metaLine.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        metaLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.2,
                          height: 1.24,
                          fontFamily: widget.fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.value,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13.2,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 13.5,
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
