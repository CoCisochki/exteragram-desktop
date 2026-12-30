part of '../peer_info_panel.dart';

class _SharedMediaSection extends StatelessWidget {
  const _SharedMediaSection({
    required this.store,
    required this.palette,
    required this.dividerStyle,
    required this.transitionMode,
    required this.fontFamily,
    required this.avatarCorners,
    required this.activeTab,
    required this.tabSwitchDir,
    required this.peerId,
    required this.isSelf,
    required this.showMembersTab,
    required this.showGiftsTab,
    this.showMediaTab = true,
    this.showFilesTab = true,
    this.showLinksTab = true,
    this.showMusicTab = true,
    this.showVoiceTab = true,
    this.showGifsTab = true,
    this.showPollsTab = false,
    this.showGroupsTab = false,
    this.showSimilarTab = false,
    required this.disableNumberRounding,
    required this.newLoadingStyle,
    required this.selectedGiftCollectionId,
    required this.onSelectGiftCollection,
    required this.canAddMembers,
    required this.participants,
    required this.items,
    required this.onSelectTab,
    required this.onAddMembers,
    required this.onTapParticipant,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final DividerStyle dividerStyle;
  final TransitionMode transitionMode;
  final String fontFamily;
  final double avatarCorners;
  final _SharedMediaTab activeTab;
  final int tabSwitchDir;
  final int peerId;
  final bool isSelf;
  final bool showMembersTab;
  final bool showGiftsTab;
  final bool showMediaTab;
  final bool showFilesTab;
  final bool showLinksTab;
  final bool showMusicTab;
  final bool showVoiceTab;
  final bool showGifsTab;
  final bool showPollsTab;
  final bool showGroupsTab;
  final bool showSimilarTab;
  final bool disableNumberRounding;
  final bool newLoadingStyle;
  final int selectedGiftCollectionId;
  final ValueChanged<int> onSelectGiftCollection;
  final bool canAddMembers;
  final List<ChatParticipantItem> participants;
  final List<ChatMessage> items;
  final void Function(_SharedMediaTab tab, int dir) onSelectTab;
  final VoidCallback onAddMembers;
  final ValueChanged<ChatParticipantItem> onTapParticipant;

  static const List<({
    _SharedMediaTab tab,
    String label,
    String icon,
    String emptyTitle,
  })> _tabs = <({
    _SharedMediaTab tab,
    String label,
    String icon,
    String emptyTitle,
  })>[
    (
      tab: _SharedMediaTab.members,
      label: 'Members',
      icon: 'group',
      emptyTitle: 'No members loaded',
    ),
    (
      tab: _SharedMediaTab.media,
      label: 'Media',
      icon: 'photo',
      emptyTitle: 'No shared media',
    ),
    (
      tab: _SharedMediaTab.files,
      label: 'Files',
      icon: 'file',
      emptyTitle: 'No shared files',
    ),
    (
      tab: _SharedMediaTab.links,
      label: 'Links',
      icon: 'link',
      emptyTitle: 'No shared links',
    ),
    (
      tab: _SharedMediaTab.music,
      label: 'Music',
      icon: 'settings_sounds',
      emptyTitle: 'No music files',
    ),
    (
      tab: _SharedMediaTab.voice,
      label: 'Voice',
      icon: 'voice',
      emptyTitle: 'No voice messages',
    ),
    (
      tab: _SharedMediaTab.gifs,
      label: 'GIFs',
      icon: 'gif',
      emptyTitle: 'No GIFs',
    ),
    (
      tab: _SharedMediaTab.polls,
      label: 'Polls',
      icon: 'settings_data',
      emptyTitle: 'No polls',
    ),
    (
      tab: _SharedMediaTab.gifts,
      label: 'Gifts',
      icon: 'gift',
      emptyTitle: 'No Star Gifts',
    ),
    (
      tab: _SharedMediaTab.groups,
      label: 'Groups',
      icon: 'group',
      emptyTitle: 'No groups in common',
    ),
    (
      tab: _SharedMediaTab.similar,
      label: 'Similar',
      icon: 'channel',
      emptyTitle: 'No similar channels',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final peerInfo = store.peerInfo?.peerId == peerId ? store.peerInfo : null;
    final commonGroups = (peerInfo != null &&
            !isSelf &&
            peerInfo.peerKind == 'user')
        ? store.commonGroupsFor(peerId)
        : const <CommonGroupItem>[];
    final similarChannels = (peerInfo != null && peerInfo.peerKind == 'channel')
        ? store.similarChannelsFor(peerId)
        : const <SimilarChannelItem>[];
    final resolvedShowPolls = showPollsTab ||
        (peerInfo != null &&
            (peerInfo.peerKind == 'group' ||
                peerInfo.peerKind == 'channel' ||
                store.sharedMediaFor(peerId, 'polls').isNotEmpty));
    final resolvedShowGroups = showGroupsTab ||
        (peerInfo != null &&
            !isSelf &&
            peerInfo.peerKind == 'user' &&
            (commonGroups.isNotEmpty ||
                peerInfo.commonGroupsCount > 0 ||
                peerInfo.commonChatsCount > 0));
    final resolvedShowSimilar = showSimilarTab ||
        (peerInfo != null &&
            peerInfo.peerKind == 'channel' &&
            similarChannels.isNotEmpty);
    final visibleTabs = _tabs.where((e) {
      return switch (e.tab) {
        _SharedMediaTab.members => showMembersTab,
        _SharedMediaTab.media => showMediaTab,
        _SharedMediaTab.files => showFilesTab,
        _SharedMediaTab.links => showLinksTab,
        _SharedMediaTab.music => showMusicTab,
        _SharedMediaTab.voice => showVoiceTab,
        _SharedMediaTab.gifs => showGifsTab,
        _SharedMediaTab.polls => resolvedShowPolls,
        _SharedMediaTab.gifts => showGiftsTab,
        _SharedMediaTab.groups => resolvedShowGroups,
        _SharedMediaTab.similar => resolvedShowSimilar,
      };
    }).toList(growable: false);
    if (visibleTabs.isEmpty) {
      return const SizedBox.shrink();
    }
    final activeSpec = visibleTabs.firstWhere(
      (e) => e.tab == activeTab,
      orElse: () => visibleTabs.first,
    );
    final resolvedTab = activeSpec.tab;
    final isMembersTab = resolvedTab == _SharedMediaTab.members;
    final isGiftsTab = resolvedTab == _SharedMediaTab.gifts;
    final isGroupsTab = resolvedTab == _SharedMediaTab.groups;
    final isSimilarTab = resolvedTab == _SharedMediaTab.similar;
    final peerGiftsAll = store.starGiftsFor(peerId);
    final giftThumbDocIds = peerGiftsAll
        .where((g) => g.docId != 0)
        .take(1)
        .map((g) => g.docId)
        .toList(growable: false);
    final allGifts = isGiftsTab ? peerGiftsAll : const <StarGiftItem>[];
    final visibleGifts = isGiftsTab
        ? (isSelf
            ? allGifts.where((g) => !g.refunded).toList(growable: false)
            : allGifts.where((g) => !g.hidden && !g.refunded).toList(growable: false))
        : const <StarGiftItem>[];
    final giftBaseList = visibleGifts;
    final giftCollections = isGiftsTab
        ? store.starGiftCollectionsFor(peerId)
        : const <StarGiftCollectionItem>[];
    final filteredGifts = selectedGiftCollectionId == 0
        ? giftBaseList
        : giftBaseList
            .where((g) => g.collectionIds.contains(selectedGiftCollectionId))
            .toList(growable: false);
    final isEmpty = isMembersTab
        ? participants.isEmpty
        : (isGroupsTab
            ? commonGroups.isEmpty
            : (isSimilarTab
                ? similarChannels.isEmpty
                : (isGiftsTab
                    ? (filteredGifts.isEmpty && giftCollections.isEmpty && !isSelf)
                    : items.isEmpty)));
    final emptySubtitle = switch (resolvedTab) {
      _SharedMediaTab.members => 'Group members will appear here once loaded',
      _SharedMediaTab.gifts => 'Gifts displayed on this profile will appear here',
      _SharedMediaTab.polls => 'Polls shared in this chat will appear here',
      _SharedMediaTab.groups => 'Groups you share with this user will appear here',
      _SharedMediaTab.similar => 'Similar channels will appear here once loaded',
      _ => 'Shared items in this chat will appear here',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SlidingMediaTabBar(
          palette: p,
          tabs: visibleTabs,
          activeTab: activeTab,
          transitionMode: transitionMode,
          fontFamily: fontFamily,
          store: store,
          giftThumbDocIds: giftThumbDocIds,
          onSelectTab: (tab) {
            final oldIdx = visibleTabs.indexWhere((e) => e.tab == activeTab);
            final newIdx = visibleTabs.indexWhere((e) => e.tab == tab);
            final dir = (oldIdx >= 0 && newIdx >= 0 && newIdx != oldIdx)
                ? (newIdx > oldIdx ? 1 : -1)
                : tabSwitchDir;
            onSelectTab(tab, dir);
          },
        ),
        if (isMembersTab && canAddMembers)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Row(
              children: <Widget>[
                Text(
                  participants.isEmpty
                      ? 'Members'
                      : '${formatGroupedInt(participants.length)} ${participants.length == 1 ? 'member' : 'members'}',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.0,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const Spacer(),
                _CompactHeaderPillButton(
                  palette: p,
                  icon: 'add',
                  label: 'Add Members',
                  fontFamily: fontFamily,
                  onTap: onAddMembers,
                ),
              ],
            ),
          ),
        ClipRect(
          child: AnimatedSwitcher(
            duration: ExteraMotion.duration(
              context,
              const Duration(milliseconds: 200),
            ),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
            layoutBuilder: (currentChild, previousChildren) {
              return Stack(
                alignment: Alignment.topCenter,
                children: <Widget>[
                  for (final prev in previousChildren)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(child: prev),
                    ),
                  if (currentChild != null) currentChild,
                ],
              );
            },
            transitionBuilder: (child, animation) {
              final dir = tabSwitchDir.toDouble();
              return AnimatedBuilder(
                animation: animation,
                child: child,
                builder: (context, inner) {
                  final isExit = animation.status == AnimationStatus.reverse;
                  final v = animation.value.clamp(0.0, 1.0);
                  final opacity = isExit
                      ? ((v - 0.55) / 0.45).clamp(0.0, 1.0)
                      : ((v - 0.45) / 0.55).clamp(0.0, 1.0);
                  final dx = isExit ? 0.0 : dir * 0.05 * (1.0 - v);
                  return Opacity(
                    opacity: opacity,
                    child: FractionalTranslation(
                      translation: Offset(dx, 0.0),
                      child: inner,
                    ),
                  );
                },
              );
            },
            child: isEmpty
                ? ColoredBox(
                    key: ValueKey<String>('${activeTab.name}:empty'),
                    color: p.settingsCard.withValues(alpha: 1.0),
                    child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          alignment: Alignment.center,
                          child: SolarIcon(
                            activeSpec.icon,
                            size: 22,
                            color: p.accent,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          activeSpec.emptyTitle,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          emptySubtitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 11.5,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ),
                    ),
                  )
                : KeyedSubtree(
                    key: ValueKey<String>('${activeTab.name}:items'),
                    child: ColoredBox(
                      color: p.settingsCard.withValues(alpha: 1.0),
                      child: _buildTabContent(
                        context,
                        giftBaseList: giftBaseList,
                        giftCollections: giftCollections,
                        filteredGifts: filteredGifts,
                        commonGroups: commonGroups,
                        similarChannels: similarChannels,
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
