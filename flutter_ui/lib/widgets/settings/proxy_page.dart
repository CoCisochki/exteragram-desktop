import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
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
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  State<ProxyPage> createState() => _ProxyPageState();
}

class _ProxyPageState extends State<ProxyPage> {
  @override
  void initState() {
    super.initState();
    widget.store.loadProxies();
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
    widget.store.deleteProxy(index);
    widget.store.showToast('Proxy removed');
  }

  Future<void> _openAddProxyDialog() async {
    await showDialog<void>(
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
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Connection Type',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
          showDividers: false,
          padding: const EdgeInsets.all(12),
          children: <Widget>[
            ExteraPillSelector<String>(
              palette: p,
              fontFamily: widget.fontFamily,
              value: activeMode,
              options: const <({String value, String label})>[
                (value: 'disabled', label: 'Disabled'),
                (value: 'system', label: 'System'),
                (value: 'enabled', label: 'Custom'),
              ],
              onChanged: (mode) => widget.store.setProxyMode(mode),
            ),
          ],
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
          dividerIndent: 58,
          children: <Widget>[
            for (var i = 0; i < st.proxies.length; i++)
              _ProxyEntryRow(
                proxy: st.proxies[i],
                selected: i == st.selectedIdx && st.mode == 'enabled',
                palette: p,
                fontFamily: widget.fontFamily,
                onTap: () =>
                    widget.store.setProxyMode('enabled', selectedIdx: i),
                onDelete: () => _confirmDeleteProxy(i, st.proxies[i]),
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
      ],
    );
  }
}

class _ProxyEntryRow extends StatelessWidget {
  const _ProxyEntryRow({
    required this.proxy,
    required this.selected,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
    required this.onDelete,
  });

  final ProxyEntryItem proxy;
  final bool selected;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final typeLabel = proxy.type.toUpperCase();
    final subtitle = proxy.user.isNotEmpty
        ? '$typeLabel · ${proxy.user}'
        : typeLabel;

    return ExteraSettingsRow(
      palette: p,
      fontFamily: fontFamily,
      icon: selected ? 'check' : 'speed',
      iconColor: selected ? p.accent : p.textSecondary,
      title: '${proxy.host}:${proxy.port}',
      subtitle: subtitle,
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: selected
                  ? p.accent.withValues(alpha: 0.16)
                  : p.textSecondary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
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
          const SizedBox(width: 8),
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
      // tdesktop MTP::ProxyData stores the MTProto secret in `password`.
      widget.store.addProxy(
        type: 'mtproto',
        host: host,
        port: port,
        user: '',
        password: _secret.text.trim(),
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
    widget.store.showToast('Proxy saved and enabled');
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
