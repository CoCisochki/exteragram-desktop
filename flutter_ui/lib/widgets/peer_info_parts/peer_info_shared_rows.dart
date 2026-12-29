part of '../peer_info_panel.dart';

extension _SharedMediaSectionRows on _SharedMediaSection {
  Widget _buildTabContent(
    BuildContext context, {
    required List<StarGiftItem> giftBaseList,
    required List<StarGiftCollectionItem> giftCollections,
    required List<StarGiftItem> filteredGifts,
    required List<CommonGroupItem> commonGroups,
    required List<SimilarChannelItem> similarChannels,
  }) {
    switch (activeTab) {
      case _SharedMediaTab.members:
        return _buildRowList(
          children: <Widget>[
            for (final member in participants)
              _PanelMemberRow(
                store: store,
                palette: palette,
                member: member,
                avatarCorners: avatarCorners,
                fontFamily: fontFamily,
                onTap: () => onTapParticipant(member),
              ),
          ],
        );
      case _SharedMediaTab.media:
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
            childAspectRatio: 1.0,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final msg = items[index];
            return _MediaGridTile(
              store: store,
              palette: palette,
              message: msg,
              isVideo: msg.mediaType == 'video' || msg.mediaType == 'round',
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
      case _SharedMediaTab.gifs:
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
            childAspectRatio: 1.0,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final msg = items[index];
            return _MediaGridTile(
              store: store,
              palette: palette,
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
      case _SharedMediaTab.files:
        return _buildRowList(
          children: <Widget>[
            for (final msg in items)
              _SharedFileRow(
                palette: palette,
                message: msg,
                newLoadingStyle: store.config.newLoadingStyle,
                fontFamily: fontFamily,
                onTap: () {
                  if (msg.localFilePath.isNotEmpty) {
                    store.saveMediaToDownloads(msg);
                  } else if (!msg.isDownloading) {
                    store.downloadMedia(msg);
                  }
                },
              ),
          ],
        );
      case _SharedMediaTab.links:
        return _buildRowList(
          children: <Widget>[
            for (final msg in items)
              _SharedLinkRow(
                palette: palette,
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
          ],
        );
      case _SharedMediaTab.music:
        return ValueListenableBuilder<VoicePlaybackState?>(
          valueListenable: store.voicePlaybackNotifier,
          builder: (context, vp, _) => _buildRowList(
            children: <Widget>[
              for (final msg in items)
                _PanelMusicRow(
                  palette: palette,
                  message: msg,
                  voicePlayback: vp,
                  fontFamily: fontFamily,
                  onTap: () => store.playAudioFromPlaylist(msg),
                ),
            ],
          ),
        );
      case _SharedMediaTab.voice:
        return ValueListenableBuilder<VoicePlaybackState?>(
          valueListenable: store.voicePlaybackNotifier,
          builder: (context, vp, _) => _buildRowList(
            children: <Widget>[
              for (final msg in items)
                _SharedVoiceRow(
                  palette: palette,
                  message: msg,
                  voicePlayback: vp,
                  fontFamily: fontFamily,
                  onTap: () => store.toggleVoicePlayPause(msg),
                ),
            ],
          ),
        );
      case _SharedMediaTab.polls:
        return _buildRowList(
          children: <Widget>[
            for (final msg in items)
              _SharedPollRow(
                palette: palette,
                message: msg,
                fontFamily: fontFamily,
                onTap: () => store.jumpToMessage(msg.peerId, msg.msgId),
              ),
          ],
        );
      case _SharedMediaTab.groups:
        return _buildRowList(
          children: <Widget>[
            for (final group in commonGroups)
              _SharedPeerTabRow(
                store: store,
                palette: palette,
                peerId: group.peerId,
                title: group.title,
                subtitle: group.membersCount > 0
                    ? '${formatGroupedInt(group.membersCount)} members'
                    : '',
                colorIndex: group.colorIndex,
                initials: group.initials,
                hasAvatar: group.hasAvatar,
                avatarCorners: avatarCorners,
                fontFamily: fontFamily,
                onTap: () => store.openChat(group.peerId),
              ),
          ],
        );
      case _SharedMediaTab.similar:
        return _buildRowList(
          children: <Widget>[
            for (final ch in similarChannels)
              _SharedPeerTabRow(
                store: store,
                palette: palette,
                peerId: ch.peerId,
                title: ch.title,
                subtitle: <String>[
                  if (ch.username.isNotEmpty) '@${ch.username}',
                  if (ch.subscribersCount > 0)
                    '${formatGroupedInt(ch.subscribersCount)} subscribers',
                ].join(' · '),
                colorIndex: ch.colorIndex,
                initials: ch.initials,
                hasAvatar: ch.hasAvatar,
                avatarCorners: avatarCorners,
                fontFamily: fontFamily,
                onTap: () => store.openChat(ch.peerId),
              ),
          ],
        );
      case _SharedMediaTab.gifts:
        final animateGifts = store.coreSettings
            .isAnimationEnabled(PowerSavingBits.stickersPanel);
        final showCollectionStrip = giftCollections.isNotEmpty || isSelf;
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
                      selected: selectedGiftCollectionId == 0,
                      palette: palette,
                      fontFamily: fontFamily,
                      animate: animateGifts,
                      onTap: () => onSelectGiftCollection(0),
                    ),
                    for (final col in giftCollections)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: ProfileGiftCollectionChip(
                          store: store,
                          label: col.title,
                          iconDocId: col.iconDocId,
                          selected:
                              selectedGiftCollectionId == col.collectionId,
                          palette: palette,
                          fontFamily: fontFamily,
                          animate: animateGifts,
                          onTap: () =>
                              onSelectGiftCollection(col.collectionId),
                        ),
                      ),
                    if (isSelf)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ProfileAddCollectionButton(
                          palette: palette,
                          fontFamily: fontFamily,
                          onTap: () => showStarGiftCollectionsDialog(
                            context,
                            store,
                            peerId: peerId,
                            fontFamily: fontFamily,
                            selectedCollectionId: selectedGiftCollectionId,
                            onCollectionDeleted: () =>
                                onSelectGiftCollection(0),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (filteredGifts.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                child: Text(
                  'No gifts in this collection.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.textMuted,
                    fontSize: 12.2,
                    fontFamily: fontFamily,
                  ),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                  childAspectRatio: 0.90,
                ),
                itemCount: filteredGifts.length,
                itemBuilder: (context, index) {
                  final gift = filteredGifts[index];
                  return ProfileGiftGridTile(
                    store: store,
                    palette: palette,
                    gift: gift,
                    animate: animateGifts,
                    autoAnimate: index < 9,
                    fontFamily: fontFamily,
                    disableNumberRounding: disableNumberRounding,
                    streamKey:
                        'panel_grid:$peerId:${gift.savedId.isNotEmpty ? gift.savedId : '${gift.docId}:$index'}',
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
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                child: store.starGiftsLoadingMoreFor(peerId)
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: ExteraM3Loader(
                            color: palette.accent,
                            size: 22,
                            enabled: newLoadingStyle,
                          ),
                        ),
                      )
                    : ExteraTonalButton(
                        palette: palette,
                        fontFamily: fontFamily,
                        label: 'Load More Gifts',
                        height: 36,
                        onTap: () => store.loadMoreStarGifts(
                          peerId,
                          collectionId: 0,
                        ),
                      ),
              ),
            if (isSelf)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                child: Center(
                  child: ProfileSendGiftsCtaPill(
                    palette: palette,
                    fontFamily: fontFamily,
                    onTap: () => showSendStarGiftModal(
                      context,
                      store,
                      peerId: 0,
                    ),
                  ),
                ),
              ),
          ],
        );
    }
  }

  Widget _buildRowList({required List<Widget> children}) {
    final rows = <Widget>[];
    final dividerColor = palette.divider.withValues(
      alpha: palette.isDark ? 0.36 : 0.72,
    );
    for (var i = 0; i < children.length; i++) {
      if (i > 0 && dividerStyle == DividerStyle.line) {
        rows.add(
          Container(
            height: 0.75,
            margin: const EdgeInsets.only(left: 58),
            color: dividerColor,
          ),
        );
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    );
  }
}

class _SharedPollRow extends StatelessWidget {
  const _SharedPollRow({
    required this.palette,
    required this.message,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final ChatMessage message;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final poll = message.poll;
    final question = poll != null && poll.question.trim().isNotEmpty
        ? poll.question.trim()
        : (message.text.trim().isNotEmpty ? message.text.trim() : 'Poll');
    final meta = poll == null
        ? message.fromName.trim()
        : <String>[
            if (poll.quiz) 'Quiz' else 'Poll',
            if (poll.closed) 'Closed',
            if (poll.totalVoters > 0)
              '${formatGroupedInt(poll.totalVoters)} ${poll.totalVoters == 1 ? 'vote' : 'votes'}',
          ].join(' · ');
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: palette.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  'settings_data',
                  size: 18,
                  color: palette.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      question,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (meta.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textMuted,
                          fontSize: 11.5,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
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

class _SharedPeerTabRow extends StatelessWidget {
  const _SharedPeerTabRow({
    required this.store,
    required this.palette,
    required this.peerId,
    required this.title,
    required this.subtitle,
    required this.colorIndex,
    required this.initials,
    required this.hasAvatar,
    required this.avatarCorners,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final int peerId;
  final String title;
  final String subtitle;
  final int colorIndex;
  final String initials;
  final bool hasAvatar;
  final double avatarCorners;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 38,
                colorIndex: colorIndex,
                initials: initials,
                store: store,
                peerId: peerId,
                hasAvatar: hasAvatar,
                avatarCorners: avatarCorners,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13.4,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11.6,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SolarIcon('chevron_right', size: 16, color: palette.iconSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
