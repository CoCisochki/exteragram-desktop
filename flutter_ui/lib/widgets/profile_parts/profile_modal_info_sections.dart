part of '../profile_modal.dart';

extension _PeerProfileModalInfoSections on _PeerProfileModalState {
  List<Widget> _buildProfileInfoRows(
    BuildContext context, {
    required ChatStore store,
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required _ResolvedProfileData data,
    required int pid,
    required PeerInfo? info,
    required String bareId,
    required bool isGroupOrChannel,
    required ChatAdminState? admin,
  }) {
    final infoRows = <Widget>[];
    if (data.phone.isNotEmpty) {
      final strictMask = config.hidePhoneNumber || config.ayuStreamerMode;
      final masked = strictMask && !_revealPhone;
      final isCopied = _copiedField == _CopyField.phone;
      final formattedPhone = formatPhoneNumber(data.phone);
      infoRows.add(
        KeyedSubtree(
          key: _phoneRowKey,
          child: ProfileHoverCopyRow(
            palette: p,
            fontFamily: fontFamily,
            title: masked ? '••••••••••' : formattedPhone,
            subtitle: masked ? 'Mobile · Tap to reveal' : 'Mobile',
            copied: isCopied,
            showCopyOnHover: !strictMask,
            onTap: () {
              if (masked) {
                _setState(() => _revealPhone = true);
              } else {
                showAnchoredPhonePopup(
                  context,
                  store,
                  anchorKey: _phoneRowKey,
                  phone: formattedPhone,
                  isSelf: data.isSelf,
                  onCopy: () => _copyValue(
                    formattedPhone,
                    _CopyField.phone,
                    'Mobile copied',
                  ),
                );
              }
            },
            persistentTrailing: strictMask
                ? _IconActionBtn(
                    tooltip: _revealPhone ? 'Hide mobile' : 'Reveal mobile',
                    palette: p,
                    icon: _revealPhone ? 'eye_off' : 'eye',
                    onTap: () =>
                        _setState(() => _revealPhone = !_revealPhone),
                  )
                : null,
          ),
        ),
      );
    }

    if (data.about.isNotEmpty) {
      final isCopied = _copiedField == _CopyField.bio;
      infoRows.add(
        KeyedSubtree(
          key: _bioRowKey,
          child: _ProfileBioRow(
            palette: p,
            fontFamily: fontFamily,
            value: data.about,
            label: data.peerKind == 'user' ? 'Bio' : 'About',
            copied: isCopied,
            onTap: () => showAnchoredBioPopup(
              context,
              store,
              anchorKey: _bioRowKey,
              bio: data.about,
              isSelf: data.isSelf,
              onCopy: () =>
                  _copyValue(data.about, _CopyField.bio, 'Bio copied'),
            ),
            onTapUsername: (username) => store.resolveUsernameInfo(username),
            onTapUrl: (url) => unawaited(
              openExternalUrl(url).then((ok) {
                if (!ok) {
                  Clipboard.setData(ClipboardData(text: url));
                  store.showToast('Link copied');
                }
              }),
            ),
          ),
        ),
      );
    }

    if (data.username.isNotEmpty) {
      final formattedUsername = '@${data.username}';
      final secondary = secondaryUsernamesFor(data.info, data.username);
      final isCopied = _copiedField == _CopyField.username;
      infoRows.add(
        ProfileUsernameRow(
          palette: p,
          fontFamily: fontFamily,
          primaryUsername: formattedUsername,
          secondaryUsernames: secondary,
          copied: isCopied,
          onTap: () => _copyValue(
            formattedUsername,
            _CopyField.username,
            'Username copied',
          ),
          onTapSecondaryUsername: (u) {
            final clean = u.replaceFirst(RegExp(r'^@+'), '');
            store.requestCollectibleInfo(pid, clean);
            showFragmentCollectibleUsernameSheet(
              context,
              store,
              username: clean,
              peerId: pid,
              peerTitle: data.title,
              colorIndex: data.colorIndex,
              initials: data.initials,
              hasAvatar: data.hasAvatar,
            );
          },
          onTapQr: !data.isSelf
              ? () => _openQr(
                    data.title,
                    data.username,
                    data.colorIndex,
                    peerKind: data.peerKind,
                    bareId: bareId,
                  )
              : null,
        ),
      );
    } else if (isGroupOrChannel &&
        !data.isSelf &&
        admin != null &&
        admin.inviteLinks.isNotEmpty &&
        admin.inviteLinks.first.link.trim().isNotEmpty) {
      final inviteUrl = admin.inviteLinks.first.link.trim();
      final isCopied = _copiedField == _CopyField.username;
      infoRows.add(
        ProfileHoverCopyRow(
          palette: p,
          fontFamily: fontFamily,
          title: inviteUrl,
          subtitle: 'Invite link',
          copied: isCopied,
          onTap: () => _copyValue(
            inviteUrl,
            _CopyField.username,
            'Invite link copied',
          ),
          persistentTrailing: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Tooltip(
              message: 'QR Code',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showProfileQrModal(
                  context,
                  store,
                  title: data.title,
                  url: inviteUrl,
                  subtitle: 'Invite link',
                  peerId: pid,
                  colorIndex: data.colorIndex,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: SolarIcon('qr', size: 22, color: p.accent),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final shift = pid > 0 ? ((pid >> 48) & 0xFF) : -1;
    final bareFromPid = ExteraBadgesService.peerIdToBareId(pid);
    final numericBare = (info != null && info.bareId.isNotEmpty)
        ? info.bareId
        : (bareFromPid > 0 ? '$bareFromPid' : '');
    final botFormattedId = (data.displayId.startsWith('-') ||
            (data.peerKind == 'user' &&
                shift != 1 &&
                shift != 2 &&
                data.displayId.isNotEmpty))
        ? data.displayId
        : (numericBare.isEmpty
            ? ''
            : (data.peerKind == 'channel' ||
                    shift == 2 ||
                    pid < -1000000000000)
                ? '-100$numericBare'
                : (data.peerKind == 'group' || shift == 1 || pid < 0)
                    ? '-$numericBare'
                    : numericBare);
    final rawDisplayId =
        (!config.showIdAndDc || config.showIdMode == ShowIdMode.hidden)
            ? null
            : (config.idFormatApi == 'bot' ||
                    config.showIdMode == ShowIdMode.botApi)
                ? botFormattedId
                : numericBare;
    if (rawDisplayId != null && rawDisplayId.isNotEmpty) {
      final maskId = config.ayuStreamerMode && !_revealId;
      final isCopied = _copiedField == _CopyField.peerId;
      final idLabel = data.peerKind == 'user' ? 'User ID' : 'Peer ID';
      final dcLoc = data.info?.dcLocation.trim() ?? '';
      final idSubtitle = maskId
          ? (dcLoc.isNotEmpty
              ? '$dcLoc · Tap to reveal'
              : '$idLabel · Tap to reveal')
          : (dcLoc.isNotEmpty ? dcLoc : idLabel);
      final parsedRegId =
          int.tryParse(info?.bareId.isNotEmpty == true ? info!.bareId : rawDisplayId) ??
              0;
      infoRows.add(
        ProfileHoverCopyRow(
          palette: p,
          fontFamily: fontFamily,
          title: maskId ? '••••••••' : rawDisplayId,
          subtitle: idSubtitle,
          copied: isCopied,
          showCopyOnHover: !config.ayuStreamerMode,
          onTap: () {
            if (maskId) {
              _setState(() => _revealId = true);
            } else {
              _copyValue(
                rawDisplayId,
                _CopyField.peerId,
                '$idLabel copied',
              );
            }
          },
          persistentTrailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (data.peerKind == 'user' && !maskId && parsedRegId > 0)
                KeyedSubtree(
                  key: _regDateKey,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Tooltip(
                      message: 'Estimated registration date',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => showAnchoredRegDateTooltip(
                          context,
                          store,
                          anchorKey: _regDateKey,
                          userId: parsedRegId,
                          isSelf: data.isSelf,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: CalendarOutlineIcon(
                            size: 16,
                            color: p.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (config.ayuStreamerMode)
                _IconActionBtn(
                  tooltip: _revealId ? 'Hide ID' : 'Reveal ID',
                  palette: p,
                  icon: _revealId ? 'eye_off' : 'eye',
                  onTap: () => _setState(() => _revealId = !_revealId),
                ),
            ],
          ),
        ),
      );
    }

    if (data.birthday.isNotEmpty) {
      infoRows.add(
        ExteraSettingsRow(
          palette: p,
          fontFamily: fontFamily,
          title: data.birthday,
          subtitle: 'Birthday',
        ),
      );
    }

    if (data.info != null &&
        data.peerKind == 'user' &&
        (data.info!.businessWorkHoursSummary.trim().isNotEmpty ||
            data.info!.businessHoursWeek.isNotEmpty)) {
      infoRows.add(
        ProfileBusinessHoursRow(
          palette: p,
          fontFamily: fontFamily,
          summary: data.info!.businessWorkHoursSummary.trim(),
          isOpen: data.info!.businessIsOpen,
          weekLines: data.info!.businessHoursWeek,
        ),
      );
    }

    if (data.info != null &&
        data.info!.businessLocationAddress.trim().isNotEmpty) {
      final addr = data.info!.businessLocationAddress.trim();
      final lat = data.info!.businessLocationLat;
      final lon = data.info!.businessLocationLon;
      final isCopied = _copiedField == _CopyField.location;
      infoRows.add(
        ProfileHoverCopyRow(
          palette: p,
          fontFamily: fontFamily,
          title: addr,
          subtitle: 'Location',
          copied: isCopied,
          showCopyOnHover: false,
          persistentTrailing: _IconActionBtn(
            tooltip: 'Copy location',
            palette: p,
            icon: 'copy',
            onTap: () => _copyValue(
              addr,
              _CopyField.location,
              'Location copied',
            ),
          ),
          onTap: () {
            final mapUrl = (lat != null && lon != null)
                ? 'https://www.openstreetmap.org/?mlat=$lat&mlon=$lon#map=15/$lat/$lon'
                : 'https://www.openstreetmap.org/search?query=${Uri.encodeComponent(addr)}';
            unawaited(
              openExternalUrl(mapUrl).then((ok) {
                if (!ok) {
                  _copyValue(addr, _CopyField.location, 'Location copied');
                }
              }),
            );
          },
        ),
      );
    }

    if (!data.isSelf) {
      final muteSubtitle = formatPeerMuteStatus(
        isMuted: data.isMuted,
        muteUntil: data.muteUntil,
        silentPosts: data.silentPosts,
      );
      infoRows.add(
        ExteraSettingsRow(
          palette: p,
          fontFamily: fontFamily,
          icon: 'notifications',
          title: 'Notifications',
          subtitle: muteSubtitle,
          switchValue: !data.isMuted,
          splitSwitch: true,
          md3Controls: config.md3Controls,
          transitionMode: config.transitionMode,
          onTap: () => showPeerMuteDurationDialog(
            context,
            store,
            peerId: pid,
            peerTitle: data.title,
            isMuted: data.isMuted,
            muteUntil: data.muteUntil,
            silentPosts: data.silentPosts,
            soundId: data.soundId,
          ),
          onSwitchChanged: (enabled) {
            if (enabled) {
              store.bridge.peerNotifyAction(<String, dynamic>{
                'action': 'set_mute',
                'peerId': formatUint64Id(pid),
                'mode': 'unmute',
              });
            } else {
              showPeerMuteDurationDialog(
                context,
                store,
                peerId: pid,
                peerTitle: data.title,
                isMuted: data.isMuted,
                muteUntil: data.muteUntil,
                silentPosts: data.silentPosts,
                soundId: data.soundId,
              );
            }
          },
        ),
      );
    }
    return infoRows;
  }

  Widget _buildProfileBodyCardsSliver(
    BuildContext context, {
    required ChatStore store,
    required ExteraPalette p,
    required ExteraConfig config,
    required String fontFamily,
    required _ResolvedProfileData data,
    required int pid,
    required bool isGroupOrChannel,
    required ChatAdminState? admin,
    required bool isGroupOrChannelAdmin,
    required bool showLineDivider,
    required bool hasCollectibleHero,
    required int heroPatternDocId,
    required int heroPatternColor,
    required List<Widget> infoRows,
    required List<SimilarChannelItem> similarChannels,
    required bool showAddToContactsCard,
    required bool showInlineMembersCard,
    required List<ChatParticipantItem> participants,
  }) {
    return
    SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: 6),
          if (data.info != null &&
              data.info!.savedMusic.isNotEmpty)
            ProfileSavedMusicCard(
              store: store,
              palette: p,
              fontFamily: fontFamily,
              peerId: pid,
              tracks: data.info!.savedMusic,
              hasCollectible: hasCollectibleHero,
              patternDocId: heroPatternDocId,
              patternColor: heroPatternColor != 0
                  ? _resolveGiftColor(
                      heroPatternColor)
                  : Colors.white,
              margin: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              radius: 20,
            ),
          if (data.personalChannelId != 0)
            PersonalChannelCard(
              store: store,
              palette: p,
              fontFamily: fontFamily,
              channelId: data.personalChannelId,
              title: data.personalChannelTitle
                      .isNotEmpty
                  ? data.personalChannelTitle
                  : 'Personal Channel',
              subscribersCount: data.info
                      ?.personalChannelSubscribers ??
                  0,
              preview: data
                      .info?.personalChannelPreview ??
                  '',
              dateUnix:
                  data.info?.personalChannelDate ?? 0,
              photoId:
                  data.info?.personalChannelPhotoId ??
                      0,
              postMsgId: data.info
                      ?.personalChannelPostMsgId ??
                  0,
              colorIndex: data.colorIndex,
              margin: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              radius: 20,
              onTap: () {
                Navigator.of(context).pop();
                store.openChat(
                    data.personalChannelId);
              },
            ),
          if (infoRows.isNotEmpty)
            ExteraSectionCard(
              palette: p,
              margin: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              radius: 20,
              showDividers: showLineDivider,
              dividerIndent: 16.0,
              children: infoRows,
            ),
          if (admin != null &&
              (admin.canEditInfo ||
                  admin.historyTtl > 0))
            ProfileAutoDeleteTtlCard(
              palette: p,
              fontFamily: fontFamily,
              cardRadius: 20,
              historyTtl: admin.historyTtl,
              canEdit: admin.canEditInfo,
              margin: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              onChanged: (ttl) {
                store.updateChatAdmin(
                  pid,
                  'set_history_ttl',
                  extra: <String, dynamic>{
                    'period': ttl,
                  },
                );
              },
            ),
          if (isGroupOrChannel &&
              ((admin != null &&
                      (isGroupOrChannelAdmin ||
                          admin.canGetStatistics)) ||
                  data.peerKind == 'channel'))
            ExteraSectionCard(
              palette: p,
              margin: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              radius: 20,
              showDividers: showLineDivider,
              dividerIndent: 16.0,
              children: <Widget>[
                if (isGroupOrChannelAdmin &&
                    admin != null &&
                    (admin.canBanUsers ||
                        admin.canManageAdmins ||
                        admin.canInvite))
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'profile',
                    title: 'Join Requests',
                    subtitle:
                        admin.pendingRequestsCount > 0
                            ? '${admin.pendingRequestsCount} pending'
                            : 'Review pending requests',
                    trailing:
                        admin.pendingRequestsCount > 0
                            ? Container(
                                padding:
                                    const EdgeInsets
                                        .symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration:
                                    BoxDecoration(
                                  color: p.accent,
                                  borderRadius:
                                      BorderRadius
                                          .circular(
                                              999),
                                ),
                                child: Text(
                                  '${admin.pendingRequestsCount}',
                                  style: TextStyle(
                                    color: p.onAccent,
                                    fontSize: 11.2,
                                    fontWeight:
                                        FontWeight
                                            .w600,
                                    fontFamily:
                                        fontFamily,
                                  ),
                                ),
                              )
                            : SolarIcon(
                                'chevron_right',
                                size: 17,
                                color:
                                    p.iconSecondary,
                              ),
                    onTap: () => showChatAdminModal(
                      context,
                      store,
                      pid,
                      initialTab: 6,
                    ),
                  ),
                if (isGroupOrChannelAdmin &&
                    admin != null &&
                    (admin.isChannel ||
                        admin.isMegagroup))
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
                      pid,
                      initialTab: 7,
                    ),
                  ),
                if (admin != null &&
                    admin.canGetStatistics)
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'settings_data',
                    title: 'Channel Statistics',
                    subtitle:
                        'Growth, views & engagement',
                    trailing: SolarIcon(
                      'chevron_right',
                      size: 17,
                      color: p.iconSecondary,
                    ),
                    onTap: () =>
                        ChannelStatsModal.show(
                      context,
                      store,
                      pid,
                    ),
                  ),
                if (data.peerKind == 'channel' ||
                    (admin?.isMegagroup ?? false))
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'settings_premium',
                    title: 'Boosts',
                    subtitle:
                        'Support channel level & perks',
                    trailing: SolarIcon(
                      'chevron_right',
                      size: 17,
                      color: p.iconSecondary,
                    ),
                    onTap: () => showBoostsModal(
                      context,
                      store,
                      pid,
                    ),
                  ),
              ],
            ),
          if (similarChannels.isNotEmpty)
            ProfileSimilarChannelsStripCard(
              store: store,
              palette: p,
              fontFamily: fontFamily,
              cardRadius: 20,
              avatarCorners: config.avatarCorners,
              channels: similarChannels,
              margin: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              onTapChannel: (ch) {
                Navigator.of(context).pop();
                store.openChat(ch.peerId);
              },
            ),
          if (showAddToContactsCard)
            ProfileAddToContactsCard(
              palette: p,
              fontFamily: fontFamily,
              cardRadius: 20,
              margin: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              onTap: () => showPeerContactEditorDialog(
                context,
                store,
                peerTitle: data.title,
                phone: data.phone,
                isEdit: false,
              ),
            ),
          if (showInlineMembersCard)
            ProfileInlineMembersCard(
              store: store,
              palette: p,
              fontFamily: fontFamily,
              cardRadius: 20,
              avatarCorners: config.avatarCorners,
              members: participants,
              canAddMembers: data.peerKind == 'group' ||
                  (admin?.canInvite ?? false),
              margin: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              onAddMembers: () => showChatAdminModal(
                context,
                store,
                pid,
                initialTab: 1,
              ),
              onTapMember: (m) =>
                  showPeerProfileModal(
                context,
                store,
                peerId: m.peerId,
              ),
            ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}
