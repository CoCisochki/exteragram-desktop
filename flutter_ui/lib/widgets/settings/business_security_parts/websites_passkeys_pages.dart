part of '../business_security_extra_pages.dart';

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
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
      children: <Widget>[
        ExteraSectionHeader(
          title: 'Logged-In Websites',
          palette: p,
          fontFamily: widget.fontFamily,
        ),
        ExteraSectionCard(
          palette: p,
          radius: cfg.sectionRadius,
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
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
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
