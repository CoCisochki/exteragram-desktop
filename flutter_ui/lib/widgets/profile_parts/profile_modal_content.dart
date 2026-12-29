part of '../profile_modal.dart';

extension _PeerProfileModalContent on _PeerProfileModalState {
  Widget _buildProfileModalContent(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.store.peerInfoTick,
        widget.store.peerPhotosTick,
        widget.store.shellTick,
        widget.store.badgesTick,
      ]),
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final data = _resolveProfileData();
        final pid = _targetPeerId;
        final info = data.info;

        if (!_commonGroupsLoaded &&
            info != null &&
            !info.isSelf &&
            info.peerKind == 'user') {
          _commonGroupsLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.loadCommonGroups(pid);
            }
          });
        }

        final gifts = store.starGiftsFor(pid);
        final commonGroups = store.commonGroupsFor(pid);
        final bareId = info?.bareId ?? '';
        final showQrButton = _shareUrlFor(
              peerId: pid,
              username: data.username,
              peerKind: data.peerKind,
              bareId: bareId,
            ) !=
            null;
        final showGiftsTab = gifts.isNotEmpty ||
            (info == null
                ? (data.peerKind == 'user' || data.peerKind == 'channel')
                : (info.giftsCount != 0 &&
                    (info.giftsCount > 0 ||
                        data.peerKind == 'user' ||
                        data.peerKind == 'channel')));
        final showGroupsTab = commonGroups.isNotEmpty ||
            (!data.isSelf &&
                data.peerKind == 'user' &&
                (info == null || info.commonGroupsCount != 0));
        final showMediaTab = store.sharedMediaFor(pid, 'media').isNotEmpty ||
            info == null ||
            info.sharedMediaCount != 0;
        final showFilesTab = store.sharedMediaFor(pid, 'files').isNotEmpty ||
            info == null ||
            info.sharedFilesCount != 0;
        final showLinksTab = store.sharedMediaFor(pid, 'links').isNotEmpty ||
            info == null ||
            info.sharedLinksCount != 0;
        final showMusicTab = store.sharedMediaFor(pid, 'music').isNotEmpty ||
            info == null ||
            info.sharedMusicCount != 0;
        final showVoiceTab = store.sharedMediaFor(pid, 'voice').isNotEmpty ||
            info == null ||
            info.sharedVoiceCount != 0;
        final showGifsTab = store.sharedMediaFor(pid, 'gifs').isNotEmpty ||
            info == null ||
            info.sharedGifsCount != 0;
        final canBlockPeer = data.peerKind == 'user' && !data.isSelf;
        final isBlocked = canBlockPeer && _isPeerBlocked(pid);

        final isGroupOrChannel =
            data.peerKind == 'group' || data.peerKind == 'channel';
        final rawAdmin = store.chatAdmin;
        final admin = (rawAdmin != null && rawAdmin.peerId == pid)
            ? rawAdmin
            : null;
        final isGroupOrChannelAdmin = admin != null &&
            (admin.canEditInfo ||
                admin.canManageAdmins ||
                admin.canBanUsers ||
                admin.canInvite);
        final showMembersTab = (data.peerKind == 'group' ||
                (data.peerKind == 'channel' &&
                    (isGroupOrChannelAdmin ||
                        (admin?.isMegagroup ?? false)))) &&
            (info == null || info.membersCount != 0);

        if (isGroupOrChannel && !_adminLoaded) {
          _adminLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.loadChatAdmin(pid);
            }
          });
        }
        if (data.peerKind == 'channel' && !_similarLoaded) {
          _similarLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.loadSimilarChannels(pid);
            }
          });
        }
        if ((data.isSelf || data.peerKind == 'user' || data.peerKind == 'channel') &&
            !_storiesLoaded) {
          _storiesLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.openPeerStories(pid);
            }
          });
        }
        if (data.isSelf && !_archiveLoaded) {
          _archiveLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.loadStoryArchive(pid);
            }
          });
        }
        if (showMembersTab && !_participantsLoaded) {
          _participantsLoaded = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              store.loadChatParticipants(pid, 'recent');
            }
          });
        }
        if (showMembersTab &&
            !_userPickedTab &&
            data.peerKind == 'group' &&
            _activeTab == _ProfileTab.media) {
          _activeTab = _ProfileTab.members;
        }
        if (data.isSelf && !_userPickedTab && _activeTab == _ProfileTab.media) {
          _activeTab = _ProfileTab.posts;
        }
        if (_activeTab == _ProfileTab.members && !showMembersTab) {
          _activeTab = _ProfileTab.media;
        }
        if (_activeTab == _ProfileTab.groups && !showGroupsTab) {
          _activeTab = showMembersTab ? _ProfileTab.members : _ProfileTab.media;
        }

        final showCallButtons = data.peerKind == 'user' && !data.isSelf;
        final showLineDivider = config.dividerStyle == DividerStyle.line;
        final allowStaticBlur =
            PerformanceController.instance.policy.allowStaticBlur;
        final useBlur = config.headerBlurStyle != HeaderBlurStyle.solid &&
            allowStaticBlur;
        final canEditChat = (data.info?.canEditInfo ?? false) ||
            (admin?.canEditInfo ?? false);
        final similarChannels = data.peerKind == 'channel'
            ? store.similarChannelsFor(pid)
            : const <SimilarChannelItem>[];

        // Collectible / accent radial backdrop resolution (prioritizing worn collectible)
        final giftPriority = prioritizeProfileGifts(gifts);
        final wornGift = (info != null && info.wornCollectibleFromStatus)
            ? wornCollectibleGiftFor(info)
            : null;
        final backdropGift = giftPriority.backdropGift;
        final badgeGift = wornGift ?? giftPriority.badgeGift;
        final exteraBadge = store.exteraBadges.badgeForPeer(
          pid,
          isChannel: data.peerKind == 'channel',
        );
        final exteraBadgePillNumber = (badgeGift == null &&
                exteraBadge != null &&
                exteraBadge.isCustom &&
                exteraBadge.number != null &&
                exteraBadge.number! > 0)
            ? exteraBadge.number!
            : 0;
        final exteraBadgePillDocId =
            exteraBadgePillNumber > 0 ? exteraBadge!.documentId : 0;
        final showExteraBadgePill = exteraBadgePillNumber > 0;
        final hasFloatingBadgePill = badgeGift != null || showExteraBadgePill;
        final showBalancePill = data.isSelf &&
            store.walletState.available &&
            (store.walletState.ready || store.walletState.balanceNano > 0);
        final hasWornBackdrop = data.wornCollectibleId != 0 &&
            (data.wornCollectibleCenterColor != 0 ||
                data.wornCollectibleEdgeColor != 0);
        final Color heroCenter;
        final Color heroEdge;
        final int heroPatternDocId;
        final int heroPatternColor;
        if (hasWornBackdrop) {
          final rawC = data.wornCollectibleCenterColor != 0
              ? data.wornCollectibleCenterColor
              : data.wornCollectibleEdgeColor;
          final rawE = data.wornCollectibleEdgeColor != 0
              ? data.wornCollectibleEdgeColor
              : data.wornCollectibleCenterColor;
          heroCenter = _resolveGiftColor(rawC);
          heroEdge = _resolveGiftColor(rawE);
          heroPatternDocId = data.wornCollectiblePatternDocId != 0
              ? data.wornCollectiblePatternDocId
              : (backdropGift?.patternDocId ?? 0);
          heroPatternColor = data.wornCollectiblePatternColor != 0
              ? data.wornCollectiblePatternColor
              : (backdropGift?.backdropPattern ?? 0);
        } else if (backdropGift != null) {
          final rawC = backdropGift.backdropCenterColor != 0
              ? backdropGift.backdropCenterColor
              : backdropGift.backdropCenter;
          final rawE = backdropGift.backdropEdgeColor != 0
              ? backdropGift.backdropEdgeColor
              : backdropGift.backdropEdge;
          heroCenter = _resolveGiftColor(rawC != 0 ? rawC : rawE);
          heroEdge = _resolveGiftColor(rawE != 0 ? rawE : rawC);
          heroPatternDocId = data.wornCollectiblePatternDocId != 0
              ? data.wornCollectiblePatternDocId
              : backdropGift.patternDocId;
          heroPatternColor = data.wornCollectiblePatternColor != 0
              ? data.wornCollectiblePatternColor
              : backdropGift.backdropPattern;
        } else {
          final peerTone = resolvePeerBackdropTint(
            store,
            data.info,
            data.colorIndex,
            p,
          );
          heroCenter =
              Color.lerp(peerTone, p.accent, 0.24) ?? peerTone;
          heroEdge =
              Color.lerp(peerTone, const Color(0xFF0E1722), 0.42) ?? peerTone;
          heroPatternDocId = data.wornCollectiblePatternDocId;
          heroPatternColor = data.wornCollectiblePatternColor;
        }
        final hasCollectibleHero = hasWornBackdrop || backdropGift != null;
        _syncMuteTicker(data.muteUntil);

        final floatingUniqueGifts = giftPriority.orbitingGifts
            .where((g) =>
                data.wornCollectibleId == 0 ||
                (g.uniqueId != data.wornCollectibleId &&
                    g.id != data.wornCollectibleId))
            .toList(growable: false);

        final infoRows = _buildProfileInfoRows(
          context,
          store: store,
          p: p,
          config: config,
          fontFamily: fontFamily,
          data: data,
          pid: pid,
          info: info,
          bareId: bareId,
          isGroupOrChannel: isGroupOrChannel,
          admin: admin,
        );

        final hasPeerStories = store.peerStoriesFor(pid).isNotEmpty ||
            (data.isSelf && store.storySavedProfile.isNotEmpty);
        final tabs = <({_ProfileTab tab, String label})>[
          if (data.isSelf) ...<({_ProfileTab tab, String label})>[
            (tab: _ProfileTab.posts, label: 'Posts'),
            (tab: _ProfileTab.archivedPosts, label: 'Archived Posts'),
            if (showGiftsTab) (tab: _ProfileTab.gifts, label: 'Gifts'),
            if (showMediaTab) (tab: _ProfileTab.media, label: 'Media'),
            if (showFilesTab) (tab: _ProfileTab.files, label: 'Files'),
            if (showLinksTab) (tab: _ProfileTab.links, label: 'Links'),
            if (showMusicTab) (tab: _ProfileTab.music, label: 'Music'),
            if (showVoiceTab) (tab: _ProfileTab.voice, label: 'Voice'),
            if (showGifsTab) (tab: _ProfileTab.gifs, label: 'GIFs'),
          ] else ...<({_ProfileTab tab, String label})>[
            if (showMembersTab) (tab: _ProfileTab.members, label: 'Members'),
            if (hasPeerStories) (tab: _ProfileTab.posts, label: 'Posts'),
            if (showMediaTab) (tab: _ProfileTab.media, label: 'Media'),
            if (showFilesTab) (tab: _ProfileTab.files, label: 'Files'),
            if (showLinksTab) (tab: _ProfileTab.links, label: 'Links'),
            if (showMusicTab) (tab: _ProfileTab.music, label: 'Music'),
            if (showVoiceTab) (tab: _ProfileTab.voice, label: 'Voice'),
            if (showGifsTab) (tab: _ProfileTab.gifs, label: 'GIFs'),
            if (showGiftsTab) (tab: _ProfileTab.gifts, label: 'Gifts'),
            if (showGroupsTab) (tab: _ProfileTab.groups, label: 'Groups'),
          ],
        ];
        if (!tabs.any((t) => t.tab == _activeTab) && tabs.isNotEmpty) {
          _activeTab = tabs.first.tab;
          final fallbackTab = _activeTab;
          if (fallbackTab != _ProfileTab.posts &&
              fallbackTab != _ProfileTab.archivedPosts &&
              fallbackTab != _ProfileTab.members &&
              fallbackTab != _ProfileTab.gifts &&
              fallbackTab != _ProfileTab.groups) {
            final fallbackKey = _PeerProfileModalState._tabKey(fallbackTab);
            if (_requestedMedia.add(fallbackKey)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  store.loadSharedMedia(pid, fallbackKey);
                }
              });
            }
          }
        }

        final nowMuteSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final effectivelyMuted = data.isMuted || data.muteUntil > nowMuteSec;
        void handleMutePillTap() {
          if (effectivelyMuted) {
            store.setPeerMuteDuration(pid, mode: 'unmute', silent: false);
            store.showToast('Notifications enabled');
            return;
          }
          showAnchoredMutePopup(
            context,
            store,
            anchorKey: _mutePillKey,
            peerId: pid,
            peerTitle: data.title,
            isMuted: data.isMuted,
            muteUntil: data.muteUntil,
            silentPosts: data.silentPosts,
            soundId: data.soundId,
          );
        }

        final actions = _buildProfileActions(
          context,
          store: store,
          data: data,
          pid: pid,
          showCallButtons: showCallButtons,
          canEditChat: canEditChat,
          isGroupOrChannel: isGroupOrChannel,
          effectivelyMuted: effectivelyMuted,
          handleMutePillTap: handleMutePillTap,
        );

        final overflowItems = _buildProfileOverflowItems(
          context,
          store: store,
          p: p,
          config: config,
          fontFamily: fontFamily,
          data: data,
          pid: pid,
          bareId: bareId,
          admin: admin,
          canEditChat: canEditChat,
          canBlockPeer: canBlockPeer,
          isBlocked: isBlocked,
        );

        final screenW = MediaQuery.of(context).size.width;
        final screenH = MediaQuery.of(context).size.height;
        final maxModalW = math.min(520.0, math.max(300.0, screenW - 32.0));
        final maxModalH = math.min(760.0, screenH * 0.88);
        final animateGifts = store.coreSettings
            .isAnimationEnabled(PowerSavingBits.stickersPanel);
        final starLevel = data.info?.starsRatingLevel ?? 0;
        final heroHeight = _avatarExpanded
            ? (320.0 + (showBalancePill ? 40.0 : 0.0))
            : (296.0 +
                (showBalancePill ? 44.0 : 0.0) +
                (hasFloatingBadgePill ? 22.0 : 0.0));
        _lastHeroHeight = heroHeight;
        final participants = showMembersTab
            ? store.chatParticipantsFor(pid, 'recent')
            : const <ChatParticipantItem>[];
        final showInlineMembersCard = data.peerKind == 'group' &&
            participants.isNotEmpty &&
            participants.length <= 15;
        final showAddToContactsCard = info != null &&
            data.peerKind == 'user' &&
            !data.isSelf &&
            !info.isContact;
        final eligibleGiftThumbs = gifts
            .where((g) =>
                g.docId != 0 && !g.refunded && (data.isSelf || !g.hidden))
            .toList(growable: false);
        int giftThumbRank(StarGiftItem g) {
          if (g.wornInStatus) return 0;
          if (g.worn && g.isUnique) return 1;
          if (g.pinned && g.isUnique) return 2;
          if (g.worn) return 3;
          if (g.pinned) return 4;
          if (g.isUnique) return 5;
          return 6;
        }
        final giftTabThumbs = <int>[];
        for (var r = 0; r <= 6 && giftTabThumbs.length < 3; r++) {
          for (final g in eligibleGiftThumbs) {
            if (giftThumbRank(g) == r) {
              giftTabThumbs.add(g.docId);
              if (giftTabThumbs.length >= 3) {
                break;
              }
            }
          }
        }

        Widget buildActionRow() => _buildProfileActionRow(
              p: p,
              config: config,
              fontFamily: fontFamily,
              actions: actions,
            );

        void onTapEmojiStatus() => _handleTapEmojiStatus(
              context,
              store: store,
              pid: pid,
              data: data,
            );

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: Material(
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: maxModalW,
                    maxHeight: maxModalH,
                  ),
                  child: GlassSurface(
                    palette: p,
                    surfaceStyle: config.glassSurfaceStyle,
                    outlineStyle: GlassOutlineStyle.hidden,
                    baseColor: p.settingsCanvas,
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      children: <Widget>[
                        GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: _moreMenuOpen
                              ? () => _setState(() => _moreMenuOpen = false)
                              : null,
                          child: CustomScrollView(
                            controller: _scrollCtrl,
                            slivers: <Widget>[
                              _buildProfileHeroSliver(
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
                                heroHeight: heroHeight,
                                heroCenter: heroCenter,
                                heroEdge: heroEdge,
                                heroPatternDocId: heroPatternDocId,
                                heroPatternColor: heroPatternColor,
                                animateGifts: animateGifts,
                                floatingUniqueGifts: floatingUniqueGifts,
                                badgeGift: badgeGift,
                                showExteraBadgePill: showExteraBadgePill,
                                exteraBadgePillNumber: exteraBadgePillNumber,
                                exteraBadgePillDocId: exteraBadgePillDocId,
                                hasFloatingBadgePill: hasFloatingBadgePill,
                                showBalancePill: showBalancePill,
                                starLevel: starLevel,
                                handleTapEmojiStatus: onTapEmojiStatus,
                                buildActionRow: buildActionRow,
                              ),
                              _buildProfileBodyCardsSliver(
                                context,
                                store: store,
                                p: p,
                                config: config,
                                fontFamily: fontFamily,
                                data: data,
                                pid: pid,
                                isGroupOrChannel: isGroupOrChannel,
                                admin: admin,
                                isGroupOrChannelAdmin: isGroupOrChannelAdmin,
                                showLineDivider: showLineDivider,
                                hasCollectibleHero: hasCollectibleHero,
                                heroPatternDocId: heroPatternDocId,
                                heroPatternColor: heroPatternColor,
                                infoRows: infoRows,
                                similarChannels: similarChannels,
                                showAddToContactsCard: showAddToContactsCard,
                                showInlineMembersCard: showInlineMembersCard,
                                participants: participants,
                              ),
                              ..._buildProfileTabSlivers(
                                context,
                                store: store,
                                p: p,
                                config: config,
                                fontFamily: fontFamily,
                                data: data,
                                pid: pid,
                                tabs: tabs,
                                giftTabThumbs: giftTabThumbs,
                                gifts: gifts,
                                commonGroups: commonGroups,
                                admin: admin,
                                allowStaticBlur: allowStaticBlur,
                                useBlur: useBlur,
                                canBlockPeer: canBlockPeer,
                                isBlocked: isBlocked,
                              ),
                            ],
                          ),
                        ),
                        if (_moreMenuOpen)
                          _buildMoreMenuOverlay(
                            p: p,
                            config: config,
                            fontFamily: fontFamily,
                            overflowItems: overflowItems,
                          ),
                        if (data.isSelf && _activeTab == _ProfileTab.gifts)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 14,
                            child: Center(
                              child: ProfileSendGiftsCtaPill(
                                palette: p,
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
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
              },
            );
  }

  void _handleTapEmojiStatus(
    BuildContext context, {
    required ChatStore store,
    required int pid,
    required _ResolvedProfileData data,
  }) {
    final box =
        (_statusBadgeKey.currentContext ?? _nameBadgesKey.currentContext)
            ?.findRenderObject() as RenderBox?;
    final screenW = MediaQuery.sizeOf(context).width;
    final anchor = box != null
        ? box.localToGlobal(Offset(box.size.width * 0.5, box.size.height))
        : Offset(screenW * 0.5, 220);
    showEmojiStatusPicker(
      context,
      store,
      anchorGlobal: anchor,
      peerId: pid,
      currentDocId: data.emojiStatusDocId,
      currentCollectibleId: data.info?.wornCollectibleFromStatus == true
          ? data.info!.wornCollectibleId
          : (data.isSelf ? store.selfEmojiStatusCollectibleId : 0),
      isChannel: data.peerKind == 'channel',
    );
  
  }

  Widget _buildMoreMenuOverlay({
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required List<_ProfileOverflowItem> overflowItems,
  }) {
    return
      Positioned(
        top: 58,
        right: 14,
        child: GlassSurface(
          palette: p,
          baseColor: p.elevatedBg,
          surfaceStyle: config.glassSurfaceStyle ==
                  GlassSurfaceStyle.solid
              ? GlassSurfaceStyle.frosted
              : config.glassSurfaceStyle,
          outlineStyle: config.glassOutlineStyle,
          borderRadius: BorderRadius.circular(20),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: SizedBox(
            width: 232,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final item in overflowItems)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _setState(() => _moreMenuOpen = false);
                      item.onTap();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: <Widget>[
                          SolarIcon(
                            item.icon,
                            size: 17,
                            color: item.destructive
                                ? const Color(0xFFEF4444)
                                : p.iconPrimary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item.label,
                              style: TextStyle(
                                color: item.destructive
                                    ? const Color(0xFFEF4444)
                                    : p.textPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography
                                        .fallbackChain,
                              ),
                            ),
                          ),
                          if (item.trailingChevron) ...<Widget>[
                            const SizedBox(width: 6),
                            SolarIcon(
                              'chevron_right',
                              size: 14,
                              color: p.iconSecondary,
                            ),
                          ],
                        ],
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
