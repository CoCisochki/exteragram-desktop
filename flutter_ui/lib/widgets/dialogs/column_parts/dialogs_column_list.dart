part of '../../dialogs_column.dart';

extension _DialogsColumnList on _DialogsColumnState {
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
                  cacheExtent: PerformanceController.instance.policy.isPotato
                      ? 250.0
                      : 600.0,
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
                      _searchFocus.unfocus();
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

  Widget _buildDialogList({
    required ChatStore store,
    required ExteraConfig config,
    required ExteraPalette palette,
    required String fontFamily,
    required double rowHeight,
    String? activePillFilter,
  }) {
    final visibleDialogs = activePillFilter == null
        ? store.dialogs
        : store.dialogs
            .where((d) => _matchesPillFilter(d, activePillFilter))
            .toList(growable: false);
    final showGlobalSearch = activePillFilter == null &&
        store.dialogSearch.trim().length >= 2 &&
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

    final showArchiveShortcut = activePillFilter == null &&
        widget.showMenuButton &&
        store.activeFolderKind == 0 &&
        store.dialogSearch.isEmpty &&
        store.hasArchive &&
        !config.hideArchiveFolder;

    if (visibleDialogs.isEmpty &&
        globalPeers.isEmpty &&
        !showArchiveShortcut) {
      final emptyText = switch (activePillFilter) {
        'unread' => 'No unread chats',
        'groups' => 'No groups',
        'channels' => 'No channels',
        _ => store.dialogSearch.isEmpty
            ? 'No chats loaded'
            : 'No matching chats',
      };
      return Center(
        child: Text(
          emptyText,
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
          cacheExtent: PerformanceController.instance.policy.isPotato
              ? 250.0
              : 600.0,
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
              onToggleCollapse: () => _setState(
                () => _archiveBannerCollapsed = !_archiveBannerCollapsed,
              ),
              onHideArchive: () => store.updateConfig(
                (c) => c.copyWith(hideArchiveFolder: true),
              ),
              onTap: () => store.selectFolder(1, 0),
            ),
          ),
        if (visibleDialogs.isNotEmpty)
          SliverVariedExtentList(
            itemExtentBuilder: (index, _) {
              if (index < 0 || index >= visibleDialogs.length) {
                return null;
              }
              final d = visibleDialogs[index];
              if (hasForumRowTopics(store, d)) {
                return 94.0;
              }
              return rowHeight;
            },
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final dialog = visibleDialogs[index];
                return _DialogRow(
                  key: ValueKey<int>(dialog.peerId),
                  store: store,
                  dialog: dialog,
                  palette: palette,
                  config: config,
                  fontFamily: fontFamily,
                  selected: dialog.peerId == store.activePeerId,
                  onTap: () {
                    _searchFocus.unfocus();
                    if (dialog.isForum) {
                      store.openForumPane(dialog.peerId);
                    } else {
                      store.openChat(dialog.peerId);
                    }
                  },
                );
              },
              childCount: visibleDialogs.length,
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
                    _searchFocus.unfocus();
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
          cacheExtent: PerformanceController.instance.policy.isPotato
              ? 250.0
              : 600.0,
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
                            shape: (d.isForum && !config.singleCornerRadius)
                                ? BoxShape.rectangle
                                : BoxShape.circle,
                            borderRadius:
                                (d.isForum && !config.singleCornerRadius)
                                    ? BorderRadius.circular(38 * 0.28 + 3)
                                    : null,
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
                                  isForum: d.isForum,
                                  squareForumAvatars:
                                      !config.singleCornerRadius,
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
                        isForum: d.isForum,
                        squareForumAvatars: !c.singleCornerRadius,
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
