part of '../peer_info_panel.dart';

extension _PeerInfoPanelShell on _PeerInfoPanelState {
  Widget _buildOpenPanel(
    BuildContext context, {
    required ChatStore store,
    required ExteraPalette p,
    required PeerInfo info,
    required ChatAdminState? admin,
    required ForumTopicItem? activeTopic,
    required String fontFamily,
    required Duration panelDuration,
    required bool showLineDivider,
    required double cardRadius,
    required bool isGroupOrChannel,
    required bool isGroupOrChannelAdmin,
    required bool canEditChat,
    required bool isMuted,
    required String copyableId,
    required bool isSelfPeer,
    required bool inTopicMode,
    required bool showMembersTab,
    required bool showMediaTab,
    required bool showFilesTab,
    required bool showLinksTab,
    required bool showMusicTab,
    required bool showVoiceTab,
    required bool showGifsTab,
    required bool showGiftsTab,
    required bool canBlockPeer,
    required bool isBlocked,
    required List<ChatParticipantItem> participants,
    required List<SimilarChannelItem> similarChannels,
    required List<_SharedMediaTab> visibleTabOrder,
    required List<ChatMessage> Function(String kind) mediaItemsFor,
    required List<Widget> infoRows,
  }) {
    final config = store.config;
    return TweenAnimationBuilder<double>(
              key: const ValueKey<String>('peer_info_open'),
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: panelDuration,
              curve: ExteraSprings.smooth,
              builder: (context, t, child) {
                return Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset((1.0 - t) * 18.0, 0.0),
                    child: child,
                  ),
                );
              },
              child: Container(
              width: 310.0,
              height: double.infinity,
              decoration: BoxDecoration(
                color: p.settingsCanvas,
                border: showLineDivider
                    ? Border(left: BorderSide(color: p.divider))
                    : null,
              ),
              child: Column(
                children: <Widget>[
                  WindowDragArea(
                    bridge: store.bridge,
                    child: Container(
                      height: ExteraTokens.topBarHeight,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        border: showLineDivider
                            ? Border(bottom: BorderSide(color: p.divider))
                            : null,
                      ),
                      child: Row(
                        children: <Widget>[
                          Text(
                            'Info',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const Spacer(),
                          _HeaderIconButton(
                            palette: p,
                            icon: 'external',
                            tooltip: 'Open full profile',
                            onTap: () => showPeerProfileModal(
                              context,
                              store,
                              peerId: info.peerId,
                            ),
                          ),
                          const SizedBox(width: 4),
                          if (isGroupOrChannel && canEditChat) ...<Widget>[
                            ProfileMergedEditMorePill(
                              moreKey: _headerMoreKey,
                              iconColor: p.iconPrimary,
                              hoverColor: p.hoverRow,
                              baseColor: p.settingsCard,
                              height: 32,
                              onTapEdit: () => showChatAdminModal(
                                context,
                                store,
                                info.peerId,
                              ),
                              onTapMore: () => _openMoreMenu(
                                context,
                                info,
                                isMuted,
                                copyableId,
                                anchorKey: _headerMoreKey,
                              ),
                            ),
                            const SizedBox(width: 4),
                          ] else ...<Widget>[
                            _HeaderIconButton(
                              key: _headerMoreKey,
                              palette: p,
                              icon: 'more',
                              tooltip: 'More actions',
                              onTap: () => _openMoreMenu(
                                context,
                                info,
                                isMuted,
                                copyableId,
                                anchorKey: _headerMoreKey,
                              ),
                            ),
                            const SizedBox(width: 2),
                          ],
                          _HeaderIconButton(
                            palette: p,
                            icon: 'close',
                            tooltip: 'Close info',
                            onTap: store.toggleInfoPanel,
                          ),
                          if (config.showWindowButtons &&
                              store.infoPanelOpen) ...<Widget>[
                            const SizedBox(width: 6),
                            WindowCaptionControls(
                              bridge: store.bridge,
                              palette: p,
                              visible: config.showWindowButtons &&
                                  store.infoPanelOpen,
                              isMaximized: store.isWindowMaximized,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.only(bottom: 20),
                      children: <Widget>[
                        if (inTopicMode && activeTopic != null) ...<Widget>[
                          _TopicInfoHeaderCard(
                            store: store,
                            palette: p,
                            fontFamily: fontFamily,
                            cardRadius: cardRadius,
                            forumPeerId: info.peerId,
                            groupTitle: info.title,
                            topic: activeTopic,
                            isMuted: _topicMuteOverrides[activeTopic.rootId] ??
                                activeTopic.isMuted,
                            onToggleMute: () {
                              final currentMuted =
                                  _topicMuteOverrides[activeTopic!.rootId] ??
                                      activeTopic.isMuted;
                              final nextMuted = !currentMuted;
                              _setState(() {
                                _topicMuteOverrides[activeTopic!.rootId] =
                                    nextMuted;
                              });
                              store.setForumTopicMuted(
                                info.peerId,
                                activeTopic.rootId,
                                nextMuted,
                              );
                              store.showToast(
                                nextMuted ? 'Topic muted' : 'Topic unmuted',
                              );
                            },
                            onViewGroupInfo: () => _setState(() {
                              _groupInfoForTopicId = activeTopic!.rootId;
                            }),
                            onOpenGroupModal: () => showPeerProfileModal(
                              context,
                              store,
                              peerId: info.peerId,
                            ),
                          ),
                        ] else ...<Widget>[
                          if (activeTopic != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: _CompactHeaderPillButton(
                                  palette: p,
                                  icon: 'back',
                                  label: 'Back to Topic: ${activeTopic.title}',
                                  fontFamily: fontFamily,
                                  onTap: () => _setState(
                                    () => _groupInfoForTopicId = 0,
                                  ),
                                ),
                              ),
                            ),
                          _ProfileHeroHeader(
                            store: store,
                            info: info,
                            palette: p,
                            avatarCorners: config.avatarCorners,
                            cardRadius: cardRadius,
                            actionsStyle: config.profileActionsStyle,
                            transitionMode: config.transitionMode,
                            fontFamily: fontFamily,
                            actions: _buildActionSpecs(
                              context,
                              info,
                              isMuted,
                              copyableId,
                              canEditChat,
                            ),
                            avatarExpanded: _avatarExpanded,
                            heroStackKey: _heroStackKey,
                            nameBadgesKey: _nameBadgesKey,
                            statusBadgeKey: _statusBadgeKey,
                            onCollapseAvatar: () =>
                                _setState(() => _avatarExpanded = false),
                            onTapExpandedHero: () => showPeerAvatarGallery(
                              context,
                              store,
                              peerId: info.peerId,
                              title: info.title,
                              colorIndex: info.colorIndex,
                              initials: info.initials,
                              hasAvatar: info.hasAvatar,
                              isSelf: isSelfPeer,
                              avatarCorners: config.avatarCorners,
                            ),
                            onTapAvatar: () {
                              _setState(() => _avatarExpanded = true);
                              store.loadPeerPhotos(info.peerId);
                            },
                            onTapEmojiStatus: isSelfPeer
                                ? () {
                                    final box = (_statusBadgeKey.currentContext ??
                                                _nameBadgesKey.currentContext)
                                            ?.findRenderObject()
                                        as RenderBox?;
                                    final anchor = box != null
                                        ? box.localToGlobal(
                                            Offset(
                                              box.size.width * 0.5,
                                              box.size.height,
                                            ),
                                          )
                                        : const Offset(280, 220);
                                    showEmojiStatusPicker(
                                      context,
                                      store,
                                      anchorGlobal: anchor,
                                      peerId: info.peerId,
                                      currentDocId: info.emojiStatusDocId,
                                      currentCollectibleId:
                                          info.wornCollectibleFromStatus
                                              ? info.wornCollectibleId
                                              : store
                                                  .selfEmojiStatusCollectibleId,
                                      isChannel: info.peerKind == 'channel',
                                    );
                                  }
                                : null,
                            onTapExteraBadge: () => showExteraBadgePerksModal(
                              context,
                              store,
                              peerId: info.peerId,
                              peerTitle: info.title,
                              isChannel: info.peerKind == 'channel',
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (info.savedMusic.isNotEmpty)
                            Builder(
                              builder: (context) {
                                final collectible = resolvePeerCollectiblePattern(
                                  info,
                                  store.starGiftsFor(info.peerId),
                                );
                                return ProfileSavedMusicCard(
                                  store: store,
                                  palette: p,
                                  fontFamily: fontFamily,
                                  peerId: info.peerId,
                                  tracks: info.savedMusic,
                                  hasCollectible: collectible.hasCollectible,
                                  patternDocId: collectible.patternDocId,
                                  patternColor: collectible.patternColor,
                                  compact: true,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  radius: cardRadius,
                                );
                              },
                            ),
                          if (info.personalChannelId != 0)
                            PersonalChannelCard(
                              store: store,
                              palette: p,
                              fontFamily: fontFamily,
                              channelId: info.personalChannelId,
                              title: info.personalChannelTitle.trim().isNotEmpty
                                  ? info.personalChannelTitle.trim()
                                  : 'Personal Channel',
                              subscribersCount: info.personalChannelSubscribers,
                              preview: info.personalChannelPreview,
                              dateUnix: info.personalChannelDate,
                              photoId: info.personalChannelPhotoId,
                              postMsgId: info.personalChannelPostMsgId,
                              colorIndex: info.colorIndex,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              radius: cardRadius,
                              onTap: () => store.openChat(info.personalChannelId),
                            ),
                          ExteraSectionCard(
                            palette: p,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            radius: cardRadius,
                            showDividers: showLineDivider,
                            dividerIndent: 16.0,
                            children: infoRows,
                          ),
                        ],
                        if (!inTopicMode &&
                            admin != null &&
                            (admin.canEditInfo || admin.historyTtl > 0))
                          ProfileAutoDeleteTtlCard(
                            palette: p,
                            fontFamily: fontFamily,
                            cardRadius: cardRadius,
                            historyTtl: admin.historyTtl,
                            canEdit: admin.canEditInfo,
                            onChanged: (ttl) {
                              store.updateChatAdmin(
                                info.peerId,
                                'set_history_ttl',
                                extra: <String, dynamic>{'period': ttl},
                              );
                            },
                          ),
                        if (!inTopicMode &&
                            admin != null &&
                            (isGroupOrChannelAdmin || admin.canGetStatistics))
                          ExteraSectionCard(
                            palette: p,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            radius: cardRadius,
                            showDividers: showLineDivider,
                            dividerIndent: 16.0,
                            children: <Widget>[
                              if (isGroupOrChannelAdmin &&
                                  (admin.canBanUsers ||
                                      admin.canManageAdmins ||
                                      admin.canInvite))
                                ExteraSettingsRow(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  icon: 'profile',
                                  title: 'Join Requests',
                                  subtitle: admin.pendingRequestsCount > 0
                                      ? '${admin.pendingRequestsCount} pending'
                                      : 'Review pending requests',
                                  trailing: admin.pendingRequestsCount > 0
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.accent,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            '${admin.pendingRequestsCount}',
                                            style: TextStyle(
                                              color: p.onAccent,
                                              fontSize: 11.2,
                                              fontWeight: FontWeight.w600,
                                              fontFamily: fontFamily,
                                            ),
                                          ),
                                        )
                                      : SolarIcon(
                                          'chevron_right',
                                          size: 17,
                                          color: p.iconSecondary,
                                        ),
                                  onTap: () => showChatAdminModal(
                                    context,
                                    store,
                                    info.peerId,
                                    initialTab: 6,
                                  ),
                                ),
                              if (isGroupOrChannelAdmin &&
                                  (admin.isChannel || admin.isMegagroup))
                                ExteraSettingsRow(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  icon: 'history',
                                  title: 'Admin Log',
                                  subtitle: 'Recent admin actions',
                                  trailing: SolarIcon(
                                    'chevron_right',
                                    size: 17,
                                    color: p.iconSecondary,
                                  ),
                                  onTap: () => showChatAdminModal(
                                    context,
                                    store,
                                    info.peerId,
                                    initialTab: 7,
                                  ),
                                ),
                              if (admin.canGetStatistics)
                                ExteraSettingsRow(
                                  palette: p,
                                  fontFamily: fontFamily,
                                  icon: 'settings_data',
                                  title: 'Channel Statistics',
                                  subtitle: 'Growth, views & engagement',
                                  trailing: SolarIcon(
                                    'chevron_right',
                                    size: 17,
                                    color: p.iconSecondary,
                                  ),
                                  onTap: () => ChannelStatsModal.show(
                                    context,
                                    store,
                                    info.peerId,
                                  ),
                                ),
                            ],
                          ),
                        if (similarChannels.isNotEmpty)
                          ProfileSimilarChannelsStripCard(
                            store: store,
                            palette: p,
                            fontFamily: fontFamily,
                            cardRadius: cardRadius,
                            avatarCorners: config.avatarCorners,
                            channels: similarChannels,
                            onTapChannel: (ch) => store.openChat(ch.peerId),
                          ),
                        if (info.peerKind == 'user' &&
                            !isSelfPeer &&
                            !info.isContact)
                          ProfileAddToContactsCard(
                            palette: p,
                            fontFamily: fontFamily,
                            cardRadius: cardRadius,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            onTap: () => showPeerContactEditorDialog(
                              context,
                              store,
                              peerTitle: info.title,
                              phone: info.phone,
                              isEdit: false,
                            ),
                          ),
                        if (!inTopicMode &&
                            info.peerKind == 'group' &&
                            participants.isNotEmpty &&
                            participants.length <= 15)
                          ProfileInlineMembersCard(
                            store: store,
                            palette: p,
                            fontFamily: fontFamily,
                            cardRadius: cardRadius,
                            avatarCorners: config.avatarCorners,
                            members: participants,
                            canAddMembers: admin?.canInvite ?? false,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            onAddMembers: () => showChatAdminModal(
                              context,
                              store,
                              info.peerId,
                              initialTab: 1,
                            ),
                            onTapMember: (participant) => showPeerProfileModal(
                              context,
                              store,
                              peerId: participant.peerId,
                            ),
                          ),
                        if (visibleTabOrder.isNotEmpty)
                          ExteraSectionCard(
                            palette: p,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            radius: cardRadius,
                            showDividers: false,
                            children: <Widget>[
                              _SharedMediaSection(
                                store: store,
                                palette: p,
                                dividerStyle: config.dividerStyle,
                                transitionMode: config.transitionMode,
                                fontFamily: fontFamily,
                                avatarCorners: config.avatarCorners,
                                activeTab: _mediaTab,
                                tabSwitchDir: _tabSwitchDir,
                                peerId: info.peerId,
                                isSelf: isSelfPeer,
                                showMembersTab: showMembersTab,
                                showGiftsTab: showGiftsTab,
                                showMediaTab: showMediaTab,
                                showFilesTab: showFilesTab,
                                showLinksTab: showLinksTab,
                                showMusicTab: showMusicTab,
                                showVoiceTab: showVoiceTab,
                                showGifsTab: showGifsTab,
                                disableNumberRounding:
                                    config.disableNumberRounding,
                                newLoadingStyle: config.newLoadingStyle,
                                selectedGiftCollectionId:
                                    _selectedGiftCollectionId,
                                onSelectGiftCollection: (colId) => _setState(
                                  () => _selectedGiftCollectionId = colId,
                                ),
                                canAddMembers: admin?.canInvite ?? false,
                                participants: participants,
                                items: mediaItemsFor(
                                  _PeerInfoPanelState._tabKey(_mediaTab),
                                ),
                                onSelectTab: (tab, dir) {
                                  _setState(() {
                                    _tabSwitchDir = dir;
                                    _mediaTab = tab;
                                  });
                                  if (tab == _SharedMediaTab.members) {
                                    store.loadChatParticipants(
                                      info.peerId,
                                      'recent',
                                    );
                                  } else if (tab == _SharedMediaTab.gifts) {
                                    store.loadStarGifts(peerId: info.peerId);
                                    store.starGiftCollectionsAction(
                                      <String, dynamic>{
                                        'action': 'load',
                                        'peerId': info.peerId.toString(),
                                      },
                                    );
                                  } else {
                                    _requestSharedMediaIfNeeded(
                                      info.peerId,
                                      _PeerInfoPanelState._tabKey(tab),
                                      forceIfUnrequested: true,
                                    );
                                  }
                                },
                                onAddMembers: () => showChatAdminModal(
                                  context,
                                  store,
                                  info.peerId,
                                  initialTab: 1,
                                ),
                                onTapParticipant: (participant) =>
                                    showPeerProfileModal(
                                  context,
                                  store,
                                  peerId: participant.peerId,
                                ),
                              ),
                            ],
                          ),
                        if (canBlockPeer)
                          ExteraSectionCard(
                            palette: p,
                            margin: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            radius: cardRadius,
                            showDividers: false,
                            children: <Widget>[
                              ExteraDestructiveRow(
                                palette: p,
                                fontFamily: fontFamily,
                                icon: 'block',
                                title: isBlocked ? 'Unblock User' : 'Block User',
                                onTap: () => _togglePeerBlocked(info),
                              ),
                            ],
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
