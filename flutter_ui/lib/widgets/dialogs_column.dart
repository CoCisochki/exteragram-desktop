import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'animated_custom_emoji.dart';
import 'apple_emoji_atlas.dart';
import 'csd_window_frame.dart';
import 'extera_m3_controls.dart';
import 'extera_settings_modal.dart';
import 'forum_topics_pane.dart';
import 'glass_surface.dart';
import 'global_search_modal.dart';
import 'peer_avatar.dart';
import 'peer_badges_row.dart';
import 'profile_modal.dart';
import 'settings/settings_routes.dart';
import 'smooth_scroll.dart';
import 'solar_icon.dart';
import 'stories_rail.dart';

class DialogsColumn extends StatefulWidget {
  const DialogsColumn({
    super.key,
    required this.store,
    this.width = 310.0,
    this.showMenuButton = false,
  });

  final ChatStore store;
  final double width;
  final bool showMenuButton;

  @override
  State<DialogsColumn> createState() => _DialogsColumnState();
}

class _DialogsColumnState extends State<DialogsColumn> {
  static const List<({String id, String label})> _kInColSearchTabs =
      <({String id, String label})>[
    (id: 'all', label: 'Chats'),
    (id: 'channels', label: 'Channels'),
    (id: 'apps', label: 'Apps'),
    (id: 'posts', label: 'Posts'),
    (id: 'photos', label: 'Photos'),
    (id: 'videos', label: 'Videos'),
    (id: 'media', label: 'Media'),
    (id: 'files', label: 'Files'),
    (id: 'links', label: 'Links'),
    (id: 'music', label: 'Music'),
    (id: 'voice', label: 'Voice'),
    (id: 'downloads', label: 'Downloads'),
  ];

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final ScrollController _searchScrollController = ScrollController();
  final ScrollController _tabSearchScrollController = ScrollController();
  DateTime _lastLoadMoreAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _tabSearchTimer;
  bool _searchActive = false;
  String _searchTab = 'all';
  bool _archiveBannerCollapsed = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _searchFocus.addListener(_onSearchFocusChanged);
    widget.store.focusDialogsSearchTick.addListener(_onFocusDialogsSearchTick);
    widget.store.clearDialogSearchTick.addListener(_onClearDialogSearchTick);
    widget.store.openSearchQueryNotifier.addListener(_onOpenSearchQuery);
  }

  @override
  void didUpdateWidget(covariant DialogsColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.focusDialogsSearchTick
          .removeListener(_onFocusDialogsSearchTick);
      oldWidget.store.clearDialogSearchTick
          .removeListener(_onClearDialogSearchTick);
      oldWidget.store.openSearchQueryNotifier.removeListener(_onOpenSearchQuery);
      widget.store.focusDialogsSearchTick.addListener(_onFocusDialogsSearchTick);
      widget.store.clearDialogSearchTick.addListener(_onClearDialogSearchTick);
      widget.store.openSearchQueryNotifier.addListener(_onOpenSearchQuery);
    }
  }

  @override
  void dispose() {
    widget.store.focusDialogsSearchTick
        .removeListener(_onFocusDialogsSearchTick);
    widget.store.clearDialogSearchTick.removeListener(_onClearDialogSearchTick);
    widget.store.openSearchQueryNotifier.removeListener(_onOpenSearchQuery);
    _tabSearchTimer?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchScrollController.dispose();
    _tabSearchScrollController.dispose();
    _searchFocus.removeListener(_onSearchFocusChanged);
    _searchFocus.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchFocusChanged() {
    if (!mounted) {
      return;
    }
    if (_searchFocus.hasFocus && !_searchActive) {
      setState(() => _searchActive = true);
    }
  }

  void _onFocusDialogsSearchTick() {
    if (!mounted) {
      return;
    }
    if (widget.width < 110.0) {
      widget.store.updateConfig((c) => c.copyWith(dialogsWidth: 310.0));
    }
    final storeQuery = widget.store.dialogSearch;
    if (storeQuery.isNotEmpty && _searchController.text != storeQuery) {
      _searchController.value = TextEditingValue(
        text: storeQuery,
        selection: TextSelection.collapsed(offset: storeQuery.length),
      );
    }
    if (!_searchActive) {
      setState(() => _searchActive = true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchFocus.requestFocus();
      }
    });
  }

  void _onOpenSearchQuery() {
    if (!mounted) {
      return;
    }
    final q = widget.store.openSearchQueryNotifier.value.query;
    if (widget.width < 110.0) {
      widget.store.updateConfig((c) => c.copyWith(dialogsWidth: 310.0));
    }
    _searchController.value = TextEditingValue(
      text: q,
      selection: TextSelection.collapsed(offset: q.length),
    );
    setState(() => _searchActive = true);
    _scheduleTabbedSearch(_searchTab, q);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchFocus.requestFocus();
      }
    });
  }

  void _onClearDialogSearchTick() {
    if (mounted) {
      _exitSearch();
    }
  }

  void _exitSearch() {
    _tabSearchTimer?.cancel();
    _searchController.clear();
    _searchFocus.unfocus();
    widget.store.setDialogSearch('');
    widget.store.clearGlobalSearchTabbed();
    setState(() {
      _searchActive = false;
      _searchTab = 'all';
    });
  }

  void _onSearchTextChanged(String query) {
    widget.store.setDialogSearch(query);
    _scheduleTabbedSearch(_searchTab, query);
  }

  String _backendSearchTab(String tab) =>
      tab == 'downloads' ? 'files' : tab;

  void _selectSearchTab(String tab) {
    if (_searchTab == tab) {
      return;
    }
    setState(() => _searchTab = tab);
    _tabSearchTimer?.cancel();
    if (tab == 'downloads') {
      widget.store.loadDownloads();
    }
    final q = _searchController.text.trim();
    if (q.length >= 2 || tab == 'all') {
      widget.store.globalSearchTabbed(_backendSearchTab(tab), q);
    }
  }

  void _scheduleTabbedSearch(String tab, String query) {
    _tabSearchTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      widget.store.clearGlobalSearchTabbed();
      return;
    }
    _tabSearchTimer = Timer(const Duration(milliseconds: 280), () {
      if (mounted) {
        widget.store.globalSearchTabbed(_backendSearchTab(tab), trimmed);
      }
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients || widget.store.dialogSearch.isNotEmpty) {
      return;
    }
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 300) {
      final now = DateTime.now();
      if (now.difference(_lastLoadMoreAt).inMilliseconds >= 400) {
        _lastLoadMoreAt = now;
        widget.store.loadMoreDialogs();
      }
    }
  }

  String _resolveActionBarTitle(ChatStore store, ExteraConfig config) {
    final s = store.session;
    return switch (config.actionBarTitle) {
      ActionBarTitleMode.appName => 'exteraGram',
      ActionBarTitleMode.firstName => s.selfFirstName.trim().isNotEmpty
          ? s.selfFirstName.trim()
          : (s.selfName.trim().isNotEmpty
              ? s.selfName.trim().split(RegExp(r'\s+')).first
              : 'exteraGram'),
      ActionBarTitleMode.username => s.selfUsername.trim().isNotEmpty
          ? '@${s.selfUsername.trim().replaceFirst(RegExp(r'^@+'), '')}'
          : (s.selfFirstName.trim().isNotEmpty
              ? s.selfFirstName.trim()
              : 'exteraGram'),
      ActionBarTitleMode.chats => 'Chats',
    };
  }

  String _activeFilterTitle(ChatStore store) {
    for (final f in store.folders) {
      if (f.kind == store.activeFolderKind &&
          f.filterId == store.activeFilterId) {
        return f.title;
      }
    }
    return 'Folder';
  }

  String _activeFilterIcon(ChatStore store) {
    for (final f in store.folders) {
      if (f.kind == store.activeFolderKind &&
          f.filterId == store.activeFilterId) {
        if (f.icon == 'filter_setup' || f.icon == 'settings') {
          return 'settings';
        }
        if (f.icon.startsWith('filter_')) {
          return f.icon;
        }
        return 'filter_custom';
      }
    }
    return 'filter_custom';
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final config = store.config;
    final p = store.palette;
    final connState = store.session.connectionState;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final rowHeight = config.useThreeLinesLayout
        ? ExteraTokens.dialogRowThreeLineHeight
        : ExteraTokens.dialogRowTwoLineHeight;

    final isCompact = widget.width < 110.0 && store.activeForumPeerId == 0;
    final inSearchMode =
        !isCompact && (_searchActive || store.dialogSearch.trim().isNotEmpty);

    final showArchiveBanner = !inSearchMode && store.activeFolderKind == 1;
    final showFolderBanner = !inSearchMode &&
        store.activeFolderKind == 2 &&
        (widget.showMenuButton || store.dialogSearch.isNotEmpty);

    if (isCompact) {
      return _buildCompactColumn(
        store: store,
        config: config,
        palette: p,
        fontFamily: fontFamily,
      );
    }

    return SelectionContainer.disabled(
      child: Container(
        width: widget.width,
        decoration: BoxDecoration(
          color: p.windowBg,
          border: config.dividerStyle == DividerStyle.line
              ? Border(right: BorderSide(color: p.divider))
              : null,
        ),
        child: AnimatedSwitcher(
          duration: ExteraMotion.duration(
            context,
            const Duration(milliseconds: 180),
          ),
          switchInCurve: ExteraSprings.smooth,
          switchOutCurve: ExteraSprings.smooth,
          transitionBuilder: (child, animation) {
            final isForum = child.key is ValueKey<int>;
            return AnimatedBuilder(
              animation: animation,
              builder: (_, inner) {
                final t = animation.value;
                final dx = (1.0 - t) * (isForum ? 10.0 : -10.0);
                return Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(dx, 0),
                    child: inner,
                  ),
                );
              },
              child: child,
            );
          },
          child: store.activeForumPeerId != 0
              ? Row(
                  key: ValueKey<int>(store.activeForumPeerId),
                  children: <Widget>[
                    _ForumRecentChatsRail(
                      store: store,
                      palette: p,
                      config: config,
                      fontFamily: fontFamily,
                    ),
                    Expanded(
                      child: ForumTopicsPane(
                        store: store,
                        forumPeerId: store.activeForumPeerId,
                      ),
                    ),
                  ],
                )
              : Column(
                  key: const ValueKey<String>('dialogs_root'),
                  children: <Widget>[
            if (config.hideDialogsSearchBar && !inSearchMode)
              WindowDragArea(
                bridge: store.bridge,
                child: SizedBox(
                  height: ExteraTokens.topBarHeight,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      widget.showMenuButton ? 6 : 14,
                      0,
                      10,
                      0,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        Align(
                          alignment: config.centerTitle
                              ? Alignment.center
                              : Alignment.centerLeft,
                          child: Padding(
                            padding: EdgeInsets.only(
                              left: (!config.centerTitle && widget.showMenuButton)
                                  ? 42
                                  : 0,
                              right: 44,
                            ),
                            child: Text(
                              _resolveActionBarTitle(store, config),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 17.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.2,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ),
                        Row(
                          children: <Widget>[
                            if (widget.showMenuButton)
                              _HeaderIconButton(
                                tooltip: 'Menu',
                                icon: 'menu',
                                palette: p,
                                onTap: store.toggleDrawer,
                              ),
                            const Spacer(),
                            if (!inSearchMode &&
                            store.passcodeState.hasPasscode) ...<Widget>[
                          const SizedBox(width: 4),
                          _HeaderIconButton(
                            tooltip: 'Lock Telegram (Ctrl+L)',
                            icon: 'lock',
                            palette: p,
                            compact: true,
                            onTap: store.lockPasscode,
                          ),
                        ],
                        if (connState != 'connected') ...<Widget>[
                              _ConnectionStatusPill(
                                connectionState: connState,
                                palette: p,
                                fontFamily: fontFamily,
                              ),
                              const SizedBox(width: 6),
                            ],
                            _HeaderIconButton(
                              tooltip: 'Search',
                              icon: 'search',
                              palette: p,
                              compact: true,
                              onTap: _onFocusDialogsSearchTick,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              WindowDragArea(
                bridge: store.bridge,
                child: SizedBox(
                  height: ExteraTokens.topBarHeight,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      widget.showMenuButton ? 6 : 12,
                      0,
                      12,
                      0,
                    ),
                    child: Row(
                      children: <Widget>[
                        if (widget.showMenuButton) ...<Widget>[
                          _HeaderIconButton(
                            tooltip: 'Menu',
                            icon: 'menu',
                            palette: p,
                            onTap: store.toggleDrawer,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Focus(
                            onKeyEvent: (_, event) {
                              if (event is KeyDownEvent &&
                                  event.physicalKey ==
                                      PhysicalKeyboardKey.escape) {
                                _exitSearch();
                                return KeyEventResult.handled;
                              }
                              return KeyEventResult.ignored;
                            },
                            child: ExteraSearchBar(
                              controller: _searchController,
                              focusNode: _searchFocus,
                              palette: p,
                              hintText: (!inSearchMode &&
                                      config.actionBarTitle !=
                                          ActionBarTitleMode.appName)
                                  ? 'Search · ${_resolveActionBarTitle(store, config)}'
                                  : 'Search',
                              fontFamily: fontFamily,
                              onChanged: _onSearchTextChanged,
                              onClear: _exitSearch,
                            ),
                          ),
                        ),
                        if (inSearchMode) ...<Widget>[
                          const SizedBox(width: 4),
                          _HeaderIconButton(
                            tooltip: 'Open global search',
                            icon: 'external',
                            palette: p,
                            compact: true,
                            onTap: () => showGlobalSearchModal(
                              context,
                              store,
                              initialQuery: _searchController.text.trim(),
                              initialTab: _searchTab,
                            ),
                          ),
                          if (_searchController.text.isEmpty) ...<Widget>[
                            const SizedBox(width: 2),
                            _HeaderIconButton(
                              tooltip: 'Close search (Esc)',
                              icon: 'close',
                              palette: p,
                              compact: true,
                              onTap: _exitSearch,
                            ),
                          ],
                        ],
                        if (!inSearchMode &&
                            store.passcodeState.hasPasscode) ...<Widget>[
                          const SizedBox(width: 4),
                          _HeaderIconButton(
                            tooltip: 'Lock Telegram (Ctrl+L)',
                            icon: 'lock',
                            palette: p,
                            compact: true,
                            onTap: store.lockPasscode,
                          ),
                        ],
                        if (connState != 'connected') ...<Widget>[
                          const SizedBox(width: 8),
                          _ConnectionStatusPill(
                            connectionState: connState,
                            palette: p,
                            fontFamily: fontFamily,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            if (!inSearchMode && config.showStories) StoriesRail(store: store),
            AnimatedSize(
              duration: ExteraMotion.duration(
                context,
                ExteraSprings.smoothDuration,
              ),
              curve: ExteraSprings.smooth,
              alignment: Alignment.topCenter,
              child: showArchiveBanner
                  ? _FilterArchiveHeader(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'archive',
                      title: 'Archived Chats',
                      count: store.archiveUnreadCount,
                      disableRounding: config.disableNumberRounding,
                      leadingBack: true,
                      onAction: () => store.selectFolder(0, 0),
                    )
                  : (showFolderBanner
                      ? _FilterArchiveHeader(
                          palette: p,
                          fontFamily: fontFamily,
                          icon: _activeFilterIcon(store),
                          title: _activeFilterTitle(store),
                          count: 0,
                          disableRounding: config.disableNumberRounding,
                          leadingBack: false,
                          onAction: () => store.selectFolder(0, 0),
                        )
                      : const SizedBox(width: double.infinity, height: 0)),
            ),
            Expanded(
              child: inSearchMode
                  ? _buildInColumnSearch(
                      store: store,
                      config: config,
                      palette: p,
                      fontFamily: fontFamily,
                      rowHeight: rowHeight,
                    )
                  : _buildDialogList(
                      store: store,
                      config: config,
                      palette: p,
                      fontFamily: fontFamily,
                      rowHeight: rowHeight,
                    ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildCompactColumn({
    required ChatStore store,
    required ExteraConfig config,
    required ExteraPalette palette,
    required String fontFamily,
  }) {
    final dialogs = store.dialogs;
    return SelectionContainer.disabled(
      child: Container(
        width: widget.width.clamp(72.0, 109.9),
        decoration: BoxDecoration(
          color: palette.windowBg,
          border: config.dividerStyle == DividerStyle.line
              ? Border(right: BorderSide(color: palette.divider))
              : null,
        ),
        child: Column(
          children: <Widget>[
            WindowDragArea(
              bridge: store.bridge,
              child: SizedBox(
                height: ExteraTokens.topBarHeight,
                child: Center(
                  child: widget.showMenuButton
                      ? _HeaderIconButton(
                          tooltip: 'Menu',
                          icon: 'menu',
                          palette: palette,
                          compact: true,
                          onTap: store.toggleDrawer,
                        )
                      : _HeaderIconButton(
                          tooltip: 'Expand & search',
                          icon: 'search',
                          palette: palette,
                          compact: true,
                          onTap: store.requestFocusDialogsSearch,
                        ),
                ),
              ),
            ),
            Expanded(
              child: SmoothWheelScroll(
                controller: _scrollController,
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: dialogs.length,
                itemBuilder: (context, index) {
                  final d = dialogs[index];
                  final selected = d.peerId == store.activePeerId;
                  return _CompactDialogTile(
                    key: ValueKey<int>(d.peerId),
                    store: store,
                    dialog: d,
                    palette: palette,
                    config: config,
                    fontFamily: fontFamily,
                    selected: selected,
                    onTap: () {
                      if (d.isForum) {
                        store.openForumPane(d.peerId);
                      } else {
                        store.openChat(d.peerId);
                      }
                    },
                  );
                },
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInColumnSearch({
    required ChatStore store,
    required ExteraConfig config,
    required ExteraPalette palette,
    required String fontFamily,
    required double rowHeight,
  }) {
    final query = _searchController.text.trim();
    final p = palette;

    final tabsBar = SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        itemCount: _kInColSearchTabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          final tab = _kInColSearchTabs[index];
          final active = _searchTab == tab.id;
          return GestureDetector(
            onTap: () => _selectSearchTab(tab.id),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: active ? p.accent : p.searchBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  tab.label,
                  style: TextStyle(
                    color: active ? Colors.white : p.textSecondary,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    if (_searchTab != 'all') {
      final items = store.globalSearchTabbedItems;
      final dlFiltered = _searchTab == 'downloads'
          ? store.downloads.where((dl) {
              if (query.isEmpty) return true;
              final q = query.toLowerCase();
              return dl.fileName.toLowerCase().contains(q) ||
                  dl.peerTitle.toLowerCase().contains(q);
            }).toList(growable: false)
          : const <DownloadEntryItem>[];
      final localPeerFallback = (query.length < 2 &&
              (_searchTab == 'channels' || _searchTab == 'apps'))
          ? store.dialogs
              .where(
                (d) => _searchTab == 'channels'
                    ? d.peerKind == 'channel'
                    : d.peerKind == 'bot',
              )
              .map(
                (d) => GlobalSearchMessageItem(
                  peerId: d.peerId,
                  peerTitle: _isSelfPeer(d.peerId, d.isSelf, store)
                      ? 'Saved Messages'
                      : d.title,
                  senderName: d.peerKind == 'channel'
                      ? 'Channel'
                      : 'Mini App / Bot',
                  colorIndex: d.colorIndex,
                  initials: d.initials,
                  hasAvatar: d.hasAvatar,
                  msgId: 0,
                  date: 0,
                  text: d.lastPreview.isNotEmpty
                      ? d.lastPreview
                      : (d.peerKind == 'channel'
                          ? 'Channel'
                          : 'Mini App / Bot'),
                  mediaType: _searchTab == 'channels' ? 'channel' : 'app',
                  isForum: d.isForum,
                  isSelf: d.isSelf,
                ),
              )
              .toList(growable: false)
          : const <GlobalSearchMessageItem>[];
      final displayItems = localPeerFallback.isNotEmpty
          ? localPeerFallback
          : items;
      final needMoreChars = query.length < 2 &&
          _searchTab != 'downloads' &&
          localPeerFallback.isEmpty;

      return Column(
        children: <Widget>[
          tabsBar,
          Container(
            height: 0.75,
            color: p.divider.withValues(alpha: 0.5),
          ),
          if (_searchTab == 'downloads' && dlFiltered.isNotEmpty) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 10, 4),
              child: Row(
                children: <Widget>[
                  Text(
                    'DOWNLOADS (${dlFiltered.length})',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 11.0,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const Spacer(),
                  if (dlFiltered.any((dl) => dl.done))
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => store.loadDownloads(clearFinished: true),
                        child: Text(
                          'Clear Finished',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 190),
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                itemCount: dlFiltered.length,
                itemBuilder: (_, idx) {
                  final dl = dlFiltered[idx];
                  return MouseRegion(
                    cursor: dl.peerId != 0
                        ? SystemMouseCursors.click
                        : SystemMouseCursors.basic,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: dl.peerId == 0
                          ? null
                          : () {
                              if (dl.msgId != 0) {
                                store.jumpToMessage(dl.peerId, dl.msgId);
                              } else {
                                store.openChat(dl.peerId);
                              }
                              _exitSearch();
                            },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Row(
                          children: <Widget>[
                            SolarIcon(
                              dl.done ? 'file' : 'download',
                              size: 16,
                              color: p.accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                dl.fileName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.0,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Container(
              height: 0.75,
              color: p.divider.withValues(alpha: 0.45),
            ),
          ],
          Expanded(
            child: needMoreChars
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        'Type at least 2 characters to search $_searchTab',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.8,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  )
                : (_searchTab == 'downloads' &&
                        dlFiltered.isEmpty &&
                        query.length < 2)
                    ? Center(
                        child: Text(
                          'No downloads yet',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.0,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      )
                    : (store.globalSearchLoading && displayItems.isEmpty)
                        ? Center(
                            child: ExteraM3Loader(
                              color: p.accent,
                              size: 28,
                              enabled: config.newLoadingStyle,
                            ),
                          )
                        : displayItems.isEmpty
                            ? Center(
                                child: Text(
                                  'No $_searchTab results',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 13.0,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              )
                            : SmoothWheelScroll(
                                controller: _tabSearchScrollController,
                                child: ListView.builder(
                                  controller: _tabSearchScrollController,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  itemCount: displayItems.length +
                                      (localPeerFallback.isEmpty &&
                                              store.globalSearchHasMore
                                          ? 1
                                          : 0),
                                  itemBuilder: (context, idx) {
                                    if (idx == displayItems.length) {
                                      return _LoadMoreSearchRow(
                                        palette: p,
                                        fontFamily: fontFamily,
                                        loading: store.globalSearchLoading,
                                        onTap: () => store.globalSearchTabbed(
                                          _backendSearchTab(_searchTab),
                                          query,
                                          loadMore: true,
                                        ),
                                      );
                                    }
                                    final item = displayItems[idx];
                                    return _InColumnMessageResultRow(
                                      store: store,
                                      item: item,
                                      palette: p,
                                      config: config,
                                      fontFamily: fontFamily,
                                      onTap: () {
                                        if (item.msgId != 0) {
                                          store.jumpToMessage(
                                            item.peerId,
                                            item.msgId,
                                          );
                                        } else {
                                          store.openChat(item.peerId);
                                        }
                                        _exitSearch();
                                      },
                                    );
                                  },
                                ),
                              ),
          ),
        ],
      );
    }

    final byId = <int, DialogItem>{
      for (final d in store.dialogs) d.peerId: d,
    };
    final recentPeers = <DialogItem>[];
    for (final pid in store.mruPeers) {
      final d = byId[pid];
      if (d != null) {
        recentPeers.add(d);
      }
      if (recentPeers.length >= 10) {
        break;
      }
    }
    if (recentPeers.isEmpty) {
      for (final d in store.dialogs) {
        recentPeers.add(d);
        if (recentPeers.length >= 10) {
          break;
        }
      }
    }

    final localIds = store.dialogs.map((d) => d.peerId).toSet();
    final globalPeers = query.length >= 2
        ? store.globalSearchResults
            .where((peer) => !localIds.contains(peer.peerId))
            .toList(growable: false)
        : const <GlobalSearchPeer>[];
    final messageItems = query.length >= 2
        ? store.globalSearchTabbedItems
        : const <GlobalSearchMessageItem>[];

    return Column(
      children: <Widget>[
        tabsBar,
        Container(
          height: 0.75,
          color: p.divider.withValues(alpha: 0.5),
        ),
        Expanded(
          child: SmoothWheelScroll(
            controller: _searchScrollController,
            child: CustomScrollView(
              controller: _searchScrollController,
              slivers: <Widget>[
              if (query.isEmpty && recentPeers.isNotEmpty) ...<Widget>[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                    child: Text(
                      'RECENT',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11.0,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.6,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 76,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: recentPeers.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, idx) {
                        final rd = recentPeers[idx];
                        final rdSaved =
                            _isSelfPeer(rd.peerId, rd.isSelf, store);
                        final rdTitle = rdSaved ? 'Saved Messages' : rd.title;
                        return GestureDetector(
                          onTap: () {
                            if (rd.isForum) {
                              store.openForumPane(rd.peerId);
                            } else {
                              store.openChat(rd.peerId);
                            }
                            _exitSearch();
                          },
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: SizedBox(
                              width: 56,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  rdSaved
                                      ? _savedMessagesBadge(
                                          size: 44,
                                          palette: p,
                                        )
                                      : PeerAvatar(
                                          size: 44,
                                          colorIndex: rd.colorIndex,
                                          initials: rd.initials,
                                          store: store,
                                          peerId: rd.peerId,
                                          hasAvatar: rd.hasAvatar,
                                          avatarCorners: config.avatarCorners,
                                        ),
                                  const SizedBox(height: 4),
                                  Builder(
                                    builder: (_) {
                                      final recentTitleStyle = TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 11.0,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      );
                                      return Text.rich(
                                        TextSpan(
                                          children: buildAppleEmojiSpans(
                                            rdTitle,
                                            style: recentTitleStyle,
                                          ),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
              if (store.dialogs.isNotEmpty) ...<Widget>[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                    child: Text(
                      query.isEmpty ? 'CHATS' : 'CHATS & CONTACTS',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11.0,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.6,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
                SliverVariedExtentList(
                  itemExtentBuilder: (index, _) {
                    if (index < 0 || index >= store.dialogs.length) {
                      return null;
                    }
                    final d = store.dialogs[index];
                    if (d.isForum && d.recentTopics.isNotEmpty) {
                      return 94.0;
                    }
                    return rowHeight;
                  },
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final dialog = store.dialogs[index];
                      return _DialogRow(
                        key: ValueKey<int>(dialog.peerId),
                        store: store,
                        dialog: dialog,
                        palette: palette,
                        config: config,
                        fontFamily: fontFamily,
                        selected: dialog.peerId == store.activePeerId,
                        onTap: () {
                          if (dialog.isForum) {
                            store.openForumPane(dialog.peerId);
                          } else {
                            store.openChat(dialog.peerId);
                          }
                          _exitSearch();
                        },
                      );
                    },
                    childCount: store.dialogs.length,
                  ),
                ),
              ],
              if (globalPeers.isNotEmpty) ...<Widget>[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                    child: Text(
                      'GLOBAL SEARCH',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11.0,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.6,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
                SliverFixedExtentList(
                  itemExtent: ExteraTokens.dialogRowTwoLineHeight,
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final peer = globalPeers[index];
                      return _GlobalSearchRow(
                        key: ValueKey<int>(peer.peerId),
                        store: store,
                        peer: peer,
                        palette: palette,
                        config: config,
                        fontFamily: fontFamily,
                        selected: peer.peerId == store.activePeerId,
                        onTap: () {
                          if (peer.isForum) {
                            store.openForumPane(peer.peerId);
                          } else {
                            store.openChat(peer.peerId);
                          }
                          _exitSearch();
                        },
                      );
                    },
                    childCount: globalPeers.length,
                  ),
                ),
              ],
              if (messageItems.isNotEmpty ||
                  (query.length >= 2 && store.globalSearchLoading)) ...<Widget>[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                    child: Text(
                      'MESSAGES',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11.0,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.6,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
                if (store.globalSearchLoading && messageItems.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Center(
                        child: ExteraM3Loader(
                          color: p.accent,
                          size: 24,
                          enabled: config.newLoadingStyle,
                        ),
                      ),
                    ),
                  )
                else
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, idx) {
                        if (idx == messageItems.length) {
                          return _LoadMoreSearchRow(
                            palette: p,
                            fontFamily: fontFamily,
                            loading: store.globalSearchLoading,
                            onTap: () => store.globalSearchTabbed(
                              'all',
                              query,
                              loadMore: true,
                            ),
                          );
                        }
                        final item = messageItems[idx];
                        return _InColumnMessageResultRow(
                          store: store,
                          item: item,
                          palette: p,
                          config: config,
                          fontFamily: fontFamily,
                          onTap: () {
                            store.openChat(item.peerId);
                            store.jumpToMessage(item.peerId, item.msgId);
                            _exitSearch();
                          },
                        );
                      },
                      childCount: messageItems.length +
                          (store.globalSearchHasMore ? 1 : 0),
                    ),
                  ),
              ],
              const SliverPadding(padding: EdgeInsets.only(bottom: 8)),
            ],
          ),
        ),
        ),
      ],
    );
  }

  Widget _buildDialogList({
    required ChatStore store,
    required ExteraConfig config,
    required ExteraPalette palette,
    required String fontFamily,
    required double rowHeight,
  }) {
    final showGlobalSearch = store.dialogSearch.trim().length >= 2 &&
        store.globalSearchResults.isNotEmpty;
    final List<GlobalSearchPeer> globalPeers;
    if (showGlobalSearch) {
      final localIds = store.dialogs.map((d) => d.peerId).toSet();
      globalPeers = store.globalSearchResults
          .where((peer) => !localIds.contains(peer.peerId))
          .toList(growable: false);
    } else {
      globalPeers = const <GlobalSearchPeer>[];
    }

    final showArchiveShortcut = widget.showMenuButton &&
        store.activeFolderKind == 0 &&
        store.dialogSearch.isEmpty &&
        store.hasArchive &&
        !config.hideArchiveFolder;

    if (store.dialogs.isEmpty &&
        globalPeers.isEmpty &&
        !showArchiveShortcut) {
      return Center(
        child: Text(
          store.dialogSearch.isEmpty ? 'No chats loaded' : 'No matching chats',
          style: TextStyle(
            color: palette.textSecondary,
            fontSize: 13,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: SmoothWheelScroll(
        controller: _scrollController,
        child: CustomScrollView(
          controller: _scrollController,
          slivers: <Widget>[
        const SliverPadding(padding: EdgeInsets.only(top: 2)),
        if (showArchiveShortcut)
          SliverToBoxAdapter(
            child: _ArchiveShortcutRow(
              palette: palette,
              config: config,
              fontFamily: fontFamily,
              unreadCount: store.archiveUnreadCount,
              unmutedCount: store.archiveUnmutedCount,
              collapsed: _archiveBannerCollapsed,
              onToggleCollapse: () => setState(
                () => _archiveBannerCollapsed = !_archiveBannerCollapsed,
              ),
              onHideArchive: () => store.updateConfig(
                (c) => c.copyWith(hideArchiveFolder: true),
              ),
              onTap: () => store.selectFolder(1, 0),
            ),
          ),
        if (store.dialogs.isNotEmpty)
          SliverVariedExtentList(
            itemExtentBuilder: (index, _) {
              if (index < 0 || index >= store.dialogs.length) {
                return null;
              }
              final d = store.dialogs[index];
              if (d.isForum && d.recentTopics.isNotEmpty) {
                return 94.0;
              }
              return rowHeight;
            },
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final dialog = store.dialogs[index];
                return _DialogRow(
                  key: ValueKey<int>(dialog.peerId),
                  store: store,
                  dialog: dialog,
                  palette: palette,
                  config: config,
                  fontFamily: fontFamily,
                  selected: dialog.peerId == store.activePeerId,
                  onTap: () {
                    if (dialog.isForum) {
                      store.openForumPane(dialog.peerId);
                    } else {
                      store.openChat(dialog.peerId);
                    }
                  },
                );
              },
              childCount: store.dialogs.length,
            ),
          ),
        if (globalPeers.isNotEmpty) ...<Widget>[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Text(
                'GLOBAL SEARCH',
                style: TextStyle(
                  color: palette.textMuted,
                  fontSize: 11.0,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.6,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
          ),
          SliverFixedExtentList(
            itemExtent: ExteraTokens.dialogRowTwoLineHeight,
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final peer = globalPeers[index];
                return _GlobalSearchRow(
                  key: ValueKey<int>(peer.peerId),
                  store: store,
                  peer: peer,
                  palette: palette,
                  config: config,
                  fontFamily: fontFamily,
                  selected: peer.peerId == store.activePeerId,
                  onTap: () {
                    store.openChat(peer.peerId);
                    _searchController.clear();
                    store.setDialogSearch('');
                  },
                );
              },
              childCount: globalPeers.length,
            ),
          ),
        ],
        const SliverPadding(padding: EdgeInsets.only(bottom: 4)),
      ],
    ),
      ),
    );
  }
}

class _FilterArchiveHeader extends StatefulWidget {
  const _FilterArchiveHeader({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.title,
    required this.count,
    required this.disableRounding,
    required this.leadingBack,
    required this.onAction,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String title;
  final int count;
  final bool disableRounding;
  final bool leadingBack;
  final VoidCallback onAction;

  @override
  State<_FilterArchiveHeader> createState() => _FilterArchiveHeaderState();
}

class _FilterArchiveHeaderState extends State<_FilterArchiveHeader> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: p.searchBg.withValues(alpha: p.isDark ? 0.58 : 0.72),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: <Widget>[
            if (widget.leadingBack) ...<Widget>[
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hovered = true),
                onExit: (_) => setState(() => _hovered = false),
                child: Tooltip(
                  message: 'Back to All Chats',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onAction,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: _hovered ? p.hoverRow : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'back',
                        size: 16,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ] else
              const SizedBox(width: 4),
            SolarIcon(widget.icon, size: 15, color: p.accent),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.8,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ),
            if (widget.count > 0) ...<Widget>[
              const SizedBox(width: 6),
              Container(
                height: 18,
                constraints: const BoxConstraints(minWidth: 18),
                padding: const EdgeInsets.symmetric(horizontal: 5.5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.mutedBadge,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  _formatUnreadCount(widget.count, widget.disableRounding),
                  textHeightBehavior: const TextHeightBehavior(
                    applyHeightToFirstAscent: false,
                    applyHeightToLastDescent: false,
                  ),
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
            if (!widget.leadingBack) ...<Widget>[
              const SizedBox(width: 4),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hovered = true),
                onExit: (_) => setState(() => _hovered = false),
                child: Tooltip(
                  message: 'Show All Chats',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onAction,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: _hovered ? p.hoverRow : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'close',
                        size: 13.5,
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
    );
  }
}

class _ArchiveShortcutRow extends StatefulWidget {
  const _ArchiveShortcutRow({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.unreadCount,
    required this.unmutedCount,
    required this.collapsed,
    required this.onToggleCollapse,
    required this.onHideArchive,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final int unreadCount;
  final int unmutedCount;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final VoidCallback onHideArchive;
  final VoidCallback onTap;

  @override
  State<_ArchiveShortcutRow> createState() => _ArchiveShortcutRowState();
}

class _ArchiveShortcutRowState extends State<_ArchiveShortcutRow> {
  bool _hovered = false;

  Future<void> _openArchiveContextMenu(
    BuildContext context,
    Offset globalPos,
  ) async {
    final p = widget.palette;
    final c = widget.config;
    final choice = await showExteraGlassMenu<String>(
      context: context,
      anchorGlobal: globalPos,
      palette: p,
      surfaceStyle: c.glassSurfaceStyle,
      outlineStyle: c.glassOutlineStyle,
      menuStyle: c.messageMenuStyle,
      fontFamily: widget.fontFamily,
      width: 196.0,
      options: <({String value, String label, bool selected, String? icon})>[
        const (
          value: 'open',
          label: 'Open Archive',
          selected: false,
          icon: 'archive',
        ),
        (
          value: 'toggle',
          label: widget.collapsed ? 'Expand Banner' : 'Collapse Banner',
          selected: false,
          icon: widget.collapsed ? 'arrow_down' : 'minimize',
        ),
        const (
          value: 'hide',
          label: 'Move to Main Menu',
          selected: false,
          icon: 'eye_off',
        ),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'open':
        widget.onTap();
        break;
      case 'toggle':
        widget.onToggleCollapse();
        break;
      case 'hide':
        widget.onHideArchive();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final c = widget.config;
    final isSolid = c.selectedRowStyle == SelectedRowStyle.telegramSolid;
    final badgeCount = c.tabCounterMode == TabCounterMode.hidden
        ? 0
        : (c.tabCounterMode == TabCounterMode.unmuted
            ? widget.unmutedCount
            : widget.unreadCount);
    final badgeColor =
        widget.unmutedCount > 0 ? p.unreadBadge : p.mutedBadge;
    final radius = c.avatarCorners.clamp(0.0, 20.0);
    final animDuration = ExteraMotion.duration(
      context,
      ExteraSprings.smoothDuration,
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: (details) {
          final vx = details.primaryVelocity ?? 0.0;
          if (vx.abs() > 140) {
            widget.onToggleCollapse();
          }
        },
        child: ExteraSpringTap(
          pressScale: 0.988,
          onTap: widget.onTap,
          onSecondaryTapUp: (d) =>
              _openArchiveContextMenu(context, d.globalPosition),
          child: AnimatedSize(
            duration: animDuration,
            curve: ExteraSprings.smooth,
            alignment: Alignment.topCenter,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              curve: Curves.easeOut,
              height: widget.collapsed ? 32 : 54,
              margin: isSolid
                  ? EdgeInsets.zero
                  : const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              padding: EdgeInsets.symmetric(horizontal: isSolid ? 14 : 10),
              decoration: BoxDecoration(
                color: _hovered
                    ? p.hoverRow
                    : (widget.collapsed
                        ? p.searchBg.withValues(alpha: p.isDark ? 0.42 : 0.62)
                        : Colors.transparent),
                borderRadius:
                    isSolid ? BorderRadius.zero : BorderRadius.circular(12),
              ),
              child: widget.collapsed
                  ? Row(
                      children: <Widget>[
                        SolarIcon(
                          'archive',
                          size: 14.5,
                          color: p.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Archived Chats',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.2,
                              fontWeight: FontWeight.w500,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (badgeCount > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            height: 17,
                            constraints: const BoxConstraints(minWidth: 17),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 5),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: badgeColor,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              _formatUnreadCount(
                                badgeCount,
                                c.disableNumberRounding,
                              ),
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 4),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onToggleCollapse,
                          child: Tooltip(
                            message: 'Expand Archived Chats',
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: SolarIcon(
                                'arrow_down',
                                size: 13,
                                color: p.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: <Widget>[
                        SizedBox(
                          width: ExteraTokens.dialogAvatarSize,
                          child: Center(
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: p.mutedBadge.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(radius),
                              ),
                              alignment: Alignment.center,
                              child: const SolarIcon(
                                'archive',
                                size: 20,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Archived Chats',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w500,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (badgeCount > 0) ...<Widget>[
                          const SizedBox(width: 8),
                          ExteraBouncePop(
                            triggerKey: badgeCount,
                            child: Container(
                              height: 20,
                              constraints: const BoxConstraints(minWidth: 20),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: badgeColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _formatUnreadCount(
                                  badgeCount,
                                  c.disableNumberRounding,
                                ),
                                textHeightBehavior: const TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                ),
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatefulWidget {
  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.palette,
    required this.onTap,
    this.compact = false,
  });

  final String tooltip;
  final String icon;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final boxSize = widget.compact ? 34.0 : 40.0;
    final iconSize = widget.compact ? 19.0 : 22.0;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            width: boxSize,
            height: boxSize,
            decoration: BoxDecoration(
              color: _hovered ? p.hoverRow : Colors.transparent,
              borderRadius: BorderRadius.circular(widget.compact ? 10 : 12),
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              widget.icon,
              size: iconSize,
              color: _hovered ? p.textPrimary : p.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectionStatusPill extends StatelessWidget {
  const _ConnectionStatusPill({
    required this.connectionState,
    required this.palette,
    required this.fontFamily,
  });

  final String connectionState;
  final ExteraPalette palette;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final (label, dotColor) = switch (connectionState) {
      'connecting' => ('Connecting', palette.accent),
      'waiting' => ('Waiting', palette.danger),
      'disconnected' => ('Offline', palette.danger),
      _ => (connectionState, palette.textMuted),
    };

    return Tooltip(
      message: label,
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: palette.searchBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String? _peerKindIcon(String peerKind) {
  switch (peerKind) {
    case 'bot':
      return 'list_bot';
    case 'channel':
      return 'list_channel';
    case 'group':
      return 'list_group';
    default:
      return null;
  }
}

bool _isSelfPeer(int peerId, bool isSelfFlag, ChatStore store) {
  return isSelfFlag ||
      (peerId != 0 &&
          store.session.selfId != 0 &&
          peerId == store.session.selfId);
}

Widget _savedMessagesBadge({
  required double size,
  required ExteraPalette palette,
  bool selectedSolid = false,
}) {
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: selectedSolid
          ? Colors.white.withValues(alpha: 0.22)
          : palette.accent,
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: SolarIcon(
      'saved',
      size: size * 0.52,
      color: Colors.white,
    ),
  );
}

String _formatUnreadCount(int count, bool disableRounding) {
  if (!disableRounding && count > 9999) {
    if (count >= 1000000) {
      final millions = (count / 1000000.0).toStringAsFixed(1);
      final trimmed = millions.endsWith('.0')
          ? millions.substring(0, millions.length - 2)
          : millions;
      return '${trimmed}M';
    }
    final thousands = (count / 1000.0).toStringAsFixed(1);
    final trimmed = thousands.endsWith('.0')
        ? thousands.substring(0, thousands.length - 2)
        : thousands;
    return '${trimmed}K';
  }
  return '$count';
}

String _formatDialogDate(int unixSec) {
  if (unixSec <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSec * 1000).toLocal();
  final now = DateTime.now();
  if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
  final todayStart = DateTime(now.year, now.month, now.day);
  final dateStart = DateTime(dt.year, dt.month, dt.day);
  final daysAgo = todayStart.difference(dateStart).inDays;
  if (daysAgo > 0 && daysAgo < 7) {
    const weekdays = <String>[
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];
    return weekdays[dt.weekday - 1];
  }
  final dd = dt.day.toString().padLeft(2, '0');
  final mo = dt.month.toString().padLeft(2, '0');
  return '$dd.$mo';
}

/// Formats tdesktop packed 64-bit PeerId (`data_peer_id.h`) for clipboard copy.
String _formatPeerIdForCopy(int peerId, ShowIdMode mode) {
  const int bareMask = 0xFFFFFFFFFFFF;
  final bare = peerId & bareMask;
  if (bare == 0) {
    return '$peerId';
  }
  final shift = (peerId >> 48) & 0xFF;
  if (mode == ShowIdMode.botApi) {
    if (shift == 2) {
      return '-100$bare';
    }
    if (shift == 1) {
      return '-$bare';
    }
  }
  return '$bare';
}

class _LiveTypingPreview extends StatelessWidget {
  const _LiveTypingPreview({
    required this.text,
    required this.color,
    required this.fontFamily,
  });

  final String text;
  final Color color;
  final String fontFamily;

  @override
  Widget build(BuildContext context) {
    final cleaned = text.endsWith('...')
        ? text.substring(0, text.length - 3)
        : text;
    return Row(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(right: 5.5),
          child: ExteraTypingDots(
            color: color,
            size: 4.0,
            spacing: 2.5,
          ),
        ),
        Expanded(
          child: Builder(
            builder: (_) {
              final typingStyle = TextStyle(
                color: color,
                fontSize: 13.2,
                fontWeight: FontWeight.w500,
                height: 1.26,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              );
              return Text.rich(
                TextSpan(
                  children: buildAppleEmojiSpans(
                    '$cleaned...',
                    style: typingStyle,
                  ),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DialogRow extends StatefulWidget {
  const _DialogRow({
    super.key,
    required this.store,
    required this.dialog,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.selected,
    required this.onTap,
  });

  final ChatStore store;
  final DialogItem dialog;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_DialogRow> createState() => _DialogRowState();
}

class _DialogRowState extends State<_DialogRow> {
  bool _hovered = false;
  double _rawSwipeDx = 0.0;
  double _swipeOffset = 0.0;
  bool _swipeDragging = false;
  bool _swipeThresholdHit = false;

  static final RegExp _invisibleSenderChars = RegExp(
    r'[\p{Z}\p{Cf}\p{Cc}\u2800\u3164\u115F\u1160\u034F\uFE00-\uFE0F\uFFA0]+',
    unicode: true,
  );

  bool _hasVisibleSenderName(String name) =>
      name.replaceAll(_invisibleSenderChars, '').isNotEmpty;

  String _initialsFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return '?';
    }
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  void _openContextMenu(BuildContext context, Offset globalPos) {
    final d = widget.dialog;
    final store = widget.store;
    final p = widget.palette;
    final c = widget.config;
    final ff = widget.fontFamily;
    final idStr = _formatPeerIdForCopy(d.peerId, c.showIdMode);
    final isArchived = d.isArchived;
    final displayTitle =
        _isSelfPeer(d.peerId, d.isSelf, store) ? 'Saved Messages' : d.title;
    final leaveLabel = d.peerKind == 'channel'
        ? 'Leave Channel'
        : (d.peerKind == 'group' ? 'Leave Group' : 'Delete Chat');
    _showDialogContextMenu(
      context: context,
      anchorGlobal: globalPos,
      palette: p,
      config: c,
      fontFamily: ff,
      actions: <_DialogMenuAction>[
        _DialogMenuAction(
          icon: 'chat_bubble',
          label: 'Open Chat',
          onTap: () => store.openChat(d.peerId),
        ),
        _DialogMenuAction(
          icon: 'sidebar',
          label: 'Open in Split Pane',
          onTap: () => store.openPopoutChat(d.peerId),
        ),
        _DialogMenuAction(
          icon: 'profile',
          label: 'View Profile',
          onTap: () => showPeerProfileModal(
            context,
            store,
            peerId: d.peerId,
          ),
        ),
        _DialogMenuAction(
          icon: 'folder',
          label: 'Add to Folder',
          onTap: () => _showAddToFolderDialog(context, store, d),
        ),
        _DialogMenuAction(
          icon: d.isPinned ? 'unpin' : 'pin',
          label: d.isPinned ? 'Unpin' : 'Pin',
          onTap: () {
            if (store.activeFolderKind == 2 && store.activeFilterId != 0) {
              store.pinDialogInFolder(
                  d.peerId, store.activeFilterId, !d.isPinned);
            } else {
              store.pinDialog(d.peerId, !d.isPinned);
            }
          },
        ),
        _DialogMenuAction(
          icon: 'archive',
          label: isArchived ? 'Unarchive' : 'Archive',
          onTap: () => store.archiveDialog(d.peerId, !isArchived),
        ),
        _DialogMenuAction(
          icon: d.unreadCount > 0 ? 'check_double' : 'chat_bubble',
          label: d.unreadCount > 0 ? 'Mark as Read' : 'Mark as Unread',
          onTap: () => store.markDialogUnread(d.peerId, d.unreadCount == 0),
        ),
        _DialogMenuAction(
          icon: d.isMuted ? 'unmute' : 'mute',
          label: d.isMuted ? 'Unmute' : 'Mute',
          onTap: () => store.setPeerMuted(d.peerId, !d.isMuted),
        ),
        _DialogMenuAction(
          icon: 'copy',
          label: 'Copy Peer ID',
          onTap: () {
            Clipboard.setData(ClipboardData(text: idStr));
            store.showToast('Copied ID $idStr');
          },
        ),
        _DialogMenuAction(
          icon: 'edit',
          label: 'Rename Locally',
          onTap: () => _showRenameLocallyDialog(
            context,
            store,
            d.peerId,
            displayTitle,
            p,
            c,
            ff,
          ),
        ),
        _DialogMenuAction(
          icon: 'eye_off',
          label: 'Hide Locally',
          onTap: () {
            store.ayuDbAction(<String, dynamic>{
              'action': 'set_peer_override',
              'peerId': '${d.peerId}',
              'hidden': true,
              'customTitle': '',
            });
            store.showToast('Hidden locally');
          },
        ),
        _DialogMenuAction(
          icon: 'delete',
          label: 'Clear History',
          destructive: true,
          onTap: () async {
            final ok = await showExteraConfirmDialog(
              context,
              palette: p,
              config: c,
              fontFamily: ff,
              title: 'Clear History',
              message: 'Clear all messages in "$displayTitle"?',
              confirmLabel: 'Clear',
              destructive: true,
            );
            if (ok) {
              store.clearChatHistory(d.peerId);
            }
          },
        ),
        if (d.peerKind == 'group' && d.peerId != store.session.selfId)
          _DialogMenuAction(
            icon: 'delete',
            label: 'Delete Own Messages',
            destructive: true,
            onTap: () async {
              final ok = await showExteraConfirmDialog(
                context,
                palette: p,
                config: c,
                fontFamily: ff,
                title: 'Delete Own Messages',
                message: 'Delete all your messages in "$displayTitle"?',
                confirmLabel: 'Delete',
                destructive: true,
              );
              if (ok) {
                store.deleteOwnMessages(d.peerId);
              }
            },
          ),
        _DialogMenuAction(
          icon: 'delete',
          label: leaveLabel,
          destructive: true,
          onTap: () async {
            final ok = await showExteraConfirmDialog(
              context,
              palette: p,
              config: c,
              fontFamily: ff,
              title: leaveLabel,
              message: d.peerKind == 'user'
                  ? 'Delete conversation with "$displayTitle"?'
                  : 'Leave "$displayTitle"?',
              confirmLabel: d.peerKind == 'user' ? 'Delete' : 'Leave',
              destructive: true,
            );
            if (ok) {
              store.deleteOrLeaveChat(d.peerId);
            }
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dialog;
    final p = widget.palette;
    final c = widget.config;
    final kindIcon = c.showChatTypeIcons ? _peerKindIcon(d.peerKind) : null;
    final showInlineBotIcon = d.peerKind == 'bot' && !c.showChatTypeIcons;
    final isSolid = c.selectedRowStyle == SelectedRowStyle.telegramSolid;
    final selectedSolid = widget.selected && isSolid;

    final bg = widget.selected
        ? (isSolid ? p.selectedRowSolid : p.selectedRowSoft)
        : (_hovered ? p.hoverRow : Colors.transparent);

    final titleColor = selectedSolid ? Colors.white : p.textPrimary;
    final previewColor =
        selectedSolid ? Colors.white.withValues(alpha: 0.90) : p.textSecondary;
    final senderColor = selectedSolid ? Colors.white : p.textPrimary;
    final bool hasUnmutedUnread = d.unreadCount > 0 && !d.isMuted;
    final Color metaColor;
    final FontWeight timeWeight;
    if (selectedSolid) {
      metaColor = Colors.white.withValues(alpha: 0.88);
      timeWeight = d.unreadCount > 0 ? FontWeight.w500 : FontWeight.w400;
    } else if (d.unreadCount > 0) {
      metaColor = hasUnmutedUnread ? p.accent : p.textMuted;
      timeWeight = FontWeight.w500;
    } else {
      metaColor = p.textMuted;
      timeWeight = FontWeight.w400;
    }
    final kindIconColor =
        selectedSolid ? Colors.white.withValues(alpha: 0.92) : p.textSecondary;
    final checkColor =
        selectedSolid ? Colors.white : (d.lastRead ? p.accent : p.textMuted);

    final isThreeLineForum = d.isForum && d.recentTopics.isNotEmpty;
    final previewMaxLines =
        isThreeLineForum ? 1 : (c.useThreeLinesLayout ? 2 : 1);
    final isGroup =
        d.peerKind == 'group' && d.peerId != widget.store.session.selfId;
    final hasSender = isGroup && _hasVisibleSenderName(d.lastSenderName);
    final showYouPrefix = isGroup && d.lastOut;
    final showPeerSender = hasSender && !d.lastOut;
    final senderPrefixText = showYouPrefix
        ? 'You: '
        : (showPeerSender
            ? '${c.filterZalgo ? stripZalgo(d.lastSenderName) : d.lastSenderName}: '
            : '');
    final showMiniAvatar = showPeerSender && c.senderMiniAvatars;
    final animateCe = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);
    final showMediaThumb = !c.ayuStreamerMode && d.lastMediaKind.isNotEmpty;
    final rawDraft = d.draftText.replaceAll(RegExp(r'\s+'), ' ').trim();
    final draftSnippet = rawDraft.isEmpty
        ? ''
        : (c.ayuStreamerMode
            ? widget.store.redactForStreamer(
                rawDraft,
                fallback: 'Draft hidden',
              )
            : (c.filterZalgo ? stripZalgo(rawDraft) : rawDraft));
    final previewText = c.ayuStreamerMode
        ? widget.store.redactForStreamer(
            d.lastPreview,
            fallback: 'Message hidden',
          )
        : (c.filterZalgo ? stripZalgo(d.lastPreview) : d.lastPreview);

    final previewStyle = TextStyle(
      color: previewColor,
      fontSize: 13.2,
      height: 1.26,
      fontFamily: widget.fontFamily,
      fontFamilyFallback: ExteraTypography.fallbackChain,
    );
    final senderPrefixStyle = previewStyle.copyWith(
      color: senderColor,
      fontWeight: FontWeight.w500,
    );

    Widget buildStaticPreview() {
      if (draftSnippet.isNotEmpty) {
        return Text.rich(
          TextSpan(
            children: <InlineSpan>[
              TextSpan(
                text: 'Draft: ',
                style: previewStyle.copyWith(
                  color: selectedSolid ? Colors.white : p.danger,
                  fontWeight: FontWeight.w500,
                ),
              ),
              ...buildAppleEmojiSpans(
                draftSnippet,
                style: previewStyle,
              ),
            ],
          ),
          maxLines: previewMaxLines,
          overflow: TextOverflow.ellipsis,
        );
      }
      final richPreviewSpans = c.ayuStreamerMode
          ? buildAppleEmojiSpans(previewText, style: previewStyle)
          : buildRichPreviewSpans(
              store: widget.store,
              text: previewText,
              entities: d.lastMessageEntities,
              style: previewStyle,
              animate: animateCe,
            );
      final miniThumb = showMediaThumb
          ? Padding(
              padding: const EdgeInsets.only(right: 4, top: 1),
              child: DialogMediaMiniThumb(
                store: widget.store,
                palette: p,
                peerId: d.peerId,
                mediaKind: d.lastMediaKind,
                docId: d.lastMediaDocId,
                msgId: d.lastMediaMsgId,
                size: 16,
                radius: 4,
                iconColor: previewColor,
              ),
            )
          : null;
      if (showMiniAvatar) {
        final miniSize = isThreeLineForum ? 16.0 : 18.0;
        return Row(
          crossAxisAlignment: isThreeLineForum
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: EdgeInsets.only(top: isThreeLineForum ? 0 : 1),
              child: PeerAvatar(
                size: miniSize,
                colorIndex: d.lastSenderColorIndex,
                initials: _initialsFor(d.lastSenderName),
                store: widget.store,
                peerId: d.lastSenderId,
                hasAvatar: d.lastSenderHasAvatar,
                avatarCorners: c.avatarCorners,
              ),
            ),
            const SizedBox(width: 5),
            if (miniThumb != null) miniThumb,
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    ...buildAppleEmojiSpans(
                      senderPrefixText,
                      style: senderPrefixStyle,
                    ),
                    ...richPreviewSpans,
                  ],
                ),
                maxLines: previewMaxLines,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      } else if (senderPrefixText.isNotEmpty) {
        return Row(
          crossAxisAlignment: isThreeLineForum
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: <Widget>[
            if (miniThumb != null) miniThumb,
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    ...buildAppleEmojiSpans(
                      senderPrefixText,
                      style: senderPrefixStyle,
                    ),
                    ...richPreviewSpans,
                  ],
                ),
                maxLines: previewMaxLines,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      }
      if (miniThumb != null) {
        return Row(
          crossAxisAlignment: isThreeLineForum
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: <Widget>[
            miniThumb,
            Expanded(
              child: Text.rich(
                TextSpan(children: richPreviewSpans),
                maxLines: previewMaxLines,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      }
      return Text.rich(
        TextSpan(children: richPreviewSpans),
        maxLines: previewMaxLines,
        overflow: TextOverflow.ellipsis,
      );
    }

    final Widget previewWidget = ValueListenableBuilder<String>(
      valueListenable: widget.store.typingNotifier(d.peerId),
      builder: (context, liveTyping, staticChild) {
        final effectiveTyping =
            widget.store.typingFor(d.peerId, fallback: d.typingText).trim();
        if (effectiveTyping.isNotEmpty) {
          return _LiveTypingPreview(
            text: effectiveTyping,
            color: selectedSolid ? Colors.white : p.accent,
            fontFamily: widget.fontFamily,
          );
        }
        return staticChild!;
      },
      child: buildStaticPreview(),
    );

    final formattedTime = _formatDialogDate(d.lastDate);
    final Widget timeWidget = Text(
      formattedTime,
      style: TextStyle(
        color: metaColor,
        fontSize: 11.5,
        fontWeight: timeWeight,
        fontFamily: widget.fontFamily,
        fontFamilyFallback: ExteraTypography.fallbackChain,
      ),
    );

    final Widget trailingTimeCluster = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (d.lastOut) ...<Widget>[
          SolarIcon(
            d.lastRead ? 'check_double' : 'check_single',
            size: 13,
            color: checkColor,
          ),
          const SizedBox(width: 3),
        ],
        if (d.isPinned)
          Container(
            height: 17,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              color: metaColor.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(8.5),
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SolarIcon(
                  'list_pin',
                  size: 11.5,
                  color: metaColor,
                ),
                if (formattedTime.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 3),
                  timeWidget,
                ],
              ],
            ),
          )
        else
          timeWidget,
      ],
    );

    // Hug the avatar corner smoothly from square (-1.5px) to full circle (+0.5px).
    final cornerFraction =
        c.avatarCorners.clamp(0.0, ExteraTokens.dialogAvatarSize / 2) /
            (ExteraTokens.dialogAvatarSize / 2);
    final dotOffset = -1.5 + 2.0 * cornerFraction;
    final ringColor = Color.alphaBlend(bg, p.windowBg);
    final dotColor = selectedSolid ? Colors.white : p.onlineDot;

    final isSaved = _isSelfPeer(d.peerId, d.isSelf, widget.store);
    final displayTitle = isSaved
        ? 'Saved Messages'
        : (c.filterZalgo ? stripZalgo(d.title) : d.title);
    final rowCard = Container(
      margin: isSolid
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      padding: EdgeInsets.symmetric(
        horizontal: isSolid ? 14 : 10,
        vertical: c.useThreeLinesLayout ? 8 : 7,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: isSolid ? BorderRadius.zero : BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: ExteraTokens.dialogAvatarSize,
            height: ExteraTokens.dialogAvatarSize,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                if (isSaved)
                  _savedMessagesBadge(
                    size: ExteraTokens.dialogAvatarSize,
                    palette: p,
                    selectedSolid: selectedSolid,
                  )
                else
                  TickerMode(
                    enabled: widget.store.coreSettings
                        .isAnimationEnabled(PowerSavingBits.chatUserpics),
                    child: PeerAvatar(
                      size: ExteraTokens.dialogAvatarSize,
                      colorIndex: d.colorIndex,
                      initials: d.initials,
                      store: widget.store,
                      peerId: d.peerId,
                      hasAvatar: d.hasAvatar,
                      avatarCorners: c.avatarCorners,
                    ),
                  ),
                    if (d.peerKind == 'user' && !isSaved)
                      ValueListenableBuilder<
                          ({bool isOnline, String onlineText})>(
                        valueListenable: widget.store.onlineNotifier(d.peerId),
                        builder: (context, onlineState, _) {
                          final isOnline = widget.store.isPeerOnline(
                            d.peerId,
                            fallback: d.isOnline,
                          );
                          if (!isOnline) {
                            return const SizedBox.shrink();
                          }
                          return Positioned(
                            right: dotOffset,
                            bottom: dotOffset,
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: ringColor,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: dotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Row(
                            children: <Widget>[
                              if (kindIcon != null && !isSaved) ...<Widget>[
                                SolarIcon(
                                  kindIcon,
                                  size: 15,
                                  color: kindIconColor,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: Text.rich(
                                  TextSpan(
                                    children: buildAppleEmojiSpans(
                                      displayTitle,
                                      style: TextStyle(
                                        color: titleColor,
                                        fontSize: 14.5,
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
                              if (showInlineBotIcon && !isSaved) ...<Widget>[
                                const SizedBox(width: 4),
                                SolarIcon(
                                  'bot',
                                  size: 13.5,
                                  color: kindIconColor,
                                ),
                              ],
                              if (!isSaved)
                                ValueListenableBuilder<int>(
                                  valueListenable: widget.store.badgesTick,
                                  builder: (_, __, ___) {
                                    final hasAny = d.isVerified ||
                                        d.isPremium ||
                                        d.isScam ||
                                        d.isFake ||
                                        d.emojiStatusDocId != 0 ||
                                        widget.store.exteraBadges.badgeForPeer(
                                              d.peerId,
                                              isChannel: d.peerKind == 'channel',
                                            ) !=
                                            null;
                                    if (!hasAny) {
                                      return const SizedBox.shrink();
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(left: 4),
                                      child: PeerBadgesRow(
                                        store: widget.store,
                                        peerId: d.peerId,
                                        size: 14,
                                        isVerified: d.isVerified,
                                      isPremium: d.isPremium,
                                      isScam: d.isScam,
                                      isFake: d.isFake,
                                      isChannel: d.peerKind == 'channel',
                                      emojiStatusDocId: d.emojiStatusDocId,
                                      color:
                                          selectedSolid ? Colors.white : p.accent,
                                      interactive: false,
                                    ),
                                  );
                                },
                              ),
                              if (d.isMuted) ...<Widget>[
                                const SizedBox(width: 4),
                                SolarIcon(
                                  'list_mute',
                                  size: 12.5,
                                  color: metaColor,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        trailingTimeCluster,
                      ],
                    ),
                    if (isThreeLineForum) ...<Widget>[
                      const SizedBox(height: 3),
                      _ForumRecentTopicsStrip(
                        store: widget.store,
                        palette: p,
                        fontFamily: widget.fontFamily,
                        topics: d.recentTopics,
                        selectedSolid: selectedSolid,
                        fadeColor: ringColor,
                      ),
                      const SizedBox(height: 3),
                    ] else
                      SizedBox(height: c.useThreeLinesLayout ? 4 : 5),
                    Row(
                      crossAxisAlignment: (!isThreeLineForum && c.useThreeLinesLayout)
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: <Widget>[
                        Expanded(child: previewWidget),
                        if (d.unreadMentions > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selectedSolid ? Colors.white : p.accent,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '@',
                              textHeightBehavior: const TextHeightBehavior(
                                applyHeightToFirstAscent: false,
                                applyHeightToLastDescent: false,
                              ),
                              style: TextStyle(
                                color: selectedSolid
                                    ? p.selectedRowSolid
                                    : Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                fontFamily: widget.fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                        if (d.unreadCount > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          ExteraBouncePop(
                            triggerKey: d.unreadCount,
                            child: Container(
                              height: 20,
                              constraints: const BoxConstraints(minWidth: 20),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.5,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: selectedSolid
                                    ? Colors.white
                                    : (d.isMuted ? p.mutedBadge : p.unreadBadge),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _formatUnreadCount(
                                  d.unreadCount,
                                  c.disableNumberRounding,
                                ),
                                textHeightBehavior: const TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                ),
                                style: TextStyle(
                                  color: selectedSolid
                                      ? p.selectedRowSolid
                                      : Colors.white,
                                  fontSize: 11.8,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
    );

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            if ((event.buttons & kMiddleMouseButton) != 0 &&
                widget.config.swipeChatAction != 'none') {
              _performQuickChatAction();
            }
          },
          child: _wrapChatSwipe(
            context,
            ExteraSpringTap(
              pressScale: 0.988,
              onTap: widget.onTap,
              onSecondaryTapUp: (details) =>
                  _openContextMenu(context, details.globalPosition),
              child: rowCard,
            ),
          ),
        ),
      ),
    );
  }

  void _performQuickChatAction() {
    final action = widget.config.swipeChatAction;
    if (action == 'none') {
      return;
    }
    final d = widget.dialog;
    final store = widget.store;
    switch (action) {
      case 'mute':
        store.setPeerMuted(d.peerId, !d.isMuted);
        store.showToast(
          d.isMuted ? 'Notifications enabled' : 'Notifications muted',
        );
        break;
      case 'pin':
        if (store.activeFolderKind == 2 && store.activeFilterId != 0) {
          store.pinDialogInFolder(
            d.peerId,
            store.activeFilterId,
            !d.isPinned,
          );
        } else {
          store.pinDialog(d.peerId, !d.isPinned);
        }
        break;
      case 'read':
        store.markDialogUnread(d.peerId, d.unreadCount == 0);
        break;
      case 'archive':
      default:
        store.archiveDialog(d.peerId, !d.isArchived);
        break;
    }
  }

  static const double _kSwipeTrigger = 56.0;

  Widget _wrapChatSwipe(BuildContext context, Widget child) {
    final action = widget.config.swipeChatAction;
    if (action == 'none') {
      return child;
    }
    final d = widget.dialog;
    final store = widget.store;
    final p = widget.palette;

    final (icon, label, color) = switch (action) {
      'mute' => (
          d.isMuted ? 'unmute' : 'mute',
          d.isMuted ? 'Unmute' : 'Mute',
          p.accent,
        ),
      'pin' => (
          d.isPinned ? 'unpin' : 'pin',
          d.isPinned ? 'Unpin' : 'Pin',
          p.accent,
        ),
      'read' => (
          d.unreadCount > 0 ? 'check_double' : 'chat_bubble',
          d.unreadCount > 0 ? 'Read' : 'Unread',
          p.accent,
        ),
      _ => (
          'archive',
          d.isArchived ? 'Unarchive' : 'Archive',
          p.accent,
        ),
    };

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => setState(() {
        _swipeDragging = true;
        _rawSwipeDx = 0.0;
      }),
      onHorizontalDragUpdate: (details) {
        _rawSwipeDx = (_rawSwipeDx + details.delta.dx).clamp(-260.0, 0.0);
        final next = _rawSwipeDx / (1.0 + _rawSwipeDx.abs() / 90.0);
        if (next != _swipeOffset) {
          setState(() {
            _swipeOffset = next;
            _swipeThresholdHit = next.abs() >= _kSwipeTrigger;
          });
        }
      },
      onHorizontalDragEnd: (_) {
        final shouldFire =
            _swipeThresholdHit || _swipeOffset.abs() >= _kSwipeTrigger;
        setState(() {
          _swipeDragging = false;
          _rawSwipeDx = 0.0;
          _swipeOffset = 0.0;
          _swipeThresholdHit = false;
        });
        if (!shouldFire) {
          return;
        }
        _performQuickChatAction();
      },
      onHorizontalDragCancel: () => setState(() {
        _swipeDragging = false;
        _rawSwipeDx = 0.0;
        _swipeOffset = 0.0;
        _swipeThresholdHit = false;
      }),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: _swipeOffset),
        duration: _swipeDragging
            ? Duration.zero
            : ExteraMotion.duration(
                context,
                const Duration(milliseconds: 240),
              ),
        curve: ExteraSprings.snappy,
        builder: (context, offset, animatedChild) {
          final progress = (offset.abs() / _kSwipeTrigger).clamp(0.0, 1.0);
          final triggered = offset.abs() >= _kSwipeTrigger;
          return Stack(
            alignment: Alignment.centerRight,
            children: <Widget>[
              if (offset < -2.0)
                Positioned.fill(
                  child: Container(
                    margin: widget.config.selectedRowStyle ==
                            SelectedRowStyle.telegramSolid
                        ? EdgeInsets.zero
                        : const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    padding: const EdgeInsets.only(right: 16),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: triggered ? 0.24 : 0.12),
                      borderRadius: widget.config.selectedRowStyle ==
                              SelectedRowStyle.telegramSolid
                          ? BorderRadius.zero
                          : BorderRadius.circular(12),
                    ),
                    alignment: Alignment.centerRight,
                    child: Opacity(
                      opacity: progress,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            label,
                            style: TextStyle(
                              color: color,
                              fontSize: 11.8,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 6),
                          SolarIcon(icon, size: 16, color: color),
                        ],
                      ),
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(offset, 0),
                child: animatedChild,
              ),
            ],
          );
        },
        child: child,
      ),
    );
  }
}

Future<void> _showRenameLocallyDialog(
  BuildContext context,
  ChatStore store,
  int peerId,
  String currentTitle,
  ExteraPalette p,
  ExteraConfig c,
  String ff,
) async {
  final controller = TextEditingController(text: currentTitle);
  await showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => ExteraDialogShell(
      palette: p,
      config: c,
      title: 'Rename Locally',
      fontFamily: ff,
      width: 380,
      maxHeight: 260,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraTextField(
              controller: controller,
              palette: p,
              hintText: 'Local custom name',
              autofocus: true,
              fontFamily: ff,
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Reset',
                    onTap: () {
                      store.ayuDbAction(<String, dynamic>{
                        'action': 'set_peer_override',
                        'peerId': '$peerId',
                        'customTitle': '',
                        'hidden': false,
                      });
                      Navigator.of(dialogCtx).pop();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Save',
                    onTap: () {
                      final next = controller.text.trim();
                      store.ayuDbAction(<String, dynamic>{
                        'action': 'set_peer_override',
                        'peerId': '$peerId',
                        'customTitle': next,
                        'hidden': false,
                      });
                      Navigator.of(dialogCtx).pop();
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
  controller.dispose();
}

class _GlobalSearchRow extends StatefulWidget {
  const _GlobalSearchRow({
    super.key,
    required this.store,
    required this.peer,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.selected,
    required this.onTap,
  });

  final ChatStore store;
  final GlobalSearchPeer peer;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_GlobalSearchRow> createState() => _GlobalSearchRowState();
}

class _GlobalSearchRowState extends State<_GlobalSearchRow> {
  bool _hovered = false;

  void _openContextMenu(BuildContext context, Offset globalPos) {
    final peer = widget.peer;
    final store = widget.store;
    final idStr = _formatPeerIdForCopy(peer.peerId, widget.config.showIdMode);
    _showDialogContextMenu(
      context: context,
      anchorGlobal: globalPos,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      actions: <_DialogMenuAction>[
        _DialogMenuAction(
          icon: 'chat_bubble',
          label: 'Open Chat',
          onTap: widget.onTap,
        ),
        _DialogMenuAction(
          icon: 'copy',
          label: 'Copy Peer ID',
          onTap: () {
            Clipboard.setData(ClipboardData(text: idStr));
            store.showToast('Copied ID $idStr');
          },
        ),
        _DialogMenuAction(
          icon: 'edit',
          label: 'Rename Locally',
          onTap: () => _showRenameLocallyDialog(
            context,
            store,
            peer.peerId,
            peer.title,
            widget.palette,
            widget.config,
            widget.fontFamily,
          ),
        ),
        _DialogMenuAction(
          icon: 'eye_off',
          label: 'Hide Locally',
          onTap: () {
            store.ayuDbAction(<String, dynamic>{
              'action': 'set_peer_override',
              'peerId': '${peer.peerId}',
              'hidden': true,
              'customTitle': '',
            });
            store.showToast('Hidden locally');
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final peer = widget.peer;
    final p = widget.palette;
    final c = widget.config;
    final kindIcon = c.showChatTypeIcons ? _peerKindIcon(peer.peerKind) : null;
    final showInlineBotIcon = peer.peerKind == 'bot' && !c.showChatTypeIcons;
    final isSolid = c.selectedRowStyle == SelectedRowStyle.telegramSolid;
    final selectedSolid = widget.selected && isSolid;

    final bg = widget.selected
        ? (isSolid ? p.selectedRowSolid : p.selectedRowSoft)
        : (_hovered ? p.hoverRow : Colors.transparent);

    final titleColor = selectedSolid ? Colors.white : p.textPrimary;
    final previewColor =
        selectedSolid ? Colors.white.withValues(alpha: 0.90) : p.textSecondary;
    final kindIconColor =
        selectedSolid ? Colors.white.withValues(alpha: 0.92) : p.textSecondary;
    final rawUsername = peer.username.isNotEmpty
        ? (peer.username.startsWith('@') ? peer.username : '@${peer.username}')
        : '';
    final maskedUsername = rawUsername.isNotEmpty && c.ayuStreamerMode
        ? widget.store.redactForStreamer(
            rawUsername,
            fallback: 'Streamer Mode',
          )
        : rawUsername;
    final subtitle = maskedUsername.isNotEmpty
        ? maskedUsername
        : switch (peer.peerKind) {
            'channel' => 'Channel',
            'group' => 'Group',
            'bot' => 'Bot',
            _ => 'User',
          };

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTapDown: (details) =>
            _openContextMenu(context, details.globalPosition),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
          margin: isSolid
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: EdgeInsets.symmetric(
            horizontal: isSolid ? 14 : 10,
            vertical: 7,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius:
                isSolid ? BorderRadius.zero : BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              if (_isSelfPeer(peer.peerId, peer.isSelf, widget.store))
                _savedMessagesBadge(
                  size: ExteraTokens.dialogAvatarSize,
                  palette: p,
                  selectedSolid: selectedSolid,
                )
              else
                PeerAvatar(
                  size: ExteraTokens.dialogAvatarSize,
                  colorIndex: peer.colorIndex,
                  initials: peer.initials,
                  store: widget.store,
                  peerId: peer.peerId,
                  hasAvatar: peer.hasAvatar,
                  avatarCorners: c.avatarCorners,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        if (kindIcon != null &&
                            !_isSelfPeer(
                              peer.peerId,
                              peer.isSelf,
                              widget.store,
                            )) ...<Widget>[
                          SolarIcon(
                            kindIcon,
                            size: 15,
                            color: kindIconColor,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                _isSelfPeer(
                                  peer.peerId,
                                  peer.isSelf,
                                  widget.store,
                                )
                                    ? 'Saved Messages'
                                    : peer.title,
                                style: TextStyle(
                                  color: titleColor,
                                  fontSize: 14.5,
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
                        if (showInlineBotIcon) ...<Widget>[
                          const SizedBox(width: 4),
                          SolarIcon(
                            'bot',
                            size: 13.5,
                            color: kindIconColor,
                          ),
                        ],
                        ValueListenableBuilder<int>(
                          valueListenable: widget.store.badgesTick,
                          builder: (_, __, ___) {
                            final hasAny = peer.isVerified ||
                                widget.store.exteraBadges.badgeForPeer(
                                      peer.peerId,
                                      isChannel: peer.peerKind == 'channel',
                                    ) !=
                                    null;
                            if (!hasAny) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: PeerBadgesRow(
                                store: widget.store,
                                peerId: peer.peerId,
                                size: 14,
                                isVerified: peer.isVerified,
                                isChannel: peer.peerKind == 'channel',
                                color: selectedSolid ? Colors.white : p.accent,
                                interactive: false,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          subtitle,
                          style: TextStyle(
                            color: previewColor,
                            fontSize: 13.2,
                            height: 1.26,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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

class _DialogMenuAction {
  const _DialogMenuAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;
}

Future<void> _showDialogContextMenu({
  required BuildContext context,
  required Offset anchorGlobal,
  required ExteraPalette palette,
  required ExteraConfig config,
  required String fontFamily,
  required List<_DialogMenuAction> actions,
}) {
  const double menuWidth = 228.0;
  const double itemHeight = 36.0;
  final effectiveStyle = switch (config.messageMenuStyle) {
    MessageMenuStyle.defaultSolid => GlassSurfaceStyle.solid,
    MessageMenuStyle.frosted => GlassSurfaceStyle.frosted,
    MessageMenuStyle.glass => config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle,
  };
  final isGlass = config.messageMenuStyle == MessageMenuStyle.glass;
  final radius = isGlass ? 20.0 : 14.0;
  final outlineStyle = isGlass
      ? config.glassOutlineStyle
      : GlassOutlineStyle.hidden;

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss dialog menu',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 165),
    pageBuilder: (ctx, _, __) {
      final screen = MediaQuery.sizeOf(ctx);
      final menuHeight = actions.length * itemHeight + 12.0;
      final openLeft = anchorGlobal.dx + menuWidth + 12.0 > screen.width;
      final openUp = anchorGlobal.dy + menuHeight + 12.0 > screen.height;
      final rawLeft =
          openLeft ? anchorGlobal.dx - menuWidth : anchorGlobal.dx;
      final rawTop = openUp ? anchorGlobal.dy - menuHeight : anchorGlobal.dy;
      final left = rawLeft
          .clamp(12.0, math.max(12.0, screen.width - menuWidth - 12.0))
          .toDouble();
      final top = rawTop
          .clamp(12.0, math.max(12.0, screen.height - menuHeight - 12.0))
          .toDouble();
      final scaleOrigin = Alignment(openLeft ? 1.0 : -1.0, openUp ? 1.0 : -1.0);

      return Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(ctx).pop(),
                onSecondaryTap: () => Navigator.of(ctx).pop(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.93, end: 1.0),
                duration: const Duration(milliseconds: 175),
                curve: Material3Tokens.curveFor(config.transitionMode),
                builder: (_, scale, child) => Transform.scale(
                  scale: scale,
                  alignment: scaleOrigin,
                  child: child,
                ),
                child: GlassSurface(
                  palette: palette,
                  baseColor: palette.elevatedBg,
                  surfaceStyle: effectiveStyle,
                  outlineStyle: outlineStyle,
                  borderRadius: BorderRadius.circular(radius),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final action in actions)
                        _DialogContextMenuRow(
                          palette: palette,
                          fontFamily: fontFamily,
                          icon: action.icon,
                          label: action.label,
                          isPillHover: isGlass,
                          destructive: action.destructive,
                          onTap: () {
                            Navigator.of(ctx).pop();
                            action.onTap();
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
    transitionBuilder: (_, anim, __, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
        child: child,
      );
    },
  );
}

class _DialogContextMenuRow extends StatefulWidget {
  const _DialogContextMenuRow({
    required this.palette,
    required this.fontFamily,
    required this.icon,
    required this.label,
    required this.isPillHover,
    required this.onTap,
    this.destructive = false,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String icon;
  final String label;
  final bool isPillHover;
  final VoidCallback onTap;
  final bool destructive;

  @override
  State<_DialogContextMenuRow> createState() => _DialogContextMenuRowState();
}

class _DialogContextMenuRowState extends State<_DialogContextMenuRow> {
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
        child: Container(
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius:
                BorderRadius.circular(widget.isPillHover ? 100.0 : 10.0),
          ),
          child: Row(
            children: <Widget>[
              SolarIcon(
                widget.icon,
                size: 16.5,
                color: widget.destructive
                    ? p.danger
                    : (_hovered ? p.textPrimary : p.textSecondary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.destructive ? p.danger : p.textPrimary,
                    fontSize: 13.3,
                    fontWeight: FontWeight.w500,
                    fontFamily: widget.fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ForumRecentTopicsStrip extends StatelessWidget {
  const _ForumRecentTopicsStrip({
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.topics,
    required this.selectedSolid,
    required this.fadeColor,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;
  final List<DialogRecentTopicItem> topics;
  final bool selectedSolid;
  final Color fadeColor;

  @override
  Widget build(BuildContext context) {
    final visible = topics.take(3).toList(growable: false);
    final animateCe = store.coreSettings
        .isAnimationEnabled(PowerSavingBits.emojiChat);
    final textColor = selectedSolid
        ? Colors.white.withValues(alpha: 0.92)
        : palette.textSecondary;
    final pillBg = selectedSolid
        ? Colors.white.withValues(alpha: 0.16)
        : palette.textSecondary.withValues(alpha: palette.isDark ? 0.12 : 0.08);

    return SizedBox(
      height: 20,
      child: ShaderMask(
        shaderCallback: (bounds) => const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: <Color>[
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          stops: <double>[0.0, 0.85, 1.0],
        ).createShader(bounds),
        blendMode: BlendMode.dstIn,
        child: ClipRect(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var i = 0; i < visible.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 4),
                  Container(
                    height: 20,
                    padding: const EdgeInsets.fromLTRB(4, 0, 6, 0),
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _ForumTopicPillIcon(
                          store: store,
                          iconEmojiId: visible[i].iconEmojiId,
                          iconColor: visible[i].iconColor,
                          selectedSolid: selectedSolid,
                          animate: animateCe,
                          fontFamily: fontFamily,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          visible[i].title.isEmpty
                              ? 'General'
                              : visible[i].title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 11.4,
                            fontWeight: FontWeight.w500,
                            height: 1.0,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ForumTopicPillIcon extends StatefulWidget {
  const _ForumTopicPillIcon({
    required this.store,
    required this.iconEmojiId,
    required this.iconColor,
    required this.selectedSolid,
    required this.animate,
    required this.fontFamily,
  });

  final ChatStore store;
  final int iconEmojiId;
  final int iconColor;
  final bool selectedSolid;
  final bool animate;
  final String? fontFamily;

  @override
  State<_ForumTopicPillIcon> createState() => _ForumTopicPillIconState();
}

class _ForumTopicPillIconState extends State<_ForumTopicPillIcon> {
  @override
  void initState() {
    super.initState();
    if (widget.iconEmojiId != 0) {
      widget.store.acquireCustomEmoji(widget.iconEmojiId, sizePx: 64);
    }
  }

  @override
  void didUpdateWidget(covariant _ForumTopicPillIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.iconEmojiId != widget.iconEmojiId ||
        oldWidget.store != widget.store) {
      if (oldWidget.iconEmojiId != 0) {
        oldWidget.store.releaseCustomEmoji(oldWidget.iconEmojiId);
      }
      if (widget.iconEmojiId != 0) {
        widget.store.acquireCustomEmoji(widget.iconEmojiId, sizePx: 64);
      }
    }
  }

  @override
  void dispose() {
    if (widget.iconEmojiId != 0) {
      widget.store.releaseCustomEmoji(widget.iconEmojiId);
    }
    super.dispose();
  }

  Widget _buildHash() {
    return SizedBox(
      width: 14,
      height: 14,
      child: Center(
        child: Text(
          '#',
          style: TextStyle(
            color: widget.selectedSolid
                ? Colors.white
                : forumTopicColorFor(widget.iconColor),
            fontSize: 12.0,
            fontWeight: FontWeight.w700,
            height: 1.0,
            fontFamily: widget.fontFamily,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.iconEmojiId == 0) {
      return _buildHash();
    }
    return ValueListenableBuilder<int>(
      valueListenable: widget.store.customEmojiNotifier(widget.iconEmojiId),
      builder: (context, _, __) {
        final frame =
            widget.store.customEmojiFrameFor(widget.iconEmojiId, sizePx: 64);
        if (frame == null) {
          return _buildHash();
        }
        return SizedBox(
          width: 14,
          height: 14,
          child: Center(
            child: AnimatedCustomEmoji(
              store: widget.store,
              docId: widget.iconEmojiId,
              size: 13,
              animate: widget.animate,
              color: widget.selectedSolid
                  ? Colors.white
                  : forumTopicColorFor(widget.iconColor),
            ),
          ),
        );
      },
    );
  }
}

class _ForumRecentChatsRail extends StatefulWidget {
  const _ForumRecentChatsRail({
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
  State<_ForumRecentChatsRail> createState() => _ForumRecentChatsRailState();
}

class _ForumRecentChatsRailState extends State<_ForumRecentChatsRail> {
  final ScrollController _railScrollCtrl = ScrollController();

  @override
  void dispose() {
    _railScrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final palette = widget.palette;
    final config = widget.config;
    final fontFamily = widget.fontFamily;
    final dialogs = store.dialogs;
    return Container(
      width: 62.0,
      decoration: BoxDecoration(
        color: palette.windowBg,
        border: Border(
          right: BorderSide(
            color: palette.divider.withValues(alpha: palette.isDark ? 0.32 : 0.65),
            width: 0.75,
          ),
        ),
      ),
      child: SmoothWheelScroll(
        controller: _railScrollCtrl,
        child: ListView.builder(
          controller: _railScrollCtrl,
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: dialogs.length,
        itemBuilder: (context, index) {
          final d = dialogs[index];
          final isSaved = _isSelfPeer(d.peerId, d.isSelf, store);
          final displayTitle = isSaved ? 'Saved Messages' : d.title;
          final active = d.peerId == store.activeForumPeerId ||
              (d.peerId == store.activePeerId && d.isForum);
          final badgeCount =
              d.unreadCount > 0 ? d.unreadCount : d.unreadMentions;
          final badgeText = _formatUnreadCount(
            badgeCount,
            config.disableNumberRounding,
          );
          final badgeColor = d.isMuted ? palette.mutedBadge : palette.unreadBadge;

          return Tooltip(
            message:
                badgeCount > 0 ? '$displayTitle ($badgeCount)' : displayTitle,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: ExteraSpringTap(
                pressScale: 0.94,
                onTap: () {
                  if (d.isForum) {
                    store.openForumPane(d.peerId);
                  } else {
                    store.closeForumPane();
                    store.openChat(d.peerId);
                  }
                },
                child: SizedBox(
                  height: 54,
                  child: Center(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: active
                                  ? palette.accent
                                  : Colors.transparent,
                              width: 2.0,
                            ),
                          ),
                          child: isSaved
                              ? _savedMessagesBadge(
                                  size: 38,
                                  palette: palette,
                                )
                              : PeerAvatar(
                                  size: 38,
                                  colorIndex: d.colorIndex,
                                  initials: d.initials,
                                  store: store,
                                  peerId: d.peerId,
                                  hasAvatar: d.hasAvatar,
                                  avatarCorners: 19,
                                ),
                        ),
                        if (badgeCount > 0)
                          Positioned(
                            right: -6,
                            bottom: -2,
                            child: Container(
                              height: 15,
                              constraints: const BoxConstraints(minWidth: 15),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3.5),
                              decoration: BoxDecoration(
                                color: badgeColor,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: palette.windowBg,
                                  width: 1.5,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                badgeText,
                                textHeightBehavior: const TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                ),
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w600,
                                  height: 1.0,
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
                ),
              ),
            ),
          );
        },
        ),
      ),
    );
  }
}

class _CompactDialogTile extends StatefulWidget {
  const _CompactDialogTile({
    super.key,
    required this.store,
    required this.dialog,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.selected,
    required this.onTap,
  });

  final ChatStore store;
  final DialogItem dialog;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CompactDialogTile> createState() => _CompactDialogTileState();
}

class _CompactDialogTileState extends State<_CompactDialogTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.dialog;
    final p = widget.palette;
    final c = widget.config;
    final isSaved = _isSelfPeer(d.peerId, d.isSelf, widget.store);
    final displayTitle = isSaved ? 'Saved Messages' : d.title;
    final badgeCount = d.unreadCount > 0 ? d.unreadCount : d.unreadMentions;
    final badgeText = _formatUnreadCount(badgeCount, c.disableNumberRounding);
    final badgeColor = d.isMuted ? p.mutedBadge : p.unreadBadge;
    final bg = widget.selected
        ? p.selectedRowSoft
        : (_hovered ? p.hoverRow : Colors.transparent);

    return Tooltip(
      message: badgeCount > 0 ? '$displayTitle ($badgeCount)' : displayTitle,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: ExteraSpringTap(
          pressScale: 0.96,
          onTap: widget.onTap,
          child: Container(
            height: 58,
            margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                isSaved
                    ? _savedMessagesBadge(size: 44, palette: p)
                    : PeerAvatar(
                        size: 44,
                        colorIndex: d.colorIndex,
                        initials: d.initials,
                        store: widget.store,
                        peerId: d.peerId,
                        hasAvatar: d.hasAvatar,
                        avatarCorners: c.avatarCorners,
                      ),
                if (badgeCount > 0)
                  Positioned(
                    right: -4,
                    top: -2,
                    child: ExteraBouncePop(
                      triggerKey: badgeCount,
                      child: Container(
                        height: 17,
                        constraints: const BoxConstraints(minWidth: 17),
                        padding: const EdgeInsets.symmetric(horizontal: 4.5),
                        decoration: BoxDecoration(
                          color: badgeColor,
                          borderRadius: BorderRadius.circular(8.5),
                          border: Border.all(color: p.windowBg, width: 1.5),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w500,
                            height: 1.0,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InColumnMessageResultRow extends StatefulWidget {
  const _InColumnMessageResultRow({
    required this.store,
    required this.item,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final GlobalSearchMessageItem item;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_InColumnMessageResultRow> createState() =>
      _InColumnMessageResultRowState();
}

class _InColumnMessageResultRowState extends State<_InColumnMessageResultRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final snippet = item.text.replaceAll('\n', ' ').trim();
    final dateStr =
        (item.msgId > 0 && item.date > 0) ? _formatDialogDate(item.date) : '';
    final preview = snippet.isNotEmpty
        ? snippet
        : (item.mediaType.isNotEmpty && item.mediaType != 'none'
            ? item.mediaType
            : 'Message');

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 40,
                colorIndex: item.colorIndex,
                initials: item.initials,
                store: widget.store,
                peerId: item.peerId,
                hasAvatar: item.hasAvatar,
                avatarCorners: widget.config.avatarCorners,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                item.peerTitle.isNotEmpty
                                    ? item.peerTitle
                                    : 'Chat ${item.peerId}',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.8,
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
                        if (dateStr.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 6),
                          Text(
                            dateStr,
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 11.2,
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
                        children: buildAppleEmojiSpans(
                          item.senderName.isNotEmpty &&
                                  item.senderName != item.peerTitle
                              ? '${item.senderName}: $preview'
                              : preview,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.6,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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

class _LoadMoreSearchRow extends StatelessWidget {
  const _LoadMoreSearchRow({
    required this.palette,
    required this.fontFamily,
    required this.loading,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: loading ? null : onTap,
          child: Container(
            height: 34,
            decoration: BoxDecoration(
              color: palette.searchBg,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: loading
                ? ExteraM3Loader(color: palette.accent, size: 18)
                : Text(
                    'Load more results',
                    style: TextStyle(
                      color: palette.accent,
                      fontSize: 12.6,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

Future<void> _showAddToFolderDialog(
  BuildContext context,
  ChatStore store,
  DialogItem dialog,
) {
  store.loadFoldersDetail();
  final p = store.palette;
  final cfg = store.config;
  final ff = ExteraTypography.fontFamily(cfg.fontMode);

  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogCtx) => _AddToFolderDialogBody(
      dialogCtx: dialogCtx,
      store: store,
      dialog: dialog,
      palette: p,
      config: cfg,
      fontFamily: ff,
    ),
  );
}

class _AddToFolderDialogBody extends StatefulWidget {
  const _AddToFolderDialogBody({
    required this.dialogCtx,
    required this.store,
    required this.dialog,
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final BuildContext dialogCtx;
  final ChatStore store;
  final DialogItem dialog;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;

  @override
  State<_AddToFolderDialogBody> createState() => _AddToFolderDialogBodyState();
}

class _AddToFolderDialogBodyState extends State<_AddToFolderDialogBody> {
  final ValueNotifier<int> _foldersDetailTick = ValueNotifier<int>(0);
  late List<ChatFolderDetail> _lastFoldersDetail;

  void _onStoreChange() {
    final next = widget.store.foldersDetail;
    if (!identical(next, _lastFoldersDetail)) {
      _lastFoldersDetail = next;
      _foldersDetailTick.value++;
    }
  }

  @override
  void initState() {
    super.initState();
    _lastFoldersDetail = widget.store.foldersDetail;
    widget.store.addListener(_onStoreChange);
  }

  @override
  void didUpdateWidget(covariant _AddToFolderDialogBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStoreChange);
      _lastFoldersDetail = widget.store.foldersDetail;
      widget.store.addListener(_onStoreChange);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChange);
    _foldersDetailTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final dialogCtx = widget.dialogCtx;
    final dialog = widget.dialog;
    final p = widget.palette;
    final cfg = widget.config;
    final ff = widget.fontFamily;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        store.dialogsTick,
        store.shellTick,
        _foldersDetailTick,
      ]),
      builder: (context, _) {
        final folders = store.foldersDetail;
          return ExteraDialogShell(
            palette: p,
            config: cfg,
            fontFamily: ff,
            title: 'Add to Folder',
            width: 360,
            maxHeight: 460,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    dialog.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontFamily: ff,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (folders.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SolarIcon('folder', size: 32, color: p.iconSecondary),
                          const SizedBox(height: 8),
                          Text(
                            'No custom folders yet',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.0,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ExteraTonalButton(
                            palette: p,
                            fontFamily: ff,
                            label: 'Manage Folders',
                            onTap: () {
                              Navigator.of(dialogCtx).pop();
                              showExteraSettingsModal(
                                context,
                                store,
                                initialPage: 'folders',
                              );
                            },
                          ),
                        ],
                      ),
                    )
                  else
                    Flexible(
                      child: SingleChildScrollView(
                        child: ExteraSectionCard(
                          palette: p,
                          radius: cfg.sectionRadius,
                          dividerIndent: 48.0,
                          children: <Widget>[
                            for (final f in folders)
                              Builder(
                                builder: (_) {
                                  final included =
                                      f.includePeerIds.contains(dialog.peerId);
                                  return ExteraSettingsRow(
                                    palette: p,
                                    fontFamily: ff,
                                    icon: f.icon.startsWith('filter_')
                                        ? f.icon
                                        : 'folder',
                                    iconColor:
                                        included ? p.accent : p.iconSecondary,
                                    title: f.title,
                                    trailing: SolarIcon(
                                      included ? 'check_circle' : 'add',
                                      size: 18,
                                      color:
                                          included ? p.accent : p.iconSecondary,
                                    ),
                                    onTap: () {
                                      final nextInc =
                                          List<int>.from(f.includePeerIds);
                                      final nextExc =
                                          List<int>.from(f.excludePeerIds);
                                      if (included) {
                                        nextInc.remove(dialog.peerId);
                                      } else {
                                        if (!nextInc.contains(dialog.peerId)) {
                                          nextInc.add(dialog.peerId);
                                        }
                                        nextExc.remove(dialog.peerId);
                                      }
                                      store.bridge.saveFolder(<String, dynamic>{
                                        'id': f.id,
                                        'title': f.title,
                                        'icon': f.iconEmoji.isNotEmpty
                                            ? f.iconEmoji
                                            : f.icon,
                                        'contacts': f.contacts,
                                        'nonContacts': f.nonContacts,
                                        'groups': f.groups,
                                        'channels': f.channels,
                                        'bots': f.bots,
                                        'excludeMuted': f.excludeMuted,
                                        'excludeRead': f.excludeRead,
                                        'excludeArchived': f.excludeArchived,
                                        'includePeerIds': nextInc
                                            .map((id) => '$id')
                                            .toList(growable: false),
                                        'excludePeerIds': nextExc
                                            .map((id) => '$id')
                                            .toList(growable: false),
                                      });
                                      store.loadFoldersDetail();
                                      store.showToast(
                                        included
                                            ? 'Removed from "${f.title}"'
                                            : 'Added to "${f.title}"',
                                      );
                                    },
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  ExteraPrimaryButton(
                    palette: p,
                    fontFamily: ff,
                    label: 'Done',
                    onTap: () => Navigator.of(dialogCtx).pop(),
                  ),
                ],
              ),
            ),
          );
        },
      );
  }
}
