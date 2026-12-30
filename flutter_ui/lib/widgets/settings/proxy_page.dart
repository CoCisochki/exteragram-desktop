import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../bridge/native_bridge.dart';
import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

class ProxyPage extends StatefulWidget {
  const ProxyPage({
    super.key,
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.embeddedInDialog = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final bool embeddedInDialog;

  @override
  State<ProxyPage> createState() => _ProxyPageState();
}

class _ProxyPageState extends State<ProxyPage> {
  final Map<String, ProxyPingResult> _proxyPingResults =
      <String, ProxyPingResult>{};
  static const String _kInvalidPingSig = '__invalid__';

  StreamSubscription<BridgeJsonEvent>? _pingSub;
  String _pingListSig = '';

  static String _proxyEndpointKey(ProxyEntryItem proxy) =>
      '${proxy.type}:${proxy.host}:${proxy.port}:${proxy.user}';

  static String _listSig(List<ProxyEntryItem> list) =>
      list.map(_proxyEndpointKey).join('|');

  @override
  void initState() {
    super.initState();
    _syncInitialPings();
    _pingSub = widget.store.bridge.jsonStream.listen(_onBridgeEvent);
    widget.store.loadProxies();
  }

  @override
  void didUpdateWidget(covariant ProxyPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      _pingSub?.cancel();
      _proxyPingResults.clear();
      _syncInitialPings();
      _pingSub = widget.store.bridge.jsonStream.listen(_onBridgeEvent);
    }
  }

  @override
  void dispose() {
    _pingSub?.cancel();
    super.dispose();
  }

  void _syncInitialPings() {
    final list = widget.store.proxies.proxies;
    _pingListSig = _listSig(list);
    widget.store.proxyPingResults.forEach((index, ping) {
      if (index >= 0 && index < list.length) {
        _proxyPingResults[_proxyEndpointKey(list[index])] = ping;
      }
    });
  }

  void _onBridgeEvent(BridgeJsonEvent event) {
    if (!mounted || event.kind != 'proxy_ping') {
      return;
    }
    final list = widget.store.proxies.proxies;
    final currentSig = _listSig(list);
    if (_pingListSig.isNotEmpty && currentSig != _pingListSig) {
      return;
    }
    var changed = false;
    void applyItem(Map<String, dynamic> raw) {
      final parsed = ProxyPingResult.fromJson(raw);
      if (parsed.index >= 0 && parsed.index < list.length) {
        _proxyPingResults[_proxyEndpointKey(list[parsed.index])] = parsed;
        changed = true;
      }
    }

    final rawResults = event.payload['results'];
    if (rawResults is List) {
      for (final item in rawResults) {
        if (item is Map<String, dynamic>) {
          applyItem(item);
        }
      }
    } else {
      applyItem(event.payload);
    }
    if (changed) {
      setState(() {});
    }
  }

  String _modeCaption(String mode) {
    switch (mode) {
      case 'disabled':
        return 'Connect directly without using any proxy server.';
      case 'enabled':
        return 'Route Telegram traffic through the selected custom proxy.';
      default:
        return 'Follow the operating system network proxy configuration.';
    }
  }

  Future<void> _confirmDeleteProxy(int index, ProxyEntryItem proxy) async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      title: 'Delete Proxy',
      message: 'Remove ${proxy.host}:${proxy.port} from saved proxies?',
      confirmLabel: 'Delete',
      destructive: true,
      fontFamily: widget.fontFamily,
    );
    if (!confirmed || !mounted) {
      return;
    }
    _proxyPingResults.remove(_proxyEndpointKey(proxy));
    _pingListSig = _kInvalidPingSig;
    widget.store.deleteProxy(index);
    widget.store.showToast('Proxy removed');
  }

  Future<void> _openAddProxyDialog() async {
    await showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _AddProxyDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final st = widget.store.proxies;
    final activeMode = (st.mode == 'disabled' ||
            st.mode == 'system' ||
            st.mode == 'enabled')
        ? st.mode
        : 'system';

    return ListView(
      padding: EdgeInsets.fromLTRB(0, widget.embeddedInDialog ? 0 : 76, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Connection Type',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 16,
          children: const <({String value, String label})>[
            (value: 'disabled', label: 'Disabled'),
            (value: 'system', label: 'System'),
            (value: 'enabled', label: 'Custom'),
          ].map((opt) {
            final selected = activeMode == opt.value;
            return ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: opt.label,
              trailing: selected
                  ? SolarIcon('check', size: 18, color: p.accent)
                  : null,
              onTap: () => widget.store.setProxyMode(opt.value),
            );
          }).toList(growable: false),
        ),
        ExteraSectionCaption(
          text: _modeCaption(activeMode),
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionHeader(
          title: 'Saved Proxies',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          dividerIndent: 60,
          children: <Widget>[
            for (var i = 0; i < st.proxies.length; i++)
              _ProxyEntryRow(
                proxy: st.proxies[i],
                ping: _proxyPingResults[_proxyEndpointKey(st.proxies[i])],
                selected: i == st.selectedIdx && st.mode == 'enabled',
                palette: p,
                fontFamily: widget.fontFamily,
                onTap: () =>
                    widget.store.setProxyMode('enabled', selectedIdx: i),
                onPing: () {
                  _pingListSig = _listSig(st.proxies);
                  widget.store.proxyAction(<String, dynamic>{
                    'action': 'ping_one',
                    'index': i,
                  });
                },
                onDelete: () => _confirmDeleteProxy(i, st.proxies[i]),
              ),
            if (st.proxies.isNotEmpty)
              ExteraSettingsRow(
                palette: p,
                fontFamily: widget.fontFamily,
                icon: 'speed',
                iconColor: p.accent,
                title: 'Ping All',
                subtitle: 'Check live latency for all saved servers',
                titleColor: p.accent,
                onTap: () {
                  _pingListSig = _listSig(st.proxies);
                  widget.store.proxyAction(
                    const <String, dynamic>{'action': 'ping_all'},
                  );
                },
              ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              icon: 'add',
              iconColor: p.accent,
              title: 'Add Proxy',
              titleColor: p.accent,
              onTap: _openAddProxyDialog,
            ),
          ],
        ),
        if (st.proxies.isEmpty)
          ExteraSectionCaption(
            text: 'No saved proxies. Add a SOCKS5, HTTP, or MTProto server.',
            palette: p,
            fontFamily: widget.fontFamily,
          ),
        ExteraSectionHeader(
          title: 'Proxy Options',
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
              title: 'Use IPv6',
              subtitle: 'Attempt IPv6 connections through proxy servers',
              switchValue: st.tryIPv6,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) => widget.store.proxyAction(<String, dynamic>{
                'action': 'set_prefs',
                'tryIPv6': v,
                'useProxyForCalls': st.useForCalls,
                'proxyRotationEnabled': st.rotationEnabled,
                if (st.rotationTimeout > 0)
                  'proxyRotationTimeout': st.rotationTimeout,
              }),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: 'Use Proxy for Calls',
              subtitle: 'Route peer-to-peer voice and video calls via proxy',
              switchValue: st.useForCalls,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) => widget.store.proxyAction(<String, dynamic>{
                'action': 'set_prefs',
                'tryIPv6': st.tryIPv6,
                'useProxyForCalls': v,
                'proxyRotationEnabled': st.rotationEnabled,
                if (st.rotationTimeout > 0)
                  'proxyRotationTimeout': st.rotationTimeout,
              }),
            ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: widget.fontFamily,
              title: 'Auto-Switch Best Proxy',
              subtitle: 'Automatically fail over to the fastest reachable server',
              switchValue: st.rotationEnabled,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: (v) => widget.store.proxyAction(<String, dynamic>{
                'action': 'set_prefs',
                'tryIPv6': st.tryIPv6,
                'useProxyForCalls': st.useForCalls,
                'proxyRotationEnabled': v,
                if (st.rotationTimeout > 0)
                  'proxyRotationTimeout': st.rotationTimeout,
              }),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProxyEntryRow extends StatelessWidget {
  const _ProxyEntryRow({
    required this.proxy,
    required this.ping,
    required this.selected,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
    required this.onPing,
    required this.onDelete,
  });

  final ProxyEntryItem proxy;
  final ProxyPingResult? ping;
  final bool selected;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onTap;
  final VoidCallback onPing;
  final VoidCallback onDelete;

  Widget? _buildPingBadge(ExteraPalette p) {
    final res = ping;
    if (res == null) {
      return null;
    }
    late final String label;
    late final Color fg;
    if (res.checking) {
      label = 'Checking...';
      fg = p.textSecondary;
    } else if (res.available && res.pingMs >= 0) {
      label = '${res.pingMs} ms';
      if (res.pingMs < 150) {
        fg = const Color(0xFF34C759);
      } else if (res.pingMs < 400) {
        fg = const Color(0xFFF59E0B);
      } else {
        fg = p.danger;
      }
    } else {
      label = res.error.isNotEmpty ? res.error : 'Unavailable';
      fg = p.danger;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onPing,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 110),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            color: fg.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: 11.0,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final typeLabel = proxy.type.toUpperCase();
    final subtitle = proxy.user.isNotEmpty
        ? '$typeLabel · ${proxy.user}'
        : typeLabel;
    final pingBadge = _buildPingBadge(p);

    return ExteraSettingsRow(
      palette: p,
      fontFamily: fontFamily,
      icon: selected ? 'check' : 'speed',
      iconColor: selected ? p.accent : p.iconSecondary,
      title: '${proxy.host}:${proxy.port}',
      subtitle: subtitle,
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (pingBadge != null) ...<Widget>[
            pingBadge,
            const SizedBox(width: 6),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: selected
                  ? p.accentSoft
                  : p.textSecondary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              typeLabel,
              style: TextStyle(
                color: selected ? p.accent : p.textSecondary,
                fontSize: 11.0,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          const SizedBox(width: 6),
          _CompactIconButton(
            icon: 'delete',
            color: p.danger,
            hoverColor: p.danger.withValues(alpha: 0.14),
            tooltip: 'Delete proxy',
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}

class _CompactIconButton extends StatefulWidget {
  const _CompactIconButton({
    required this.icon,
    required this.color,
    required this.hoverColor,
    required this.tooltip,
    required this.onTap,
  });

  final String icon;
  final Color color;
  final Color hoverColor;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_CompactIconButton> createState() => _CompactIconButtonState();
}

class _CompactIconButtonState extends State<_CompactIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered ? widget.hoverColor : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: SolarIcon(widget.icon, size: 16, color: widget.color),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddProxyDialog extends StatefulWidget {
  const _AddProxyDialog({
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
  State<_AddProxyDialog> createState() => _AddProxyDialogState();
}

class _AddProxyDialogState extends State<_AddProxyDialog> {
  String _type = 'socks5';
  final TextEditingController _host = TextEditingController();
  final TextEditingController _port = TextEditingController(text: '1080');
  final TextEditingController _user = TextEditingController();
  final TextEditingController _pass = TextEditingController();
  final TextEditingController _secret = TextEditingController();

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _user.dispose();
    _pass.dispose();
    _secret.dispose();
    super.dispose();
  }

  static bool _isValidMtProtoSecret(String secret) {
    if (secret.isEmpty) {
      return false;
    }
    if (RegExp(r'^[0-9A-Fa-f]+$').hasMatch(secret)) {
      return secret.length >= 32 && secret.length.isEven;
    }
    if (!RegExp(r'^[A-Za-z0-9+/=_-]+$').hasMatch(secret)) {
      return false;
    }
    try {
      final normalized = base64Url.normalize(secret);
      final bytes = normalized.contains('+') || normalized.contains('/')
          ? base64.decode(normalized)
          : base64Url.decode(normalized);
      return bytes.length >= 16;
    } catch (_) {
      return false;
    }
  }

  void _submit() {
    final host = _host.text.trim();
    if (host.isEmpty) {
      widget.store.showToast('Enter proxy server address');
      return;
    }
    final port = int.tryParse(_port.text.trim());
    if (port == null || port < 1 || port > 65535) {
      widget.store.showToast('Enter a valid port (1-65535)');
      return;
    }
    if (_type == 'mtproto') {
      final secret = _secret.text.trim();
      if (!_isValidMtProtoSecret(secret)) {
        widget.store.showToast('Enter a valid MTProto secret (hex or base64)');
        return;
      }
      // tdesktop MTP::ProxyData stores the MTProto secret in `password`.
      widget.store.addProxy(
        type: 'mtproto',
        host: host,
        port: port,
        user: '',
        password: secret,
      );
    } else {
      widget.store.addProxy(
        type: _type,
        host: host,
        port: port,
        user: _user.text.trim(),
        password: _pass.text,
      );
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ExteraDialogShell(
      palette: p,
      config: widget.config,
      title: 'Add Proxy',
      fontFamily: widget.fontFamily,
      width: 420,
      maxHeight: 540,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraPillSelector<String>(
              palette: p,
              fontFamily: widget.fontFamily,
              value: _type,
              options: const <({String value, String label})>[
                (value: 'socks5', label: 'SOCKS5'),
                (value: 'http', label: 'HTTP'),
                (value: 'mtproto', label: 'MTProto'),
              ],
              onChanged: (v) {
                setState(() {
                  _type = v;
                  if (v == 'http' && _port.text.trim() == '1080') {
                    _port.text = '8080';
                  } else if (v == 'mtproto' &&
                      (_port.text.trim() == '1080' ||
                          _port.text.trim() == '8080')) {
                    _port.text = '443';
                  } else if (v == 'socks5' &&
                      (_port.text.trim() == '8080' ||
                          _port.text.trim() == '443')) {
                    _port.text = '1080';
                  }
                });
              },
            ),
            const SizedBox(height: 14),
            ExteraTextField(
              controller: _host,
              palette: p,
              fontFamily: widget.fontFamily,
              labelText: 'Server',
              hintText: '127.0.0.1 or hostname',
              autofocus: true,
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _port,
              palette: p,
              fontFamily: widget.fontFamily,
              labelText: 'Port',
              hintText: '1080',
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 10),
            if (_type == 'mtproto')
              ExteraTextField(
                controller: _secret,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'Secret',
                hintText: 'Hex or Base64 secret',
                onSubmitted: (_) => _submit(),
              )
            else ...<Widget>[
              ExteraTextField(
                controller: _user,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'Username',
                hintText: 'Optional',
              ),
              const SizedBox(height: 10),
              ExteraTextField(
                controller: _pass,
                palette: p,
                fontFamily: widget.fontFamily,
                labelText: 'Password',
                hintText: 'Optional',
                obscureText: true,
                onSubmitted: (_) => _submit(),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: widget.fontFamily,
                    label: 'Save',
                    onTap: _submit,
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
