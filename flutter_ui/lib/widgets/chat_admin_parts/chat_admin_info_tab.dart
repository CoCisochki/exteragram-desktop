part of '../chat_admin_modal.dart';

extension _ChatAdminInfoTab on _ChatAdminDialogState {
  Widget _buildInfoTab(
    ChatAdminState admin,
    ExteraPalette p,
    String? fontFamily,
  ) {
    final config = widget.store.config;
    final canEdit = admin.canEditInfo;
    final hasAvatar = _resolvedHasAvatar();
    final isSavingInfo = _pendingInfoSaveCount > 0;
    final nextUsername = _normalizeUsername(_usernameCtrl.text);
    final hasDirty = _titleCtrl.text.trim() != admin.title ||
        _aboutCtrl.text != admin.about ||
        (!admin.isBasicGroup && nextUsername != admin.username);

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ExteraSectionCard(
            palette: p,
            padding: const EdgeInsets.all(14),
            showDividers: false,
            children: <Widget>[
              Row(
                children: <Widget>[
                  PeerAvatar(
                    size: 56,
                    colorIndex: (widget.peerId.abs()) % 7,
                    initials: _initialsFromTitle(admin.title),
                    avatarCorners: config.avatarCorners,
                    store: widget.store,
                    peerId: widget.peerId,
                    hasAvatar: hasAvatar,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          admin.title.isNotEmpty ? admin.title : 'Chat',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 15.0,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_chatTypeLabel(admin)} · ${formatGroupedInt(admin.membersCount)} '
                          '${admin.isChannel ? 'subscribers' : 'members'}',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.2,
                            fontFamily: fontFamily,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (canEdit) ...<Widget>[
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        height: 36,
                        label: 'Upload Photo',
                        icon: 'camera',
                        onTap: _pickChatPhoto,
                      ),
                    ),
                    if (hasAvatar) ...<Widget>[
                      const SizedBox(width: 8),
                      Expanded(
                        child: ExteraDangerButton(
                          palette: p,
                          fontFamily: fontFamily,
                          height: 36,
                          label: 'Remove Photo',
                          icon: 'delete',
                          onTap: _clearChatPhoto,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
          ExteraSectionHeader(
            title: 'Details',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
          ),
          ExteraSectionCard(
            palette: p,
            padding: const EdgeInsets.all(14),
            showDividers: false,
            children: <Widget>[
              Opacity(
                opacity: canEdit ? 1.0 : 0.65,
                child: ExteraTextField(
                  controller: _titleCtrl,
                  palette: p,
                  fontFamily: fontFamily,
                  labelText: 'Title',
                  hintText: 'Chat title',
                  readOnly: !canEdit,
                  onChanged: (_) => _setState(() {}),
                ),
              ),
              const SizedBox(height: 10),
              Opacity(
                opacity: canEdit ? 1.0 : 0.65,
                child: ExteraTextField(
                  controller: _aboutCtrl,
                  palette: p,
                  fontFamily: fontFamily,
                  labelText: 'About / Description',
                  hintText: 'Description',
                  maxLines: 3,
                  readOnly: !canEdit,
                  onChanged: (_) => _setState(() {}),
                ),
              ),
              if (!admin.isBasicGroup) ...<Widget>[
                const SizedBox(height: 10),
                Opacity(
                  opacity: canEdit ? 1.0 : 0.65,
                  child: ExteraTextField(
                    controller: _usernameCtrl,
                    palette: p,
                    fontFamily: fontFamily,
                    labelText: 'Public Username',
                    hintText: 'username (empty for private)',
                    prefixIcon: 'link',
                    readOnly: !canEdit,
                    onChanged: (_) => _setState(() {}),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (isSavingInfo)
                Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.48),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      ExteraM3Loader(
                        color: p.onAccent,
                        size: 16,
                        enabled: config.newLoadingStyle,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Saving…',
                        style: TextStyle(
                          color: p.onAccent,
                          fontSize: 14.0,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ExteraPrimaryButton(
                  palette: p,
                  fontFamily: fontFamily,
                  label: 'Save',
                  icon: 'check',
                  onTap: canEdit && hasDirty && _titleCtrl.text.trim().isNotEmpty
                      ? () => _saveInfo(admin)
                      : null,
                ),
            ],
          ),
          if (!canEdit)
            ExteraSectionCaption(
              text: 'You do not have permission to edit chat info.',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
            ),
          if (admin.isMegagroup &&
              (canEdit || admin.canManageAdmins)) ...<Widget>[
            ExteraSectionHeader(
              title: 'Topics & Forum',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
            ),
            ExteraSectionCard(
              palette: p,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'folder',
                  title: 'Topics (Forum)',
                  subtitle: 'Organize discussions into separate topics',
                  switchValue: admin.isForum,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: (enabled) => widget.store.updateChatAdmin(
                    widget.peerId,
                    'toggle_forum',
                    extra: <String, dynamic>{
                      'enabled': enabled,
                      'tabs': admin.forumTabs,
                    },
                  ),
                ),
                if (admin.isForum)
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'sidebar',
                    title: 'Display Topics as Tabs',
                    subtitle: 'Show topic strip inside chat view',
                    switchValue: admin.forumTabs,
                    md3Controls: config.md3Controls,
                    transitionMode: config.transitionMode,
                    onSwitchChanged: (tabs) => widget.store.updateChatAdmin(
                      widget.peerId,
                      'toggle_forum',
                      extra: <String, dynamic>{
                        'enabled': true,
                        'tabs': tabs,
                      },
                    ),
                  ),
              ],
            ),
          ],
          ExteraSectionHeader(
            title: 'Auto-Delete Messages',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: IgnorePointer(
              ignoring: !canEdit,
              child: Opacity(
                opacity: canEdit ? 1.0 : 0.55,
                child: ExteraPillSelector<int>(
                  palette: p,
                  fontFamily: fontFamily,
                  options: _kHistoryTtlOptions,
                  value: _kHistoryTtlOptions.any((o) => o.value == _historyTtl)
                      ? _historyTtl
                      : 0,
                  onChanged: _setHistoryTtl,
                ),
              ),
            ),
          ),
          if (!admin.isBasicGroup) ...<Widget>[
            ExteraSectionHeader(
              title: admin.isChannel ? 'Channel Settings' : 'Group Settings',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            ),
            ExteraSectionCard(
              palette: p,
              padding: const EdgeInsets.all(14),
              showDividers: false,
              children: <Widget>[
                Text(
                  'Available Reactions',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.6,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                  ),
                ),
                const SizedBox(height: 8),
                IgnorePointer(
                  ignoring: !canEdit,
                  child: Opacity(
                    opacity: canEdit ? 1.0 : 0.55,
                    child: ExteraPillSelector<String>(
                      palette: p,
                      fontFamily: fontFamily,
                      options: _kReactionsModeOptions,
                      value: _reactionsMode == 'default'
                          ? 'all'
                          : (_kReactionsModeOptions
                                  .any((o) => o.value == _reactionsMode)
                              ? _reactionsMode
                              : 'all'),
                      onChanged: (mode) => _saveReactions(
                        modeOverride: mode == 'all'
                            ? (_allowCustomReactions ? 'all' : 'default')
                            : mode,
                      ),
                    ),
                  ),
                ),
                if (_reactionsMode == 'all' ||
                    _reactionsMode == 'default') ...<Widget>[
                  const SizedBox(height: 10),
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'emoji_custom',
                    title: 'Custom Emoji Reactions',
                    subtitle: 'Allow Telegram Premium custom emoji reactions',
                    switchValue: _reactionsMode == 'all',
                    md3Controls: config.md3Controls,
                    transitionMode: config.transitionMode,
                    padding: EdgeInsets.zero,
                    minHeight: 42,
                    onSwitchChanged: canEdit
                        ? (allowCustom) => _saveReactions(
                              modeOverride: allowCustom ? 'all' : 'default',
                            )
                        : null,
                  ),
                ],
                if (_reactionsMode == 'some') ...<Widget>[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _kCommonReactionEmojis.map((emoji) {
                      final selected = _selectedReactionEmojis.contains(emoji);
                      return MouseRegion(
                        cursor: canEdit
                            ? SystemMouseCursors.click
                            : SystemMouseCursors.basic,
                        child: GestureDetector(
                          onTap: canEdit
                              ? () {
                                  _setState(() {
                                    if (selected) {
                                      _selectedReactionEmojis.remove(emoji);
                                    } else {
                                      _selectedReactionEmojis.add(emoji);
                                    }
                                  });
                                }
                              : null,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 110),
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: selected ? p.accentSoft : p.hoverRow,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color:
                                    selected ? p.accent : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: AppleEmojiGlyph(emoji: emoji, size: 20),
                          ),
                        ),
                      );
                    }).toList(growable: false),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ExteraTextField(
                          controller: _reactionLimitCtrl,
                          palette: p,
                          fontFamily: fontFamily,
                          labelText: 'Max Reactions per Post (1–11)',
                          keyboardType: TextInputType.number,
                          readOnly: !canEdit,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ExteraPrimaryButton(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Apply',
                        expanded: false,
                        height: 44,
                        onTap: canEdit ? () => _saveReactions() : null,
                      ),
                    ],
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            ExteraSectionCard(
              palette: p,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'settings_stars',
                  title: 'Paid Stars Reactions',
                  subtitle: 'Allow Telegram Stars reactions on posts',
                  switchValue: _paidReactionsEnabled,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: canEdit
                      ? (v) => _saveReactions(paidOverride: v)
                      : null,
                ),
                if (admin.isChannel) ...<Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'edit',
                    title: 'Sign Messages',
                    subtitle: 'Add admin names to published posts',
                    switchValue: admin.signatures,
                    md3Controls: config.md3Controls,
                    transitionMode: config.transitionMode,
                    onSwitchChanged: canEdit
                        ? (v) => widget.store.updateChatAdmin(
                              widget.peerId,
                              'toggle_signatures',
                              extra: <String, dynamic>{
                                'signatures': v,
                                'signatureProfiles': admin.signatureProfiles,
                              },
                            )
                        : null,
                  ),
                  if (admin.signatures)
                    ExteraSettingsRow(
                      palette: p,
                      fontFamily: fontFamily,
                      icon: 'profile',
                      title: 'Show Author Profiles',
                      subtitle: 'Link signature to admin profile',
                      switchValue: admin.signatureProfiles,
                      md3Controls: config.md3Controls,
                      transitionMode: config.transitionMode,
                      onSwitchChanged: canEdit
                          ? (v) => widget.store.updateChatAdmin(
                                widget.peerId,
                                'toggle_signatures',
                                extra: <String, dynamic>{
                                  'signatures': true,
                                  'signatureProfiles': v,
                                },
                              )
                          : null,
                    ),
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'chat_bubble',
                    title: 'Discussion Group',
                    subtitle: admin.discussionPeerId != 0
                        ? (admin.discussionTitle.isNotEmpty
                            ? admin.discussionTitle
                            : 'Linked Group')
                        : 'No linked discussion group',
                    trailing: canEdit
                        ? SolarIcon(
                            'chevron_right',
                            size: 17,
                            color: p.iconSecondary,
                          )
                        : null,
                    onTap: canEdit ? () => _pickDiscussionGroup(admin) : null,
                  ),
                ],
                if (admin.isMegagroup) ...<Widget>[
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'stop_hand',
                    title: 'Aggressive Anti-Spam',
                    subtitle: 'Automatically filter automated spam messages',
                    switchValue: admin.antiSpam,
                    md3Controls: config.md3Controls,
                    transitionMode: config.transitionMode,
                    onSwitchChanged: canEdit
                        ? (v) => widget.store.updateChatAdmin(
                              widget.peerId,
                              'toggle_antispam',
                              extra: <String, dynamic>{'enabled': v},
                            )
                        : null,
                  ),
                  ExteraSettingsRow(
                    palette: p,
                    fontFamily: fontFamily,
                    icon: 'eye_off',
                    title: 'Hide Members',
                    subtitle: 'Only admins can view the full member list',
                    switchValue: admin.participantsHidden,
                    md3Controls: config.md3Controls,
                    transitionMode: config.transitionMode,
                    onSwitchChanged: canEdit
                        ? (v) => widget.store.updateChatAdmin(
                              widget.peerId,
                              'toggle_participants_hidden',
                              extra: <String, dynamic>{'enabled': v},
                            )
                        : null,
                  ),
                ],
              ],
            ),
          ],
          if (admin.canGetStatistics) ...<Widget>[
            ExteraSectionHeader(
              title: 'Analytics',
              palette: p,
              fontFamily: fontFamily,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
            ),
            ExteraSectionCard(
              palette: p,
              children: <Widget>[
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'settings_data',
                  title: 'Statistics',
                  subtitle: 'View growth, interactions, and recent posts',
                  trailing: SolarIcon(
                    'chevron_right',
                    size: 17,
                    color: p.iconSecondary,
                  ),
                  onTap: () => ChannelStatsModal.show(
                    context,
                    widget.store,
                    widget.peerId,
                  ),
                ),
              ],
            ),
          ],
          ExteraSectionHeader(
            title: 'Privacy & History',
            palette: p,
            fontFamily: fontFamily,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
          ),
          ExteraSectionCard(
            palette: p,
            children: <Widget>[
              if (!admin.isChannel)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: fontFamily,
                  icon: 'history',
                  title: 'Chat History for New Members',
                  subtitle: admin.isBasicGroup
                      ? 'Available after upgrading to a supergroup'
                      : (!_chatHistoryHidden
                          ? 'New members can see earlier messages'
                          : 'New members only see messages sent after joining'),
                  switchValue: admin.isBasicGroup ? false : !_chatHistoryHidden,
                  md3Controls: config.md3Controls,
                  transitionMode: config.transitionMode,
                  onSwitchChanged: (!admin.isBasicGroup && canEdit)
                      ? (visible) {
                          final hidden = !visible;
                          _setState(() => _chatHistoryHidden = hidden);
                          widget.store.updateChatAdmin(
                            widget.peerId,
                            'toggle_history_hidden',
                            extra: <String, dynamic>{'hidden': hidden},
                          );
                        }
                      : null,
                ),
              ExteraSettingsRow(
                palette: p,
                fontFamily: fontFamily,
                icon: 'privacy',
                title: 'Restrict Saving Content',
                subtitle:
                    'Prevent members from saving, copying, or forwarding content',
                switchValue: _noforwards,
                md3Controls: config.md3Controls,
                transitionMode: config.transitionMode,
                onSwitchChanged: canEdit
                    ? (enabled) {
                        _setState(() => _noforwards = enabled);
                        widget.store.updateChatAdmin(
                          widget.peerId,
                          'toggle_noforwards',
                          extra: <String, dynamic>{'enabled': enabled},
                        );
                      }
                    : null,
              ),
            ],
          ),
          if (admin.isCreator)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
              child: ExteraDangerButton(
                palette: p,
                fontFamily: fontFamily,
                icon: 'delete',
                label: 'Delete Chat',
                onTap: () => _confirmDeleteChat(admin),
              ),
            ),
        ],
      ),
    );
  }
}
