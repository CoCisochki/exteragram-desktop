part of '../profile_modal.dart';

extension _PeerProfileModalHeroSliver on _PeerProfileModalState {
  Widget _buildProfileHeroSliver(
    BuildContext context, {
    required ChatStore store,
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required _ResolvedProfileData data,
    required int pid,
    required PeerInfo? info,
    required String bareId,
    required List<StarGiftItem> gifts,
    required List<CommonGroupItem> commonGroups,
    required bool isGroupOrChannel,
    required bool canEditChat,
    required bool showQrButton,
    required bool allowStaticBlur,
    required bool useBlur,
    required double heroHeight,
    required Color heroCenter,
    required Color heroEdge,
    required int heroPatternDocId,
    required int heroPatternColor,
    required bool animateGifts,
    required List<StarGiftItem> floatingUniqueGifts,
    required StarGiftItem? badgeGift,
    required bool showExteraBadgePill,
    required int exteraBadgePillNumber,
    required int exteraBadgePillDocId,
    required bool hasFloatingBadgePill,
    required bool showBalancePill,
    required int starLevel,
    required VoidCallback handleTapEmojiStatus,
    required Widget Function() buildActionRow,
  }) {
    return
    TweenAnimationBuilder<double>(
      tween: Tween<double>(end: heroHeight),
      duration: ExteraMotion.duration(
        context,
        const Duration(milliseconds: 240),
      ),
      curve: Curves.easeOutCubic,
      builder: (context, animHeroH, _) {
        return SliverAppBar(
          pinned: true,
          elevation: 0,
          scrolledUnderElevation: 0,
          automaticallyImplyLeading: false,
          toolbarHeight: 58,
          collapsedHeight: 58,
          expandedHeight: animHeroH,
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          flexibleSpace: LayoutBuilder(
            builder: (context, constraints) {
              final curH = constraints.biggest.height;
              final span =
                  math.max(1.0, animHeroH - 58.0);
              final collapseT =
                  ((animHeroH - curH) / span)
                      .clamp(0.0, 1.0);
              final contentOpacity =
                  (1.0 - collapseT * 1.45)
                      .clamp(0.0, 1.0);
              final showBarTitle = collapseT >= 0.72;
              final useTabSubtitle =
                  collapseT >= 0.86;
              final barAlpha = useBlur
                  ? (collapseT * 0.72)
                      .clamp(0.0, 0.72)
                  : Curves.easeIn
                      .transform(collapseT)
                      .clamp(0.0, 0.96);
              final barBg = p.settingsCanvas
                  .withValues(alpha: barAlpha);
              final isLightCollapsed = showBarTitle &&
                  !p.isDark &&
                  !useBlur;
              final iconCol = isLightCollapsed
                  ? p.iconPrimary
                  : Colors.white;
              final iconHover = isLightCollapsed
                  ? p.hoverRow
                  : Colors.white
                      .withValues(alpha: 0.24);
              final iconBase = isLightCollapsed
                  ? Colors.transparent
                  : Colors.black
                      .withValues(alpha: 0.28);
              final barTitleColor = (useBlur &&
                      !p.isDark &&
                      showBarTitle)
                  ? p.textPrimary
                  : (showBarTitle && !p.isDark
                      ? p.textPrimary
                      : Colors.white);
              final barSubColor =
                  (showBarTitle && !p.isDark)
                      ? p.textSecondary
                      : Colors.white
                          .withValues(alpha: 0.78);

              return ClipRect(
                child: Stack(
                  key: _heroStackKey,
                  fit: StackFit.expand,
                  children: <Widget>[
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center:
                              const Alignment(0, -0.35),
                          radius: 1.2,
                          colors: <Color>[
                            heroCenter,
                            heroEdge,
                          ],
                        ),
                      ),
                    ),
                    if (!_avatarExpanded) ...<Widget>[
                      if (heroPatternDocId != 0)
                        TelegramProfileAvatarPatternOverlay(
                          store: store,
                          patternDocId:
                              heroPatternDocId,
                          patternColor:
                              heroPatternColor != 0
                                  ? _resolveGiftColor(
                                      heroPatternColor,
                                    )
                                  : Colors.white,
                          avatarSize: 88,
                          avatarTop: 52,
                          scrollProgress: collapseT,
                        )
                      else if ((data.info
                                  ?.profileBackgroundEmojiId ??
                              0) !=
                          0)
                        Opacity(
                          opacity: contentOpacity,
                          child:
                              ProfileBackgroundEmojiLayer(
                            store: store,
                            emojiId: data.info!
                                .profileBackgroundEmojiId,
                            heroCenter: heroCenter,
                            heroEdge: heroEdge,
                          ),
                        ),
                    ],
                    if (contentOpacity > 0.01)
                      Opacity(
                        opacity: contentOpacity,
                        child: AnimatedSwitcher(
                          duration:
                              ExteraMotion.duration(
                            context,
                            const Duration(
                                milliseconds: 220),
                          ),
                          switchInCurve:
                              Curves.easeOutCubic,
                          switchOutCurve:
                              Curves.easeOutCubic,
                          layoutBuilder:
                              (currentChild, previousChildren) {
                            return Stack(
                              fit: StackFit.expand,
                              children: <Widget>[
                                for (final prev in previousChildren)
                                  IgnorePointer(child: prev),
                                if (currentChild != null) currentChild,
                              ],
                            );
                          },
                          child: _avatarExpanded
                              ? _buildExpandedAvatarHero(
                                  context,
                                  store: store,
                                  pid: pid,
                                  title: data.title,
                                  subtitle:
                                      data.subtitle,
                                  peerKind:
                                      data.peerKind,
                                  colorIndex:
                                      data.colorIndex,
                                  initials:
                                      data.initials,
                                  hasAvatar:
                                      data.hasAvatar,
                                  isVerified:
                                      data.isVerified,
                                  isPremium:
                                      data.isPremium,
                                  isScam: data.isScam,
                                  isFake: data.isFake,
                                  emojiStatusDocId: data
                                      .emojiStatusDocId,
                                  isSelf: data.isSelf,
                                  membersCount: data
                                      .membersCount,
                                  info: data.info,
                                  p: p,
                                  config: config,
                                  fontFamily:
                                      fontFamily,
                                  heroEdge: heroEdge,
                                  starLevel:
                                      starLevel,
                                  isGroupOrChannel:
                                      isGroupOrChannel,
                                  nameBadgesKey:
                                      _nameBadgesKey,
                                  onTapEmojiStatus:
                                      data.isSelf
                                          ? handleTapEmojiStatus
                                          : null,
                                  onTapExteraBadge: () =>
                                      showExteraBadgePerksModal(
                                          context,
                                          store,
                                          peerId: pid,
                                          peerTitle:
                                              data.title,
                                          isChannel:
                                              data.peerKind ==
                                                  'channel'),
                                  onTapPhoto: () =>
                                      _openAvatarGallery(
                                    data.title,
                                    data.colorIndex,
                                    data.initials,
                                    data.hasAvatar,
                                    data.isSelf,
                                    config
                                        .avatarCorners,
                                  ),
                                  actionRow:
                                      buildActionRow(),
                                )
                              : _buildCompactHeroContent(
                                    context,
                                    store: store,
                                    p: p,
                                    config: config,
                                    fontFamily: fontFamily,
                                    data: data,
                                    pid: pid,
                                    info: info,
                                    isGroupOrChannel: isGroupOrChannel,
                                    heroEdge: heroEdge,
                                    starLevel: starLevel,
                                    hasFloatingBadgePill: hasFloatingBadgePill,
                                    showBalancePill: showBalancePill,
                                    handleTapEmojiStatus: handleTapEmojiStatus,
                                    buildActionRow: buildActionRow,
                                  ),
                        ),
                      ),
                    if (!_avatarExpanded &&
                        floatingUniqueGifts
                            .isNotEmpty)
                      TelegramOrbitingGiftsLayer(
                        gifts: floatingUniqueGifts,
                        store: store,
                        avatarSize: 88,
                        avatarTop: 52,
                        centerColor: heroCenter,
                        edgeColor: heroEdge,
                        scrollProgress: collapseT,
                        animate: animateGifts,
                        surfaceKey:
                            'profile_orbit:$pid',
                        hasBadgePill: badgeGift != null,
                        onTapGift: (g) =>
                            StarGiftDetailModal.show(
                          context,
                          store,
                          g,
                          peerId: pid,
                          isOwner: data.isSelf,
                        ),
                      ),
                    if (!_avatarExpanded &&
                        badgeGift != null &&
                        contentOpacity > 0.01)
                      Positioned.fill(
                        child: LayoutBuilder(
                          builder:
                              (context, constraints) {
                            final w =
                                constraints.maxWidth;
                            final badgeMaxW =
                                math.min(
                              190.0,
                              math.max(
                                  96.0, w - 20.0),
                            );
                            return AnchoredProfileGiftBadge(
                              heroKey: _heroStackKey,
                              statusIconKey:
                                  _statusBadgeKey,
                              fallbackRowKey:
                                  _nameBadgesKey,
                              gift: badgeGift,
                              fontFamily: fontFamily,
                              maxWidth: badgeMaxW,
                              minTop: 62.0,
                              gap: 5.0,
                              opacity: contentOpacity,
                              syncToken:
                                  '${pid}_${data.title}_${data.emojiStatusDocId}_${badgeGift.id}_${w.round()}',
                              onTap: () =>
                                  StarGiftDetailModal
                                      .show(
                                context,
                                store,
                                badgeGift,
                                peerId: pid,
                                isOwner: data.isSelf,
                              ),
                            );
                          },
                        ),
                      ),
                    if (!_avatarExpanded &&
                        showExteraBadgePill &&
                        contentOpacity > 0.01)
                      Positioned.fill(
                        child: LayoutBuilder(
                          builder:
                              (context, constraints) {
                            final w =
                                constraints.maxWidth;
                            final badgeMaxW =
                                math.min(
                              190.0,
                              math.max(
                                  96.0, w - 20.0),
                            );
                            return _AnchoredExteraBadgeCaption(
                              heroKey: _heroStackKey,
                              statusIconKey:
                                  _statusBadgeKey,
                              fallbackRowKey:
                                  _nameBadgesKey,
                              label:
                                  'Badge #$exteraBadgePillNumber',
                              hasEmojiStatus: data
                                      .emojiStatusDocId !=
                                  0,
                              hasFlagPill:
                                  data.isScam ||
                                      data.isFake,
                              fontFamily: fontFamily,
                              maxWidth: badgeMaxW,
                              minTop: 62.0,
                              gap: 5.0,
                              opacity: contentOpacity,
                              syncToken:
                                  '${pid}_${data.title}_${data.emojiStatusDocId}_${exteraBadgePillNumber}_${exteraBadgePillDocId}_${w.round()}',
                              onTap: () =>
                                  showExteraBadgePerksModal(
                                context,
                                store,
                                peerId: pid,
                                peerTitle: data.title,
                                isChannel:
                                    data.peerKind ==
                                        'channel',
                              ),
                            );
                          },
                        ),
                      ),
                    _buildCollapsedTopBar(
                      context,
                      store: store,
                      p: p,
                      config: config,
                      fontFamily: fontFamily,
                      data: data,
                      pid: pid,
                      info: info,
                      bareId: bareId,
                      gifts: gifts,
                      commonGroups: commonGroups,
                      isGroupOrChannel: isGroupOrChannel,
                      canEditChat: canEditChat,
                      showQrButton: showQrButton,
                      allowStaticBlur: allowStaticBlur,
                      useBlur: useBlur,
                      collapseT: collapseT,
                      showBarTitle: showBarTitle,
                      useTabSubtitle: useTabSubtitle,
                      barBg: barBg,
                      barTitleColor: barTitleColor,
                      barSubColor: barSubColor,
                      iconCol: iconCol,
                      iconHover: iconHover,
                      iconBase: iconBase,
                      handleTapEmojiStatus: handleTapEmojiStatus,
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildCompactHeroContent(
    BuildContext context, {
    required ChatStore store,
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required _ResolvedProfileData data,
    required int pid,
    required PeerInfo? info,
    required bool isGroupOrChannel,
    required Color heroEdge,
    required int starLevel,
    required bool hasFloatingBadgePill,
    required bool showBalancePill,
    required VoidCallback handleTapEmojiStatus,
    required Widget Function() buildActionRow,
  }) {
    return Align(
        key: const ValueKey<
            String>(
            'compact_hero'),
        alignment: Alignment
            .topCenter,
        child: Padding(
          padding:
              const EdgeInsets
                  .fromLTRB(
            16,
            52,
            16,
            14,
          ),
          child: Column(
            mainAxisSize:
                MainAxisSize
                    .min,
            children: <Widget>[
              ValueListenableBuilder<
                  int>(
                valueListenable:
                    store.avatarNotifier(
                        pid),
                builder: (context,
                    _, __) {
                  final bytes =
                      store
                          .avatarFor(
                    pid,
                    hasAvatar:
                        data.hasAvatar,
                  );
                  return MouseRegion(
                    cursor: SystemMouseCursors
                        .click,
                    child:
                        GestureDetector(
                      onTap:
                          () {
                        _setState(() => _avatarExpanded = true);
                        store.loadPeerPhotos(pid);
                      },
                      child:
                          Container(
                        decoration:
                            BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.28),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child:
                            PeerAvatar(
                          size: 88,
                          colorIndex: data.colorIndex,
                          initials: data.initials,
                          imageBytes: bytes,
                          avatarCorners: 44,
                        ),
                      ),
                    ),
                  );
                },
              ),
              SizedBox(
                height: hasFloatingBadgePill
                    ? 36
                    : 10,
              ),
              KeyedSubtree(
                key:
                    _nameBadgesKey,
                child: Row(
                  mainAxisSize:
                      MainAxisSize
                          .min,
                  mainAxisAlignment:
                      MainAxisAlignment
                          .center,
                  children: <Widget>[
                    Flexible(
                      child:
                          Text.rich(
                        TextSpan(
                          children: buildAppleEmojiSpans(
                            data.title,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 21.0,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              fontFamily: fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        maxLines:
                            1,
                        overflow:
                            TextOverflow.ellipsis,
                        textAlign:
                            TextAlign.center,
                      ),
                    ),
                    const SizedBox(
                        width:
                            5),
                    PeerBadgesRow(
                      store:
                          store,
                      peerId:
                          pid,
                      peerTitle:
                          data.title,
                      size:
                          17.0,
                      emojiStatusKey:
                          _statusBadgeKey,
                      isVerified:
                          data.isVerified,
                      isPremium:
                          data.isPremium,
                      isScam:
                          data.isScam,
                      isFake:
                          data.isFake,
                      isChannel:
                          data.peerKind == 'channel',
                      emojiStatusDocId:
                          data.emojiStatusDocId,
                      color:
                          Colors.white,
                      onTapEmojiStatus: data.isSelf
                          ? handleTapEmojiStatus
                          : null,
                      onTapExteraBadge: () =>
                          showExteraBadgePerksModal(
                            context,
                            store,
                            peerId: pid,
                            peerTitle: data.title,
                            isChannel: data.peerKind == 'channel',
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(
                  height:
                      4),
              if (isGroupOrChannel)
                Text(
                  data.membersCount >
                          0
                      ? '${_PeerProfileModalState._formatCount(data.membersCount)} ${data.peerKind == 'channel' ? 'subscribers' : 'members'}'
                      : (data.subtitle.isNotEmpty
                          ? data.subtitle
                          : (data.peerKind == 'channel' ? 'Channel' : 'Group')),
                  maxLines:
                      1,
                  overflow:
                      TextOverflow
                          .ellipsis,
                  style:
                      TextStyle(
                    color: Colors
                        .white
                        .withValues(alpha: 0.78),
                    fontSize:
                        13.0,
                    fontFamily:
                        fontFamily,
                    fontFamilyFallback:
                        ExteraTypography.fallbackChain,
                  ),
                )
              else
                ValueListenableBuilder<
                    ({
                      bool
                          isOnline,
                      String
                          onlineText,
                    })>(
                  valueListenable:
                      store.onlineNotifier(
                          pid),
                  builder: (context,
                      _,
                      __) {
                    final isOnline = store.isPeerOnline(
                        pid,
                        fallback:
                            info?.isOnline ?? false);
                    final status = store.onlineTextFor(
                        pid,
                        fallback:
                            data.subtitle);
                    if (status.isEmpty &&
                        starLevel ==
                            0) {
                      return const SizedBox.shrink();
                    }
                    final onlineVisual =
                        isOnline ||
                            status == 'online';
                    return Row(
                      mainAxisSize:
                          MainAxisSize.min,
                      children: <Widget>[
                        if (starLevel !=
                            0) ...<Widget>[
                          TelegramStarLevelBadge(
                            level: starLevel,
                            accentColor: p.accent,
                            fontFamily: fontFamily,
                            overColoredCover: true,
                            coverTintColor: heroEdge,
                            onTap: data.info != null
                                ? () => showStarRatingModal(
                                      context,
                                      palette: p,
                                      peerInfo: data.info!,
                                      fontFamily: fontFamily,
                                      config: config,
                                    )
                                : null,
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (status.isNotEmpty)
                          Flexible(
                            child: Text(
                              status,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: onlineVisual ? Colors.white : Colors.white.withValues(alpha: 0.80),
                                fontSize: 13.0,
                                fontWeight: onlineVisual ? FontWeight.w500 : FontWeight.w400,
                                fontFamily: fontFamily,
                                fontFamilyFallback: ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              const SizedBox(
                  height:
                      16),
              buildActionRow(),
              if (showBalancePill) ...<Widget>[
                const SizedBox(
                    height:
                        12),
                ProfileBalancePill(
                  tonNano: store
                      .walletState
                      .balanceNano,
                  fontFamily:
                      fontFamily,
                  onTap: () =>
                      showWalletModal(
                    context,
                    store,
                  ),
                ),
              ],
            ],
          ),
        ),
    );
  }
}
