import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../state/controllers/performance_controller.dart';
import '../state/extera_config.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'apple_emoji_atlas.dart';
import 'channel_feed_modal.dart';
import 'csd_window_frame.dart';
import 'dialogs/forum_row_topics_strip.dart';
import 'extera_m3_controls.dart';
import 'extera_settings_modal.dart';
import 'forum_topics_pane.dart';
import 'glass_surface.dart';
import 'global_search_modal.dart';
import 'main_menu_drawer.dart';
import 'peer_avatar.dart';
import 'peer_badges_row.dart';
import 'profile_modal.dart';
import 'settings/settings_routes.dart';
import 'smooth_scroll.dart';
import 'solar_icon.dart';
import 'stories_rail.dart';
import 'wallet_modal.dart';

part 'dialogs/column_parts/column_header_widgets.dart';
part 'dialogs/column_parts/dialog_context_menus.dart';
part 'dialogs/column_parts/dialog_row.dart';
part 'dialogs/column_parts/dialog_row_actions.dart';
part 'dialogs/column_parts/dialog_row_helpers.dart';
part 'dialogs/column_parts/dialog_search_rows.dart';
part 'dialogs/column_parts/dialogs_column_list.dart';
part 'dialogs/column_parts/dialogs_column_search.dart';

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
  String? _pillFilter;

  bool _matchesPillFilter(DialogItem d, String filter) {
    return switch (filter) {
      'unread' =>
        d.unreadCount > 0 || d.unreadMentions > 0 || d.unreadReactionsCount > 0,
      'groups' => d.peerKind == 'group',
      'channels' => d.peerKind == 'channel',
      _ => true,
    };
  }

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
    final activePillFilter =
        (!inSearchMode && config.pillStack) ? _pillFilter : null;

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
        child: ClipRect(
          child: AnimatedSwitcher(
            duration: ExteraMotion.duration(
              context,
              const Duration(milliseconds: 180),
            ),
            switchInCurve: ExteraSprings.smooth,
            switchOutCurve: ExteraSprings.smooth,
            layoutBuilder: (currentChild, previousChildren) => Stack(
              fit: StackFit.expand,
              children: <Widget>[
                for (final prev in previousChildren)
                  IgnorePointer(child: prev),
                if (currentChild != null) currentChild,
              ],
            ),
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
                ? ColoredBox(
                    key: ValueKey<int>(store.activeForumPeerId),
                    color: p.windowBg,
                    child: Row(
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
                    ),
                  )
                : ColoredBox(
                    key: const ValueKey<String>('dialogs_root'),
                    color: p.windowBg,
                    child: Column(
                      children: <Widget>[
            if (config.hideDialogsSearchBar && !inSearchMode)
              SizedBox(
                height: ExteraTokens.topBarHeight,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Positioned.fill(
                      child: WindowDragArea(
                        bridge: store.bridge,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            widget.showMenuButton ? 6 : 14,
                            0,
                            10,
                            0,
                          ),
                          child: Align(
                            alignment: config.centerTitle
                                ? Alignment.center
                                : Alignment.centerLeft,
                            child: Padding(
                              padding: EdgeInsets.only(
                                left: (!config.centerTitle &&
                                        widget.showMenuButton)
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
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        widget.showMenuButton ? 6 : 14,
                        0,
                        10,
                        0,
                      ),
                      child: Row(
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
                              icon: 'privacy',
                              palette: p,
                              compact: true,
                              onTap: store.lockPasscode,
                            ),
                          ],
                          if (!inSearchMode && widget.width >= 290.0) ...<Widget>[
                            const SizedBox(width: 2),
                            _HeaderIconButton(
                              tooltip: 'Channel Feed',
                              icon: 'list_channel',
                              palette: p,
                              compact: true,
                              onTap: () =>
                                  showChannelFeedModal(context, store),
                            ),
                          ],
                          if (!inSearchMode &&
                              connState == 'connected' &&
                              widget.width >= 260.0) ...<Widget>[
                            const SizedBox(width: 2),
                            _HeaderWalletButton(
                              tooltip: 'Wallet',
                              palette: p,
                              compact: true,
                              onTap: () => showWalletModal(context, store),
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
                    ),
                  ],
                ),
              )
            else
              SizedBox(
                height: ExteraTokens.topBarHeight,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Positioned.fill(
                      child: WindowDragArea(
                        bridge: store.bridge,
                        child: const SizedBox.expand(),
                      ),
                    ),
                    Padding(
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
                              child: Listener(
                                // Block WindowDragArea underneath so clicking/selecting inside Search never initiates window drag.
                                behavior: HitTestBehavior.opaque,
                                child: Stack(
                                  alignment: Alignment.centerRight,
                                  children: <Widget>[
                                    ExteraSearchBar(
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
                                    if (!inSearchMode &&
                                        store.passcodeState.hasPasscode)
                                      Positioned(
                                        right: 4,
                                        child: _SearchBarLockButton(
                                          palette: p,
                                          onTap: store.lockPasscode,
                                        ),
                                      ),
                                  ],
                                ),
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
                          if (!inSearchMode && widget.width >= 300.0) ...<Widget>[
                            const SizedBox(width: 4),
                            _HeaderIconButton(
                              tooltip: 'Channel Feed',
                              icon: 'list_channel',
                              palette: p,
                              compact: true,
                              onTap: () => showChannelFeedModal(context, store),
                            ),
                          ],
                          if (!inSearchMode &&
                              connState == 'connected' &&
                              widget.width >= 280.0) ...<Widget>[
                            const SizedBox(width: 4),
                            _HeaderWalletButton(
                              tooltip: 'Wallet',
                              palette: p,
                              compact: true,
                              onTap: () => showWalletModal(context, store),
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
                  ],
                ),
              ),
            if (!inSearchMode && config.pillStack)
              _PillStackBar(
                palette: p,
                fontFamily: fontFamily,
                selected: _pillFilter,
                onToggle: (id) => setState(
                  () => _pillFilter = _pillFilter == id ? null : id,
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
                      activePillFilter: activePillFilter,
                    ),
            ),
          ],
        ),
        ),
        ),
        ),
      ),
    );
  }

  void _setState(VoidCallback fn) => setState(fn);
}

class _HeaderWalletButton extends StatefulWidget {
  const _HeaderWalletButton({
    required this.tooltip,
    required this.palette,
    required this.onTap,
    this.compact = false,
  });

  final String tooltip;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<_HeaderWalletButton> createState() => _HeaderWalletButtonState();
}

class _HeaderWalletButtonState extends State<_HeaderWalletButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final boxSize = widget.compact ? 34.0 : 40.0;
    final iconSize = widget.compact ? 18.0 : 20.0;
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
            child: TonDiamondIcon(size: iconSize),
          ),
        ),
      ),
    );
  }
}
