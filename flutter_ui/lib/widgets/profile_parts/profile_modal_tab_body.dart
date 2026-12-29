part of '../profile_modal.dart';

extension _PeerProfileModalTabBody on _PeerProfileModalState {
  List<Widget> _buildProfileTabSlivers(
    BuildContext context, {
    required ChatStore store,
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required _ResolvedProfileData data,
    required int pid,
    required List<_ProfileTabEntry> tabs,
    required List<int> giftTabThumbs,
    required List<StarGiftItem> gifts,
    required List<CommonGroupItem> commonGroups,
    required ChatAdminState? admin,
    required bool allowStaticBlur,
    required bool useBlur,
    required bool canBlockPeer,
    required bool isBlocked,
  }) {
    return <Widget>[
      if (tabs.isNotEmpty) ...<Widget>[
        SliverPersistentHeader(
          pinned: true,
          delegate: _ProfileTabBarHeaderDelegate(
            height: 54,
            backgroundColor: Colors.transparent,
            dividerColor: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  14, 6, 14, 6),
              child: ClipRRect(
                borderRadius:
                    BorderRadius.circular(999),
                child: exteraOptionalBlur(
                  enabled: useBlur && allowStaticBlur,
                  sigmaX: useBlur ? 18 : 0,
                  sigmaY: useBlur ? 18 : 0,
                  tileMode: TileMode.clamp,
                  child: Container(
                    decoration: BoxDecoration(
                      color: p.settingsCard.withValues(
                        alpha: useBlur
                            ? (p.isDark ? 0.84 : 0.90)
                            : 0.98,
                      ),
                      borderRadius:
                          BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(
                          alpha: p.isDark ? 0.12 : 0.55,
                        ),
                        width: 0.8,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: _SlidingProfileTabBar(
                      tabs: tabs,
                      activeTab: _activeTab,
                      palette: p,
                      fontFamily: fontFamily,
                      store: store,
                      giftThumbDocIds: giftTabThumbs,
                      onSelectTab: (tab) => _selectTab(
                        tab,
                        tabs: tabs,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding:
                const EdgeInsets.fromLTRB(14, 4, 14, 20),
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.stretch,
              children: <Widget>[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.settingsCard.withValues(alpha: 1.0),
                    borderRadius:
                        BorderRadius.circular(20),
                  ),
                  child: ClipRRect(
                    borderRadius:
                        BorderRadius.circular(20),
                    child: AnimatedSwitcher(
                      duration: ExteraMotion.duration(
                        context,
                        const Duration(
                            milliseconds: 200),
                      ),
                      switchInCurve:
                          Curves.easeOutCubic,
                      switchOutCurve: Curves.easeOutCubic,
                      layoutBuilder:
                          (currentChild, previousChildren) {
                        return ClipRect(
                          child: Stack(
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
                          ),
                        );
                      },
                      transitionBuilder:
                          (child, animation) {
                        return AnimatedBuilder(
                          animation: animation,
                          child: child,
                          builder: (context, inner) {
                            final isExit =
                                animation.status == AnimationStatus.reverse;
                            final v = animation.value.clamp(0.0, 1.0);
                            final opacity = isExit
                                ? ((v - 0.55) / 0.45).clamp(0.0, 1.0)
                                : ((v - 0.50) / 0.50).clamp(0.0, 1.0);
                            final dir = _tabSwitchDir.toDouble();
                            final dx = isExit
                                ? -dir * 0.05 * (1.0 - v)
                                : dir * 0.05 * (1.0 - v);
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
                      child: KeyedSubtree(
                        key: ValueKey<_ProfileTab>(
                            _activeTab),
                        child: ColoredBox(
                          color: p.settingsCard.withValues(alpha: 1.0),
                          child: _buildTabBody(
                            context,
                            store,
                            pid,
                            p,
                            config,
                            fontFamily,
                            gifts,
                            commonGroups,
                            isSelf: data.isSelf,
                            canAddMembers: data.peerKind == 'group' ||
                                (admin?.canInvite ?? false),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (canBlockPeer) ...<Widget>[
                  const SizedBox(height: 12),
                  ExteraSectionCard(
                    palette: p,
                    margin: EdgeInsets.zero,
                    radius: 20,
                    showDividers: false,
                    children: <Widget>[
                      ExteraDestructiveRow(
                        palette: p,
                        fontFamily: fontFamily,
                        icon: 'block',
                        title: isBlocked
                            ? 'Unblock User'
                            : 'Block User',
                        onTap: () =>
                            _togglePeerBlocked(pid),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ] else if (canBlockPeer)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                14, 8, 14, 20),
            child: ExteraSectionCard(
              palette: p,
              margin: EdgeInsets.zero,
              radius: 20,
              showDividers: false,
              children: <Widget>[
                ExteraDestructiveRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'block',
                  title: isBlocked
                      ? 'Unblock User'
                      : 'Block User',
                  onTap: () => _togglePeerBlocked(pid),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Widget _buildTabBody(
    BuildContext context,
    ChatStore store,
    int peerId,
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
    List<StarGiftItem> gifts,
    List<CommonGroupItem> commonGroups, {
    required bool isSelf,
    bool canAddMembers = false,
  }) {
    switch (_activeTab) {
      case _ProfileTab.posts:
        final stories = store.peerStoriesFor(peerId).isNotEmpty
            ? store.peerStoriesFor(peerId)
            : (isSelf ? store.storySavedProfile : const <StoryItem>[]);
        if (stories.isEmpty) {
          return _EmptyTabState(
            icon: 'photo',
            title: 'No posts yet...',
            subtitle: isSelf
                ? 'Publish photos and videos to display on your profile page'
                : 'Story posts published to this profile will appear here.',
            palette: p,
            fontFamily: fontFamily,
            actionButton: isSelf
                ? ExteraPrimaryButton(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'camera',
                    label: 'Add a post',
                    radius: 999,
                    height: 40,
                    onTap: () => StoryComposerModal.show(
                      context,
                      store,
                      targetPeerId: peerId,
                    ),
                  )
                : null,
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
            childAspectRatio: 0.72,
          ),
          itemCount: stories.length,
          itemBuilder: (context, index) {
            final story = stories[index];
            return _ProfileStoryGridTile(
              store: store,
              palette: p,
              peerId: peerId,
              story: story,
              fontFamily: fontFamily,
              onTap: () => showStoryViewerDialog(
                context,
                store,
                peerId,
                initialStoryId: story.id,
                archiveStories: stories,
              ),
            );
          },
        );
      case _ProfileTab.archivedPosts:
        final archived = store.storyArchive;
        if (archived.isEmpty) {
          return _EmptyTabState(
            icon: 'archive',
            title: 'No archived posts yet.',
            subtitle: 'Archived profile story posts will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
            childAspectRatio: 0.72,
          ),
          itemCount: archived.length,
          itemBuilder: (context, index) {
            final story = archived[index];
            return _ProfileStoryGridTile(
              store: store,
              palette: p,
              peerId: peerId,
              story: story,
              fontFamily: fontFamily,
              onTap: () => showStoryViewerDialog(
                context,
                store,
                peerId,
                initialStoryId: story.id,
                archiveStories: archived,
              ),
            );
          },
        );
      case _ProfileTab.members:
        final participants = store.chatParticipantsFor(peerId, 'recent');
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (canAddMembers)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: Row(
                  children: <Widget>[
                    Text(
                      participants.isEmpty
                          ? 'Members'
                          : '${formatGroupedInt(participants.length)} ${participants.length == 1 ? 'member' : 'members'}',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const Spacer(),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => showChatAdminModal(
                          context,
                          store,
                          peerId,
                          initialTab: 1,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              SolarIcon('add', size: 13, color: p.accent),
                              const SizedBox(width: 5),
                              Text(
                                'Add Members',
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 11.6,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (participants.isEmpty)
              _EmptyTabState(
                icon: 'group',
                title: 'No Members Loaded',
                subtitle: 'Group members will appear here.',
                palette: p,
                fontFamily: fontFamily,
              )
            else ...<Widget>[
              for (final member in participants)
                _ProfileMemberRow(
                  store: store,
                  palette: p,
                  member: member,
                  avatarCorners: config.avatarCorners,
                  fontFamily: fontFamily,
                  onTap: () => showPeerProfileModal(
                    context,
                    store,
                    peerId: member.peerId,
                  ),
                ),
              const SizedBox(height: 6),
            ],
          ],
        );
      case _ProfileTab.media:
        final items = store.sharedMediaFor(peerId, 'media');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'photo',
            title: 'No Shared Media',
            subtitle: 'Photos and videos from this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final msg = items[index];
            final isVideo =
                msg.mediaType == 'video' || msg.mediaType == 'round';
            return _MediaThumbTile(
              store: store,
              palette: p,
              message: msg,
              isVideo: isVideo,
              fontFamily: fontFamily,
              onTap: () => showMediaViewerDialog(
                context,
                store,
                initialMessage: msg,
                galleryMessages: items,
              ),
            );
          },
        );
      case _ProfileTab.music:
        final items = store.sharedMediaFor(peerId, 'music');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'settings_sounds',
            title: 'No Music Files',
            subtitle: 'Audio tracks shared in this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return ValueListenableBuilder<VoicePlaybackState?>(
          valueListenable: store.voicePlaybackNotifier,
          builder: (context, vp, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final msg in items)
                _MusicListRow(
                  palette: p,
                  message: msg,
                  voicePlayback: vp,
                  fontFamily: fontFamily,
                  onTap: () => store.playAudioFromPlaylist(msg),
                ),
              const SizedBox(height: 6),
            ],
          ),
        );
      case _ProfileTab.gifs:
        final items = store.sharedMediaFor(peerId, 'gifs');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'gif',
            title: 'No GIFs',
            subtitle: 'GIF animations from this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final msg = items[index];
            return _MediaThumbTile(
              store: store,
              palette: p,
              message: msg,
              isVideo: false,
              isGif: true,
              fontFamily: fontFamily,
              onTap: () => showMediaViewerDialog(
                context,
                store,
                initialMessage: msg,
                galleryMessages: items,
              ),
            );
          },
        );
      case _ProfileTab.files:
        final items = store.sharedMediaFor(peerId, 'files');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'file',
            title: 'No Shared Files',
            subtitle: 'Documents shared in this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final msg in items)
              _FileListRow(
                palette: p,
                message: msg,
                newLoadingStyle: config.newLoadingStyle,
                fontFamily: fontFamily,
                onTap: () {
                  if (msg.localFilePath.isNotEmpty) {
                    store.saveMediaToDownloads(msg);
                  } else if (!msg.isDownloading) {
                    store.downloadMedia(msg);
                  }
                },
              ),
            const SizedBox(height: 6),
          ],
        );
      case _ProfileTab.links:
        final items = store.sharedMediaFor(peerId, 'links');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'link',
            title: 'No Shared Links',
            subtitle: 'Links shared in this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final msg in items)
              _LinkListRow(
                palette: p,
                message: msg,
                fontFamily: fontFamily,
                onOpenUrl: (url) {
                  if (url.isNotEmpty) {
                    unawaited(
                      openExternalUrl(url).then((ok) {
                        if (!ok) {
                          Clipboard.setData(ClipboardData(text: url));
                          store.showToast('Link copied');
                        }
                      }),
                    );
                  }
                },
              ),
            const SizedBox(height: 6),
          ],
        );
      case _ProfileTab.voice:
        final items = store.sharedMediaFor(peerId, 'voice');
        if (items.isEmpty) {
          return _EmptyTabState(
            icon: 'voice',
            title: 'No Voice Messages',
            subtitle: 'Voice messages from this chat will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return ValueListenableBuilder<VoicePlaybackState?>(
          valueListenable: store.voicePlaybackNotifier,
          builder: (context, vp, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final msg in items)
                _VoiceListRow(
                  palette: p,
                  message: msg,
                  voicePlayback: vp,
                  fontFamily: fontFamily,
                  onTap: () => store.toggleVoicePlayPause(msg),
                ),
              const SizedBox(height: 6),
            ],
          ),
        );
      case _ProfileTab.gifts:
        final visibleGifts = isSelf
            ? gifts.where((g) => !g.refunded).toList(growable: false)
            : gifts
                .where((g) => !g.hidden && !g.refunded)
                .toList(growable: false);
        final baseList = visibleGifts.isNotEmpty || isSelf ? visibleGifts : gifts;
        final collections = store.starGiftCollectionsFor(peerId);
        final list = _selectedCollectionId == 0
            ? baseList
            : baseList
                .where((g) => g.collectionIds.contains(_selectedCollectionId))
                .toList(growable: false);
        final showCollectionStrip = collections.isNotEmpty || isSelf;
        final animateGifts = store.coreSettings
            .isAnimationEnabled(PowerSavingBits.stickersPanel);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showCollectionStrip)
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                  children: <Widget>[
                    ProfileGiftCollectionChip(
                      store: store,
                      label: 'All Gifts',
                      selected: _selectedCollectionId == 0,
                      palette: p,
                      fontFamily: fontFamily,
                      animate: animateGifts,
                      onTap: () => _setState(() => _selectedCollectionId = 0),
                    ),
                    for (final col in collections)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: ProfileGiftCollectionChip(
                          store: store,
                          label: col.title,
                          iconDocId: col.iconDocId,
                          selected: _selectedCollectionId == col.collectionId,
                          palette: p,
                          fontFamily: fontFamily,
                          animate: animateGifts,
                          onTap: () => _setState(
                            () => _selectedCollectionId = col.collectionId,
                          ),
                        ),
                      ),
                    if (isSelf)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ProfileAddCollectionButton(
                          palette: p,
                          fontFamily: fontFamily,
                          onTap: () => _openManageCollectionsModal(
                            peerId,
                            p,
                            config,
                            fontFamily,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (list.isEmpty)
              _EmptyTabState(
                icon: 'gift',
                title: _selectedCollectionId != 0
                    ? 'No Gifts in Collection'
                    : 'No Star Gifts',
                subtitle: _selectedCollectionId != 0
                    ? 'Assign gifts to this collection from their detail sheet.'
                    : 'Gifts displayed on this profile will appear here.',
                palette: p,
                fontFamily: fontFamily,
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(10, 4, 10, isSelf ? 66 : 12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: 112,
                ),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final gift = list[index];
                  return _GiftGridTile(
                    store: store,
                    palette: p,
                    gift: gift,
                    animate: animateGifts,
                    autoAnimate: index < 12,
                    fontFamily: fontFamily,
                    disableNumberRounding: config.disableNumberRounding,
                    streamKey:
                        'profile_grid:$peerId:${gift.savedId.isNotEmpty ? gift.savedId : '${gift.docId}:$index'}',
                    onTap: () => StarGiftDetailModal.show(
                      context,
                      store,
                      gift,
                      peerId: peerId,
                      isOwner: isSelf,
                    ),
                  );
                },
              ),
            if (store.hasMoreStarGiftsFor(peerId))
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: store.starGiftsLoadingMoreFor(peerId)
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: ExteraM3Loader(
                            color: p.accent,
                            size: 24,
                            enabled: config.newLoadingStyle,
                          ),
                        ),
                      )
                    : ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Load More Gifts',
                        height: 38,
                        onTap: () => store.loadMoreStarGifts(
                          peerId,
                          collectionId: 0,
                        ),
                      ),
              ),
          ],
        );
      case _ProfileTab.groups:
        if (commonGroups.isEmpty) {
          return _EmptyTabState(
            icon: 'group',
            title: 'No Groups in Common',
            subtitle: 'Groups you share with this user will appear here.',
            palette: p,
            fontFamily: fontFamily,
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final group in commonGroups)
              _CommonGroupRow(
                store: store,
                palette: p,
                group: group,
                avatarCorners: config.avatarCorners,
                fontFamily: fontFamily,
                onTap: () {
                  Navigator.of(context).pop();
                  store.openChat(group.peerId);
                },
              ),
            const SizedBox(height: 6),
          ],
        );
    }
  }
}
