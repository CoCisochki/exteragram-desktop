import 'dart:async';

import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'peer_avatar.dart';
import 'solar_icon.dart';

const List<({String id, String label, String icon})> _kSearchTabs =
    <({String id, String label, String icon})>[
  (id: 'chats', label: 'Chats', icon: 'all_chats'),
  (id: 'channels', label: 'Channels', icon: 'channel'),
  (id: 'apps', label: 'Apps', icon: 'bot'),
  (id: 'posts', label: 'Posts', icon: 'mini_quote'),
  (id: 'media', label: 'Media', icon: 'photo'),
  (id: 'downloads', label: 'Downloads', icon: 'download'),
  (id: 'links', label: 'Links', icon: 'link'),
  (id: 'files', label: 'Files', icon: 'file'),
  (id: 'music', label: 'Music', icon: 'play'),
  (id: 'voice', label: 'Voice', icon: 'mic'),
];

const List<({String id, String label, int seconds})> _kDatePresets =
    <({String id, String label, int seconds})>[
  (id: 'any', label: 'Any time', seconds: 0),
  (id: 'day', label: 'Today', seconds: 86400),
  (id: 'week', label: '7 days', seconds: 7 * 86400),
  (id: 'month', label: '30 days', seconds: 30 * 86400),
  (id: 'year', label: 'This year', seconds: 365 * 86400),
];

const List<String> _kMonths = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _twoDigits(int n) => n < 10 ? '0$n' : '$n';

String _formatShortDate(int unixSeconds) {
  if (unixSeconds <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
  final now = DateTime.now();
  if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
    return '${_twoDigits(dt.hour)}:${_twoDigits(dt.minute)}';
  }
  final month = _kMonths[dt.month - 1];
  if (dt.year == now.year) {
    return '$month ${dt.day}';
  }
  return '$month ${dt.day}, ${dt.year}';
}

String _mediaBadgeLabel(String mediaType) {
  switch (mediaType.trim().toLowerCase()) {
    case 'photo':
    case 'photos':
      return 'Photo';
    case 'video':
    case 'videos':
      return 'Video';
    case 'file':
    case 'files':
    case 'document':
      return 'File';
    case 'link':
    case 'links':
    case 'webpage':
      return 'Link';
    case 'music':
    case 'audio':
      return 'Audio';
    case 'voice':
      return 'Voice';
    case 'round':
    case 'video_note':
      return 'Video Note';
    case 'gif':
    case 'animation':
      return 'GIF';
    case 'sticker':
    case 'sticker_webp':
    case 'sticker_tgs':
    case 'sticker_webm':
      return 'Sticker';
    case 'poll':
      return 'Poll';
    default:
      final cleaned = mediaType.trim();
      if (cleaned.isEmpty || cleaned == 'none') {
        return '';
      }
      return cleaned[0].toUpperCase() + cleaned.substring(1);
  }
}

Future<void> showGlobalSearchModal(
  BuildContext context,
  ChatStore store, {
  String initialQuery = '',
  String initialTab = 'chats',
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _GlobalSearchDialog(
      store: store,
      initialQuery: initialQuery,
      initialTab: initialTab,
    ),
  );
}

class _GlobalSearchDialog extends StatefulWidget {
  const _GlobalSearchDialog({
    required this.store,
    required this.initialQuery,
    required this.initialTab,
  });

  final ChatStore store;
  final String initialQuery;
  final String initialTab;

  @override
  State<_GlobalSearchDialog> createState() => _GlobalSearchDialogState();
}

class _GlobalSearchDialogState extends State<_GlobalSearchDialog> {
  late final TextEditingController _controller;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _senderChipKey = GlobalKey();
  final GlobalKey _dateChipKey = GlobalKey();
  late String _tab;
  String _senderFilter = '';
  String _datePresetId = 'any';
  Timer? _debounceTimer;

  bool get _isPeerTab =>
      _tab == 'chats' || _tab == 'channels' || _tab == 'apps';

  String _backendTabFor(String tab) {
    switch (tab) {
      case 'channels':
      case 'apps':
      case 'posts':
      case 'photos':
      case 'videos':
      case 'media':
      case 'links':
      case 'files':
      case 'music':
      case 'voice':
        return tab;
      case 'downloads':
        return 'files';
      default:
        return 'all';
    }
  }

  String _normalizeInitialTab(String raw) {
    if (_kSearchTabs.any((t) => t.id == raw)) {
      return raw;
    }
    if (raw == 'all') return 'chats';
    return 'chats';
  }

  @override
  void initState() {
    super.initState();
    _tab = _normalizeInitialTab(widget.initialTab);
    _controller = TextEditingController(text: widget.initialQuery);
    _scrollController.addListener(_onScroll);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _dispatchSearch(_controller.text);
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_isPeerTab || !_scrollController.hasClients) {
      return;
    }
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 160 &&
        widget.store.globalSearchHasMore &&
        !widget.store.globalSearchLoading) {
      widget.store.globalSearchTabbed(
        _backendTabFor(_tab),
        _controller.text,
        loadMore: true,
      );
    }
  }

  void _dispatchSearch(String text) {
    final trimmed = text.trim();
    if (_tab == 'downloads') {
      widget.store.loadDownloads();
      if (trimmed.length >= 2) {
        widget.store.globalSearchTabbed('files', trimmed);
      } else {
        widget.store.clearGlobalSearchTabbed();
      }
      return;
    }
    if (_isPeerTab) {
      if (trimmed.isNotEmpty) {
        widget.store.searchGlobalDebounced(trimmed);
      }
      if ((_tab == 'chats' || _tab == 'channels' || _tab == 'apps') &&
          trimmed.isNotEmpty) {
        widget.store.globalSearchTabbed(_backendTabFor(_tab), trimmed);
      } else {
        widget.store.clearGlobalSearchTabbed();
      }
      return;
    }
    if (_tab == 'posts' && trimmed.isEmpty) {
      widget.store.clearGlobalSearchTabbed();
      return;
    }
    widget.store.globalSearchTabbed(_backendTabFor(_tab), trimmed);
  }

  void _onQueryChanged(String text) {
    setState(() {});
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) {
        return;
      }
      _dispatchSearch(text);
    });
  }

  void _onSubmitted(String text) {
    _debounceTimer?.cancel();
    _dispatchSearch(text);
  }

  void _selectTab(String nextTab) {
    if (_tab == nextTab) {
      return;
    }
    _debounceTimer?.cancel();
    setState(() {
      _tab = nextTab;
      if (_isPeerTab) {
        _senderFilter = '';
      }
    });
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    _dispatchSearch(_controller.text);
  }

  void _clearQuery() {
    _debounceTimer?.cancel();
    _controller.clear();
    setState(() {});
    _dispatchSearch('');
  }

  String _activeTabIcon() {
    for (final t in _kSearchTabs) {
      if (t.id == _tab) {
        return t.icon;
      }
    }
    return 'search';
  }

  ({String id, String label, int seconds}) get _activeDatePreset {
    for (final p in _kDatePresets) {
      if (p.id == _datePresetId) return p;
    }
    return _kDatePresets.first;
  }

  int _dateMinUnix() {
    final secs = _activeDatePreset.seconds;
    if (secs <= 0) return 0;
    return (DateTime.now().millisecondsSinceEpoch ~/ 1000) - secs;
  }

  Future<void> _openSenderMenu(ChatStore store) async {
    final box =
        _senderChipKey.currentContext?.findRenderObject() as RenderBox?;
    final anchor = box != null
        ? box.localToGlobal(Offset(0, box.size.height + 6))
        : const Offset(120, 180);
    final senders = <String>{};
    for (final item in store.globalSearchTabbedItems) {
      final s = item.senderName.trim();
      if (s.isNotEmpty) senders.add(s);
    }
    for (final d in store.dialogs.take(20)) {
      final s = d.title.trim();
      if (s.isNotEmpty && senders.length < 18) senders.add(s);
    }
    final options = <({String value, String label, bool selected, String? icon})>[
      (
        value: '',
        label: 'Anyone',
        selected: _senderFilter.isEmpty,
        icon: 'profile',
      ),
      for (final name in senders)
        (
          value: name,
          label: name,
          selected: _senderFilter == name,
          icon: null,
        ),
    ];
    final cfg = store.config;
    final choice = await showExteraGlassMenu<String>(
      context: context,
      anchorGlobal: anchor,
      palette: store.palette,
      surfaceStyle: cfg.glassSurfaceStyle,
      outlineStyle: cfg.glassOutlineStyle,
      menuStyle: cfg.messageMenuStyle,
      fontFamily: ExteraTypography.fontFamily(cfg.fontMode),
      width: 220,
      options: options,
    );
    if (!mounted || choice == null) return;
    setState(() => _senderFilter = choice);
  }

  Future<void> _openDateMenu(ChatStore store) async {
    final box = _dateChipKey.currentContext?.findRenderObject() as RenderBox?;
    final anchor = box != null
        ? box.localToGlobal(Offset(0, box.size.height + 6))
        : const Offset(240, 180);
    final cfg = store.config;
    final choice = await showExteraGlassMenu<String>(
      context: context,
      anchorGlobal: anchor,
      palette: store.palette,
      surfaceStyle: cfg.glassSurfaceStyle,
      outlineStyle: cfg.glassOutlineStyle,
      menuStyle: cfg.messageMenuStyle,
      fontFamily: ExteraTypography.fontFamily(cfg.fontMode),
      width: 170,
      options: <({String value, String label, bool selected, String? icon})>[
        for (final preset in _kDatePresets)
          (
            value: preset.id,
            label: preset.label,
            selected: _datePresetId == preset.id,
            icon: 'history',
          ),
      ],
    );
    if (!mounted || choice == null) return;
    setState(() => _datePresetId = choice);
  }

  List<GlobalSearchMessageItem> _applyFilters(
    ChatStore store,
    List<GlobalSearchMessageItem> raw,
  ) {
    final minDate = _dateMinUnix();
    return raw.where((item) {
      if (minDate > 0 && item.date > 0 && item.date < minDate) {
        return false;
      }
      if (_senderFilter.isNotEmpty &&
          item.senderName.toLowerCase() != _senderFilter.toLowerCase() &&
          item.peerTitle.toLowerCase() != _senderFilter.toLowerCase()) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  Widget _buildRecentPeersStrip(
    ChatStore store,
    ExteraPalette p,
    String fontFamily,
    double avatarCorners,
  ) {
    final peers = store.dialogs.where((d) => !d.isArchived).take(14).toList();
    if (peers.isEmpty) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
        itemCount: peers.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final d = peers[idx];
          final isSaved = d.isSelf ||
              (d.peerId != 0 &&
                  store.session.selfId != 0 &&
                  d.peerId == store.session.selfId);
          final label = isSaved ? 'Saved' : d.title.split(' ').first;
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openSearchTarget(
                context,
                store,
                peerId: d.peerId,
                itemIsForum: d.isForum,
              ),
              child: SizedBox(
                width: 56,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (isSaved)
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: p.accent,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const SolarIcon(
                          'saved',
                          size: 21,
                          color: Colors.white,
                        ),
                      )
                    else
                      PeerAvatar(
                        size: 42,
                        colorIndex: d.colorIndex,
                        initials: d.initials,
                        store: store,
                        peerId: d.peerId,
                        hasAvatar: d.hasAvatar,
                        avatarCorners: avatarCorners,
                      ),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 10.8,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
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
  }

  Widget _buildFilterRow(ChatStore store, ExteraPalette p, String fontFamily) {
    if (_isPeerTab) {
      return const SizedBox.shrink();
    }
    final hasAnyFilter = _senderFilter.isNotEmpty || _datePresetId != 'any';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            _FilterChipBtn(
              key: _senderChipKey,
              palette: p,
              fontFamily: fontFamily,
              icon: 'profile',
              label: _senderFilter.isEmpty
                  ? 'Sender: Anyone'
                  : 'From: $_senderFilter',
              active: _senderFilter.isNotEmpty,
              onTap: () => _openSenderMenu(store),
            ),
            const SizedBox(width: 6),
            _FilterChipBtn(
              key: _dateChipKey,
              palette: p,
              fontFamily: fontFamily,
              icon: 'history',
              label: _activeDatePreset.label,
              active: _datePresetId != 'any',
              onTap: () => _openDateMenu(store),
            ),
            if (hasAnyFilter) ...<Widget>[
              const SizedBox(width: 6),
              _FilterChipBtn(
                palette: p,
                fontFamily: fontFamily,
                icon: 'clear',
                label: 'Reset',
                active: false,
                onTap: () => setState(() {
                  _senderFilter = '';
                  _datePresetId = 'any';
                }),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _isPeerForum(ChatStore store, int peerId, {bool itemIsForum = false}) {
    if (itemIsForum) {
      return true;
    }
    for (final d in store.dialogs) {
      if (d.peerId == peerId) {
        return d.isForum;
      }
    }
    for (final g in store.globalSearchResults) {
      if (g.peerId == peerId) {
        return g.isForum;
      }
    }
    final profile = store.profileFor(peerId);
    if (profile != null && profile.peerId == peerId) {
      return profile.isForum;
    }
    return false;
  }

  void _openSearchTarget(
    BuildContext context,
    ChatStore store, {
    required int peerId,
    int msgId = 0,
    bool itemIsForum = false,
  }) {
    if (peerId == 0) {
      return;
    }
    final isForum = _isPeerForum(store, peerId, itemIsForum: itemIsForum);
    if (msgId != 0) {
      if (isForum) {
        store.openForumPane(peerId);
      }
      store.jumpToMessage(peerId, msgId);
    } else if (isForum) {
      store.openForumPane(peerId);
    } else {
      store.closeForumPane();
      store.openChat(peerId);
    }
    Navigator.of(context).pop();
  }

  Widget _buildTabBar(ExteraPalette p, String fontFamily) {
    final pillItems = _kSearchTabs
        .map(
          (t) => ExteraPillTabItem<String>(
            value: t.id,
            label: t.label,
          ),
        )
        .toList(growable: false);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: SizedBox(
        width: 820,
        child: ExteraSlidingPillBar<String>(
          items: pillItems,
          selected: _tab,
          onSelected: _selectTab,
          pillColor: p.accentSoft,
          backgroundColor: p.searchBg.withValues(alpha: 0.6),
          activeTextColor: p.accent,
          inactiveTextColor: p.textSecondary,
          height: 34,
          borderRadius: 12,
          fontFamily: fontFamily,
        ),
      ),
    );
  }

  Widget _buildEmptyOrStatus({
    required ExteraPalette p,
    required String fontFamily,
    required String icon,
    required String message,
    Color? iconColor,
    Color? textColor,
    Widget? action,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: p.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Center(
                child: SolarIcon(
                  icon,
                  size: 23,
                  color: iconColor ?? p.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textColor ?? p.textSecondary,
                fontSize: 13.4,
                height: 1.35,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            if (action != null) ...<Widget>[
              const SizedBox(height: 14),
              action,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPeerResults(
    ChatStore store,
    ExteraPalette p,
    String fontFamily,
    double avatarCorners,
    double cardRadius,
  ) {
    final query = _controller.text.trim().toLowerCase();
    bool matchesKind(String kind) {
      switch (_tab) {
        case 'channels':
          return kind == 'channel';
        case 'apps':
          return kind == 'bot';
        default:
          return true;
      }
    }

    final seen = <int>{};
    final peers = <({
      int peerId,
      String title,
      String subtitle,
      String peerKind,
      int colorIndex,
      String initials,
      bool hasAvatar,
      bool isVerified,
      bool isForum,
      bool isSelf,
    })>[];

    for (final d in store.dialogs) {
      if (!matchesKind(d.peerKind)) continue;
      final isSaved = d.isSelf ||
          (d.peerId != 0 &&
              store.session.selfId != 0 &&
              d.peerId == store.session.selfId);
      final title = isSaved ? 'Saved Messages' : d.title;
      if (query.isNotEmpty && !title.toLowerCase().contains(query)) continue;
      if (seen.add(d.peerId)) {
        peers.add((
          peerId: d.peerId,
          title: title,
          subtitle: d.peerKind == 'channel'
              ? 'Channel'
              : (d.peerKind == 'bot'
                  ? 'Mini App / Bot'
                  : (d.lastPreview.isNotEmpty ? d.lastPreview : 'Chat')),
          peerKind: d.peerKind,
          colorIndex: d.colorIndex,
          initials: d.initials,
          hasAvatar: d.hasAvatar,
          isVerified: d.isVerified,
          isForum: d.isForum,
          isSelf: isSaved,
        ));
      }
    }
    if (query.isNotEmpty) {
      for (final g in store.globalSearchResults) {
        if (!matchesKind(g.peerKind)) continue;
        final isSaved = g.isSelf ||
            (g.peerId != 0 &&
                store.session.selfId != 0 &&
                g.peerId == store.session.selfId);
        if (seen.add(g.peerId)) {
          peers.add((
            peerId: g.peerId,
            title: isSaved ? 'Saved Messages' : g.title,
            subtitle: g.username.isNotEmpty ? '@${g.username}' : g.peerKind,
            peerKind: g.peerKind,
            colorIndex: g.colorIndex,
            initials: g.initials,
            hasAvatar: g.hasAvatar,
            isVerified: g.isVerified,
            isForum: g.isForum,
            isSelf: isSaved,
          ));
        }
      }
      if (_tab == 'channels' || _tab == 'apps') {
        for (final item in store.globalSearchTabbedItems) {
          if (item.peerId != 0 && seen.add(item.peerId)) {
            final isSaved = item.isSelf ||
                (store.session.selfId != 0 &&
                    item.peerId == store.session.selfId);
            peers.add((
              peerId: item.peerId,
              title: isSaved ? 'Saved Messages' : item.peerTitle,
              subtitle: item.senderName.isNotEmpty
                  ? item.senderName
                  : (_tab == 'apps' ? 'Mini App / Bot' : 'Channel'),
              peerKind: _tab == 'apps' ? 'bot' : 'channel',
              colorIndex: item.colorIndex,
              initials: item.initials,
              hasAvatar: item.hasAvatar,
              isVerified: false,
              isForum: item.isForum,
              isSelf: isSaved,
            ));
          }
        }
      }
    }

    final msgItems = _tab == 'chats' && query.isNotEmpty
        ? _applyFilters(store, store.globalSearchTabbedItems)
        : const <GlobalSearchMessageItem>[];

    if (peers.isEmpty && msgItems.isEmpty) {
      return _buildEmptyOrStatus(
        p: p,
        fontFamily: fontFamily,
        icon: _activeTabIcon(),
        message: query.isEmpty
            ? 'No matching ${_tab == 'apps' ? 'apps or bots' : _tab}'
            : 'No results found',
      );
    }

    final dividerColor = p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Container(
        decoration: BoxDecoration(
          color: p.settingsCard,
          borderRadius: BorderRadius.circular(cardRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListView(
          controller: _scrollController,
          padding: EdgeInsets.zero,
          children: <Widget>[
            for (var i = 0; i < peers.length; i++) ...<Widget>[
              _PeerSearchRow(
                store: store,
                palette: p,
                fontFamily: fontFamily,
                peerId: peers[i].peerId,
                title: peers[i].title,
                subtitle: peers[i].subtitle,
                query: _controller.text.trim(),
                colorIndex: peers[i].colorIndex,
                initials: peers[i].initials,
                hasAvatar: peers[i].hasAvatar,
                isVerified: peers[i].isVerified,
                isSelf: peers[i].isSelf,
                avatarCorners: avatarCorners,
                onTap: () => _openSearchTarget(
                  context,
                  store,
                  peerId: peers[i].peerId,
                  itemIsForum: peers[i].isForum,
                ),
              ),
              if (i < peers.length - 1 || msgItems.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 64),
                  child: ColoredBox(
                    color: dividerColor,
                    child: const SizedBox(width: double.infinity, height: 0.75),
                  ),
                ),
            ],
            if (msgItems.isNotEmpty) ...<Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                child: Text(
                  'Messages',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              for (var i = 0; i < msgItems.length; i++) ...<Widget>[
                _GlobalSearchResultRow(
                  store: store,
                  palette: p,
                  fontFamily: fontFamily,
                  item: msgItems[i],
                  query: _controller.text.trim(),
                  avatarCorners: avatarCorners,
                  onTap: () => _openSearchTarget(
                    context,
                    store,
                    peerId: msgItems[i].peerId,
                    msgId: msgItems[i].msgId,
                    itemIsForum: msgItems[i].isForum,
                  ),
                ),
                if (i < msgItems.length - 1)
                  Padding(
                    padding: const EdgeInsets.only(left: 64),
                    child: ColoredBox(
                      color: dividerColor,
                      child:
                          const SizedBox(width: double.infinity, height: 0.75),
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMediaGrid(
    ChatStore store,
    ExteraPalette p,
    String fontFamily,
    List<GlobalSearchMessageItem> items,
    bool hasMore,
    bool loading,
    double cardRadius,
    bool useM3Loader,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Container(
        decoration: BoxDecoration(
          color: p.settingsCard,
          borderRadius: BorderRadius.circular(cardRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomScrollView(
          controller: _scrollController,
          slivers: <Widget>[
            SliverPadding(
              padding: const EdgeInsets.all(10),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = items[index];
                    final isVideo = item.mediaType.toLowerCase().contains('video');
                    final listenable = isVideo
                        ? store.docThumbNotifier(item.peerId, item.msgId)
                        : store.photoNotifier(item.peerId, item.msgId);
                    return MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _openSearchTarget(
                          context,
                          store,
                          peerId: item.peerId,
                          msgId: item.msgId,
                          itemIsForum: item.isForum,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              ValueListenableBuilder<int>(
                                valueListenable: listenable,
                                builder: (_, __, ___) {
                                  final bytes = isVideo
                                      ? store.docThumbFor(
                                          item.peerId,
                                          item.msgId,
                                        )
                                      : store.photoFor(
                                          item.peerId,
                                          item.msgId,
                                        );
                                  if (bytes != null) {
                                    return Image.memory(
                                      bytes,
                                      fit: BoxFit.cover,
                                      cacheWidth: 220,
                                      gaplessPlayback: true,
                                    );
                                  }
                                  return ColoredBox(
                                    color: p.hoverRow,
                                    child: Center(
                                      child: SolarIcon(
                                        isVideo ? 'video' : 'photo',
                                        size: 22,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                  );
                                },
                              ),
                              if (isVideo)
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xAA000000),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const SolarIcon(
                                      'video',
                                      size: 11,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.fromLTRB(
                                    6,
                                    14,
                                    6,
                                    4,
                                  ),
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: <Color>[
                                        Color(0x00000000),
                                        Color(0xAA000000),
                                      ],
                                    ),
                                  ),
                                  child: Text(
                                    item.peerTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.2,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                  childCount: items.length,
                ),
              ),
            ),
            if (hasMore || loading)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: hasMore
                      ? ExteraTonalButton(
                          palette: p,
                          fontFamily: fontFamily,
                          label: loading ? 'Loading...' : 'Load More',
                          height: 36,
                          onTap: loading
                              ? null
                              : () => store.globalSearchTabbed(
                                    _backendTabFor(_tab),
                                    _controller.text,
                                    loadMore: true,
                                  ),
                        )
                      : Center(
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 22,
                            enabled: useM3Loader,
                          ),
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildResults(
    ChatStore store,
    ExteraPalette p,
    String fontFamily,
    double avatarCorners,
    double cardRadius,
    bool useM3Loader,
  ) {
    if (_isPeerTab) {
      return _buildPeerResults(store, p, fontFamily, avatarCorners, cardRadius);
    }

    if (_tab == 'downloads') {
      final q = _controller.text.trim().toLowerCase();
      final downloads = store.downloads.where((d) {
        if (q.isEmpty) return true;
        return d.fileName.toLowerCase().contains(q) ||
            d.peerTitle.toLowerCase().contains(q);
      }).toList(growable: false);
      if (downloads.isEmpty && store.globalSearchTabbedItems.isEmpty) {
        return _buildEmptyOrStatus(
          p: p,
          fontFamily: fontFamily,
          icon: 'download',
          message: 'No active or completed downloads',
        );
      }
      if (downloads.isNotEmpty) {
        final dividerColor = p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72);
        final tabbedMatches = q.length >= 2
            ? _applyFilters(store, store.globalSearchTabbedItems)
            : const <GlobalSearchMessageItem>[];
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: ListView(
            controller: _scrollController,
            padding: EdgeInsets.zero,
            children: <Widget>[
              Container(
                decoration: BoxDecoration(
                  color: p.settingsCard,
                  borderRadius: BorderRadius.circular(cardRadius),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                      child: Row(
                        children: <Widget>[
                          Text(
                            'Downloads',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 11.8,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                          const Spacer(),
                          if (downloads.any((d) => d.done))
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () =>
                                    store.loadDownloads(clearFinished: true),
                                child: Text(
                                  'Clear Finished',
                                  style: TextStyle(
                                    color: p.accent,
                                    fontSize: 12.0,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    for (var i = 0; i < downloads.length; i++) ...<Widget>[
                      MouseRegion(
                        cursor: downloads[i].peerId != 0
                            ? SystemMouseCursors.click
                            : SystemMouseCursors.basic,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: downloads[i].peerId == 0
                              ? null
                              : () => _openSearchTarget(
                                    context,
                                    store,
                                    peerId: downloads[i].peerId,
                                    msgId: downloads[i].msgId,
                                  ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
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
                                      downloads[i].done ? 'file' : 'download',
                                      size: 17,
                                      color: p.accent,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Text(
                                        downloads[i].fileName,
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
                                      if (downloads[i].peerTitle.isNotEmpty)
                                        Text(
                                          downloads[i].peerTitle,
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
                      ),
                      if (i < downloads.length - 1)
                        Padding(
                          padding: const EdgeInsets.only(left: 58),
                          child: ColoredBox(
                            color: dividerColor,
                            child: const SizedBox(
                              width: double.infinity,
                              height: 0.75,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              if (tabbedMatches.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: p.settingsCard,
                    borderRadius: BorderRadius.circular(cardRadius),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                        child: Text(
                          'Files in Chats',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      for (var i = 0;
                          i < tabbedMatches.length;
                          i++) ...<Widget>[
                        _GlobalSearchResultRow(
                          store: store,
                          palette: p,
                          fontFamily: fontFamily,
                          item: tabbedMatches[i],
                          query: _controller.text.trim(),
                          avatarCorners: avatarCorners,
                          onTap: () => _openSearchTarget(
                            context,
                            store,
                            peerId: tabbedMatches[i].peerId,
                            msgId: tabbedMatches[i].msgId,
                            itemIsForum: tabbedMatches[i].isForum,
                          ),
                        ),
                        if (i < tabbedMatches.length - 1)
                          Padding(
                            padding: const EdgeInsets.only(left: 64),
                            child: ColoredBox(
                              color: dividerColor,
                              child: const SizedBox(
                                width: double.infinity,
                                height: 0.75,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      }
    }

    final rawItems = store.globalSearchTabbedItems;
    final items = _applyFilters(store, rawItems);
    final loading = store.globalSearchLoading;
    final hasMore = store.globalSearchHasMore;
    final error = store.globalSearchError.trim();

    if (loading && rawItems.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExteraM3Loader(
              color: p.accent,
              size: 30,
              enabled: useM3Loader,
            ),
            const SizedBox(height: 12),
            Text(
              'Searching...',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 13.0,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      );
    }

    if (error.isNotEmpty && rawItems.isEmpty) {
      return _buildEmptyOrStatus(
        p: p,
        fontFamily: fontFamily,
        icon: 'info',
        iconColor: p.danger,
        textColor: p.danger,
        message: error,
        action: ExteraTonalButton(
          palette: p,
          fontFamily: fontFamily,
          label: 'Retry',
          expanded: false,
          height: 36,
          onTap: () => _dispatchSearch(_controller.text),
        ),
      );
    }

    if (items.isEmpty) {
      final isInitialPrompt =
          _tab == 'posts' && _controller.text.trim().isEmpty;
      return _buildEmptyOrStatus(
        p: p,
        fontFamily: fontFamily,
        icon: _activeTabIcon(),
        message: isInitialPrompt
            ? 'Type to search channel posts'
            : (rawItems.isNotEmpty
                ? 'No results match active filters'
                : 'No results found'),
      );
    }

    if (_tab == 'media') {
      return _buildMediaGrid(
        store,
        p,
        fontFamily,
        items,
        hasMore,
        loading,
        cardRadius,
        useM3Loader,
      );
    }

    final dividerColor = p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72);
    final showFooter = hasMore || loading || error.isNotEmpty;
    final totalCount = items.length + (showFooter ? 1 : 0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Container(
        decoration: BoxDecoration(
          color: p.settingsCard,
          borderRadius: BorderRadius.circular(cardRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListView.builder(
          controller: _scrollController,
          padding: EdgeInsets.zero,
          itemCount: totalCount,
          itemBuilder: (context, index) {
            if (index >= items.length) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (error.isNotEmpty) ...<Widget>[
                      Text(
                        error,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.danger,
                          fontSize: 12.4,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (hasMore)
                      ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        label: loading ? 'Loading...' : 'Load More',
                        height: 38,
                        onTap: loading
                            ? null
                            : () => store.globalSearchTabbed(
                                  _backendTabFor(_tab),
                                  _controller.text,
                                  loadMore: true,
                                ),
                      )
                    else if (loading)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 22,
                            enabled: useM3Loader,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }

            final item = items[index];
            final showDivider = index < items.length - 1;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _GlobalSearchResultRow(
                  store: store,
                  palette: p,
                  fontFamily: fontFamily,
                  item: item,
                  query: _controller.text.trim(),
                  avatarCorners: avatarCorners,
                  onTap: () => _openSearchTarget(
                    context,
                    store,
                    peerId: item.peerId,
                    msgId: item.msgId,
                    itemIsForum: item.isForum,
                  ),
                ),
                if (showDivider)
                  Padding(
                    padding: const EdgeInsets.only(left: 64),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final cfg = store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final cardRadius = cfg.sectionRadius.clamp(14.0, 22.0);

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          title: 'Global Search',
          fontFamily: fontFamily,
          width: 620,
          maxHeight: 680,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: ExteraTextField(
                  controller: _controller,
                  palette: p,
                  fontFamily: fontFamily,
                  prefixIcon: 'search',
                  hintText: 'Search messages',
                  autofocus: true,
                  onChanged: _onQueryChanged,
                  onSubmitted: _onSubmitted,
                  trailing: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _controller,
                    builder: (_, value, __) {
                      if (value.text.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _clearQuery,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: SolarIcon(
                              'close',
                              size: 15,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              _buildTabBar(p, fontFamily),
              const SizedBox(height: 8),
              if (_controller.text.trim().isEmpty)
                _buildRecentPeersStrip(store, p, fontFamily, cfg.avatarCorners),
              _buildFilterRow(store, p, fontFamily),
              Expanded(
                child: _buildResults(
                  store,
                  p,
                  fontFamily,
                  cfg.avatarCorners,
                  cardRadius,
                  cfg.newLoadingStyle,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

List<InlineSpan> _highlightQuerySpans(
  String text,
  String query,
  ExteraPalette p,
  TextStyle? baseStyle,
) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty || text.isEmpty) {
    return <InlineSpan>[TextSpan(text: text, style: baseStyle)];
  }
  final lower = text.toLowerCase();
  final spans = <InlineSpan>[];
  var start = 0;
  while (start < text.length) {
    final idx = lower.indexOf(needle, start);
    if (idx < 0) {
      spans.add(TextSpan(text: text.substring(start), style: baseStyle));
      break;
    }
    if (idx > start) {
      spans.add(TextSpan(text: text.substring(start, idx), style: baseStyle));
    }
    final end = idx + needle.length;
    spans.add(
      TextSpan(
        text: text.substring(idx, end),
        style: (baseStyle ?? const TextStyle()).copyWith(
          color: p.accent,
          backgroundColor: p.accentSoft,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    start = end;
  }
  return spans;
}

class _FilterChipBtn extends StatefulWidget {
  const _FilterChipBtn({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_FilterChipBtn> createState() => _FilterChipBtnState();
}

class _FilterChipBtnState extends State<_FilterChipBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.active
        ? p.accentSoft
        : (_hovered ? p.hoverRow : p.searchBg.withValues(alpha: 0.65));
    final fg = widget.active ? p.accent : p.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 12.5, color: fg),
              const SizedBox(width: 5),
              Text(
                widget.label,
                maxLines: 1,
                style: TextStyle(
                  color: widget.active ? p.accent : p.textPrimary,
                  fontSize: 11.8,
                  fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PeerSearchRow extends StatefulWidget {
  const _PeerSearchRow({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.peerId,
    required this.title,
    required this.subtitle,
    required this.query,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    required this.isVerified,
    this.isSelf = false,
    required this.avatarCorners,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final int peerId;
  final String title;
  final String subtitle;
  final String query;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final bool isVerified;
  final bool isSelf;
  final double avatarCorners;
  final VoidCallback onTap;

  @override
  State<_PeerSearchRow> createState() => _PeerSearchRowState();
}

class _PeerSearchRowState extends State<_PeerSearchRow> {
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: <Widget>[
              if (widget.isSelf)
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: p.accent,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const SolarIcon(
                    'saved',
                    size: 19,
                    color: Colors.white,
                  ),
                )
              else
                PeerAvatar(
                  size: 38,
                  colorIndex: widget.colorIndex,
                  initials: widget.initials,
                  store: widget.store,
                  peerId: widget.peerId,
                  hasAvatar: widget.hasAvatar,
                  avatarCorners: widget.avatarCorners,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: _highlightQuerySpans(
                                widget.title,
                                widget.query,
                                p,
                                TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 14.0,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.isVerified) ...<Widget>[
                          const SizedBox(width: 4),
                          SolarIcon('verified', size: 13.5, color: p.accent),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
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
  }
}

class _GlobalSearchResultRow extends StatefulWidget {
  const _GlobalSearchResultRow({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.item,
    required this.query,
    required this.avatarCorners,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String fontFamily;
  final GlobalSearchMessageItem item;
  final String query;
  final double avatarCorners;
  final VoidCallback onTap;

  @override
  State<_GlobalSearchResultRow> createState() => _GlobalSearchResultRowState();
}

class _GlobalSearchResultRowState extends State<_GlobalSearchResultRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final dateStr = _formatShortDate(item.date);
    final badge = _mediaBadgeLabel(item.mediaType);
    final snippet = item.text.replaceAll('\n', ' ').trim();
    final showSender =
        item.senderName.isNotEmpty && item.senderName != item.peerTitle;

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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: PeerAvatar(
                  size: 38,
                  colorIndex: item.colorIndex,
                  initials: item.initials,
                  store: widget.store,
                  peerId: item.peerId,
                  hasAvatar: item.hasAvatar,
                  avatarCorners: widget.avatarCorners,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            item.peerTitle.isNotEmpty
                                ? item.peerTitle
                                : 'Chat ${item.peerId}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 14.0,
                              fontWeight: FontWeight.w500,
                              height: 1.25,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (badge.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: p.accentSoft,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              badge,
                              maxLines: 1,
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 11.0,
                                fontWeight: FontWeight.w500,
                                height: 1.2,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                        if (dateStr.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 8),
                          Text(
                            dateStr,
                            maxLines: 1,
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 11.8,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          if (showSender)
                            TextSpan(
                              text: '${item.senderName}: ',
                              style: TextStyle(
                                color: p.accent,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ..._highlightQuerySpans(
                            snippet.isNotEmpty
                                ? snippet
                                : (badge.isNotEmpty ? badge : 'Message'),
                            widget.query,
                            p,
                            null,
                          ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.8,
                        height: 1.32,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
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
  }
}
