part of '../composer_bar.dart';

extension _ComposerBarSendAndSlowmode on _ComposerBarState {
  void _maybeLoadSendAsPeers() {
    final store = widget.store;
    final info = widget.peerInfo ?? store?.peerInfo;
    final peerId = info?.peerId ?? store?.activePeerId ?? 0;
    if (store == null || peerId == 0) {
      return;
    }
    final kind = info?.peerKind ?? '';
    if (kind != 'group' && kind != 'channel') {
      return;
    }
    if (_lastSendAsLoadedPeerId == peerId) {
      return;
    }
    _lastSendAsLoadedPeerId = peerId;
    store.loadSendAsPeers(peerId);
  }

  Widget _buildSendAsSlot(ExteraPalette p, {required double height}) {
    if (widget.config.hideSendAsButton) {
      return const SizedBox.shrink();
    }
    final store = widget.store;
    if (store == null) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<int>(
      valueListenable: store.composerTick,
      builder: (context, _, __) {
        final peerId = widget.peerInfo?.peerId ?? store.activePeerId;
        final peers = peerId != 0
            ? store.sendAsPeersFor(peerId)
            : const <SendAsPeerItem>[];
        if (peers.length <= 1) {
          return const SizedBox.shrink();
        }
        final chosenId = store.sendAsChosenFor(peerId);
        SendAsPeerItem chosen = peers.first;
        for (final item in peers) {
          if (item.peerId == chosenId) {
            chosen = item;
            break;
          }
        }
        return Builder(
          builder: (anchorCtx) => Tooltip(
            message: 'Send message as ${chosen.title}',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _openSendAsPopup(
                  anchorCtx,
                  peerId,
                  peers,
                  chosen.peerId,
                ),
                child: SizedBox(
                  width: 38,
                  height: height,
                  child: Center(
                    child: _sendAsPopupOpen
                        ? Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: p.accent.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: SolarIcon(
                                'close',
                                size: 15,
                                color: p.accent,
                              ),
                            ),
                          )
                        : Container(
                            padding: const EdgeInsets.all(1.5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: p.accent.withValues(alpha: 0.5),
                                width: 1.2,
                              ),
                            ),
                            child: PeerAvatar(
                              size: 26,
                              colorIndex: chosen.peerId,
                              initials: _ComposerBarState._initialsForTitle(chosen.title),
                              avatarCorners: 28.0,
                              store: store,
                              peerId: chosen.peerId,
                              hasAvatar: chosen.peerId != 0,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openSendAsPopup(
    BuildContext anchorCtx,
    int peerId,
    List<SendAsPeerItem> peers,
    int chosenPeerId,
  ) async {
    final store = widget.store;
    if (store == null) {
      return;
    }
    final anchorBox = anchorCtx.findRenderObject() as RenderBox?;
    final overlayBox = Overlay.of(anchorCtx, rootOverlay: true)
        .context
        .findRenderObject() as RenderBox?;
    if (anchorBox == null || overlayBox == null) {
      return;
    }
    final anchorTopLeft =
        anchorBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    const popupWidth = 272.0;
    const maxPopupHeight = 328.0;
    final left = (anchorTopLeft.dx + 12.0)
        .clamp(12.0, (overlayBox.size.width - popupWidth - 12.0).clamp(12.0, double.infinity));
    final maxBottom = (overlayBox.size.height - 120.0) < 12.0
        ? 12.0
        : (overlayBox.size.height - 120.0);
    final bottom =
        (overlayBox.size.height - anchorTopLeft.dy + 8.0).clamp(12.0, maxBottom);
    final enabledMotion = ExteraMotion.animationsEnabled(context);

    _setState(() => _sendAsPopupOpen = true);
    try {
      await showExteraDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close send message as',
        barrierColor: Colors.transparent,
        transitionDuration:
            enabledMotion ? ExteraSprings.snappyDuration : Duration.zero,
        reverseTransitionDuration:
            enabledMotion ? ExteraSprings.dismissDuration : Duration.zero,
        transitionBuilder: (_, animation, __, child) {
          if (!enabledMotion) {
            return child;
          }
          final isClosing = animation.status == AnimationStatus.reverse;
          final curved = CurvedAnimation(
            parent: animation,
            curve: isClosing ? Curves.easeIn : ExteraSprings.snappy,
          );
          return IgnorePointer(
            ignoring: isClosing,
            child: FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: isClosing ? Curves.easeIn : Curves.easeOutCubic,
              ),
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
                alignment: Alignment.bottomLeft,
                child: child,
              ),
            ),
          );
        },
        builder: (dialogCtx) {
          return Stack(
            children: <Widget>[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(dialogCtx).pop(),
                  onSecondaryTap: () => Navigator.of(dialogCtx).pop(),
                ),
              ),
              Positioned(
                left: left,
                bottom: bottom,
                width: popupWidth,
                child: Material(
                  type: MaterialType.transparency,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: maxPopupHeight),
                    child: GlassSurface(
                      palette: p,
                      baseColor: p.elevatedBg,
                      surfaceStyle: surfaceStyle,
                      outlineStyle: outlineStyle,
                      borderRadius: BorderRadius.circular(18),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                            child: Text(
                              'Send message as...',
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          Flexible(
                            child: ListView.builder(
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              itemCount: peers.length,
                              itemBuilder: (context, idx) {
                                final item = peers[idx];
                                final isChosen = item.peerId == chosenPeerId;
                                return _SendAsPeerRow(
                                  item: item,
                                  isChosen: isChosen,
                                  palette: p,
                                  store: store,
                                  fontFamily: fontFamily,
                                  onTap: () {
                                    Navigator.of(dialogCtx).pop();
                                    store.setSendAsPeer(peerId, item.peerId);
                                  },
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    } finally {
      if (mounted) {
        _setState(() => _sendAsPopupOpen = false);
      }
    }
  }

  void _syncSlowmodeFromPeerInfo({bool force = false}) {
    final info = widget.peerInfo;
    final peerId = info?.peerId ?? widget.store?.activePeerId ?? 0;
    if (peerId != _lastSyncedSlowmodePeerId) {
      _lastSyncedSlowmodePeerId = peerId;
      _slowmodeTimer?.cancel();
      _slowmodeRemaining = info?.slowmodeSecondsLeft ?? 0;
      if (_slowmodeRemaining > 0) {
        _startSlowmodeTimer();
      }
      return;
    }
    if (force && info != null && info.slowmodeSecondsLeft > 0) {
      if (info.slowmodeSecondsLeft > _slowmodeRemaining) {
        _slowmodeRemaining = info.slowmodeSecondsLeft;
        _startSlowmodeTimer();
      }
    }
  }

  void _startSlowmodeTimer([int? initialSeconds]) {
    if (initialSeconds != null && initialSeconds > 0) {
      _slowmodeRemaining = initialSeconds;
    }
    _slowmodeTimer?.cancel();
    if (_slowmodeRemaining <= 0) {
      return;
    }
    _slowmodeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_slowmodeRemaining <= 1) {
        timer.cancel();
        _setState(() => _slowmodeRemaining = 0);
      } else {
        _setState(() => _slowmodeRemaining--);
      }
    });
  }

  void _handleSend() {
    if (_slowmodeRemaining > 0 && widget.editingMessage == null) {
      widget.onToast?.call(
        'Slowmode active (${_ComposerBarState._formatSlowmode(_slowmodeRemaining)})',
      );
      return;
    }
    final effect = _selectedEffect;
    final store = widget.store;
    final peerId = widget.peerInfo?.peerId ?? store?.activePeerId ?? 0;
    final rawText = widget.controller.text;
    final canSendEffect =
        rawText.trim().isNotEmpty && widget.pendingAttachments.isEmpty;
    // Attachments open the preview sheet before sending; do not start slowmode on unconfirmed sends.
    final willSend =
        rawText.trim().isNotEmpty &&
        widget.pendingAttachments.isEmpty &&
        widget.editingMessage == null;
    if (effect != null &&
        widget.editingMessage == null &&
        store != null &&
        peerId != 0 &&
        canSendEffect) {
      final topicRootId = store.activeTopicRootId;
      store.sendMessageWithEffect(
        peerId,
        rawText,
        replyToMsgId: widget.replyingTo?.msgId ?? 0,
        topicRootId: topicRootId,
        effectId: effect.effectId,
      );
      widget.controller.clear();
      store.saveDraft(peerId, '', topicRootId: topicRootId);
      _setState(() => _selectedEffect = null);
    } else {
      widget.onSend();
    }
    final sm = widget.peerInfo?.slowmodeSeconds ?? 0;
    if (willSend && sm > 0 && widget.editingMessage == null) {
      _setState(() => _slowmodeRemaining = sm);
      _startSlowmodeTimer();
    }
  }
}
