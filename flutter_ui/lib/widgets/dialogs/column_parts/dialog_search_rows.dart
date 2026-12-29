part of '../../dialogs_column.dart';

class _GlobalSearchRow extends StatefulWidget {
  const _GlobalSearchRow({
    super.key,
    required this.store,
    required this.peer,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.selected,
    required this.onTap,
  });

  final ChatStore store;
  final GlobalSearchPeer peer;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_GlobalSearchRow> createState() => _GlobalSearchRowState();
}

class _GlobalSearchRowState extends State<_GlobalSearchRow> {
  bool _hovered = false;

  void _openContextMenu(BuildContext context, Offset globalPos) {
    final peer = widget.peer;
    final store = widget.store;
    final idStr = _formatPeerIdForCopy(peer.peerId, widget.config.showIdMode);
    _showDialogContextMenu(
      context: context,
      anchorGlobal: globalPos,
      palette: widget.palette,
      config: widget.config,
      fontFamily: widget.fontFamily,
      actions: <_DialogMenuAction>[
        _DialogMenuAction(
          icon: 'chat_bubble',
          label: 'Open Chat',
          onTap: widget.onTap,
        ),
        _DialogMenuAction(
          icon: 'copy',
          label: 'Copy Peer ID',
          onTap: () {
            Clipboard.setData(ClipboardData(text: idStr));
            store.showToast('Copied ID $idStr');
          },
        ),
        _DialogMenuAction(
          icon: 'edit',
          label: 'Rename Locally',
          onTap: () => _showRenameLocallyDialog(
            context,
            store,
            peer.peerId,
            peer.title,
            widget.palette,
            widget.config,
            widget.fontFamily,
          ),
        ),
        _DialogMenuAction(
          icon: 'eye_off',
          label: 'Hide Locally',
          onTap: () {
            store.ayuDbAction(<String, dynamic>{
              'action': 'set_peer_override',
              'peerId': '${peer.peerId}',
              'hidden': true,
              'customTitle': '',
            });
            store.showToast('Hidden locally');
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final peer = widget.peer;
    final p = widget.palette;
    final c = widget.config;
    final kindIcon = c.showChatTypeIcons ? _peerKindIcon(peer.peerKind) : null;
    final showInlineBotIcon = peer.peerKind == 'bot' && !c.showChatTypeIcons;
    final isSolid = c.selectedRowStyle == SelectedRowStyle.telegramSolid;
    final selectedSolid = widget.selected && isSolid;

    final bg = widget.selected
        ? (isSolid ? p.selectedRowSolid : p.selectedRowSoft)
        : (_hovered ? p.hoverRow : Colors.transparent);

    final titleColor = selectedSolid ? Colors.white : p.textPrimary;
    final previewColor =
        selectedSolid ? Colors.white.withValues(alpha: 0.90) : p.textSecondary;
    final kindIconColor =
        selectedSolid ? Colors.white.withValues(alpha: 0.92) : p.textSecondary;
    final rawUsername = peer.username.isNotEmpty
        ? (peer.username.startsWith('@') ? peer.username : '@${peer.username}')
        : '';
    final maskedUsername = rawUsername.isNotEmpty && c.ayuStreamerMode
        ? widget.store.redactForStreamer(
            rawUsername,
            fallback: 'Streamer Mode',
          )
        : rawUsername;
    final subtitle = maskedUsername.isNotEmpty
        ? maskedUsername
        : switch (peer.peerKind) {
            'channel' => 'Channel',
            'group' => 'Group',
            'bot' => 'Bot',
            _ => 'User',
          };

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTapDown: (details) =>
            _openContextMenu(context, details.globalPosition),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
          margin: isSolid
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: EdgeInsets.symmetric(
            horizontal: isSolid ? 14 : 10,
            vertical: 7,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius:
                isSolid ? BorderRadius.zero : BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              if (_isSelfPeer(peer.peerId, peer.isSelf, widget.store))
                _savedMessagesBadge(
                  size: ExteraTokens.dialogAvatarSize,
                  palette: p,
                  selectedSolid: selectedSolid,
                )
              else
                PeerAvatar(
                  size: ExteraTokens.dialogAvatarSize,
                  colorIndex: peer.colorIndex,
                  initials: peer.initials,
                  store: widget.store,
                  peerId: peer.peerId,
                  hasAvatar: peer.hasAvatar,
                  avatarCorners: c.avatarCorners,
                  isForum: peer.isForum,
                  squareForumAvatars: !c.singleCornerRadius,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        if (kindIcon != null &&
                            !_isSelfPeer(
                              peer.peerId,
                              peer.isSelf,
                              widget.store,
                            )) ...<Widget>[
                          SolarIcon(
                            kindIcon,
                            size: 15,
                            color: kindIconColor,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                _isSelfPeer(
                                  peer.peerId,
                                  peer.isSelf,
                                  widget.store,
                                )
                                    ? 'Saved Messages'
                                    : peer.title,
                                style: TextStyle(
                                  color: titleColor,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (showInlineBotIcon) ...<Widget>[
                          const SizedBox(width: 4),
                          SolarIcon(
                            'bot',
                            size: 13.5,
                            color: kindIconColor,
                          ),
                        ],
                        ValueListenableBuilder<int>(
                          valueListenable: widget.store.badgesTick,
                          builder: (_, __, ___) {
                            final hasAny = peer.isVerified ||
                                widget.store.exteraBadges.badgeForPeer(
                                      peer.peerId,
                                      isChannel: peer.peerKind == 'channel',
                                    ) !=
                                    null;
                            if (!hasAny) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: PeerBadgesRow(
                                store: widget.store,
                                peerId: peer.peerId,
                                size: 14,
                                isVerified: peer.isVerified,
                                isChannel: peer.peerKind == 'channel',
                                color: selectedSolid ? Colors.white : p.accent,
                                interactive: false,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          subtitle,
                          style: TextStyle(
                            color: previewColor,
                            fontSize: 13.2,
                            height: 1.26,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchBarLockButton extends StatefulWidget {
  const _SearchBarLockButton({
    required this.palette,
    required this.onTap,
  });

  final ExteraPalette palette;
  final VoidCallback onTap;

  @override
  State<_SearchBarLockButton> createState() => _SearchBarLockButtonState();
}

class _SearchBarLockButtonState extends State<_SearchBarLockButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: 'Lock Telegram (Ctrl+L)',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered
                  ? p.textSecondary.withValues(alpha: p.isDark ? 0.16 : 0.10)
                  : Colors.transparent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(
              'privacy',
              size: 16.5,
              color: _hovered ? p.textPrimary : p.iconSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _InColumnMessageResultRow extends StatefulWidget {
  const _InColumnMessageResultRow({
    required this.store,
    required this.item,
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.onTap,
  });

  final ChatStore store;
  final GlobalSearchMessageItem item;
  final ExteraPalette palette;
  final ExteraConfig config;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<_InColumnMessageResultRow> createState() =>
      _InColumnMessageResultRowState();
}

class _InColumnMessageResultRowState extends State<_InColumnMessageResultRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final item = widget.item;
    final snippet = item.text.replaceAll('\n', ' ').trim();
    final dateStr =
        (item.msgId > 0 && item.date > 0) ? _formatDialogDate(item.date) : '';
    final preview = snippet.isNotEmpty
        ? snippet
        : (item.mediaType.isNotEmpty && item.mediaType != 'none'
            ? item.mediaType
            : 'Message');

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered ? p.hoverRow : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              PeerAvatar(
                size: 40,
                colorIndex: item.colorIndex,
                initials: item.initials,
                store: widget.store,
                peerId: item.peerId,
                hasAvatar: item.hasAvatar,
                avatarCorners: widget.config.avatarCorners,
                isForum: item.isForum,
                squareForumAvatars: !widget.config.singleCornerRadius,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: buildAppleEmojiSpans(
                                item.peerTitle.isNotEmpty
                                    ? item.peerTitle
                                    : 'Chat ${item.peerId}',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.8,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: widget.fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (dateStr.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 6),
                          Text(
                            dateStr,
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 11.2,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text.rich(
                      TextSpan(
                        children: buildAppleEmojiSpans(
                          item.senderName.isNotEmpty &&
                                  item.senderName != item.peerTitle
                              ? '${item.senderName}: $preview'
                              : preview,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.6,
                            fontFamily: widget.fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadMoreSearchRow extends StatelessWidget {
  const _LoadMoreSearchRow({
    required this.palette,
    required this.fontFamily,
    required this.loading,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: loading ? null : onTap,
          child: Container(
            height: 34,
            decoration: BoxDecoration(
              color: palette.searchBg,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: loading
                ? ExteraM3Loader(color: palette.accent, size: 18)
                : Text(
                    'Load more results',
                    style: TextStyle(
                      color: palette.accent,
                      fontSize: 12.6,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
