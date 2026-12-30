part of '../peer_info_panel.dart';

extension _PeerInfoPanelInfoRows on _PeerInfoPanelState {
  List<Widget> _buildInfoRows(
    BuildContext context, {
    required ChatStore store,
    required ExteraPalette p,
    required PeerInfo? info,
    required ChatAdminState? admin,
    required String fontFamily,
    required bool isGroupOrChannel,
    required bool canEditChat,
    required bool isMuted,
    required bool isSelfPeer,
    required bool maskSensitive,
    required bool maskId,
    required String? rawDisplayId,
  }) {
    final config = store.config;
    final infoRows = <Widget>[];
    if (info != null) {
      final rawPhoneSource = info.phone.trim().isNotEmpty
          ? info.phone.trim()
          : (isSelfPeer ? store.session.selfPhone.trim() : '');
      if (rawPhoneSource.isNotEmpty) {
        final formattedPhone = formatPhoneNumber(rawPhoneSource);
        final isCopied = _copiedTarget == _CopyTarget.phone &&
            _copiedPeerId == info.peerId;
        infoRows.add(
          KeyedSubtree(
            key: _phoneRowKey,
            child: ProfileHoverCopyRow(
              palette: p,
              fontFamily: fontFamily,
              title: maskSensitive ? '••••••••••' : formattedPhone,
              subtitle: maskSensitive ? 'Phone · Tap to reveal' : 'Mobile',
              copied: isCopied,
              showCopyOnHover:
                  !(config.hidePhoneNumber || config.ayuStreamerMode),
              onTap: () {
                if (maskSensitive) {
                  _setState(() => _revealSensitive = true);
                } else {
                  showAnchoredPhonePopup(
                    context,
                    store,
                    anchorKey: _phoneRowKey,
                    phone: formattedPhone,
                    isSelf: isSelfPeer,
                    onCopy: () {
                      _copyText(
                        formattedPhone,
                        peerId: info.peerId,
                        target: _CopyTarget.phone,
                      );
                      store.showToast('Mobile copied');
                    },
                  );
                }
              },
              persistentTrailing:
                  (config.hidePhoneNumber || config.ayuStreamerMode)
                      ? _InlineActionIconButton(
                          key: ValueKey<bool>(_revealSensitive),
                          tooltip: _revealSensitive ? 'Hide' : 'Reveal',
                          palette: p,
                          onTap: () => _setState(
                            () => _revealSensitive = !_revealSensitive,
                          ),
                          child: SolarIcon(
                            _revealSensitive ? 'eye_off' : 'eye',
                            size: 16,
                            color: p.textSecondary,
                          ),
                        )
                      : null,
            ),
          ),
        );
      }

      if (info.about.isNotEmpty) {
        infoRows.add(
          KeyedSubtree(
            key: _bioRowKey,
            child: _SelectableBioRow(
              palette: p,
              label: info.peerKind == 'user' ? 'Bio' : 'About',
              value: info.about,
              fontFamily: fontFamily,
              copied: _copiedTarget == _CopyTarget.bio &&
                  _copiedPeerId == info.peerId,
              onTap: () => showAnchoredBioPopup(
                context,
                store,
                anchorKey: _bioRowKey,
                bio: info.about,
                isSelf: isSelfPeer,
                onCopy: () {
                  _copyText(
                    info.about,
                    peerId: info.peerId,
                    target: _CopyTarget.bio,
                  );
                  store.showToast('Bio copied');
                },
              ),
              onCopy: () => _copyText(
                info.about,
                peerId: info.peerId,
                target: _CopyTarget.bio,
              ),
            ),
          ),
        );
      }

      if (info.username.isNotEmpty) {
        final cleanPrimary =
            info.username.trim().replaceFirst(RegExp(r'^@+'), '');
        final formattedUsername = '@$cleanPrimary';
        final secondary = secondaryUsernamesFor(info, info.username);
        final isCopied = _copiedTarget == _CopyTarget.username &&
            _copiedPeerId == info.peerId;
        infoRows.add(
          ProfileUsernameRow(
            palette: p,
            fontFamily: fontFamily,
            primaryUsername: formattedUsername,
            secondaryUsernames: secondary,
            copied: isCopied,
            onTap: () => _copyText(
              formattedUsername,
              peerId: info.peerId,
              target: _CopyTarget.username,
            ),
            onTapSecondaryUsername: (u) {
              final clean = u.replaceFirst(RegExp(r'^@+'), '');
              store.requestCollectibleInfo(info.peerId, clean);
              showFragmentCollectibleUsernameSheet(
                context,
                store,
                username: clean,
                peerId: info.peerId,
                peerTitle: info.title,
                colorIndex: info.colorIndex,
                initials: info.initials,
                hasAvatar: info.hasAvatar,
              );
            },
            onTapQr: !isSelfPeer
                ? () => showProfileQrModal(
                      context,
                      store,
                      title: info.title,
                      url: 'https://t.me/$cleanPrimary',
                      subtitle: formattedUsername,
                      peerId: info.peerId,
                      colorIndex: info.colorIndex,
                    )
                : null,
          ),
        );
      } else if (isGroupOrChannel &&
          !isSelfPeer &&
          admin != null &&
          admin.inviteLinks.isNotEmpty &&
          admin.inviteLinks.first.link.trim().isNotEmpty) {
        final inviteUrl = admin.inviteLinks.first.link.trim();
        final isCopied = _copiedTarget == _CopyTarget.username &&
            _copiedPeerId == info.peerId;
        infoRows.add(
          ProfileHoverCopyRow(
            palette: p,
            fontFamily: fontFamily,
            title: inviteUrl,
            subtitle: 'Invite link',
            copied: isCopied,
            onTap: () => _copyText(
              inviteUrl,
              peerId: info.peerId,
              target: _CopyTarget.username,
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
                    title: info.title,
                    url: inviteUrl,
                    subtitle: 'Invite link',
                    peerId: info.peerId,
                    colorIndex: info.colorIndex,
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

      final peerKindLabel = _PeerInfoPanelState._formatPeerKind(info.peerKind);
      final idTitlePrefix = info.peerKind == 'user' ? 'User ID' : 'Peer ID';
      final hasVisibleId = rawDisplayId != null && rawDisplayId.isNotEmpty;
      final isIdCopied =
          _copiedTarget == _CopyTarget.peerId && _copiedPeerId == info.peerId;

      if (hasVisibleId) {
        final dcLoc = info.dcLocation.trim();
        final baseIdSub = dcLoc.isNotEmpty
            ? '$idTitlePrefix · $dcLoc'
            : '$idTitlePrefix · $peerKindLabel';
        final parsedRegId =
            int.tryParse(info.bareId.isNotEmpty ? info.bareId : rawDisplayId) ??
                0;
        infoRows.add(
          ProfileHoverCopyRow(
            palette: p,
            fontFamily: fontFamily,
            title: maskId ? '••••••••' : rawDisplayId,
            subtitle: maskId ? '$baseIdSub · Tap to reveal' : baseIdSub,
            copied: isIdCopied,
            showCopyOnHover: !config.ayuStreamerMode,
            onTap: () {
              if (maskId) {
                _setState(() => _revealSensitive = true);
              } else {
                _copyText(
                  rawDisplayId,
                  peerId: info.peerId,
                  target: _CopyTarget.peerId,
                );
              }
            },
            persistentTrailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (info.peerKind == 'user' && !maskId && parsedRegId > 0)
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
                            isSelf: isSelfPeer,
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
                  _InlineActionIconButton(
                    key: ValueKey<bool>(_revealSensitive),
                    tooltip: _revealSensitive ? 'Hide ID' : 'Reveal ID',
                    palette: p,
                    onTap: () => _setState(
                      () => _revealSensitive = !_revealSensitive,
                    ),
                    child: SolarIcon(
                      _revealSensitive ? 'eye_off' : 'eye',
                      size: 16,
                      color: p.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        );
      } else {
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            title: peerKindLabel,
            subtitle: 'Peer Kind',
          ),
        );
      }

      final birthdayLabel = formatPeerBirthday(info);
      if (birthdayLabel.isNotEmpty) {
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            title: birthdayLabel,
            subtitle: 'Birthday',
          ),
        );
      }

      final commonGroupsList = store.commonGroupsFor(info.peerId);
      final rawCommonCount = info.commonGroupsCount >= 0
          ? info.commonGroupsCount
          : info.commonChatsCount;
      final commonCount = math.max(rawCommonCount, commonGroupsList.length);
      if (!isSelfPeer && info.peerKind == 'user' && commonCount > 0) {
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'group',
            title: commonCount == 1
                ? '1 Group in Common'
                : '${formatGroupedInt(commonCount)} Groups in Common',
            subtitle: 'View shared groups',
            trailing: SolarIcon(
              'chevron_right',
              size: 17,
              color: p.iconSecondary,
            ),
            onTap: () => showPeerProfileModal(
              context,
              store,
              peerId: info.peerId,
              initialTab: 'groups',
            ),
          ),
        );
      }

      if (info.peerKind == 'user' &&
          (info.businessWorkHoursSummary.trim().isNotEmpty ||
              info.businessHoursWeek.isNotEmpty)) {
        infoRows.add(
          ProfileBusinessHoursRow(
            palette: p,
            fontFamily: fontFamily,
            summary: info.businessWorkHoursSummary.trim(),
            isOpen: info.businessIsOpen,
            weekLines: info.businessHoursWeek,
          ),
        );
      }

      if (info.businessLocationAddress.trim().isNotEmpty) {
        final addr = info.businessLocationAddress.trim();
        final lat = info.businessLocationLat;
        final lon = info.businessLocationLon;
        final isLocCopied =
            _copiedTarget == _CopyTarget.location && _copiedPeerId == info.peerId;
        infoRows.add(
          ProfileHoverCopyRow(
            palette: p,
            fontFamily: fontFamily,
            title: addr,
            subtitle: 'Location',
            copied: isLocCopied,
            showCopyOnHover: false,
            persistentTrailing: _InlineActionIconButton(
              tooltip: 'Copy location',
              palette: p,
              onTap: () {
                _copyText(
                  addr,
                  peerId: info.peerId,
                  target: _CopyTarget.location,
                );
                store.showToast('Location copied');
              },
              child: SolarIcon('copy', size: 15, color: p.iconSecondary),
            ),
            onTap: () {
              final mapUrl = (lat != null && lon != null)
                  ? 'https://www.openstreetmap.org/?mlat=$lat&mlon=$lon#map=15/$lat/$lon'
                  : 'https://www.openstreetmap.org/search?query=${Uri.encodeComponent(addr)}';
              unawaited(
                openExternalUrl(mapUrl).then((ok) {
                  if (!ok) {
                    _copyText(
                      addr,
                      peerId: info.peerId,
                      target: _CopyTarget.location,
                    );
                    store.showToast('Location copied');
                  }
                }),
              );
            },
          ),
        );
      }

      infoRows.add(
        ExteraSettingsRow(
          palette: p,
          fontFamily: fontFamily,
          icon: 'notifications',
          title: 'Notifications',
          subtitle: formatPeerMuteStatus(
            isMuted: isMuted,
            muteUntil: info.muteUntil,
            silentPosts: info.silentPosts,
          ),
          switchValue: !isMuted,
          splitSwitch: true,
          md3Controls: config.md3Controls,
          transitionMode: config.transitionMode,
          onTap: () => showPeerMuteDurationDialog(
            context,
            store,
            peerId: info.peerId,
            peerTitle: info.title,
            isMuted: isMuted,
            muteUntil: info.muteUntil,
            silentPosts: info.silentPosts,
            soundId: info.soundId,
          ),
          onSwitchChanged: (enabled) {
            if (enabled) {
              store.bridge.peerNotifyAction(<String, dynamic>{
                'action': 'set_mute',
                'peerId': formatUint64Id(info.peerId),
                'mode': 'unmute',
              });
            } else {
              showPeerMuteDurationDialog(
                context,
                store,
                peerId: info.peerId,
                peerTitle: info.title,
                isMuted: isMuted,
                muteUntil: info.muteUntil,
                silentPosts: info.silentPosts,
                soundId: info.soundId,
              );
            }
          },
        ),
      );
      if (isGroupOrChannel && canEditChat) {
        final isChannel = info.peerKind == 'channel';
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            icon: 'edit',
            iconColor: p.accent,
            title: isChannel ? 'Edit Channel' : 'Manage Group',
            titleColor: p.accent,
            subtitle: isChannel
                ? 'Info, admins, invite links & permissions'
                : 'Info, members, permissions & invites',
            trailing: SolarIcon(
              'chevron_right',
              size: 17,
              color: p.iconSecondary,
            ),
            onTap: () => showChatAdminModal(context, store, info.peerId),
          ),
        );
      } else if (isGroupOrChannel) {
        if (info.linkedChatId != 0) {
          infoRows.add(
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'chat_bubble',
              iconColor: p.accent,
              title: 'Discuss',
              subtitle: 'Open linked discussion group',
              trailing: SolarIcon(
                'chevron_right',
                size: 17,
                color: p.iconSecondary,
              ),
              onTap: () => store.openChat(info.linkedChatId),
            ),
          );
        }
        if (info.peerKind == 'channel') {
          infoRows.add(
            ExteraSettingsRow(
              palette: p,
              fontFamily: fontFamily,
              icon: 'settings_premium',
              iconColor: p.accent,
              title: 'Boost Channel',
              subtitle: 'Support channel level & perks',
              trailing: SolarIcon(
                'chevron_right',
                size: 17,
                color: p.iconSecondary,
              ),
              onTap: () => showBoostsModal(context, store, info.peerId),
            ),
          );
        }
        infoRows.add(
          ExteraSettingsRow(
            palette: p,
            fontFamily: fontFamily,
            icon: info.canJoin ? 'add' : 'logout',
            iconColor: info.canJoin ? p.accent : const Color(0xFFEF4444),
            title: info.canJoin
                ? (info.peerKind == 'channel' ? 'Join Channel' : 'Join Group')
                : (info.peerKind == 'channel'
                    ? 'Leave Channel'
                    : 'Leave Group'),
            titleColor: info.canJoin ? p.accent : const Color(0xFFEF4444),
            onTap: () {
              if (info.canJoin) {
                store.joinPeer(info.peerId);
              } else {
                _confirmAndLeaveChat(context, info);
              }
            },
          ),
        );
      }
    }
    return infoRows;
  }
}
