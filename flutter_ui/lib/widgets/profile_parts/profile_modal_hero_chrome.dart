part of '../profile_modal.dart';

extension _PeerProfileModalHeroChrome on _PeerProfileModalState {
  Widget _buildCollapsedTopBar(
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
    required double collapseT,
    required bool showBarTitle,
    required bool useTabSubtitle,
    required Color barBg,
    required Color barTitleColor,
    required Color barSubColor,
    required Color iconCol,
    required Color iconHover,
    required Color iconBase,
    required VoidCallback handleTapEmojiStatus,
  }) {
    return
    Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: 58,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (collapseT > 0.04 &&
                useBlur &&
                allowStaticBlur)
              BackdropFilter(
                filter: ui.ImageFilter
                    .blur(
                  sigmaX: 18.0 *
                      collapseT,
                  sigmaY: 18.0 *
                      collapseT,
                  tileMode:
                      TileMode.clamp,
                ),
                child: const SizedBox
                    .expand(),
              ),
            DecoratedBox(
              decoration:
                  BoxDecoration(
                color: barBg,
                border: showBarTitle
                    ? Border(
                        bottom:
                            BorderSide(
                          color: p
                              .divider
                              .withValues(
                            alpha:
                                0.35,
                          ),
                          width: 0.7,
                        ),
                      )
                    : null,
              ),
            ),
            Positioned.fill(
              child: Padding(
                padding:
                    const EdgeInsets
                        .symmetric(
                  horizontal: 102,
                ),
                child: Center(
                  child:
                      AnimatedOpacity(
                    opacity:
                        showBarTitle
                            ? 1.0
                            : 0.0,
                    duration:
                        const Duration(
                      milliseconds:
                          140,
                    ),
                    child: Column(
                      mainAxisSize:
                          MainAxisSize
                              .min,
                      children: <Widget>[
                        Row(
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
                                      color: barTitleColor,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w600,
                                      height: 1.15,
                                      fontFamily: fontFamily,
                                      fontFamilyFallback: ExteraTypography.fallbackChain,
                                    ),
                                  ),
                                ),
                                maxLines:
                                    1,
                                overflow:
                                    TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(
                                width:
                                    4),
                            PeerBadgesRow(
                              store:
                                  store,
                              peerId:
                                  pid,
                              peerTitle:
                                  data.title,
                              size:
                                  14.5,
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
                                  barTitleColor,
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
                        if (useTabSubtitle)
                          Text(
                            _collapsedTabSubtitle(
                              store,
                              pid,
                              isSelf:
                                  data.isSelf,
                              membersCount:
                                  data.membersCount,
                              giftsCount: math.max(
                                gifts.length,
                                info?.giftsCount ??
                                    0,
                              ),
                              commonGroupsCount: math.max(
                                commonGroups
                                    .length,
                                info?.commonGroupsCount ??
                                    0,
                              ),
                            ),
                            maxLines:
                                1,
                            overflow:
                                TextOverflow
                                    .ellipsis,
                            style:
                                TextStyle(
                              color:
                                  barSubColor,
                              fontSize:
                                  11.2,
                              height:
                                  1.15,
                              fontFamily:
                                  fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          )
                        else if (isGroupOrChannel)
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
                              color:
                                  barSubColor,
                              fontSize:
                                  11.2,
                              height:
                                  1.15,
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
                              final status = store.onlineTextFor(
                                  pid,
                                  fallback:
                                      data.subtitle);
                              if (status
                                  .isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Text(
                                status,
                                maxLines:
                                    1,
                                overflow:
                                    TextOverflow.ellipsis,
                                style:
                                    TextStyle(
                                  color:
                                      barSubColor,
                                  fontSize:
                                      11.2,
                                  height:
                                      1.15,
                                  fontFamily:
                                      fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding:
                  const EdgeInsets
                      .symmetric(
                horizontal: 14,
              ),
              child: Row(
                children: <Widget>[
                  if (_avatarExpanded)
                    _TopBarIconButton(
                      icon: 'back',
                      tooltip:
                          'Collapse avatar',
                      iconColor:
                          iconCol,
                      hoverColor:
                          iconHover,
                      baseColor:
                          iconBase,
                      size: 40,
                      onTap: () => _setState(
                          () => _avatarExpanded =
                              false),
                    )
                  else if (showQrButton)
                    _TopBarIconButton(
                      icon: 'qr',
                      tooltip:
                          'QR Code',
                      iconColor:
                          iconCol,
                      hoverColor:
                          iconHover,
                      baseColor:
                          iconBase,
                      size: 40,
                      onTap: () =>
                          _openQr(
                        data.title,
                        data.username,
                        data
                            .colorIndex,
                        peerKind: data
                            .peerKind,
                        bareId:
                            bareId,
                      ),
                    ),
                  const Spacer(),
                  if (isGroupOrChannel &&
                      canEditChat)
                    ProfileMergedEditMorePill(
                      iconColor:
                          iconCol,
                      hoverColor:
                          iconHover,
                      baseColor:
                          iconBase,
                      onTapEdit: () =>
                          showChatAdminModal(
                        context,
                        store,
                        pid,
                      ),
                      onTapMore: () =>
                          _setState(
                        () =>
                            _moreMenuOpen =
                                !_moreMenuOpen,
                      ),
                    )
                  else
                    _TopBarIconButton(
                      icon: 'more',
                      tooltip:
                          'More actions',
                      iconColor:
                          iconCol,
                      hoverColor:
                          iconHover,
                      baseColor:
                          iconBase,
                      size: 40,
                      onTap: () =>
                          _setState(
                        () =>
                            _moreMenuOpen =
                                !_moreMenuOpen,
                      ),
                    ),
                  const SizedBox(
                      width: 8),
                  _TopBarIconButton(
                    icon: 'close',
                    tooltip: 'Close',
                    iconColor:
                        iconCol,
                    hoverColor:
                        iconHover,
                    baseColor:
                        iconBase,
                    size: 40,
                    onTap: () =>
                        Navigator.of(
                                context)
                            .pop(),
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

Widget _buildExpandedAvatarHero(
  BuildContext context, {
  required ChatStore store,
  required int pid,
  required String title,
  required String subtitle,
  required String peerKind,
  required int colorIndex,
  required String initials,
  required bool hasAvatar,
  required bool isVerified,
  required bool isPremium,
  required bool isScam,
  required bool isFake,
  required int emojiStatusDocId,
  required bool isSelf,
  required int membersCount,
  required PeerInfo? info,
  required ExteraPalette p,
  required ExteraConfig config,
  required String fontFamily,
  required Color heroEdge,
  required int starLevel,
  required bool isGroupOrChannel,
  required GlobalKey nameBadgesKey,
  required VoidCallback? onTapEmojiStatus,
  required VoidCallback onTapExteraBadge,
  required VoidCallback onTapPhoto,
  required Widget actionRow,
}) {
  return Stack(
    key: const ValueKey<String>('expanded_hero'),
    fit: StackFit.expand,
    children: <Widget>[
      MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTapPhoto,
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[
              store.peerPhotosTick,
              store.avatarNotifier(pid),
            ]),
            builder: (context, _) {
              final photos = store.peerPhotosFor(pid);
              Uint8List? bytes;
              if (photos.isNotEmpty) {
                final cur = photos.first;
                bytes = store.peerPhotoBytesFor(pid, cur.photoId);
              }
              bytes ??= store.avatarFor(pid, hasAvatar: hasAvatar);
              if (bytes != null) {
                return Image.memory(
                  bytes,
                  cacheWidth: 840,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.high,
                  gaplessPlayback: true,
                );
              }
              return Center(
                child: Text(
                  initials,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.90),
                    fontSize: 64.0,
                    fontWeight: FontWeight.w700,
                    fontFamily: fontFamily,
                  ),
                ),
              );
            },
          ),
        ),
      ),
      IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const <double>[0.0, 0.36, 0.72, 1.0],
              colors: <Color>[
                Colors.black.withValues(alpha: 0.24),
                Colors.transparent,
                Colors.black.withValues(alpha: 0.56),
                Colors.black.withValues(alpha: 0.84),
              ],
            ),
          ),
        ),
      ),
      Positioned(
        left: 16,
        right: 16,
        bottom: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            KeyedSubtree(
              key: nameBadgesKey,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          title,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22.0,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  PeerBadgesRow(
                    store: store,
                    peerId: pid,
                    peerTitle: title,
                    size: 17.0,
                    isVerified: isVerified,
                    isPremium: isPremium,
                    isScam: isScam,
                    isFake: isFake,
                    isChannel: peerKind == 'channel',
                    emojiStatusDocId: emojiStatusDocId,
                    color: Colors.white,
                    onTapEmojiStatus: onTapEmojiStatus,
                    onTapExteraBadge: onTapExteraBadge,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            if (isGroupOrChannel)
              Text(
                membersCount > 0
                    ? '${_PeerProfileModalState._formatCount(membersCount)} ${peerKind == 'channel' ? 'subscribers' : 'members'}'
                    : (subtitle.isNotEmpty
                        ? subtitle
                        : (peerKind == 'channel' ? 'Channel' : 'Group')),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: 13.0,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              )
            else
              ValueListenableBuilder<({bool isOnline, String onlineText})>(
                valueListenable: store.onlineNotifier(pid),
                builder: (context, _, __) {
                  final isOnline = store.isPeerOnline(
                    pid,
                    fallback: info?.isOnline ?? false,
                  );
                  final status = store.onlineTextFor(pid, fallback: subtitle);
                  if (status.isEmpty && starLevel == 0) {
                    return const SizedBox.shrink();
                  }
                  final onlineVisual = isOnline || status == 'online';
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (starLevel != 0) ...<Widget>[
                        TelegramStarLevelBadge(
                          level: starLevel,
                          accentColor: p.accent,
                          fontFamily: fontFamily,
                          overColoredCover: true,
                          coverTintColor: heroEdge,
                          onTap: info != null
                              ? () => showStarRatingModal(
                                    context,
                                    palette: p,
                                    peerInfo: info,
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
                              color: onlineVisual
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.82),
                              fontSize: 13.0,
                              fontWeight: onlineVisual
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 12),
            actionRow,
            if (isSelf &&
                store.walletState.available &&
                (store.walletState.ready ||
                    store.walletState.balanceNano > 0)) ...<Widget>[
              const SizedBox(height: 10),
              ProfileBalancePill(
                tonNano: store.walletState.balanceNano,
                fontFamily: fontFamily,
                onTap: () => showWalletModal(context, store),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}
