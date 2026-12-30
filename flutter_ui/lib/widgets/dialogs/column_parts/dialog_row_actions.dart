part of '../../dialogs_column.dart';

extension _DialogRowActions on _DialogRowState {
  void _openContextMenu(BuildContext context, Offset globalPos) {
    final d = widget.dialog;
    final store = widget.store;
    final p = widget.palette;
    final c = widget.config;
    final ff = widget.fontFamily;
    final idStr = _formatPeerIdForCopy(d.peerId, c.showIdMode);
    final isArchived = d.isArchived;
    final isSelf = _isSelfPeer(d.peerId, d.isSelf, store);
    final displayTitle = isSelf ? 'Saved Messages' : d.title;
    final leaveLabel = d.peerKind == 'channel'
        ? 'Leave Channel'
        : (d.peerKind == 'group' ? 'Leave Group' : 'Delete Chat');
    _showDialogContextMenu(
      context: context,
      anchorGlobal: globalPos,
      palette: p,
      config: c,
      fontFamily: ff,
      actions: <_DialogMenuAction>[
        _DialogMenuAction(
          icon: 'chat_bubble',
          label: 'Open Chat',
          onTap: () => store.openChat(d.peerId),
        ),
        _DialogMenuAction(
          icon: 'sidebar',
          label: 'Open in Split Pane',
          onTap: () => store.openPopoutChat(d.peerId),
        ),
        _DialogMenuAction(
          icon: 'profile',
          label: 'View Profile',
          onTap: () => showPeerProfileModal(
            context,
            store,
            peerId: d.peerId,
          ),
        ),
        _DialogMenuAction(
          icon: 'folder',
          label: 'Add to Folder',
          onTap: () => _showAddToFolderDialog(context, store, d),
        ),
        _DialogMenuAction(
          icon: d.isPinned ? 'unpin' : 'pin',
          label: d.isPinned ? 'Unpin' : 'Pin',
          onTap: () {
            if (store.activeFolderKind == 2 && store.activeFilterId != 0) {
              store.pinDialogInFolder(
                  d.peerId, store.activeFilterId, !d.isPinned);
            } else {
              store.pinDialog(d.peerId, !d.isPinned);
            }
          },
        ),
        if (!isSelf)
          _DialogMenuAction(
            icon: 'archive',
            label: isArchived ? 'Unarchive' : 'Archive',
            onTap: () => store.archiveDialog(d.peerId, !isArchived),
          ),
        _DialogMenuAction(
          icon: d.unreadCount > 0 ? 'check_double' : 'chat_bubble',
          label: d.unreadCount > 0 ? 'Mark as Read' : 'Mark as Unread',
          onTap: () => store.markDialogUnread(d.peerId, d.unreadCount == 0),
        ),
        _DialogMenuAction(
          icon: d.isMuted ? 'unmute' : 'mute',
          label: d.isMuted ? 'Unmute' : 'Mute',
          onTap: () => store.setPeerMuted(d.peerId, !d.isMuted),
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
            d.peerId,
            displayTitle,
            p,
            c,
            ff,
          ),
        ),
        _DialogMenuAction(
          icon: 'eye_off',
          label: 'Hide Locally',
          onTap: () {
            String? existingCustomTitle;
            for (final ov in store.ayuPeerOverrides) {
              if (ov.peerId == d.peerId && ov.customTitle.isNotEmpty) {
                existingCustomTitle = ov.customTitle;
                break;
              }
            }
            store.ayuDbAction(<String, dynamic>{
              'action': 'set_peer_override',
              'peerId': '${d.peerId}',
              'hidden': true,
              if (existingCustomTitle != null)
                'customTitle': existingCustomTitle,
            });
            store.showToast('Hidden locally');
          },
        ),
        _DialogMenuAction(
          icon: 'delete',
          label: 'Clear History',
          destructive: true,
          onTap: () async {
            final ok = await showExteraConfirmDialog(
              context,
              palette: p,
              config: c,
              fontFamily: ff,
              title: 'Clear History',
              message: 'Clear all messages in "$displayTitle"?',
              confirmLabel: 'Clear',
              destructive: true,
            );
            if (ok) {
              store.clearChatHistory(d.peerId);
            }
          },
        ),
        if (d.peerKind == 'group' && d.peerId != store.session.selfId)
          _DialogMenuAction(
            icon: 'delete',
            label: 'Delete Own Messages',
            destructive: true,
            onTap: () async {
              final ok = await showExteraConfirmDialog(
                context,
                palette: p,
                config: c,
                fontFamily: ff,
                title: 'Delete Own Messages',
                message: 'Delete all your messages in "$displayTitle"?',
                confirmLabel: 'Delete',
                destructive: true,
              );
              if (ok) {
                store.deleteOwnMessages(d.peerId);
              }
            },
          ),
        if (!isSelf)
          _DialogMenuAction(
            icon: 'delete',
            label: leaveLabel,
            destructive: true,
            onTap: () async {
              final ok = await showExteraConfirmDialog(
                context,
                palette: p,
                config: c,
                fontFamily: ff,
                title: leaveLabel,
                message: d.peerKind == 'user'
                    ? 'Delete conversation with "$displayTitle"?'
                    : 'Leave "$displayTitle"?',
                confirmLabel: d.peerKind == 'user' ? 'Delete' : 'Leave',
                destructive: true,
              );
              if (ok) {
                store.deleteOrLeaveChat(d.peerId);
              }
            },
          ),
      ],
    );
  }

  bool get _isUnarchiveSwipeDisabled =>
      widget.config.swipeChatAction == 'archive' &&
      widget.config.disableUnarchiveSwipe &&
      (widget.store.activeFolderKind == 1 || widget.dialog.isArchived);

  void _performQuickChatAction() {
    final action = widget.config.swipeChatAction;
    if (action == 'none' || _isUnarchiveSwipeDisabled) {
      return;
    }
    final d = widget.dialog;
    final store = widget.store;
    switch (action) {
      case 'mute':
        store.setPeerMuted(d.peerId, !d.isMuted);
        store.showToast(
          d.isMuted ? 'Notifications enabled' : 'Notifications muted',
        );
        break;
      case 'pin':
        if (store.activeFolderKind == 2 && store.activeFilterId != 0) {
          store.pinDialogInFolder(
            d.peerId,
            store.activeFilterId,
            !d.isPinned,
          );
        } else {
          store.pinDialog(d.peerId, !d.isPinned);
        }
        break;
      case 'read':
        store.markDialogUnread(d.peerId, d.unreadCount == 0);
        break;
      case 'archive':
      default:
        store.archiveDialog(d.peerId, !d.isArchived);
        break;
    }
  }

  Widget _wrapChatSwipe(BuildContext context, Widget child) {
    final action = widget.config.swipeChatAction;
    if (action == 'none' || _isUnarchiveSwipeDisabled) {
      return child;
    }
    final d = widget.dialog;
    final store = widget.store;
    final p = widget.palette;

    final (icon, label, color) = switch (action) {
      'mute' => (
          d.isMuted ? 'unmute' : 'mute',
          d.isMuted ? 'Unmute' : 'Mute',
          p.accent,
        ),
      'pin' => (
          d.isPinned ? 'unpin' : 'pin',
          d.isPinned ? 'Unpin' : 'Pin',
          p.accent,
        ),
      'read' => (
          d.unreadCount > 0 ? 'check_double' : 'chat_bubble',
          d.unreadCount > 0 ? 'Read' : 'Unread',
          p.accent,
        ),
      _ => (
          'archive',
          d.isArchived ? 'Unarchive' : 'Archive',
          p.accent,
        ),
    };

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _setState(() {
        _swipeDragging = true;
        _rawSwipeDx = 0.0;
      }),
      onHorizontalDragUpdate: (details) {
        _rawSwipeDx = (_rawSwipeDx + details.delta.dx).clamp(-260.0, 0.0);
        final next = _rawSwipeDx / (1.0 + _rawSwipeDx.abs() / 90.0);
        if (next != _swipeOffset) {
          _setState(() {
            _swipeOffset = next;
            _swipeThresholdHit = next.abs() >= _DialogRowState._kSwipeTrigger;
          });
        }
      },
      onHorizontalDragEnd: (_) {
        final shouldFire =
            _swipeThresholdHit || _swipeOffset.abs() >= _DialogRowState._kSwipeTrigger;
        _setState(() {
          _swipeDragging = false;
          _rawSwipeDx = 0.0;
          _swipeOffset = 0.0;
          _swipeThresholdHit = false;
        });
        if (!shouldFire) {
          return;
        }
        _performQuickChatAction();
      },
      onHorizontalDragCancel: () => _setState(() {
        _swipeDragging = false;
        _rawSwipeDx = 0.0;
        _swipeOffset = 0.0;
        _swipeThresholdHit = false;
      }),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: _swipeOffset),
        duration: _swipeDragging
            ? Duration.zero
            : ExteraMotion.duration(
                context,
                const Duration(milliseconds: 240),
              ),
        curve: ExteraSprings.snappy,
        builder: (context, offset, animatedChild) {
          final progress = (offset.abs() / _DialogRowState._kSwipeTrigger).clamp(0.0, 1.0);
          final triggered = offset.abs() >= _DialogRowState._kSwipeTrigger;
          return Stack(
            alignment: Alignment.centerRight,
            children: <Widget>[
              if (offset < -2.0)
                Positioned.fill(
                  child: Container(
                    margin: widget.config.selectedRowStyle ==
                            SelectedRowStyle.telegramSolid
                        ? EdgeInsets.zero
                        : const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    padding: const EdgeInsets.only(right: 16),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: triggered ? 0.24 : 0.12),
                      borderRadius: widget.config.selectedRowStyle ==
                              SelectedRowStyle.telegramSolid
                          ? BorderRadius.zero
                          : BorderRadius.circular(12),
                    ),
                    alignment: Alignment.centerRight,
                    child: Opacity(
                      opacity: progress,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            label,
                            style: TextStyle(
                              color: color,
                              fontSize: 11.8,
                              fontWeight: FontWeight.w600,
                              fontFamily: widget.fontFamily,
                              fontFamilyFallback: ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(width: 6),
                          SolarIcon(icon, size: 16, color: color),
                        ],
                      ),
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(offset, 0),
                child: animatedChild,
              ),
            ],
          );
        },
        child: child,
      ),
    );
  }
}
