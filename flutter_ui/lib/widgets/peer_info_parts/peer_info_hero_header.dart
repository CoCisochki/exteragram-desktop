part of '../peer_info_panel.dart';

class _ProfileHeroHeader extends StatelessWidget {
  const _ProfileHeroHeader({
    required this.store,
    required this.info,
    required this.palette,
    required this.avatarCorners,
    required this.cardRadius,
    required this.actionsStyle,
    required this.transitionMode,
    required this.fontFamily,
    required this.actions,
    required this.onTapAvatar,
    this.avatarExpanded = false,
    this.onTapExpandedHero,
    this.onCollapseAvatar,
    this.heroStackKey,
    this.nameBadgesKey,
    this.statusBadgeKey,
    this.onTapEmojiStatus,
    this.onTapExteraBadge,
  });

  final ChatStore store;
  final PeerInfo info;
  final ExteraPalette palette;
  final double avatarCorners;
  final double cardRadius;
  final ProfileActionsStyle actionsStyle;
  final TransitionMode transitionMode;
  final String fontFamily;
  final List<_ProfileActionSpec> actions;
  final VoidCallback onTapAvatar;
  final bool avatarExpanded;
  final VoidCallback? onTapExpandedHero;
  final VoidCallback? onCollapseAvatar;
  final GlobalKey? heroStackKey;
  final GlobalKey? nameBadgesKey;
  final GlobalKey? statusBadgeKey;
  final VoidCallback? onTapEmojiStatus;
  final VoidCallback? onTapExteraBadge;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final peerTint = resolvePeerBackdropTint(store, info, info.colorIndex, p);
    final gifts = store.starGiftsFor(info.peerId);
    final giftPriority = prioritizeProfileGifts(gifts);
    final wornGift = info.wornCollectibleFromStatus
        ? wornCollectibleGiftFor(info)
        : null;
    final backdropGift = giftPriority.backdropGift;
    final badgeGift = wornGift ?? giftPriority.badgeGift;
    final orbitingGifts = giftPriority.orbitingGifts;
    final isSelf = info.peerId == store.session.selfId || info.isSelf;
    final animateGifts = store.coreSettings
        .isAnimationEnabled(PowerSavingBits.stickersPanel);

    final hasWornBackdrop = info.wornCollectibleId != 0 &&
        (info.wornCollectibleCenterColor != 0 ||
            info.wornCollectibleEdgeColor != 0);
    Color resolveRgb(int raw) =>
        (raw & 0xFF000000) == 0 ? Color(0xFF000000 | raw) : Color(raw);
    final Color? collectibleCenter;
    final Color? collectibleEdge;
    final int heroPatternDocId;
    final int heroPatternColor;
    if (hasWornBackdrop) {
      final rawC = info.wornCollectibleCenterColor != 0
          ? info.wornCollectibleCenterColor
          : info.wornCollectibleEdgeColor;
      final rawE = info.wornCollectibleEdgeColor != 0
          ? info.wornCollectibleEdgeColor
          : info.wornCollectibleCenterColor;
      collectibleCenter = resolveRgb(rawC);
      collectibleEdge = resolveRgb(rawE);
      heroPatternDocId = info.wornCollectiblePatternDocId != 0
          ? info.wornCollectiblePatternDocId
          : (backdropGift?.patternDocId ?? 0);
      heroPatternColor = info.wornCollectiblePatternColor != 0
          ? info.wornCollectiblePatternColor
          : (backdropGift?.backdropPattern ?? 0);
    } else if (backdropGift != null) {
      final rawC = backdropGift.backdropCenterColor != 0
          ? backdropGift.backdropCenterColor
          : backdropGift.backdropCenter;
      final rawE = backdropGift.backdropEdgeColor != 0
          ? backdropGift.backdropEdgeColor
          : backdropGift.backdropEdge;
      collectibleCenter = resolveRgb(rawC != 0 ? rawC : rawE);
      collectibleEdge = resolveRgb(rawE != 0 ? rawE : rawC);
      heroPatternDocId = info.wornCollectiblePatternDocId != 0
          ? info.wornCollectiblePatternDocId
          : backdropGift.patternDocId;
      heroPatternColor = info.wornCollectiblePatternColor != 0
          ? info.wornCollectiblePatternColor
          : backdropGift.backdropPattern;
    } else {
      collectibleCenter = null;
      collectibleEdge = null;
      heroPatternDocId = info.wornCollectiblePatternDocId;
      heroPatternColor = info.wornCollectiblePatternColor;
    }

    final hasCollectible = collectibleCenter != null && collectibleEdge != null;

    if (avatarExpanded) {
      return AnimatedSize(
        duration: ExteraMotion.duration(
          context,
          const Duration(milliseconds: 220),
        ),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: 250,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onTapExpandedHero ?? onTapAvatar,
                      child: ListenableBuilder(
                        listenable: Listenable.merge(<Listenable>[
                          store.peerPhotosTick,
                          store.avatarNotifier(info.peerId),
                        ]),
                        builder: (context, _) {
                          final photos = store.peerPhotosFor(info.peerId);
                          Uint8List? bytes;
                          if (photos.isNotEmpty) {
                            bytes = store.peerPhotoBytesFor(
                              info.peerId,
                              photos.first.photoId,
                            );
                          }
                          bytes ??= store.avatarFor(
                            info.peerId,
                            hasAvatar: info.hasAvatar,
                          );
                          if (bytes != null) {
                            return Image.memory(
                              bytes,
                              cacheWidth: 720,
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.high,
                              gaplessPlayback: true,
                            );
                          }
                          return DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: const Alignment(0, -0.3),
                                radius: 1.1,
                                colors: <Color>[
                                  collectibleCenter ?? peerTint,
                                  collectibleEdge ??
                                      Color.lerp(
                                        peerTint,
                                        Colors.black,
                                        0.42,
                                      )!,
                                ],
                              ),
                            ),
                            child: Center(
                              child: Text(
                                info.initials,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.90),
                                  fontSize: 56.0,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: fontFamily,
                                ),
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
                          stops: const <double>[0.0, 0.45, 1.0],
                          colors: <Color>[
                            Colors.black.withValues(alpha: 0.16),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.78),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (onCollapseAvatar != null)
                    Positioned(
                      top: 10,
                      right: 10,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onCollapseAvatar,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.42),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                                width: 0.75,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: const SolarIcon(
                              'back',
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 12,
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
                                      info.title,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 18.0,
                                        fontWeight: FontWeight.w700,
                                        height: 1.2,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 5),
                              PeerBadgesRow(
                                store: store,
                                peerId: info.peerId,
                                peerTitle: info.title,
                                size: 16.0,
                                isVerified: info.isVerified,
                                isPremium: info.isPremium,
                                isScam: info.isScam,
                                isFake: info.isFake,
                                isChannel: info.peerKind == 'channel',
                                emojiStatusDocId: info.emojiStatusDocId,
                                color: Colors.white,
                                onTapEmojiStatus: onTapEmojiStatus,
                                onTapExteraBadge: onTapExteraBadge,
                              ),
                            ],
                          ),
                        ),
                        ValueListenableBuilder<
                            ({bool isOnline, String onlineText})>(
                          valueListenable: store.onlineNotifier(info.peerId),
                          builder: (context, _, __) {
                            final isOnline = store.isPeerOnline(
                              info.peerId,
                              fallback: info.isOnline,
                            );
                            final subtitle = store.onlineTextFor(
                              info.peerId,
                              fallback: info.subtitle,
                            );
                            if (subtitle.isEmpty &&
                                info.starsRatingLevel == 0) {
                              return const SizedBox.shrink();
                            }
                            final onlineVisual =
                                isOnline || subtitle == 'online';
                            return Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (info.starsRatingLevel != 0) ...<Widget>[
                                    TelegramStarLevelBadge(
                                      level: info.starsRatingLevel,
                                      accentColor: p.accent,
                                      fontFamily: fontFamily,
                                      overColoredCover: true,
                                      coverTintColor: collectibleEdge,
                                      onTap: () => showStarRatingModal(
                                        context,
                                        palette: p,
                                        peerInfo: info,
                                        fontFamily: fontFamily,
                                        config: store.config,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                  ],
                                  if (subtitle.isNotEmpty)
                                    Flexible(
                                      child: Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: onlineVisual
                                              ? Colors.white
                                              : Colors.white
                                                  .withValues(alpha: 0.80),
                                          fontSize: 12.2,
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
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
              child: Column(
                children: <Widget>[
                  _ProfileActionsSection(
                    palette: p,
                    style: actionsStyle,
                    cardRadius: cardRadius,
                    transitionMode: transitionMode,
                    fontFamily: fontFamily,
                    actions: actions,
                    overHero: false,
                  ),
                  if (isSelf) ...<Widget>[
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
        ),
      );
    }

    return ClipRect(
      child: Stack(
        key: heroStackKey,
        children: <Widget>[
          Positioned.fill(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (hasCollectible)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.35),
                        radius: 1.05,
                        colors: <Color>[
                          collectibleCenter.withValues(alpha: 1.0),
                          collectibleEdge.withValues(alpha: 1.0),
                        ],
                      ),
                    ),
                  )
                else ...<Widget>[
                  ValueListenableBuilder<int>(
                    valueListenable: store.avatarNotifier(info.peerId),
                    builder: (context, _, __) {
                      final avatarBytes = store.avatarFor(
                        info.peerId,
                        hasAvatar: info.hasAvatar,
                      );
                      if (avatarBytes == null ||
                          !PerformanceController
                              .instance.policy.allowChromeBlur) {
                        return const SizedBox.shrink();
                      }
                      return Opacity(
                        opacity: p.isDark ? 0.24 : 0.16,
                        child: ImageFiltered(
                          imageFilter: ui.ImageFilter.blur(
                            sigmaX: 34,
                            sigmaY: 34,
                            tileMode: TileMode.clamp,
                          ),
                          child: Transform.scale(
                            scale: 1.24,
                            child: Image.memory(
                              avatarBytes,
                              cacheWidth: 256,
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.low,
                              gaplessPlayback: true,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const <double>[0.0, 0.74, 1.0],
                        colors: <Color>[
                          peerTint.withValues(alpha: p.isDark ? 0.26 : 0.16),
                          p.settingsCanvas.withValues(alpha: 0.72),
                          p.settingsCanvas,
                        ],
                      ),
                    ),
                  ),
                ],
                if (heroPatternDocId != 0)
                  TelegramProfileAvatarPatternOverlay(
                    store: store,
                    patternDocId: heroPatternDocId,
                    patternColor: heroPatternColor != 0
                        ? resolveRgb(heroPatternColor)
                        : (p.isDark ? Colors.white : peerTint),
                    avatarSize: 88,
                    avatarTop: 26,
                    scrollProgress: 0.0,
                  )
                else if (info.profileBackgroundEmojiId != 0)
                  ProfileBackgroundEmojiLayer(
                    store: store,
                    emojiId: info.profileBackgroundEmojiId,
                    heroCenter: collectibleCenter ?? peerTint,
                    heroEdge: p.settingsCanvas,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 26, 12, 10),
            child: Column(
              children: <Widget>[
                SizedBox(
                  width: 88,
                  height: 88,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: <Widget>[
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: onTapAvatar,
                          child: Tooltip(
                            message: 'Expand profile photo',
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: <Widget>[
                                Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      avatarCorners >= 28.0
                                          ? 45.0
                                          : (avatarCorners.clamp(0.0, 28.0) *
                                              88.0 /
                                              56.0),
                                    ),
                                    boxShadow: <BoxShadow>[
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: p.isDark ? 0.28 : 0.14,
                                        ),
                                        blurRadius: 18,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: PeerAvatar(
                                    size: 88,
                                    colorIndex: info.colorIndex,
                                    initials: info.initials,
                                    avatarCorners: avatarCorners,
                                    store: store,
                                    peerId: info.peerId,
                                    hasAvatar: info.hasAvatar,
                                  ),
                                ),
                                ValueListenableBuilder<
                                    ({bool isOnline, String onlineText})>(
                                  valueListenable:
                                      store.onlineNotifier(info.peerId),
                                  builder: (context, _, __) {
                                    final isOnline = store.isPeerOnline(
                                      info.peerId,
                                      fallback: info.isOnline,
                                    );
                                    if (!isOnline) {
                                      return const SizedBox.shrink();
                                    }
                                    return Positioned(
                                      right: 3,
                                      bottom: 3,
                                      child: Container(
                                        width: 18,
                                        height: 18,
                                        decoration: BoxDecoration(
                                          color: p.onlineDot,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: p.settingsCanvas,
                                            width: 3.0,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: badgeGift != null ? 34 : 10),
                KeyedSubtree(
                  key: nameBadgesKey,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                info.title,
                                style: TextStyle(
                                  color: hasCollectible
                                      ? Colors.white
                                      : p.textPrimary,
                                  fontSize: 17.0,
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 5),
                        PeerBadgesRow(
                          store: store,
                          peerId: info.peerId,
                          peerTitle: info.title,
                          size: 16.0,
                          emojiStatusKey: statusBadgeKey,
                          isVerified: info.isVerified,
                          isPremium: info.isPremium,
                          isScam: info.isScam,
                          isFake: info.isFake,
                          isChannel: info.peerKind == 'channel',
                          emojiStatusDocId: info.emojiStatusDocId,
                          color: hasCollectible ? Colors.white : p.accent,
                          onTapEmojiStatus: onTapEmojiStatus,
                          onTapExteraBadge: onTapExteraBadge,
                        ),
                      ],
                    ),
                  ),
                ),
                ValueListenableBuilder<({bool isOnline, String onlineText})>(
                  valueListenable: store.onlineNotifier(info.peerId),
                  builder: (context, _, __) {
                    final isGroupOrChannel =
                        info.peerKind == 'group' || info.peerKind == 'channel';
                    final isOnline = store.isPeerOnline(
                      info.peerId,
                      fallback: info.isOnline,
                    );
                    final subtitle = (isGroupOrChannel && info.membersCount > 0)
                        ? '${formatGroupedInt(info.membersCount)} ${info.peerKind == 'channel' ? (info.membersCount == 1 ? 'subscriber' : 'subscribers') : (info.membersCount == 1 ? 'member' : 'members')}'
                        : store.onlineTextFor(
                            info.peerId,
                            fallback: info.subtitle,
                          );
                    if (subtitle.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          if (info.starsRatingLevel != 0) ...<Widget>[
                            TelegramStarLevelBadge(
                              level: info.starsRatingLevel,
                              accentColor: p.accent,
                              fontFamily: fontFamily,
                              overColoredCover: hasCollectible,
                              coverTintColor: collectibleEdge,
                              onTap: () => showStarRatingModal(
                                context,
                                palette: p,
                                peerInfo: info,
                                fontFamily: fontFamily,
                                config: store.config,
                              ),
                            ),
                            const SizedBox(width: 5),
                          ],
                          Flexible(
                            child: Text(
                              subtitle,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: hasCollectible
                                    ? ((isOnline || subtitle == 'online')
                                        ? Colors.white
                                        : Colors.white.withValues(alpha: 0.80))
                                    : ((isOnline || subtitle == 'online')
                                        ? p.onlineDot
                                        : p.textSecondary),
                                fontSize: 12.5,
                                fontWeight: (isOnline || subtitle == 'online')
                                    ? FontWeight.w500
                                    : FontWeight.w400,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                _ProfileActionsSection(
                  palette: p,
                  style: actionsStyle,
                  cardRadius: cardRadius,
                  transitionMode: transitionMode,
                  fontFamily: fontFamily,
                  actions: actions,
                  overHero: hasCollectible,
                ),
                if (isSelf) ...<Widget>[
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
          if (orbitingGifts.isNotEmpty)
            Positioned.fill(
              child: TelegramOrbitingGiftsLayer(
                gifts: orbitingGifts,
                store: store,
                avatarSize: 88,
                avatarTop: 26,
                centerColor: collectibleCenter ?? peerTint,
                edgeColor: collectibleEdge ?? p.settingsCanvas,
                scrollProgress: 0.0,
                animate: animateGifts,
                hasBadgePill: badgeGift != null,
                surfaceKey: 'panel_orbit:${info.peerId}',
                onTapGift: (g) => StarGiftDetailModal.show(
                  context,
                  store,
                  g,
                  peerId: info.peerId,
                  isOwner: isSelf,
                ),
              ),
            ),
          if (badgeGift != null &&
              heroStackKey != null &&
              statusBadgeKey != null &&
              nameBadgesKey != null)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final badgeMaxW = math.min(
                    172.0,
                    math.max(92.0, w - 20.0),
                  );
                  return AnchoredProfileGiftBadge(
                    heroKey: heroStackKey!,
                    statusIconKey: statusBadgeKey!,
                    fallbackRowKey: nameBadgesKey!,
                    gift: badgeGift,
                    fontFamily: fontFamily,
                    maxWidth: badgeMaxW,
                    minTop: 12.0,
                    gap: 5.0,
                    syncToken:
                        '${info.peerId}_${info.title}_${info.emojiStatusDocId}_${badgeGift.id}_${w.round()}',
                    onTap: () => StarGiftDetailModal.show(
                      context,
                      store,
                      badgeGift,
                      peerId: info.peerId,
                      isOwner: isSelf,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
