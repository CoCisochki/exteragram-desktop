import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

class FoldersPage extends StatefulWidget {
  const FoldersPage({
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
  State<FoldersPage> createState() => _FoldersPageState();
}

class _FoldersPageState extends State<FoldersPage> {
  @override
  void initState() {
    super.initState();
    widget.store.loadFoldersDetail();
  }

  bool _hasFolderNamed(String name) {
    final target = name.trim().toLowerCase();
    for (final f in widget.store.foldersDetail) {
      if (f.title.trim().toLowerCase() == target) {
        return true;
      }
    }
    return false;
  }

  String _folderSummary(ChatFolderDetail f) {
    final parts = <String>[
      if (f.contacts) 'Contacts',
      if (f.nonContacts) 'Non-Contacts',
      if (f.groups) 'Groups',
      if (f.channels) 'Channels',
      if (f.bots) 'Bots',
    ];
    if (f.includeCount > 0) {
      parts.add('+${f.includeCount} included');
    }
    if (f.excludeCount > 0) {
      parts.add('-${f.excludeCount} excluded');
    }
    if (parts.isEmpty) {
      return 'Custom chats';
    }
    return parts.join(', ');
  }

  void _addRecommendedUnread() {
    widget.store.saveFolder(
      title: 'Unread',
      contacts: true,
      nonContacts: true,
      groups: true,
      channels: true,
      bots: true,
      excludeRead: true,
      excludeArchived: true,
    );
    widget.store.showToast('Added Unread folder');
  }

  void _addRecommendedPersonal() {
    widget.store.saveFolder(
      title: 'Personal',
      contacts: true,
      nonContacts: true,
      excludeArchived: true,
    );
    widget.store.showToast('Added Personal folder');
  }

  Future<void> _confirmDeleteFolder(
    BuildContext context,
    ChatFolderDetail folder,
  ) async {
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      title: 'Delete Folder',
      message:
          'Delete "${folder.title}"? Chats inside this folder will not be deleted.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) {
      return;
    }
    widget.store.deleteFolder(folder.id);
    widget.store.showToast('Folder deleted');
  }

  Future<void> _openFolderEditor(
    BuildContext context, {
    ChatFolderDetail? existing,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _FolderEditorDialog(
        store: widget.store,
        palette: widget.palette,
        config: widget.config,
        fontFamily: widget.fontFamily,
        existing: existing,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final folders = widget.store.foldersDetail;
    final radius = cfg.sectionRadius;

    final showUnreadRec = !_hasFolderNamed('Unread');
    final showPersonalRec = !_hasFolderNamed('Personal');
    final showRecommended = showUnreadRec || showPersonalRec;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.manageFolders),
      padding: const EdgeInsets.fromLTRB(0, 66, 0, 24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
          child: Column(
            children: <Widget>[
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Center(
                  child: SolarIcon('folder', size: 32, color: p.accent),
                ),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 330),
                child: Text(
                  'Create folders for different groups of chats and quickly switch between them.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.0,
                    height: 1.35,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (showRecommended) ...<Widget>[
          ExteraSectionHeader(
            title: 'Recommended Folders',
            palette: p,
            fontFamily: ff,
          ),
          ExteraSectionCard(
            palette: p,
            radius: radius,
            dividerIndent: 16.0,
            children: <Widget>[
              if (showUnreadRec)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  title: 'Unread',
                  subtitle: 'New messages from all chats.',
                  trailing: _AccentAddPill(
                    palette: p,
                    fontFamily: ff,
                    onTap: _addRecommendedUnread,
                  ),
                  onTap: _addRecommendedUnread,
                ),
              if (showPersonalRec)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: ff,
                  title: 'Personal',
                  subtitle: 'Only messages from personal chats.',
                  trailing: _AccentAddPill(
                    palette: p,
                    fontFamily: ff,
                    onTap: _addRecommendedPersonal,
                  ),
                  onTap: _addRecommendedPersonal,
                ),
            ],
          ),
        ],
        ExteraSectionHeader(
          title: 'Chat Folders',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 58.0,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              icon: 'all_chats',
              title: 'All Chats',
              trailing: Text(
                'Default',
                style: TextStyle(
                  color: p.textMuted,
                  fontSize: 12.5,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            for (final f in folders)
              ExteraSettingsRow(
                palette: p,
                fontFamily: ff,
                icon: 'folder',
                iconColor: p.accent,
                title: f.title,
                subtitle: _folderSummary(f),
                onTap: () => _openFolderEditor(context, existing: f),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _FolderRowIconButton(
                      palette: p,
                      icon: 'edit',
                      color: p.accent,
                      tooltip: 'Edit folder',
                      onTap: () => _openFolderEditor(context, existing: f),
                    ),
                    const SizedBox(width: 4),
                    _FolderRowIconButton(
                      palette: p,
                      icon: 'delete',
                      color: p.danger,
                      tooltip: 'Delete folder',
                      onTap: () => _confirmDeleteFolder(context, f),
                    ),
                  ],
                ),
              ),
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              leading: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: p.accent,
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: SolarIcon('add', size: 15, color: Colors.white),
                ),
              ),
              title: 'Create New Folder',
              titleColor: p.accent,
              onTap: () => _openFolderEditor(context),
            ),
          ],
        ),
      ],
    );
  }
}

class _AccentAddPill extends StatefulWidget {
  const _AccentAddPill({
    required this.palette,
    required this.onTap,
    this.fontFamily,
  });

  final ExteraPalette palette;
  final VoidCallback onTap;
  final String? fontFamily;

  @override
  State<_AccentAddPill> createState() => _AccentAddPillState();
}

class _AccentAddPillState extends State<_AccentAddPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = _hovered
        ? (Color.lerp(p.accent, Colors.white, 0.1) ?? p.accent)
        : p.accent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Text(
            'Add',
            style: TextStyle(
              color: Colors.white,
              fontSize: 13.0,
              fontWeight: FontWeight.w500,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}

class _FolderRowIconButton extends StatefulWidget {
  const _FolderRowIconButton({
    required this.palette,
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_FolderRowIconButton> createState() => _FolderRowIconButtonState();
}

class _FolderRowIconButtonState extends State<_FolderRowIconButton> {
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
              color: _hovered
                  ? widget.color.withValues(alpha: 0.14)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: SolarIcon(widget.icon, size: 16.5, color: widget.color),
            ),
          ),
        ),
      ),
    );
  }
}

class _FolderEditorDialog extends StatefulWidget {
  const _FolderEditorDialog({
    required this.store,
    required this.palette,
    required this.config,
    required this.fontFamily,
    this.existing,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final ChatFolderDetail? existing;

  @override
  State<_FolderEditorDialog> createState() => _FolderEditorDialogState();
}

class _FolderEditorDialogState extends State<_FolderEditorDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _includeSearchCtrl;
  late final TextEditingController _excludeSearchCtrl;

  late bool _contacts;
  late bool _nonContacts;
  late bool _groups;
  late bool _channels;
  late bool _bots;
  late bool _excludeMuted;
  late bool _excludeRead;
  late bool _excludeArchived;

  final Set<int> _includedPeerIds = <int>{};
  final Set<int> _excludedPeerIds = <int>{};
  String _includeQuery = '';
  String _excludeQuery = '';

  @override
  void initState() {
    super.initState();
    final f = widget.existing;
    _titleCtrl = TextEditingController(text: f?.title ?? '');
    _includeSearchCtrl = TextEditingController();
    _excludeSearchCtrl = TextEditingController();
    _contacts = f?.contacts ?? true;
    _nonContacts = f?.nonContacts ?? true;
    _groups = f?.groups ?? true;
    _channels = f?.channels ?? false;
    _bots = f?.bots ?? false;
    _excludeMuted = f?.excludeMuted ?? false;
    _excludeRead = f?.excludeRead ?? false;
    _excludeArchived = f?.excludeArchived ?? true;
    if (f != null) {
      _includedPeerIds.addAll(f.includePeerIds);
      _excludedPeerIds.addAll(f.excludePeerIds);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _includeSearchCtrl.dispose();
    _excludeSearchCtrl.dispose();
    super.dispose();
  }

  List<DialogItem> _filterDialogs(String query) {
    final q = query.trim().toLowerCase();
    final dialogs = widget.store.dialogs;
    if (q.isEmpty) {
      return dialogs.take(24).toList(growable: false);
    }
    return dialogs
        .where((d) => d.title.toLowerCase().contains(q))
        .take(24)
        .toList(growable: false);
  }

  String _peerKindIcon(String kind) {
    switch (kind) {
      case 'group':
      case 'supergroup':
        return 'group';
      case 'channel':
        return 'channel';
      case 'bot':
        return 'bot';
      default:
        return 'profile';
    }
  }

  Widget _toggleRow(String title, bool value, ValueChanged<bool> onChanged) {
    return ExteraSettingsRow(
      palette: widget.palette,
      fontFamily: widget.fontFamily,
      title: title,
      minHeight: 44.0,
      switchValue: value,
      md3Controls: widget.config.md3Controls,
      transitionMode: widget.config.transitionMode,
      onSwitchChanged: onChanged,
    );
  }

  Widget _peerPickerSection({
    required TextEditingController searchController,
    required String query,
    required ValueChanged<String> onQueryChanged,
    required Set<int> selectedSet,
    required Set<int> oppositeSet,
    required String hintText,
  }) {
    final p = widget.palette;
    final ff = widget.fontFamily;
    final peers = _filterDialogs(query);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSearchBar(
            controller: searchController,
            palette: p,
            fontFamily: ff,
            hintText: hintText,
            onChanged: onQueryChanged,
          ),
          const SizedBox(height: 8),
          if (peers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'No matching chats',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.5,
                  fontFamily: ff,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 156),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: peers.length,
                itemBuilder: (context, index) {
                  final peer = peers[index];
                  final selected = selectedSet.contains(peer.peerId);
                  return MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        setState(() {
                          if (selected) {
                            selectedSet.remove(peer.peerId);
                          } else {
                            selectedSet.add(peer.peerId);
                            oppositeSet.remove(peer.peerId);
                          }
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 110),
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? p.accent.withValues(alpha: 0.14)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: ExteraTokens.peerColor(peer.colorIndex)
                                    .withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Center(
                                child: SolarIcon(
                                  _peerKindIcon(peer.peerKind),
                                  size: 14,
                                  color: ExteraTokens.peerColor(peer.colorIndex),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                peer.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: selected ? p.accent : p.textPrimary,
                                  fontSize: 13.2,
                                  fontWeight: selected
                                      ? FontWeight.w500
                                      : FontWeight.w400,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (selected)
                              SolarIcon('check', size: 16, color: p.accent),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  void _save() {
    final name = _titleCtrl.text.trim();
    if (name.isEmpty) {
      widget.store.showToast('Enter a folder name');
      return;
    }
    final payload = <String, dynamic>{
      'id': widget.existing?.id ?? 0,
      'title': name,
      'icon': widget.existing?.icon ?? '',
      'contacts': _contacts,
      'nonContacts': _nonContacts,
      'groups': _groups,
      'channels': _channels,
      'bots': _bots,
      'excludeMuted': _excludeMuted,
      'excludeRead': _excludeRead,
      'excludeArchived': _excludeArchived,
      'includePeerIds':
          _includedPeerIds.map((id) => '$id').toList(growable: false),
      'excludePeerIds':
          _excludedPeerIds.map((id) => '$id').toList(growable: false),
    };
    widget.store.bridge.saveFolder(payload);
    widget.store.showToast(
      widget.existing != null ? 'Folder saved' : 'Folder created',
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final isEdit = widget.existing != null;
    final radius = cfg.sectionRadius;

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      fontFamily: ff,
      title: isEdit ? 'Edit Folder' : 'New Folder',
      width: 470,
      maxHeight: 650,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Flexible(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: ExteraTextField(
                    controller: _titleCtrl,
                    palette: p,
                    fontFamily: ff,
                    labelText: 'Folder Name',
                    hintText: 'Work, News, Friends...',
                    autofocus: !isEdit,
                    onSubmitted: (_) => _save(),
                  ),
                ),
                ExteraSectionHeader(
                  title: _includedPeerIds.isEmpty
                      ? 'Included Chats'
                      : 'Included Chats (${_includedPeerIds.length} selected)',
                  palette: p,
                  fontFamily: ff,
                ),
                ExteraSectionCard(
                  palette: p,
                  radius: radius,
                  dividerIndent: 16.0,
                  children: <Widget>[
                    _toggleRow(
                      'Contacts',
                      _contacts,
                      (v) => setState(() => _contacts = v),
                    ),
                    _toggleRow(
                      'Non-Contacts',
                      _nonContacts,
                      (v) => setState(() => _nonContacts = v),
                    ),
                    _toggleRow(
                      'Groups',
                      _groups,
                      (v) => setState(() => _groups = v),
                    ),
                    _toggleRow(
                      'Channels',
                      _channels,
                      (v) => setState(() => _channels = v),
                    ),
                    _toggleRow(
                      'Bots',
                      _bots,
                      (v) => setState(() => _bots = v),
                    ),
                    _peerPickerSection(
                      searchController: _includeSearchCtrl,
                      query: _includeQuery,
                      onQueryChanged: (q) => setState(() => _includeQuery = q),
                      selectedSet: _includedPeerIds,
                      oppositeSet: _excludedPeerIds,
                      hintText: 'Search chats to include',
                    ),
                  ],
                ),
                ExteraSectionHeader(
                  title: _excludedPeerIds.isEmpty
                      ? 'Excluded Chats'
                      : 'Excluded Chats (${_excludedPeerIds.length} selected)',
                  palette: p,
                  fontFamily: ff,
                ),
                ExteraSectionCard(
                  palette: p,
                  radius: radius,
                  dividerIndent: 16.0,
                  children: <Widget>[
                    _toggleRow(
                      'Muted',
                      _excludeMuted,
                      (v) => setState(() => _excludeMuted = v),
                    ),
                    _toggleRow(
                      'Read',
                      _excludeRead,
                      (v) => setState(() => _excludeRead = v),
                    ),
                    _toggleRow(
                      'Archived',
                      _excludeArchived,
                      (v) => setState(() => _excludeArchived = v),
                    ),
                    _peerPickerSection(
                      searchController: _excludeSearchCtrl,
                      query: _excludeQuery,
                      onQueryChanged: (q) => setState(() => _excludeQuery = q),
                      selectedSet: _excludedPeerIds,
                      oppositeSet: _includedPeerIds,
                      hintText: 'Search chats to exclude',
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    label: isEdit ? 'Save Folder' : 'Create Folder',
                    onTap: _save,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
