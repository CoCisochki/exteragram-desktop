part of '../chat_view.dart';

class _ChatHeaderChrome extends StatelessWidget {
  const _ChatHeaderChrome({
    required this.store,
    required this.palette,
    required this.config,
    required this.peerInfo,
    required this.activeUnreadCount,
    required this.isMuted,
    required this.selectionMode,
    required this.onToggleSelectionMode,
    required this.pinnedMessage,
    required this.pinnedIndex,
    required this.pinnedTotal,
    required this.pinnedThumb,
    required this.onTapPinned,
    required this.onOpenPinnedSheet,
    required this.searchController,
    required this.searchFocus,
    required this.matchCount,
    required this.serverOnlyCount,
    required this.activeMatchIndex,
    required this.jumpListOpen,
    required this.onToggleJumpList,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSearchPrevious,
    required this.onSearchNext,
    this.searchFromName = '',
    this.searchDateLabel = '',
    this.onPickSearchSender,
    this.onClearSearchSender,
    this.onPickSearchDate,
    this.onClearSearchDate,
    this.isSavedMessages = false,
    this.savedSublistsOpen = false,
    this.onToggleSavedSublists,
    this.onToggleTranslateBar,
    this.translationBar,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final ExteraConfig config;
  final PeerInfo? peerInfo;
  final int activeUnreadCount;
  final bool isMuted;
  final bool selectionMode;
  final VoidCallback onToggleSelectionMode;
  final ChatMessage? pinnedMessage;
  final int pinnedIndex;
  final int pinnedTotal;
  final Uint8List? pinnedThumb;
  final VoidCallback onTapPinned;
  final VoidCallback onOpenPinnedSheet;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final int matchCount;
  final int serverOnlyCount;
  final int activeMatchIndex;
  final bool jumpListOpen;
  final VoidCallback onToggleJumpList;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onSearchPrevious;
  final VoidCallback onSearchNext;
  final String searchFromName;
  final String searchDateLabel;
  final VoidCallback? onPickSearchSender;
  final VoidCallback? onClearSearchSender;
  final VoidCallback? onPickSearchDate;
  final VoidCallback? onClearSearchDate;
  final bool isSavedMessages;
  final bool savedSublistsOpen;
  final VoidCallback? onToggleSavedSublists;
  final VoidCallback? onToggleTranslateBar;
  final Widget? translationBar;

  bool _isSavedPeer(PeerInfo? info) {
    if (info != null && info.isSelf) {
      return true;
    }
    final pid = info?.peerId ?? store.activePeerId;
    return isSavedMessages ||
        (pid != 0 && store.session.selfId != 0 && pid == store.session.selfId);
  }

  Widget _buildHeaderAvatar(PeerInfo info, double size) {
    if (_isSavedPeer(info)) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: palette.accent,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: SolarIcon(
          'saved',
          size: size * 0.52,
          color: Colors.white,
        ),
      );
    }
    return TickerMode(
      enabled: store.coreSettings
          .isAnimationEnabled(PowerSavingBits.chatUserpics),
      child: PeerAvatar(
        size: size,
        colorIndex: info.colorIndex,
        initials: info.initials,
        avatarCorners: config.avatarCorners,
        store: store,
        peerId: info.peerId,
        hasAvatar: info.hasAvatar,
      ),
    );
  }

  void _onHeaderIdentityTap(BuildContext context, int peerId) {
    final info = peerInfo;
    if (_isSavedPeer(info)) {
      if (store.activeSavedSublistPeerId == 0 &&
          onToggleSavedSublists != null) {
        onToggleSavedSublists!();
        return;
      }
      if (peerId != 0) {
        showPeerProfileModal(context, store, peerId: peerId);
      }
      return;
    }
    if (info != null && info.isForum && store.activeTopicRootId > 0) {
      showTopicInfoModal(
        context,
        store,
        peerId: peerId,
        topicRootId: store.activeTopicRootId,
      );
      return;
    }
    if (store.activeTopicRootId != 0) {
      if (!store.infoPanelOpen) {
        store.toggleInfoPanel();
      }
      return;
    }
    showPeerProfileModal(context, store, peerId: peerId);
  }

  ForumTopicItem? _findActiveForumTopic(PeerInfo info) {
    if (store.activeTopicRootId <= 0 || info.peerKind == 'channel') {
      return null;
    }
    for (final t in store.forumTopicsFor(info.peerId)) {
      if (t.rootId == store.activeTopicRootId) {
        return t;
      }
    }
    return null;
  }

  bool _isOpenForumTopic(PeerInfo info) {
    if (store.activeTopicRootId <= 0) {
      return false;
    }
    return info.isForum || _findActiveForumTopic(info) != null;
  }

  String _cleanTopicTitle(PeerInfo info, String raw) {
    var title = raw.trim();
    final groupTitle = info.title.trim();
    if (groupTitle.isNotEmpty) {
      final sepPrefix = '$groupTitle · ';
      if (title.startsWith(sepPrefix)) {
        title = title.substring(sepPrefix.length).trim();
        if (title.startsWith('# ')) {
          title = title.substring(2).trim();
        }
      }
    }
    return title;
  }

  Widget _buildHeaderTitleRow(
    BuildContext context,
    PeerInfo info,
    TextStyle titleStyle,
    bool isMuted, {
    bool centerRow = false,
  }) {
    final isOpenTopic = _isOpenForumTopic(info);
    if (isOpenTopic) {
      final topic = _findActiveForumTopic(info);
      final rawTopicTitle = (topic?.title.isNotEmpty ?? false)
          ? topic!.title
          : (store.activeTopicTitle.isNotEmpty
              ? store.activeTopicTitle
              : (info.topicTitle.isNotEmpty
                  ? info.topicTitle
                  : 'Topic #${store.activeTopicRootId}'));
      final cleaned = _cleanTopicTitle(info, rawTopicTitle);
      final topicTitle =
          cleaned.isNotEmpty ? cleaned : 'Topic #${store.activeTopicRootId}';
      final topicIconId = (topic?.iconId ?? 0) != 0
          ? topic!.iconId
          : info.topicIconId;
      final topicColorId = topic?.colorId ??
          (store.activeTopicColorId != 0
              ? store.activeTopicColorId
              : info.topicColorId);
      final isGeneral =
          (topic?.isGeneral ?? false) || store.activeTopicRootId == 1;
      final iconColor = forumTopicColorFor(topicColorId);
      final topicIcon = topicIconId != 0
          ? AnimatedCustomEmoji(
              store: store,
              docId: topicIconId,
              size: 18,
              animate: store.coreSettings
                  .isAnimationEnabled(PowerSavingBits.emojiStatus),
              fallbackWidget: isGeneral
                  ? SolarIcon('hashtag', size: 17, color: palette.textSecondary)
                  : SolarIcon('chat', size: 17, color: iconColor),
            )
          : (isGeneral
              ? SolarIcon('hashtag', size: 17, color: palette.textSecondary)
              : Container(
                  width: 19,
                  height: 19,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: SolarIcon('hashtag', size: 12, color: iconColor),
                ));
      return Row(
        mainAxisSize: centerRow ? MainAxisSize.min : MainAxisSize.max,
        children: <Widget>[
          topicIcon,
          const SizedBox(width: 6),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: buildAppleEmojiSpans(topicTitle, style: titleStyle),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isMuted) ...<Widget>[
            const SizedBox(width: 5),
            SolarIcon(
              'list_mute',
              size: 13,
              color: palette.iconSecondary,
            ),
          ],
          if (config.ayuGhostEnabled) _buildGhostBadge(),
        ],
      );
    }
    var savedSublistTitle = '';
    if (store.activeSavedSublistPeerId != 0) {
      for (final s in store.savedSublists) {
        if (s.peerId == store.activeSavedSublistPeerId) {
          savedSublistTitle = s.title;
          break;
        }
      }
    }
    final isSaved = _isSavedPeer(info);
    final baseTitle = isSaved ? 'Saved Messages' : info.title;
    final titleText = store.activeTopicRootId > 0
        ? '$baseTitle  ·  Comments'
        : (store.activeSavedSublistPeerId != 0
            ? (savedSublistTitle.isNotEmpty
                ? '$baseTitle  ·  $savedSublistTitle'
                : baseTitle)
            : baseTitle);
    return Row(
      mainAxisSize: centerRow ? MainAxisSize.min : MainAxisSize.max,
      children: <Widget>[
        Flexible(
          child: Text.rich(
            TextSpan(
              children: buildAppleEmojiSpans(titleText, style: titleStyle),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (!isSaved)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: TickerMode(
              enabled: store.coreSettings
                  .isAnimationEnabled(PowerSavingBits.emojiStatus),
              child: PeerBadgesRow(
                store: store,
                peerId: info.peerId,
                peerTitle: info.title,
                size: 15,
                isVerified: info.isVerified,
                isPremium: config.hideStatusInHeader ? false : info.isPremium,
                isScam: info.isScam,
                isFake: info.isFake,
                isChannel: info.peerKind == 'channel',
                emojiStatusDocId:
                    config.hideStatusInHeader ? 0 : info.emojiStatusDocId,
                color: palette.accent,
                onTapExteraBadge: () => showExteraBadgePerksModal(
                  context,
                  store,
                  peerId: info.peerId,
                  peerTitle: info.title,
                  isChannel: info.peerKind == 'channel',
                ),
              ),
            ),
          ),
        if (isMuted) ...<Widget>[
          const SizedBox(width: 4),
          SolarIcon(
            'list_mute',
            size: 13,
            color: palette.iconSecondary,
          ),
        ],
        if (config.ayuGhostEnabled) _buildGhostBadge(),
      ],
    );
  }

  String _formatRelativeLastSeen(String text) {
    final match = RegExp(
      r'^last seen (?:(today|yesterday) )?at (\d{1,2}):(\d{2})(?:\s*([AaPp][Mm]))?$',
      caseSensitive: false,
    ).firstMatch(text.trim());
    if (match == null) {
      return text;
    }
    final dayToken = match.group(1)?.toLowerCase();
    var hour = int.tryParse(match.group(2)!) ?? -1;
    final minute = int.tryParse(match.group(3)!) ?? -1;
    final meridiem = match.group(4)?.toLowerCase();
    if (meridiem == 'pm' && hour >= 1 && hour < 12) {
      hour += 12;
    } else if (meridiem == 'am' && hour == 12) {
      hour = 0;
    }
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      return text;
    }
    final now = DateTime.now();
    final dayOffset = dayToken == 'yesterday' ? -1 : 0;
    final seenAt = DateTime(now.year, now.month, now.day + dayOffset, hour, minute);
    final diff = now.difference(seenAt);
    if (diff.isNegative) {
      return text;
    }
    if (diff.inDays >= 1 && dayToken == 'yesterday' && diff.inHours >= 24) {
      return 'last seen ${diff.inDays} ${diff.inDays == 1 ? 'day' : 'days'} ago';
    }
    if (diff.inHours >= 1) {
      return 'last seen ${diff.inHours} ${diff.inHours == 1 ? 'hour' : 'hours'} ago';
    }
    if (diff.inMinutes >= 1) {
      return 'last seen ${diff.inMinutes} ${diff.inMinutes == 1 ? 'minute' : 'minutes'} ago';
    }
    return 'last seen just now';
  }

  String _formatSubtitleCounts(String text) {
    return text.replaceAllMapped(
      RegExp(r'\b(\d{4,})\b(?=\s+(?:subscribers?|members?|online)\b)'),
      (m) {
        final raw = m.group(1)!;
        final val = int.tryParse(raw);
        return val != null ? formatGroupedInt(val) : raw;
      },
    );
  }

  ({String text, bool isAccent, bool isTyping}) _resolveSubtitle(PeerInfo info) {
    if (_isOpenForumTopic(info)) {
      final topic = _findActiveForumTopic(info);
      final count = (info.topicRootId == store.activeTopicRootId &&
              info.topicMessagesCount >= 0)
          ? info.topicMessagesCount
          : (topic?.messagesCount ?? -1);
      final label = count >= 0
          ? '${formatGroupedInt(count)} ${count == 1 ? 'message' : 'messages'}'
          : (info.title.trim().isNotEmpty ? info.title.trim() : 'Topic');
      return (text: label, isAccent: false, isTyping: false);
    }
    if (_isSavedPeer(info)) {
      final subText = store.activeSavedSublistPeerId != 0
          ? 'Saved Messages'
          : (savedSublistsOpen
              ? 'tap to view as messages'
              : 'tap to view as chats');
      return (text: subText, isAccent: false, isTyping: false);
    }
    final typing = store.typingFor(info.peerId);
    if (typing.isNotEmpty) {
      return (text: typing, isAccent: true, isTyping: true);
    }
    final onlineText = store.onlineTextFor(info.peerId);
    final isOnline = store.isPeerOnline(
      info.peerId,
      fallback: info.isOnline,
    );
    final rawSub = onlineText.isNotEmpty
        ? onlineText
        : (isOnline && info.peerKind == 'user'
            ? 'online'
            : (info.subtitle.isNotEmpty
                ? info.subtitle
                : (info.membersCount > 0 &&
                        (info.peerKind == 'channel' || info.peerKind == 'group')
                    ? '${formatGroupedInt(info.membersCount)} ${info.peerKind == 'channel' ? (info.membersCount == 1 ? 'subscriber' : 'subscribers') : (info.membersCount == 1 ? 'member' : 'members')}'
                    : (info.username.isNotEmpty ? '@${info.username}' : ''))));
    final counted = _formatSubtitleCounts(rawSub);
    final resolved = (config.relativeLastSeen &&
            info.peerKind == 'user' &&
            !isOnline)
        ? _formatRelativeLastSeen(counted)
        : counted;
    final displayText = (config.ayuStreamerMode &&
            (resolved.startsWith('@') || resolved.startsWith('+')))
        ? store.redactForStreamer(resolved, fallback: 'Streamer Mode')
        : resolved;
    final isAccent = displayText.toLowerCase() == 'online' ||
        (isOnline && info.peerKind == 'user');
    return (text: displayText, isAccent: isAccent, isTyping: false);
  }

  Widget _buildGhostBadge() {
    return Padding(
      padding: const EdgeInsets.only(left: 5),
      child: Tooltip(
        message: 'Ghost Mode active',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: palette.accentSoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: SolarIcon(
            'ghost',
            size: 13,
            color: palette.accent,
          ),
        ),
      ),
    );
  }

  bool get _showCaptionControls =>
      config.showWindowButtons &&
      !(store.infoPanelOpen && store.peerInfo != null);

  Future<void> _openHeaderMenu(BuildContext buttonContext) async {
    final renderObject = buttonContext.findRenderObject();
    if (renderObject is! RenderBox) {
      return;
    }
    final anchorGlobal = renderObject.localToGlobal(
      Offset(renderObject.size.width, renderObject.size.height),
    );
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final info = peerInfo;
    final peerId = info?.peerId ?? store.activePeerId;
    final peerTitle =
        (info?.title ?? '').trim().isNotEmpty ? info!.title : 'Chat';
    final isUser = info?.peerKind == 'user';
    final isChannelOrGroup =
        info?.peerKind == 'channel' || info?.peerKind == 'group';
    final isSaved = _isSavedPeer(info);
    final hasSearchQuery =
        store.inChatSearchOpen && searchController.text.trim().isNotEmpty;

    final selected = await showExteraGlassMenu<String>(
      context: buttonContext,
      anchorGlobal: anchorGlobal,
      palette: palette,
      surfaceStyle: config.glassSurfaceStyle,
      outlineStyle: config.glassOutlineStyle,
      menuStyle: config.messageMenuStyle,
      fontFamily: fontFamily,
      width: 232.0,
      options: <({String value, String label, bool selected, String? icon})>[
        (
          value: 'search',
          label: store.inChatSearchOpen ? 'Close Search' : 'Search Messages',
          selected: store.inChatSearchOpen,
          icon: 'search',
        ),
        if (hasSearchQuery)
          const (
            value: 'clear_search',
            label: 'Clear Search',
            selected: false,
            icon: 'clear',
          ),
        if (peerId != 0 && !isSaved)
          (
            value: 'view_profile',
            label: isUser ? 'View Profile' : 'Peer Info',
            selected: false,
            icon: isUser ? 'profile' : 'info',
          ),
        if (peerId != 0 && (info?.isForum ?? false))
          const (
            value: 'view_topics',
            label: 'View Topics',
            selected: false,
            icon: 'all_chats',
          ),
        if (peerId != 0 && isChannelOrGroup)
          (
            value: 'manage_chat',
            label: info?.peerKind == 'channel'
                ? 'Manage Channel'
                : 'Manage Group',
            selected: false,
            icon: 'edit',
          ),
        if (peerId != 0)
          (
            value: 'toggle_mute',
            label: isMuted ? 'Unmute Notifications' : 'Mute Notifications',
            selected: false,
            icon: isMuted ? 'unmute' : 'mute',
          ),
        if (peerId != 0 && (config.ayuGhostEnabled || activeUnreadCount > 0))
          const (
            value: 'mark_read',
            label: 'Mark as Read',
            selected: false,
            icon: 'check_double',
          ),
        if (peerId != 0 && isUser && !isSaved) ...const <({
          String value,
          String label,
          bool selected,
          String? icon,
        })>[
          (
            value: 'voice_call',
            label: 'Voice Call',
            selected: false,
            icon: 'calls',
          ),
          (
            value: 'video_call',
            label: 'Video Call',
            selected: false,
            icon: 'video',
          ),
        ],
        if (peerId != 0 && onToggleTranslateBar != null)
          (
            value: 'translate_chat',
            label: store.chatTranslationEnabledFor(peerId)
                ? 'Show Original Chat'
                : 'Translate Chat',
            selected: store.chatTranslationEnabledFor(peerId),
            icon: 'translate',
          ),
        if (isSaved && onToggleSavedSublists != null)
          (
            value: 'saved_sublists',
            label: savedSublistsOpen ? 'View as Messages' : 'View as Chats',
            selected: savedSublistsOpen,
            icon: 'contacts',
          ),
        (
          value: 'select_messages',
          label: selectionMode ? 'Cancel Selection' : 'Select Messages',
          selected: selectionMode,
          icon: 'check',
        ),
        if (peerId != 0 && isChannelOrGroup)
          const (
            value: 'boosts',
            label: 'Boosts',
            selected: false,
            icon: 'settings_premium',
          ),
        if (peerId != 0)
          const (
            value: 'set_wallpaper',
            label: 'Set Chat Wallpaper',
            selected: false,
            icon: 'palette',
          ),
        if (peerId != 0)
          const (
            value: 'export_chat',
            label: 'Export Chat',
            selected: false,
            icon: 'download',
          ),
      ],
    );

    if (!buttonContext.mounted || selected == null) {
      return;
    }
    switch (selected) {
      case 'search':
        store.toggleInChatSearch();
        break;
      case 'clear_search':
        onClearSearch();
        break;
      case 'view_profile':
        if (peerId != 0) {
          showPeerProfileModal(buttonContext, store, peerId: peerId);
        }
        break;
      case 'view_topics':
        if (peerId != 0) {
          store.openForumPane(peerId);
        }
        break;
      case 'manage_chat':
        if (peerId != 0) {
          showChatAdminModal(buttonContext, store, peerId);
        }
        break;
      case 'toggle_mute':
        if (peerId != 0) {
          store.setPeerMuted(peerId, !isMuted);
          store.showToast(
            isMuted ? 'Notifications enabled' : 'Notifications muted',
          );
        }
        break;
      case 'mark_read':
        if (peerId != 0) {
          store.markPeerReadExplicit(peerId);
        }
        break;
      case 'voice_call':
        if (peerId != 0) {
          store.startCall(peerId, video: false);
        }
        break;
      case 'video_call':
        if (peerId != 0) {
          store.startCall(peerId, video: true);
        }
        break;
      case 'select_messages':
        onToggleSelectionMode();
        break;
      case 'translate_chat':
        onToggleTranslateBar?.call();
        break;
      case 'saved_sublists':
        onToggleSavedSublists?.call();
        break;
      case 'boosts':
        if (peerId != 0) {
          showBoostsModal(buttonContext, store, peerId);
        }
        break;
      case 'set_wallpaper':
        if (peerId != 0) {
          _showPerChatWallpaperDialog(buttonContext, store, peerId, peerTitle);
        }
        break;
      case 'export_chat':
        if (peerId != 0) {
          showChatExportModal(buttonContext, store, peerId, peerTitle);
        }
        break;
    }
  }

  Widget _buildPeerIdentity(
    BuildContext context, {
    required PeerInfo info,
    required double avatarSize,
    required bool compact,
    required VoidCallback onTapAvatar,
    required VoidCallback onTapTitle,
  }) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final showHeaderAvatar =
        config.showChatHeaderAvatar && !_isOpenForumTopic(info);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showHeaderAvatar) ...<Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTapAvatar,
              child: _buildHeaderAvatar(info, avatarSize),
            ),
          ),
          SizedBox(width: compact ? 9 : 10),
        ],
        Flexible(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTapTitle,
              child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: config.centerTitle
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: <Widget>[
              _buildHeaderTitleRow(
                context,
                info,
                TextStyle(
                  color: p.textPrimary,
                  fontSize: compact ? 14 : 14.5,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
                isMuted,
                centerRow: true,
              ),
              ValueListenableBuilder<String>(
                valueListenable: store.typingNotifier(info.peerId),
                builder: (context, _, __) {
                  return ValueListenableBuilder<
                      ({bool isOnline, String onlineText})>(
                    valueListenable: store.onlineNotifier(info.peerId),
                    builder: (context, _, __) {
                      final sub = _resolveSubtitle(info);
                      if (sub.text.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (sub.isTyping) ...<Widget>[
                              ExteraTypingDots(
                                color: p.accent,
                                size: 3.6,
                                spacing: 2.2,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Flexible(
                              child: Text(
                                sub.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: sub.isAccent
                                      ? p.accent
                                      : p.textSecondary,
                                  fontSize: 12,
                                  height: 1.15,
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
                  );
                },
              ),
            ],
          ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    switch (config.chatHeaderStyle) {
      case ChatHeaderStyle.floatingPills:
        return _buildFloatingPillsHeader(context);
      case ChatHeaderStyle.m3Minimal:
        return _buildM3MinimalHeader(context);
      case ChatHeaderStyle.classicBar:
        return _buildClassicBarHeader(context);
    }
  }
}
