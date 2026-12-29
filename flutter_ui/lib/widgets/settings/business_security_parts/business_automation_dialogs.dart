part of '../business_security_extra_pages.dart';

extension _BusinessAutomationDialogs on _BusinessSettingsPageState {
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
                    radius: cfg.sectionRadius,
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
    await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _BusinessChatLinkDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
      ),
    );
  }

  Future<void> _editChatLink(Map<String, dynamic> lnk) async {
    final linkUrl = (lnk['link'] as String?) ?? (lnk['url'] as String?) ?? '';
    if (linkUrl.isEmpty) {
      return;
    }
    await showExteraDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _BusinessChatLinkDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        linkUrl: linkUrl,
        initialTitle: lnk['title'] as String? ?? '',
        initialMessage: lnk['message'] as String? ?? '',
      ),
    );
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
                radius: cfg.sectionRadius,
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
                radius: cfg.sectionRadius,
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
}

class _BusinessChatLinkDialog extends StatefulWidget {
  const _BusinessChatLinkDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.linkUrl,
    this.initialTitle = '',
    this.initialMessage = '',
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final String? linkUrl;
  final String initialTitle;
  final String initialMessage;

  @override
  State<_BusinessChatLinkDialog> createState() =>
      _BusinessChatLinkDialogState();
}

class _BusinessChatLinkDialogState extends State<_BusinessChatLinkDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _msgCtrl;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.initialTitle);
    _msgCtrl = TextEditingController(text: widget.initialMessage);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.linkUrl != null;
    return ExteraDialogShell(
      palette: widget.palette,
      config: widget.config,
      title: isEdit ? 'Edit Business Link' : 'Create Business Link',
      fontFamily: widget.fontFamily,
      width: 410,
      maxHeight: 380,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: _titleCtrl,
              palette: widget.palette,
              fontFamily: widget.fontFamily,
              labelText: 'Link Title (Optional)',
              hintText: 'Support',
            ),
            const SizedBox(height: 10),
            ExteraTextField(
              controller: _msgCtrl,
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
                    onTap: () => Navigator.of(context).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: widget.palette,
                    fontFamily: widget.fontFamily,
                    label: isEdit ? 'Save' : 'Create',
                    onTap: () {
                      final title = _titleCtrl.text.trim();
                      final msg = _msgCtrl.text.trim();
                      widget.store.businessAction(<String, dynamic>{
                        'action': isEdit ? 'edit_link' : 'create_link',
                        if (isEdit) 'link': widget.linkUrl,
                        'title': title,
                        'message': msg,
                      });
                      Navigator.of(context).pop(true);
                    },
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
