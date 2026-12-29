part of '../chat_admin_modal.dart';

class _ParticipantRow extends StatelessWidget {
  const _ParticipantRow({
    required this.item,
    required this.admin,
    required this.filter,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.onPromote,
    required this.onEditAdmin,
    required this.onRestrict,
    required this.onDemote,
    required this.onKick,
    required this.onBan,
    required this.onUnban,
  });

  final ChatParticipantItem item;
  final ChatAdminState admin;
  final String filter;
  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onPromote;
  final VoidCallback onEditAdmin;
  final VoidCallback onRestrict;
  final VoidCallback onDemote;
  final VoidCallback onKick;
  final VoidCallback onBan;
  final VoidCallback onUnban;

  ({String label, Color fg, Color bg})? _roleBadge(ExteraPalette p) {
    if (item.role == 'creator') {
      return (
        label: item.rank.isNotEmpty ? item.rank : 'Creator',
        fg: p.accent,
        bg: p.accent.withValues(alpha: 0.15),
      );
    }
    if (item.role == 'admin') {
      return (
        label: item.rank.isNotEmpty ? item.rank : 'Admin',
        fg: p.accent,
        bg: p.accent.withValues(alpha: 0.14),
      );
    }
    if (item.role == 'banned') {
      return (
        label: 'Banned',
        fg: p.danger,
        bg: p.danger.withValues(alpha: 0.14),
      );
    }
    if (item.role == 'restricted') {
      return (
        label: 'Restricted',
        fg: p.danger,
        bg: p.danger.withValues(alpha: 0.12),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final config = store.config;
    final isSelf = item.peerId == store.session.selfId;
    final isCreator = item.role == 'creator';
    final isAdmin = item.role == 'admin';
    final canActOnTarget = !isSelf && !isCreator;
    final canEditRole =
        canActOnTarget && admin.canManageAdmins && (!isAdmin || item.canBeEdited);
    final canModerate =
        canActOnTarget && admin.canBanUsers && (!isAdmin || item.canBeEdited);

    final badge = _roleBadge(p);
    final actions = <Widget>[];

    if (filter == 'banned') {
      if (canActOnTarget && admin.canBanUsers) {
        actions.add(
          _CompactActionPill(
            palette: p,
            label: 'Unban',
            fontFamily: fontFamily,
            onTap: onUnban,
          ),
        );
      }
    } else if (filter == 'admins') {
      if (canEditRole && isAdmin) {
        if (!admin.isBasicGroup) {
          actions.add(
            _CompactIconAction(
              palette: p,
              icon: 'edit',
              tooltip: 'Edit Admin Rights & Title',
              onTap: onEditAdmin,
            ),
          );
        }
        actions.add(
          _CompactActionPill(
            palette: p,
            label: 'Demote',
            danger: true,
            fontFamily: fontFamily,
            onTap: onDemote,
          ),
        );
      }
    } else {
      if (canEditRole) {
        if (isAdmin) {
          if (!admin.isBasicGroup) {
            actions.add(
              _CompactIconAction(
                palette: p,
                icon: 'edit',
                tooltip: 'Edit Admin Rights & Title',
                onTap: onEditAdmin,
              ),
            );
          }
          actions.add(
            _CompactActionPill(
              palette: p,
              label: 'Demote',
              fontFamily: fontFamily,
              onTap: onDemote,
            ),
          );
        } else {
          actions.add(
            _CompactActionPill(
              palette: p,
              label: 'Promote',
              fontFamily: fontFamily,
              onTap: onPromote,
            ),
          );
        }
      }
      if (canModerate) {
        if (!admin.isBasicGroup && !admin.isChannel && !isAdmin) {
          actions.add(
            _CompactActionPill(
              palette: p,
              label: filter == 'restricted' ? 'Permissions' : 'Restrict',
              fontFamily: fontFamily,
              onTap: onRestrict,
            ),
          );
        }
        actions.add(
          _CompactActionPill(
            palette: p,
            label: 'Remove',
            tooltip: admin.isChannel
                ? 'Remove subscriber (can rejoin)'
                : 'Remove from group (can rejoin)',
            danger: true,
            fontFamily: fontFamily,
            onTap: onKick,
          ),
        );
        if (!admin.isBasicGroup) {
          actions.add(
            _CompactActionPill(
              palette: p,
              label: 'Ban',
              tooltip: 'Ban user permanently',
              danger: true,
              fontFamily: fontFamily,
              onTap: onBan,
            ),
          );
        }
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: MouseRegion(
              cursor: item.peerId != 0
                  ? SystemMouseCursors.click
                  : MouseCursor.defer,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: item.peerId != 0
                    ? () => showPeerProfileModal(
                          context,
                          store,
                          peerId: item.peerId,
                        )
                    : null,
                child: Row(
                  children: <Widget>[
                    PeerAvatar(
                      size: 38,
                      colorIndex: item.colorIndex,
                      initials: item.initials,
                      avatarCorners: config.avatarCorners,
                      store: store,
                      peerId: item.peerId,
                      hasAvatar: item.hasAvatar,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  item.name.isNotEmpty
                                      ? item.name
                                      : 'User ${item.peerId}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 13.8,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              if (badge != null) ...<Widget>[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: badge.bg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    badge.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: badge.fg,
                                      fontSize: 10.8,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: fontFamily,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (item.username.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 1),
                            Text(
                              '@${item.username}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.0,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (actions.isNotEmpty) ...<Widget>[
            const SizedBox(width: 8),
            Wrap(
              spacing: 5,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

class _JoinRequestRow extends StatelessWidget {
  const _JoinRequestRow({
    required this.item,
    required this.store,
    required this.palette,
    required this.fontFamily,
    required this.onApprove,
    required this.onDecline,
  });

  final JoinRequestItem item;
  final ChatStore store;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onApprove;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: MouseRegion(
              cursor: item.userId != 0
                  ? SystemMouseCursors.click
                  : MouseCursor.defer,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: item.userId != 0
                    ? () => showPeerProfileModal(
                          context,
                          store,
                          peerId: item.userId,
                        )
                    : null,
                child: Row(
                  children: <Widget>[
                    PeerAvatar(
                      size: 38,
                      colorIndex: item.colorIndex,
                      initials: item.initials,
                      avatarCorners: store.config.avatarCorners,
                      store: store,
                      peerId: item.userId,
                      hasAvatar: item.hasAvatar,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.name.isNotEmpty
                                ? item.name
                                : 'User ${item.userId}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.8,
                              fontWeight: FontWeight.w500,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          if (item.username.isNotEmpty)
                            Text(
                              '@${item.username}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 11.8,
                                fontFamily: fontFamily,
                              ),
                            ),
                          if (item.bio.isNotEmpty)
                            Text(
                              item.bio,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.8,
                                fontFamily: fontFamily,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _CompactActionPill(
            palette: p,
            label: 'Approve',
            icon: 'check',
            fontFamily: fontFamily,
            onTap: onApprove,
          ),
          const SizedBox(width: 5),
          _CompactActionPill(
            palette: p,
            label: 'Decline',
            icon: 'close',
            danger: true,
            fontFamily: fontFamily,
            onTap: onDecline,
          ),
        ],
      ),
    );
  }
}

class _AdminLogRow extends StatelessWidget {
  const _AdminLogRow({
    required this.event,
    required this.palette,
    required this.fontFamily,
  });

  final AdminLogEventItem event;
  final ExteraPalette palette;
  final String? fontFamily;

  String _formatDate(int sec) {
    if (sec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(sec * 1000).toLocal();
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$dd.$mo $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final timeStr = _formatDate(event.date);
    final actionText =
        event.action.isNotEmpty ? event.action : 'Action';
    final isDestructive = actionText.toLowerCase().contains('delete') ||
        actionText.toLowerCase().contains('ban') ||
        actionText.toLowerCase().contains('kick') ||
        actionText.toLowerCase().contains('revoke');
    final badgeColor = isDestructive ? p.danger : p.accent;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  event.actorName.isNotEmpty
                      ? event.actorName
                      : 'Admin ${event.actorPeerId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.4,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  actionText,
                  style: TextStyle(
                    color: badgeColor,
                    fontSize: 10.8,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
              if (timeStr.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                Text(
                  timeStr,
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 11.0,
                    fontFamily: fontFamily,
                  ),
                ),
              ],
            ],
          ),
          if (event.summary.isNotEmpty) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              event.summary,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 12.6,
                height: 1.32,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
          if (event.detail.isNotEmpty) ...<Widget>[
            const SizedBox(height: 3),
            Text(
              event.detail,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 11.8,
                height: 1.3,
                fontFamily: fontFamily,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InviteLinkCard extends StatelessWidget {
  const _InviteLinkCard({
    required this.item,
    required this.palette,
    required this.fontFamily,
    required this.onCopy,
    this.onQr,
    this.onEdit,
    this.onRevoke,
    this.onDelete,
  });

  final InviteLinkItem item;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onCopy;
  final VoidCallback? onQr;
  final VoidCallback? onEdit;
  final VoidCallback? onRevoke;
  final VoidCallback? onDelete;

  String _formatExpire(int expireSec) {
    if (expireSec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(expireSec * 1000).toLocal();
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return 'Exp $dd.$mo $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final usageText = item.usageLimit > 0
        ? '${formatGroupedInt(item.usage)} / ${formatGroupedInt(item.usageLimit)} joined'
        : '${formatGroupedInt(item.usage)} joined';
    final statusParts = <String>[usageText];
    if (item.permanent) {
      statusParts.add('Primary');
    }
    if (item.requestApproval) {
      statusParts.add('Approval');
    }
    if (item.expireDate > 0) {
      statusParts.add(_formatExpire(item.expireDate));
    }
    if (item.revoked) {
      statusParts.add('Revoked');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: p.settingsCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: (item.revoked ? p.danger : p.accent)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: SolarIcon(
                  'link',
                  size: 17,
                  color: item.revoked ? p.danger : p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.label.isNotEmpty ? item.label : item.link,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: item.revoked ? p.textSecondary : p.textPrimary,
                        fontSize: 13.6,
                        fontWeight: FontWeight.w500,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    if (item.label.isNotEmpty)
                      Text(
                        item.link,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.8,
                          fontFamily: fontFamily,
                        ),
                      ),
                    const SizedBox(height: 1),
                    Text(
                      statusParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: item.revoked ? p.danger : p.textSecondary,
                        fontSize: 11.8,
                        fontFamily: fontFamily,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              _CompactActionPill(
                palette: p,
                label: 'Copy',
                icon: 'copy',
                fontFamily: fontFamily,
                onTap: onCopy,
              ),
              if (onQr != null) ...<Widget>[
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'QR',
                  icon: 'qr',
                  fontFamily: fontFamily,
                  onTap: onQr!,
                ),
              ],
              if (onEdit != null) ...<Widget>[
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'Edit',
                  icon: 'edit',
                  fontFamily: fontFamily,
                  onTap: onEdit!,
                ),
              ],
              if (onRevoke != null) ...<Widget>[
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'Revoke',
                  danger: true,
                  fontFamily: fontFamily,
                  onTap: onRevoke!,
                ),
              ],
              if (onDelete != null) ...<Widget>[
                const SizedBox(width: 6),
                _CompactActionPill(
                  palette: p,
                  label: 'Delete',
                  icon: 'delete',
                  danger: true,
                  fontFamily: fontFamily,
                  onTap: onDelete!,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
