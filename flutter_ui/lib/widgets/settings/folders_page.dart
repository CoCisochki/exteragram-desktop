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
import '../peer_avatar.dart';
import '../solar_icon.dart';
import 'settings_routes.dart';

const List<String> _kFolderFilterIcons = <String>[
  'filter_custom',
  'filter_private',
  'filter_group',
  'filter_channels',
  'filter_bots',
  'filter_unread',
  'filter_unmuted',
  'filter_favorite',
  'filter_love',
  'filter_like',
  'filter_work',
  'filter_study',
  'filter_home',
  'filter_game',
  'filter_travel',
  'filter_money',
  'filter_note',
  'filter_book',
  'filter_cat',
  'filter_crown',
  'filter_flower',
  'filter_light',
  'filter_mask',
  'filter_palette',
  'filter_party',
  'filter_sport',
  'filter_trade',
  'filter_airplane',
  'filter_all',
];

const Map<String, String> _kFolderFilterIconToEmoji = <String, String>{
  'filter_custom': '📁',
  'filter_private': '👤',
  'filter_group': '👥',
  'filter_channels': '📢',
  'filter_bots': '🤖',
  'filter_unread': '✅',
  'filter_unmuted': '🔔',
  'filter_favorite': '⭐',
  'filter_love': '❤',
  'filter_like': '👌',
  'filter_work': '💼',
  'filter_study': '🎓',
  'filter_home': '🏠',
  'filter_game': '🎮',
  'filter_travel': '✈️',
  'filter_money': '💰',
  'filter_note': '🎵',
  'filter_book': '📕',
  'filter_cat': '🐱',
  'filter_crown': '👑',
  'filter_flower': '🌹',
  'filter_light': '💡',
  'filter_mask': '🎭',
  'filter_palette': '🎨',
  'filter_party': '🍸',
  'filter_sport': '⚽️',
  'filter_trade': '📈',
  'filter_airplane': '🛫',
  'filter_all': '💬',
};

final Map<String, String> _kEmojiToFolderFilterIcon = <String, String>{
  for (final e in _kFolderFilterIconToEmoji.entries)
    e.value.replaceAll('\uFE0F', ''): e.key,
};

String _resolveFolderIconName(String raw, {String iconEmoji = ''}) {
  final cleanEmoji = iconEmoji.trim().replaceAll('\uFE0F', '');
  if (cleanEmoji.isNotEmpty) {
    final mapped = _kEmojiToFolderFilterIcon[cleanEmoji];
    if (mapped != null) {
      return mapped;
    }
  }
  final cleanRaw = raw.trim().replaceAll('\uFE0F', '');
  if (cleanRaw.isNotEmpty && !cleanRaw.startsWith('filter_')) {
    final mapped = _kEmojiToFolderFilterIcon[cleanRaw];
    if (mapped != null) {
      return mapped;
    }
  }
  if (raw.startsWith('filter_') && _kFolderFilterIcons.contains(raw)) {
    return raw;
  }
  return 'filter_custom';
}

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
  int _lastExportedSeq = 0;
  List<ChatFolderDetail>? _optimisticFolders;
  List<ChatFolderDetail>? _lastServerList;
  String _lastServerIdsKey = '';

  @override
  void initState() {
    super.initState();
    _lastExportedSeq = widget.store.exportedFolderLinkNotifier.value?.seq ?? 0;
    _lastServerList = widget.store.foldersDetail;
    widget.store.exportedFolderLinkNotifier.addListener(_onExportedFolderLink);
    widget.store.loadFoldersDetail();
    widget.store.businessAction(const <String, dynamic>{'action': 'load'});
  }

  @override
  void dispose() {
    widget.store.exportedFolderLinkNotifier
        .removeListener(_onExportedFolderLink);
    super.dispose();
  }

  void _onExportedFolderLink() {
    final val = widget.store.exportedFolderLinkNotifier.value;
    if (!mounted || val == null || val.seq == _lastExportedSeq) {
      return;
    }
    _lastExportedSeq = val.seq;
    if (val.error.isEmpty && val.link.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: val.link));
      widget.store.showToast('Copied folder link: ${val.link}');
    }
  }

  List<ChatFolderDetail> _resolvedFolders() {
    final server = widget.store.foldersDetail;
    final serverKey =
        server.map((f) => '${f.id}:${f.title}:${f.colorIndex}').join('|');
    final reloaded = !identical(server, _lastServerList);
    final mismatch = _optimisticFolders != null &&
        (_optimisticFolders!.length != server.length ||
            !_optimisticFolders!
                .map((f) => f.id)
                .toSet()
                .containsAll(server.map((f) => f.id)));
    if (reloaded || serverKey != _lastServerIdsKey || mismatch) {
      _lastServerList = server;
      _lastServerIdsKey = serverKey;
      _optimisticFolders = null;
    }
    return _optimisticFolders ?? server;
  }

  void _onReorderFolders(
    List<ChatFolderDetail> current,
    int oldIndex,
    int newIndex,
  ) {
    if (newIndex > oldIndex) {
      newIndex -= 1;
    }
    if (oldIndex == newIndex ||
        oldIndex < 0 ||
        oldIndex >= current.length ||
        newIndex < 0 ||
        newIndex >= current.length) {
      return;
    }
    final next = List<ChatFolderDetail>.from(current);
    final moved = next.removeAt(oldIndex);
    next.insert(newIndex, moved);
    setState(() {
      _optimisticFolders = next;
    });
    final ids =
        next.map((f) => f.id).where((id) => id != 0).toList(growable: false);
    widget.store.reorderFolders(ids);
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
      icon: _kFolderFilterIconToEmoji['filter_unread'] ?? '✅',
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
      icon: _kFolderFilterIconToEmoji['filter_private'] ?? '👤',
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
    return showExteraDialog<void>(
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
    final folders = _resolvedFolders();
    final radius = cfg.sectionRadius;
    final dividerColor =
        (p.isDark ? Colors.white : Colors.black).withValues(alpha: 0.05);

    final showUnreadRec = !_hasFolderNamed('Unread');
    final showPersonalRec = !_hasFolderNamed('Personal');
    final showRecommended = showUnreadRec || showPersonalRec;

    return ListView(
      key: const PageStorageKey<SettingsPageId>(SettingsPageId.manageFolders),
      padding: const EdgeInsets.fromLTRB(0, 76, 0, 24),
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
            if (folders.isNotEmpty)
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                proxyDecorator: (child, index, animation) {
                  return Material(
                    type: MaterialType.transparency,
                    child: Container(
                      decoration: BoxDecoration(
                        color: p.settingsCard,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: child,
                    ),
                  );
                },
                onReorder: (oldIndex, newIndex) =>
                    _onReorderFolders(folders, oldIndex, newIndex),
                itemCount: folders.length,
                itemBuilder: (context, index) {
                  final f = folders[index];
                  final tagColor = f.colorIndex >= 0
                      ? ExteraTokens.peerColor(f.colorIndex)
                      : null;
                  return Column(
                    key: ValueKey<int>(f.id),
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ExteraSettingsRow(
                        palette: p,
                        fontFamily: ff,
                        icon: _resolveFolderIconName(
                          f.icon,
                          iconEmoji: f.iconEmoji,
                        ),
                        iconColor: tagColor ?? p.accent,
                        title: f.title,
                        subtitle: _folderSummary(f),
                        onTap: () => _openFolderEditor(context, existing: f),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            ReorderableDragStartListener(
                              index: index,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.grab,
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: SolarIcon(
                                    'menu',
                                    size: 16,
                                    color: p.textMuted,
                                  ),
                                ),
                              ),
                            ),
                            Builder(
                              builder: (btnCtx) => Tooltip(
                                message: 'Folder actions',
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () async {
                                      final box = btnCtx.findRenderObject()
                                          as RenderBox?;
                                      final overlayBox = Overlay.of(btnCtx)
                                          .context
                                          .findRenderObject() as RenderBox?;
                                      if (box == null || overlayBox == null) {
                                        return;
                                      }
                                      final anchor = box.localToGlobal(
                                        box.size.bottomRight(Offset.zero),
                                        ancestor: overlayBox,
                                      );
                                      final action =
                                          await showExteraGlassMenu<String>(
                                        context: btnCtx,
                                        anchorGlobal: anchor,
                                        palette: p,
                                        surfaceStyle: cfg.glassSurfaceStyle,
                                        outlineStyle: cfg.glassOutlineStyle,
                                        menuStyle: cfg.messageMenuStyle,
                                        fontFamily: ff,
                                        width: 190.0,
                                        options: <({
                                          String value,
                                          String label,
                                          bool selected,
                                          String? icon,
                                        })>[
                                          (
                                            value: 'edit',
                                            label: 'Edit',
                                            selected: false,
                                            icon: null,
                                          ),
                                          (
                                            value: 'share',
                                            label: 'Share',
                                            selected: false,
                                            icon: null,
                                          ),
                                          if (index > 0)
                                            (
                                              value: 'up',
                                              label: 'Move Up',
                                              selected: false,
                                              icon: null,
                                            ),
                                          if (index < folders.length - 1)
                                            (
                                              value: 'down',
                                              label: 'Move Down',
                                              selected: false,
                                              icon: null,
                                            ),
                                          (
                                            value: 'delete',
                                            label: 'Delete',
                                            selected: false,
                                            icon: null,
                                          ),
                                        ],
                                      );
                                      if (!mounted ||
                                          !this.context.mounted ||
                                          action == null) {
                                        return;
                                      }
                                      switch (action) {
                                        case 'edit':
                                          _openFolderEditor(
                                            this.context,
                                            existing: f,
                                          );
                                          break;
                                        case 'share':
                                          widget.store
                                              .exportFolderLink(f.id, f.title);
                                          break;
                                        case 'up':
                                          _onReorderFolders(
                                            folders,
                                            index,
                                            index - 1,
                                          );
                                          break;
                                        case 'down':
                                          _onReorderFolders(
                                            folders,
                                            index,
                                            index + 2,
                                          );
                                          break;
                                        case 'delete':
                                          _confirmDeleteFolder(this.context, f);
                                          break;
                                      }
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.all(6),
                                      child: SolarIcon(
                                        'more',
                                        size: 16,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (index < folders.length - 1)
                        Padding(
                          padding: const EdgeInsets.only(left: 58.0),
                          child: ColoredBox(
                            color: dividerColor,
                            child: const SizedBox(
                              width: double.infinity,
                              height: 0.75,
                            ),
                          ),
                        ),
                    ],
                  );
                },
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
        ExteraSectionHeader(
          title: 'Folder Tags',
          palette: p,
          fontFamily: ff,
        ),
        ExteraSectionCard(
          palette: p,
          radius: radius,
          dividerIndent: 16,
          children: <Widget>[
            ExteraSettingsRow(
              palette: p,
              fontFamily: ff,
              title: 'Show Folder Tags',
              subtitle: 'Display folder names as colored tags in the chat list',
              switchValue: widget.store.businessState.folderTags,
              md3Controls: cfg.md3Controls,
              transitionMode: cfg.transitionMode,
              onSwitchChanged: widget.store.toggleBusinessFolderTags,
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

typedef _FolderPickerPeer = ({
  int peerId,
  String title,
  String subtitle,
  int colorIndex,
  String initials,
  bool hasAvatar,
});

class _FolderEditorDialogState extends State<_FolderEditorDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _includeSearchCtrl;
  late final TextEditingController _excludeSearchCtrl;

  late String _selectedIcon;
  late int _colorIndex;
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
  final Map<int, _FolderPickerPeer> _rememberedPeers =
      <int, _FolderPickerPeer>{};
  final Set<int> _requestedPeerProfiles = <int>{};
  String _includeQuery = '';
  String _excludeQuery = '';

  @override
  void initState() {
    super.initState();
    final f = widget.existing;
    _titleCtrl = TextEditingController(text: f?.title ?? '');
    _includeSearchCtrl = TextEditingController();
    _excludeSearchCtrl = TextEditingController();
    _selectedIcon = _resolveFolderIconName(
      f?.icon ?? '',
      iconEmoji: f?.iconEmoji ?? '',
    );
    _colorIndex = f?.colorIndex ?? -1;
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
      for (final peer in f.includePeers) {
        if (peer.peerId != 0) {
          _includedPeerIds.add(peer.peerId);
        }
      }
      _excludedPeerIds.addAll(f.excludePeerIds);
      for (final peer in f.excludePeers) {
        if (peer.peerId != 0) {
          _excludedPeerIds.add(peer.peerId);
        }
      }
    }
    widget.store.loadContacts();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _includeSearchCtrl.dispose();
    _excludeSearchCtrl.dispose();
    super.dispose();
  }

  List<_FolderPickerPeer> _filterPeers(String query, Set<int> selectedSet) {
    final q = query.trim().toLowerCase();
    final qClean = q.startsWith('@') ? q.substring(1) : q;
    final seen = <int>{};
    final all = <_FolderPickerPeer>[];

    void addPeer({
      required int peerId,
      required String title,
      required String subtitle,
      required int colorIndex,
      required String initials,
      required bool hasAvatar,
    }) {
      if (peerId == 0 || !seen.add(peerId)) {
        return;
      }
      final cleanTitle = title.trim().isNotEmpty ? title.trim() : 'Chat $peerId';
      final cleanInitials = initials.trim().isNotEmpty
          ? initials.trim()
          : cleanTitle.substring(0, 1).toUpperCase();
      all.add((
        peerId: peerId,
        title: cleanTitle,
        subtitle: subtitle,
        colorIndex: colorIndex,
        initials: cleanInitials,
        hasAvatar: hasAvatar,
      ));
    }

    for (final d in widget.store.dialogs) {
      final prof = widget.store.profileFor(d.peerId);
      addPeer(
        peerId: d.peerId,
        title: d.isSelf ? 'Saved Messages' : d.title,
        subtitle: prof?.username ?? '',
        colorIndex: d.colorIndex,
        initials: d.initials,
        hasAvatar: d.hasAvatar,
      );
    }
    for (final c in widget.store.contacts) {
      addPeer(
        peerId: c.peerId,
        title: c.name,
        subtitle: c.username,
        colorIndex: c.colorIndex,
        initials: c.initials,
        hasAvatar: c.hasAvatar,
      );
    }
    final existing = widget.existing;
    if (existing != null) {
      for (final bp in existing.includePeers) {
        final prof = widget.store.profileFor(bp.peerId);
        addPeer(
          peerId: bp.peerId,
          title: bp.isSelf
              ? 'Saved Messages'
              : (bp.title.trim().isNotEmpty
                  ? bp.title
                  : (prof?.title ?? '')),
          subtitle: prof?.username ?? '',
          colorIndex: bp.colorIndex,
          initials: bp.initials.trim().isNotEmpty
              ? bp.initials
              : (prof?.initials ?? ''),
          hasAvatar: bp.hasAvatar,
        );
      }
      for (final bp in existing.excludePeers) {
        final prof = widget.store.profileFor(bp.peerId);
        addPeer(
          peerId: bp.peerId,
          title: bp.isSelf
              ? 'Saved Messages'
              : (bp.title.trim().isNotEmpty
                  ? bp.title
                  : (prof?.title ?? '')),
          subtitle: prof?.username ?? '',
          colorIndex: bp.colorIndex,
          initials: bp.initials.trim().isNotEmpty
              ? bp.initials
              : (prof?.initials ?? ''),
          hasAvatar: bp.hasAvatar,
        );
      }
    }
    for (final remembered in _rememberedPeers.values) {
      addPeer(
        peerId: remembered.peerId,
        title: remembered.title,
        subtitle: remembered.subtitle,
        colorIndex: remembered.colorIndex,
        initials: remembered.initials,
        hasAvatar: remembered.hasAvatar,
      );
    }
    if (q.isNotEmpty) {
      for (final g in widget.store.globalSearchResults) {
        addPeer(
          peerId: g.peerId,
          title: g.isSelf ? 'Saved Messages' : g.title,
          subtitle: g.username,
          colorIndex: g.colorIndex,
          initials: g.initials,
          hasAvatar: g.hasAvatar,
        );
      }
    }

    for (final id in selectedSet) {
      if (id == 0 || seen.contains(id)) {
        continue;
      }
      final prof = widget.store.profileFor(id);
      if (prof != null) {
        addPeer(
          peerId: id,
          title: prof.isSelf ? 'Saved Messages' : prof.title,
          subtitle: prof.username,
          colorIndex: prof.colorIndex,
          initials: prof.initials,
          hasAvatar: prof.hasAvatar,
        );
      } else {
        final isSelf = id == widget.store.session.selfId;
        addPeer(
          peerId: id,
          title: isSelf ? 'Saved Messages' : 'Chat $id',
          subtitle: '',
          colorIndex: id.abs() % 7,
          initials: isSelf ? 'S' : '#',
          hasAvatar: true,
        );
        if (_requestedPeerProfiles.add(id)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              widget.store.loadProfileInfo(id);
            }
          });
        }
      }
    }

    if (q.isEmpty) {
      final selected = <_FolderPickerPeer>[];
      final rest = <_FolderPickerPeer>[];
      for (final p in all) {
        if (selectedSet.contains(p.peerId)) {
          selected.add(p);
        } else {
          rest.add(p);
        }
      }
      return <_FolderPickerPeer>[...selected, ...rest];
    }

    return all.where((p) {
      if (p.title.toLowerCase().contains(q)) {
        return true;
      }
      if (qClean.isNotEmpty && p.subtitle.toLowerCase().contains(qClean)) {
        return true;
      }
      return false;
    }).toList(growable: false);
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
    final peers = _filterPeers(query, selectedSet);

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
            onChanged: (q) {
              onQueryChanged(q);
              widget.store.searchGlobalDebounced(q);
            },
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
            SizedBox(
              height: math.min(240.0, peers.length * 44.0),
              child: ListView.builder(
                itemExtent: 44.0,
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
                          _rememberedPeers[peer.peerId] = peer;
                          if (selected) {
                            selectedSet.remove(peer.peerId);
                          } else {
                            selectedSet.add(peer.peerId);
                            oppositeSet.remove(peer.peerId);
                          }
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 110),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: selected
                                ? p.accent.withValues(alpha: 0.14)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Row(
                            children: <Widget>[
                              PeerAvatar(
                                size: 32,
                                colorIndex: peer.colorIndex,
                                initials: peer.initials,
                                avatarCorners: widget.config.avatarCorners,
                                store: widget.store,
                                peerId: peer.peerId,
                                hasAvatar: peer.hasAvatar,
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
      'icon': _kFolderFilterIconToEmoji[_selectedIcon] ?? '📁',
      'colorIndex': _colorIndex,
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

  Widget _buildColorTagPicker(ExteraPalette p, String? ff) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
      child: Row(
        children: <Widget>[
          Text(
            'Tag Color',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              fontFamily: ff,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(width: 10),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _colorIndex = -1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 110),
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: _colorIndex < 0 ? p.accentSoft : p.settingsCard,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: _colorIndex < 0
                        ? p.accent
                        : p.divider.withValues(alpha: 0.4),
                    width: _colorIndex < 0 ? 1.5 : 0.75,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  'None',
                  style: TextStyle(
                    color: _colorIndex < 0 ? p.accent : p.textSecondary,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w500,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 7,
              runSpacing: 6,
              children: <Widget>[
                for (var i = 0; i < ExteraTokens.peerColors.length; i++)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _colorIndex = i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 110),
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: ExteraTokens.peerColors[i],
                          shape: BoxShape.circle,
                          border: _colorIndex == i
                              ? Border.all(color: Colors.white, width: 2.0)
                              : null,
                          boxShadow: _colorIndex == i
                              ? <BoxShadow>[
                                  BoxShadow(
                                    color: ExteraTokens.peerColors[i]
                                        .withValues(alpha: 0.55),
                                    blurRadius: 6,
                                  ),
                                ]
                              : null,
                        ),
                        child: _colorIndex == i
                            ? const Center(
                                child: SolarIcon(
                                  'check',
                                  size: 13,
                                  color: Colors.white,
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    final isEdit = widget.existing != null;
    final radius = cfg.sectionRadius;

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => ExteraDialogShell(
        palette: p,
        config: cfg,
        fontFamily: ff,
        title: isEdit ? 'Edit Folder' : 'New Folder',
        width: 470,
        maxHeight: 670,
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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          'Folder Icon',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: ff,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final iconName in _kFolderFilterIcons)
                              ExteraSpringTap(
                                pressScale: 0.90,
                                onTap: () =>
                                    setState(() => _selectedIcon = iconName),
                                child: AnimatedContainer(
                                  duration: ExteraMotion.duration(
                                    context,
                                    const Duration(milliseconds: 140),
                                  ),
                                  curve: ExteraMotion.curve(context),
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: _selectedIcon == iconName
                                        ? p.accentSoft
                                        : p.settingsCard,
                                    borderRadius: BorderRadius.circular(11),
                                    border: Border.all(
                                      color: _selectedIcon == iconName
                                          ? p.accent
                                          : p.divider.withValues(alpha: 0.4),
                                      width:
                                          _selectedIcon == iconName ? 1.5 : 0.75,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: SolarIcon(
                                    iconName,
                                    size: 20,
                                    color: _selectedIcon == iconName
                                        ? p.accent
                                        : p.iconSecondary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _buildColorTagPicker(p, ff),
                  if (isEdit && widget.existing!.id > 0) ...<Widget>[
                    const SizedBox(height: 8),
                    ExteraSectionCard(
                      palette: p,
                      radius: radius,
                      dividerIndent: 58.0,
                      children: <Widget>[
                        ExteraSettingsRow(
                          palette: p,
                          fontFamily: ff,
                          icon: 'link',
                          iconColor: p.accent,
                          title: 'Share Folder Link',
                          titleColor: p.accent,
                          subtitle: 'Create an invite link for this folder',
                          onTap: () {
                            final title = _titleCtrl.text.trim().isNotEmpty
                                ? _titleCtrl.text.trim()
                                : widget.existing!.title;
                            widget.store.exportFolderLink(
                              widget.existing!.id,
                              title,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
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
      ),
    );
  }
}
