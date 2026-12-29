part of '../../dialogs_column.dart';

extension _DialogsColumnSearch on _DialogsColumnState {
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
        itemCount: _DialogsColumnState._kInColSearchTabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          final tab = _DialogsColumnState._kInColSearchTabs[index];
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
                                          isForum: rd.isForum,
                                          squareForumAvatars:
                                              !config.singleCornerRadius,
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
}
