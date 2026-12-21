import 'package:flutter/material.dart';

import '../kit/extera_kit.dart';
import '../models/chat_models.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'peer_avatar.dart';
import 'settings/settings_routes.dart';
import 'solar_icon.dart';

/// Opens a glass modal previewing a shareable `t.me/addlist/<slug>` folder link.
Future<void> showAddlistFolderDialog(
  BuildContext context,
  ChatStore store,
  String slug,
) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _AddlistFolderDialog(
      store: store,
      slug: slug,
    ),
  );
}

class _AddlistFolderDialog extends StatefulWidget {
  const _AddlistFolderDialog({
    required this.store,
    required this.slug,
  });

  final ChatStore store;
  final String slug;

  @override
  State<_AddlistFolderDialog> createState() => _AddlistFolderDialogState();
}

class _AddlistFolderDialogState extends State<_AddlistFolderDialog> {
  bool _joining = false;
  int _initialJoinSeq = 0;
  final Set<int> _excludedPeerIds = <int>{};

  @override
  void initState() {
    super.initState();
    _initialJoinSeq = widget.store.folderLinkJoinResultNotifier.value?.seq ?? 0;
    widget.store.folderLinkJoinResultNotifier.addListener(_onJoinResult);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.store.checkFolderLink(widget.slug);
      }
    });
  }

  @override
  void dispose() {
    widget.store.folderLinkJoinResultNotifier.removeListener(_onJoinResult);
    super.dispose();
  }

  String _normalizedSlug(String raw) {
    var s = raw.trim();
    final idx = s.toLowerCase().indexOf('/addlist/');
    if (idx >= 0) {
      s = s.substring(idx + 9);
    }
    final qIdx = s.indexOf('?');
    if (qIdx >= 0) {
      s = s.substring(0, qIdx);
    }
    final sIdx = s.indexOf('/');
    if (sIdx >= 0) {
      s = s.substring(0, sIdx);
    }
    return s.trim();
  }

  void _onJoinResult() {
    if (!mounted || !_joining) {
      return;
    }
    final res = widget.store.folderLinkJoinResultNotifier.value;
    if (res == null || res.seq <= _initialJoinSeq) {
      return;
    }
    final targetSlug = _normalizedSlug(widget.slug);
    if (res.slug.isNotEmpty &&
        targetSlug.isNotEmpty &&
        res.slug != targetSlug) {
      return;
    }
    if (res.ok) {
      final info = widget.store.folderInviteInfo;
      final label =
          (info != null && info.title.isNotEmpty) ? info.title : targetSlug;
      widget.store.showToast(
        (info?.alreadyJoined ?? false)
            ? 'Updated folder "$label"'
            : 'Added folder "$label"',
      );
      Navigator.of(context).pop();
    } else {
      setState(() => _joining = false);
    }
  }

  Future<void> _confirmRemoveFolder(
    FolderInviteInfo info,
    ExteraPalette p,
    String fontFamily,
  ) async {
    if (info.filterId <= 0) {
      widget.store.showToast('Unable to remove folder: missing folder ID');
      return;
    }
    final label = info.title.isNotEmpty ? info.title : 'this folder';
    final confirmed = await showExteraConfirmDialog(
      context,
      palette: p,
      config: widget.store.config,
      fontFamily: fontFamily,
      title: 'Remove Folder',
      message: 'Remove "$label" from your chat folders?',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (confirmed && mounted) {
      widget.store.deleteFolder(info.filterId);
      widget.store.showToast('Removed folder "$label"');
      Navigator.of(context).pop();
    }
  }

  void _togglePeer(int peerId) {
    if (peerId == 0) {
      return;
    }
    setState(() {
      if (_excludedPeerIds.contains(peerId)) {
        _excludedPeerIds.remove(peerId);
      } else {
        _excludedPeerIds.add(peerId);
      }
    });
  }

  String _peerKindLabel(String kind) {
    switch (kind) {
      case 'channel':
        return 'Channel';
      case 'group':
        return 'Group';
      case 'bot':
        return 'Bot';
      default:
        return 'Chat';
    }
  }

  Widget _buildPeerRow(
    ChatStore store,
    ExteraPalette p,
    String fontFamily,
    double avatarCorners,
    GlobalSearchPeer peer, {
    required bool isSelected,
    required bool isAlreadyJoined,
  }) {
    final handle = peer.username.isNotEmpty
        ? (peer.username.startsWith('@')
            ? peer.username
            : '@${peer.username}')
        : _peerKindLabel(peer.peerKind);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _togglePeer(peer.peerId),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: isSelected ? p.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected ? p.accent : p.textSecondary,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: isSelected
                    ? SolarIcon('check', size: 12, color: p.onAccent)
                    : null,
              ),
              const SizedBox(width: 10),
              PeerAvatar(
                size: 38,
                colorIndex: peer.colorIndex,
                initials: peer.initials,
                store: store,
                peerId: peer.peerId,
                hasAvatar: peer.hasAvatar,
                avatarCorners: avatarCorners,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            peer.title.isNotEmpty ? peer.title : 'Chat',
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
                        if (peer.isVerified) ...<Widget>[
                          const SizedBox(width: 4),
                          SolarIcon('verified', size: 14, color: p.accent),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            handle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.2,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ),
                        if (isAlreadyJoined) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: p.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              'Already joined',
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 10.6,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        ],
                      ],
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final cfg = store.config;
        final fontFamily = ExteraTypography.fontFamily(cfg.fontMode);
        final info = store.folderInviteInfo;
        final radius = cfg.sectionRadius.clamp(14.0, 22.0);
        final dividerColor = p.divider.withValues(alpha: p.isDark ? 0.36 : 0.72);
        final knownPeerIds = store.dialogs.map((d) => d.peerId).toSet();

        final modalTitle = (info != null && info.title.isNotEmpty)
            ? info.title
            : 'Add Folder';

        Widget body;
        if (info == null) {
          body = Padding(
            padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ExteraM3Loader(
                  color: p.accent,
                  size: 30,
                  enabled: cfg.newLoadingStyle,
                ),
                const SizedBox(height: 14),
                Text(
                  'Checking folder link...',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.2,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
            ),
          );
        } else if (info.error.isNotEmpty) {
          body = Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: p.danger.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: SolarIcon('info', size: 26, color: p.danger),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  info.error,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.danger,
                    fontSize: 13.2,
                    height: 1.35,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTonalButton(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Close',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: fontFamily,
                        label: 'Retry',
                        onTap: () => store.checkFolderLink(widget.slug),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        } else {
          final peers = info.peers;
          final totalCount =
              peers.isNotEmpty ? peers.length : info.chatCount;
          final selectedCount = peers
              .where((peer) => !_excludedPeerIds.contains(peer.peerId))
              .length;
          final alreadyAdded = info.alreadyJoined;

          body = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon('folder', size: 22, color: p.accent),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            info.title.isNotEmpty
                                ? info.title
                                : 'Shared Folder',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 15.0,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            peers.isNotEmpty
                                ? '$selectedCount / ${peers.length} chats selected'
                                : (totalCount > 0
                                    ? '$totalCount ${totalCount == 1 ? 'chat' : 'chats'} included'
                                    : 'Shared chat folder'),
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.5,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (peers.isNotEmpty)
                Flexible(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                    decoration: BoxDecoration(
                      color: p.settingsCard,
                      borderRadius: BorderRadius.circular(radius),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: peers.length,
                      itemBuilder: (context, index) {
                        final peer = peers[index];
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            _buildPeerRow(
                              store,
                              p,
                              fontFamily,
                              cfg.avatarCorners,
                              peer,
                              isSelected:
                                  !_excludedPeerIds.contains(peer.peerId),
                              isAlreadyJoined:
                                  knownPeerIds.contains(peer.peerId),
                            ),
                            if (index < peers.length - 1)
                              Padding(
                                padding: const EdgeInsets.only(left: 94),
                                child: ColoredBox(
                                  color: dividerColor,
                                  child: const SizedBox(
                                    width: double.infinity,
                                    height: 0.75,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
                  child: Text(
                    alreadyAdded
                        ? 'This folder is already in your chat list.'
                        : 'Add this folder to include its chats in your sidebar.',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13.0,
                      height: 1.35,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: alreadyAdded
                          ? ExteraDangerButton(
                              palette: p,
                              fontFamily: fontFamily,
                              label: 'Remove',
                              onTap: _joining
                                  ? null
                                  : () =>
                                      _confirmRemoveFolder(info, p, fontFamily),
                            )
                          : ExteraTonalButton(
                              palette: p,
                              fontFamily: fontFamily,
                              label: 'Cancel',
                              onTap: () => Navigator.of(context).pop(),
                            ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        fontFamily: fontFamily,
                        label: _joining
                            ? (alreadyAdded ? 'Updating...' : 'Adding...')
                            : (alreadyAdded ? 'Update Folder' : 'Add Folder'),
                        onTap: _joining
                            ? null
                            : () {
                                if (_excludedPeerIds.isNotEmpty) {
                                  store.showToast(
                                    'Per-chat selection syncs once supported by the native bridge; applying full folder invite.',
                                  );
                                }
                                setState(() => _joining = true);
                                store.joinFolderLink(widget.slug);
                              },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        return ExteraDialogShell(
          palette: p,
          config: cfg,
          fontFamily: fontFamily,
          title: modalTitle,
          width: 440,
          maxHeight: 580,
          child: body,
        );
      },
    );
  }
}
