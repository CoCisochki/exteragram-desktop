part of '../chat_view.dart';

class PopoutChatPane extends StatefulWidget {
  const PopoutChatPane({
    super.key,
    required this.store,
    required this.peerId,
  });

  final ChatStore store;
  final int peerId;

  @override
  State<PopoutChatPane> createState() => _PopoutChatPaneState();
}

class _PopoutChatPaneState extends State<PopoutChatPane> {
  final TextEditingController _quickReplyController = TextEditingController();

  @override
  void dispose() {
    _quickReplyController.dispose();
    super.dispose();
  }

  void _sendQuickReply() {
    final text = _quickReplyController.text.trim();
    if (text.isEmpty || widget.peerId == 0) {
      return;
    }
    widget.store.bridge.sendText(widget.peerId, text);
    _quickReplyController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    DialogItem? dialog;
    for (final d in store.dialogs) {
      if (d.peerId == widget.peerId) {
        dialog = d;
        break;
      }
    }
    final title = dialog?.title.isNotEmpty == true
        ? dialog!.title
        : 'Chat ${widget.peerId}';
    final wp = _resolveWallpaperForPeer(cfg, store.coreSettings, widget.peerId);

    return Container(
      decoration: BoxDecoration(
        color: p.windowBg,
        border: Border(left: BorderSide(color: p.divider)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned.fill(
            child: ChatWallpaper(
              palette: p,
              showPattern: wp.showPattern,
              patternIntensity: wp.intensity,
              presetId: wp.presetId,
              customWallpaperPath: wp.customPath,
            ),
          ),
          Column(
            children: <Widget>[
              Container(
                height: ExteraTokens.topBarHeight,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: p.headerBg.withValues(alpha: 0.92),
                  border: Border(bottom: BorderSide(color: p.divider)),
                ),
                child: Row(
                  children: <Widget>[
                    if (dialog != null)
                      TickerMode(
                        enabled: store.coreSettings
                            .isAnimationEnabled(PowerSavingBits.chatUserpics),
                        child: PeerAvatar(
                          size: 32,
                          colorIndex: dialog.colorIndex,
                          initials: dialog.initials,
                          avatarCorners: cfg.avatarCorners,
                          store: store,
                          peerId: dialog.peerId,
                          hasAvatar: dialog.hasAvatar,
                        ),
                      ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          Text(
                            'Split Pane',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w500,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Tooltip(
                      message: 'Open in Main Pane',
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            store.openChat(widget.peerId);
                            store.closePopoutChat();
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: SolarIcon(
                              'external',
                              size: 16,
                              color: p.iconPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Tooltip(
                      message: 'Close Split Pane',
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: store.closePopoutChat,
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: SolarIcon(
                              'close',
                              size: 16,
                              color: p.iconSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(14),
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: p.inBubble.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: p.divider),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Text(
                                'Latest Message',
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 11.8,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: ff,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                              const Spacer(),
                              if (dialog != null && dialog.unreadCount > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${dialog.unreadCount} unread',
                                    style: TextStyle(
                                      color: p.onAccent,
                                      fontSize: 10.8,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: ff,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            (dialog?.lastPreview.isNotEmpty == true)
                                ? dialog!.lastPreview
                                : 'No recent message preview.',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.5,
                              height: 1.4,
                              fontFamily: ff,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        ExteraTonalButton(
                          palette: p,
                          fontFamily: ff,
                          icon: 'chat_bubble',
                          label: 'Open Chat',
                          onTap: () {
                            store.openChat(widget.peerId);
                            store.closePopoutChat();
                          },
                        ),
                        if (dialog != null)
                          ExteraTonalButton(
                            palette: p,
                            fontFamily: ff,
                            icon: dialog.isMuted ? 'unmute' : 'mute',
                            label: dialog.isMuted ? 'Unmute' : 'Mute',
                            onTap: () => store.setPeerMuted(
                              widget.peerId,
                              !dialog!.isMuted,
                            ),
                          ),
                        if (dialog != null && dialog.unreadCount > 0)
                          ExteraTonalButton(
                            palette: p,
                            fontFamily: ff,
                            icon: 'check_double',
                            label: 'Mark Read',
                            onTap: () =>
                                store.markPeerReadExplicit(widget.peerId),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                decoration: BoxDecoration(
                  color: p.composerBg.withValues(alpha: 0.94),
                  border: Border(top: BorderSide(color: p.divider)),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraTextField(
                        controller: _quickReplyController,
                        palette: p,
                        hintText: 'Quick message...',
                        fontFamily: ff,
                        onSubmitted: (_) => _sendQuickReply(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: _sendQuickReply,
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: p.accent,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: SolarIcon(
                            'send',
                            size: 17,
                            color: p.onAccent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
