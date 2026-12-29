part of '../chat_admin_modal.dart';

extension _ChatAdminManagementTabs on _ChatAdminDialogState {
  Widget _buildPermissionsTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    if (admin.isChannel) {
      return _AdminEmptyState(
        palette: p,
        icon: 'channel',
        message: 'Broadcast channels do not use default member permissions.',
        fontFamily: fontFamily,
      );
    }

    final config = widget.store.config;
    final canEditPerms = admin.canBanUsers || admin.canEditInfo;
    final rightsChanged = _rightsMask != admin.defaultRightsMask;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (admin.isMegagroup) ...<Widget>[
            ExteraSectionHeader(
              title: 'Slow Mode',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: IgnorePointer(
                ignoring: !canEditPerms,
                child: Opacity(
                  opacity: canEditPerms ? 1.0 : 0.55,
                  child: ExteraPillSelector<int>(
                    palette: p,
                    fontFamily: fontFamily,
                    options: _kSlowModeOptions,
                    value: _kSlowModeOptions.any((o) => o.value == _slowMode)
                        ? _slowMode
                        : 0,
                    onChanged: _setSlowMode,
                  ),
                ),
              ),
            ),
            ExteraSectionCaption(
              text:
                  'Members will only be able to send one message per selected interval.',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
            ),
          ],
          ExteraSectionHeader(
            title: 'What members of this group can do',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
          ),
          ExteraSectionCard(
            palette: p,
            dividerIndent: 16,
            children: _kDefaultRightDefs.map((def) {
              final allowed = (_rightsMask & (1 << def.bit)) == 0;
              return ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                title: def.label,
                switchValue: allowed,
                md3Controls: config.md3Controls,
                transitionMode: config.transitionMode,
                minHeight: 44,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                onSwitchChanged: canEditPerms
                    ? (v) => _toggleRightBit(def.bit, v)
                    : null,
              );
            }).toList(growable: false),
          ),
          if (!canEditPerms)
            ExteraSectionCaption(
              text: 'You do not have permission to change default rights.',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: ExteraPrimaryButton(
              palette: p,
              fontFamily: fontFamily,
              label: 'Save Permissions',
              icon: 'check',
              onTap: canEditPerms && rightsChanged ? _saveDefaultRights : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParticipantsTab(
    ChatAdminState admin,
    String filter,
    ExteraPalette p,
    String? fontFamily,
  ) {
    if (filter == 'banned' && admin.isBasicGroup) {
      return _AdminEmptyState(
        palette: p,
        icon: 'settings_privacy',
        message: 'Banned users list is available for supergroups and channels.',
        fontFamily: fontFamily,
      );
    }

    final canViewRestricted = _canViewRestricted(admin);
    if (filter == 'restricted' && !canViewRestricted) {
      return _AdminEmptyState(
        palette: p,
        icon: 'privacy',
        message: 'Only administrators can view restricted users.',
        fontFamily: fontFamily,
      );
    }

    final rawList = widget.store.chatParticipantsFor(widget.peerId, filter);
    final isNonAdmin = !_hasAnyAdminAccess(admin);
    final membersHiddenForNonAdmin = admin.participantsHidden &&
        isNonAdmin &&
        (filter == 'recent' || filter == 'bots');
    if (membersHiddenForNonAdmin && rawList.isEmpty) {
      return _AdminEmptyState(
        palette: p,
        icon: 'eye_off',
        message:
            'Member list is hidden by group administrators.\nOnly admins can view all members.',
        fontFamily: fontFamily,
      );
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final items = q.isEmpty
        ? rawList
        : rawList.where((m) {
            return m.name.toLowerCase().contains(q) ||
                m.username.toLowerCase().contains(q) ||
                m.rank.toLowerCase().contains(q);
          }).toList(growable: false);

    final emptyLabel = switch (filter) {
      'admins' => 'No administrators found.',
      'banned' => 'No banned users.',
      'restricted' => 'No restricted users.',
      'bots' => 'No bots found.',
      _ => 'No members found.',
    };

    final canAddAction = switch (filter) {
      'admins' => admin.canManageAdmins,
      'banned' => admin.canBanUsers && !admin.isBasicGroup,
      _ => admin.canInvite,
    };
    final addActionLabel = switch (filter) {
      'admins' => 'Add Admin',
      'banned' => 'Ban User',
      _ => 'Add Member',
    };
    final isMembersTab =
        filter == 'recent' || filter == 'restricted' || filter == 'bots';
    final memberFilters = <({String key, String label})>[
      (key: 'recent', label: 'All'),
      if (canViewRestricted) (key: 'restricted', label: 'Restricted'),
      (key: 'bots', label: 'Bots'),
    ];

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: ExteraSearchBar(
                  controller: _searchCtrl,
                  palette: p,
                  fontFamily: fontFamily,
                  hintText: switch (filter) {
                    'admins' => 'Search admins',
                    'banned' => 'Search banned users',
                    'restricted' => 'Search restricted users',
                    'bots' => 'Search bots',
                    _ => 'Search members',
                  },
                  onChanged: _onSearchChanged,
                  onClear: () => _onSearchChanged(''),
                ),
              ),
              if (canAddAction) ...<Widget>[
                const SizedBox(width: 8),
                ExteraTonalButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: addActionLabel,
                  icon: 'add',
                  height: 38,
                  radius: 12,
                  expanded: false,
                  onTap: () => _openParticipantActionPicker(admin, filter),
                ),
              ],
            ],
          ),
        ),
        if (isMembersTab)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: memberFilters.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final f = memberFilters[idx];
                  final selected = _resolvedMemberFilter(admin) == f.key;
                  return _FilterChipPill(
                    palette: p,
                    label: f.label,
                    selected: selected,
                    fontFamily: fontFamily,
                    onTap: () {
                      if (_memberFilter == f.key) {
                        return;
                      }
                      _setState(() => _memberFilter = f.key);
                      widget.store.loadChatParticipants(
                        widget.peerId,
                        f.key,
                        query: _searchCtrl.text.trim(),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        if (membersHiddenForNonAdmin)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: p.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                SolarIcon('eye_off', size: 15, color: p.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Members are hidden by group administrators. Only admins can view the full list.',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.0,
                      fontFamily: fontFamily,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: items.isEmpty
              ? _AdminEmptyState(
                  palette: p,
                  icon: filter == 'banned'
                      ? 'privacy'
                      : (filter == 'bots' ? 'bot' : 'group'),
                  message: emptyLabel,
                  fontFamily: fontFamily,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _ParticipantRow(
                      item: item,
                      admin: admin,
                      filter: filter,
                      store: widget.store,
                      palette: p,
                      fontFamily: fontFamily,
                      onPromote: () => _promoteOrEditAdmin(
                        item,
                        admin,
                        isAlreadyAdmin: false,
                      ),
                      onEditAdmin: () => _promoteOrEditAdmin(
                        item,
                        admin,
                        isAlreadyAdmin: true,
                      ),
                      onRestrict: () => _restrictMember(item, admin),
                      onDemote: () => _demoteAdmin(item),
                      onKick: () => _kickMember(item, admin),
                      onBan: () => _banMember(item),
                      onUnban: () => _unbanMember(item),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildInvitesTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    if (!admin.canInvite) {
      return _AdminEmptyState(
        palette: p,
        icon: 'link',
        message: 'You do not have permission to manage invite links.',
        fontFamily: fontFamily,
      );
    }

    final links = admin.inviteLinks;
    final hasRevoked = links.any((l) => l.revoked);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Create Invite Link',
                  icon: 'add',
                  onTap: () => _createOrEditInviteLink(),
                ),
              ),
              if (hasRevoked) ...<Widget>[
                const SizedBox(width: 8),
                ExteraDangerButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Delete All Revoked',
                  icon: 'delete',
                  expanded: false,
                  height: 44,
                  onTap: _destroyRevokedInvites,
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: links.isEmpty
              ? _AdminEmptyState(
                  palette: p,
                  icon: 'link',
                  message: 'No invite links yet.',
                  fontFamily: fontFamily,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  itemCount: links.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final link = links[index];
                    return _InviteLinkCard(
                      item: link,
                      palette: p,
                      fontFamily: fontFamily,
                      onCopy: () => _copyInviteLink(link.link),
                      onQr: () => showProfileQrModal(
                        context,
                        widget.store,
                        title: link.label.isNotEmpty
                            ? link.label
                            : (admin.title.isNotEmpty
                                ? admin.title
                                : 'Invite Link'),
                        url: link.link,
                        subtitle: 'Scan to join this chat',
                        peerId: widget.peerId,
                        colorIndex: (widget.peerId.abs()) % 7,
                      ),
                      onEdit: (!link.revoked && !link.permanent)
                          ? () => _createOrEditInviteLink(existing: link)
                          : null,
                      onRevoke: !link.revoked
                          ? () => _revokeInviteLink(link)
                          : null,
                      onDelete: (!link.permanent || link.revoked)
                          ? () => _deleteInviteLink(link)
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildJoinRequestsTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    final requests = widget.store.joinRequests;
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? requests
        : requests.where((r) {
            return r.name.toLowerCase().contains(q) ||
                r.username.toLowerCase().contains(q) ||
                r.bio.toLowerCase().contains(q);
          }).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          child: ExteraSearchBar(
            controller: _searchCtrl,
            palette: p,
            fontFamily: fontFamily,
            hintText: 'Search join requests',
            onChanged: _onSearchChanged,
            onClear: () => _onSearchChanged(''),
          ),
        ),
        if (requests.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: ExteraTonalButton(
                    palette: p,
                    fontFamily: fontFamily,
                    height: 36,
                    label: 'Approve All (${formatGroupedInt(requests.length)})',
                    icon: 'check_circle',
                    onTap: () => _processAllJoinRequests(approve: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ExteraDangerButton(
                    palette: p,
                    fontFamily: fontFamily,
                    height: 36,
                    label: 'Decline All',
                    icon: 'close',
                    onTap: () => _processAllJoinRequests(approve: false),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: filtered.isEmpty
              ? _AdminEmptyState(
                  palette: p,
                  icon: 'profile',
                  message: 'No pending join requests.',
                  fontFamily: fontFamily,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final req = filtered[index];
                    return _JoinRequestRow(
                      item: req,
                      store: widget.store,
                      palette: p,
                      fontFamily: fontFamily,
                      onApprove: () => widget.store.processJoinRequest(
                        widget.peerId,
                        req.userId,
                        link: req.inviteLink,
                        approve: true,
                      ),
                      onDecline: () => widget.store.processJoinRequest(
                        widget.peerId,
                        req.userId,
                        link: req.inviteLink,
                        approve: false,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAdminLogTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    if (admin.isBasicGroup) {
      return _AdminEmptyState(
        palette: p,
        icon: 'history',
        message: 'Admin log is available for supergroups and channels.',
        fontFamily: fontFamily,
      );
    }

    final events = widget.store.adminLogEvents;
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? events
        : events.where((e) {
            return e.actorName.toLowerCase().contains(q) ||
                e.action.toLowerCase().contains(q) ||
                e.summary.toLowerCase().contains(q) ||
                e.detail.toLowerCase().contains(q);
          }).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          child: ExteraSearchBar(
            controller: _searchCtrl,
            palette: p,
            fontFamily: fontFamily,
            hintText: 'Search recent actions',
            onChanged: _onSearchChanged,
            onClear: () => _onSearchChanged(''),
          ),
        ),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: _kAdminLogFilters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (context, idx) {
              final f = _kAdminLogFilters[idx];
              final selected = _logFilterMask == f.mask;
              return _FilterChipPill(
                palette: p,
                label: f.label,
                selected: selected,
                fontFamily: fontFamily,
                onTap: () {
                  if (_logFilterMask == f.mask) {
                    return;
                  }
                  _setState(() {
                    _logFilterMask = f.mask;
                    _adminLogLoading = true;
                    _adminLogHasMore = false;
                  });
                  widget.store.loadAdminLog(
                    widget.peerId,
                    query: _searchCtrl.text.trim(),
                    filterMask: f.mask,
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _adminLogLoading && filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ExteraM3Loader(
                        color: p.accent,
                        size: 30,
                        enabled: widget.store.config.newLoadingStyle,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Loading admin log…',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.0,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ],
                  ),
                )
              : filtered.isEmpty
                  ? _AdminEmptyState(
                      palette: p,
                      icon: 'history',
                      message: 'No recent admin actions.',
                      fontFamily: fontFamily,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      itemCount: filtered.length + (_adminLogHasMore ? 1 : 0),
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        if (index == filtered.length) {
                          final lastId = events.isNotEmpty ? events.last.id : 0;
                          if (lastId == 0 || !_adminLogHasMore) {
                            return const SizedBox.shrink();
                          }
                          if (_adminLogLoading) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Center(
                                child: ExteraM3Loader(
                                  color: p.accent,
                                  size: 24,
                                  enabled: widget.store.config.newLoadingStyle,
                                ),
                              ),
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: ExteraTonalButton(
                              palette: p,
                              fontFamily: fontFamily,
                              height: 38,
                              label: 'Load Older Actions',
                              icon: 'history',
                              onTap: () {
                                _setState(() => _adminLogLoading = true);
                                widget.store.loadAdminLog(
                                  widget.peerId,
                                  query: _searchCtrl.text.trim(),
                                  filterMask: _logFilterMask,
                                  maxId: lastId,
                                );
                              },
                            ),
                          );
                        }
                        return _AdminLogRow(
                          event: filtered[index],
                          palette: p,
                          fontFamily: fontFamily,
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
