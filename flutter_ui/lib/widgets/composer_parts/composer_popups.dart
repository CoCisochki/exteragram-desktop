part of '../composer_bar.dart';

extension _ComposerBarPopups on _ComposerBarState {
  Future<void> _openSendOptionsMenu(
    BuildContext context,
    Offset globalPosition,
  ) async {
    final hasText = widget.controller.text.trim().isNotEmpty;
    if (!hasText || widget.editingMessage != null) {
      return;
    }
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final anchor = Offset(globalPosition.dx + 8, globalPosition.dy - 140);

    final choice = await showExteraGlassMenu<String>(
      context: context,
      anchorGlobal: anchor,
      palette: p,
      surfaceStyle: config.glassSurfaceStyle,
      outlineStyle: config.glassOutlineStyle,
      menuStyle: config.messageMenuStyle,
      fontFamily: fontFamily,
      width: 214.0,
      options: <({String value, String label, bool selected, String? icon})>[
        const (value: 'send', label: 'Send', selected: false, icon: 'send'),
        if (widget.store != null)
          (
            value: 'effects',
            label: _selectedEffect != null
                ? 'Message Effect Selected'
                : 'Send with Effect…',
            selected: _selectedEffect != null,
            icon: 'star',
          ),
        const (
          value: 'silent',
          label: 'Send Without Sound',
          selected: false,
          icon: 'mute',
        ),
        if (widget.onScheduleSend != null)
          const (
            value: 'schedule',
            label: 'Schedule Message',
            selected: false,
            icon: 'history',
          ),
        if (widget.onOpenScheduled != null)
          const (
            value: 'open_scheduled',
            label: 'Scheduled Messages',
            selected: false,
            icon: 'history',
          ),
        if (widget.onCreatePoll != null)
          const (
            value: 'create_poll',
            label: 'Create Poll',
            selected: false,
            icon: 'info',
          ),
        if (widget.onToggleDisableWebPreview != null)
          (
            value: 'toggle_web_preview',
            label: 'Disable Link Preview',
            selected: widget.disableWebPreview,
            icon: 'link',
          ),
        if (widget.onToggleInvertMedia != null)
          (
            value: 'toggle_invert_media',
            label: 'Media Above Text',
            selected: widget.invertMedia,
            icon: 'photo',
          ),
        const (
          value: 'copy_draft',
          label: 'Copy Draft',
          selected: false,
          icon: 'copy',
        ),
      ],
    );
    if (!mounted || choice == null) {
      return;
    }
    switch (choice) {
      case 'send':
        _handleSend();
        break;
      case 'effects':
        await _openMessageEffectsPopup(context, globalPosition);
        break;
      case 'silent':
        if (widget.onSendSilent != null) {
          widget.onSendSilent!();
        } else {
          _handleSend();
          widget.onToast?.call('Sent without sound');
        }
        break;
      case 'schedule':
        widget.onScheduleSend?.call();
        break;
      case 'open_scheduled':
        widget.onOpenScheduled?.call();
        break;
      case 'create_poll':
        widget.onCreatePoll?.call();
        break;
      case 'toggle_web_preview':
        widget.onToggleDisableWebPreview?.call(!widget.disableWebPreview);
        break;
      case 'toggle_invert_media':
        widget.onToggleInvertMedia?.call(!widget.invertMedia);
        break;
      case 'copy_draft':
        Clipboard.setData(ClipboardData(text: widget.controller.text));
        widget.onToast?.call('Copied draft to clipboard');
        break;
    }
  }

  Future<void> _openEffectsForAnchor(BuildContext anchorContext) async {
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null) {
      return;
    }
    final center = box.localToGlobal(
      Offset(box.size.width * 0.5, box.size.height * 0.5),
    );
    await _openMessageEffectsPopup(anchorContext, center);
  }

  Future<void> _openMessageEffectsPopup(
    BuildContext context,
    Offset globalPosition,
  ) async {
    final store = widget.store;
    if (store == null || widget.editingMessage != null) {
      return;
    }
    store.loadAvailableEffects();
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlayBox == null) {
      return;
    }
    const popupWidth = 304.0;
    const estHeight = 236.0;
    final maxLeft =
        (overlayBox.size.width - popupWidth - 12.0).clamp(12.0, double.infinity);
    final left = (globalPosition.dx - popupWidth + 24.0).clamp(12.0, maxLeft);
    final maxTop = (overlayBox.size.height - 160.0) < 12.0
        ? 12.0
        : (overlayBox.size.height - 160.0);
    final top = (globalPosition.dy - estHeight - 16.0).clamp(12.0, maxTop);
    final enabledMotion = ExteraMotion.animationsEnabled(context);

    await showExteraDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close message effects',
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
              alignment: Alignment.bottomRight,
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
              top: top,
              width: popupWidth,
              child: Material(
                type: MaterialType.transparency,
                child: GlassSurface(
                  palette: p,
                  baseColor: p.elevatedBg,
                  surfaceStyle: surfaceStyle,
                  outlineStyle: outlineStyle,
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  shadows: <BoxShadow>[
                    BoxShadow(
                      color: p.isDark
                          ? const Color(0x48000000)
                          : const Color(0x20000000),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                  child: ListenableBuilder(
                    listenable: Listenable.merge(<Listenable>[
                      store.composerTick,
                      store.shellTick,
                    ]),
                    builder: (context, _) {
                      final effects = store.availableEffects;
                      final isSelfPremium = store.session.selfIsPremium;
                      final hasText =
                          widget.controller.text.trim().isNotEmpty;
                      final peerId =
                          widget.peerInfo?.peerId ?? store.activePeerId;

                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              SolarIcon('star', size: 15, color: p.accent),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Message Effects',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 13.0,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: fontFamily,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                              if (_selectedEffect != null)
                                ExteraSpringTap(
                                  pressScale: 0.94,
                                  onTap: () {
                                    _setState(() => _selectedEffect = null);
                                    Navigator.of(dialogCtx).pop();
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      'Clear',
                                      style: TextStyle(
                                        color: p.accent,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (effects.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Center(
                                child: ExteraM3Loader(
                                  color: p.accent,
                                  size: 22,
                                  enabled: config.newLoadingStyle,
                                ),
                              ),
                            )
                          else
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 170),
                              child: SingleChildScrollView(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: <Widget>[
                                    for (final eff in effects)
                                      _MessageEffectTile(
                                        palette: p,
                                        effect: eff,
                                        selected: _selectedEffect?.effectId ==
                                            eff.effectId,
                                        locked: eff.premiumRequired &&
                                            !isSelfPremium,
                                        onTap: () {
                                          if (eff.premiumRequired &&
                                              !isSelfPremium) {
                                            widget.onToast?.call(
                                              'Telegram Premium required for this effect',
                                            );
                                            return;
                                          }
                                          if (_slowmodeRemaining > 0) {
                                            _setState(
                                                () => _selectedEffect = eff);
                                            Navigator.of(dialogCtx).pop();
                                            return;
                                          }
                                          if (hasText &&
                                              widget.pendingAttachments.isEmpty &&
                                              peerId != 0) {
                                            final topicRootId =
                                                store.activeTopicRootId;
                                            store.sendMessageWithEffect(
                                              peerId,
                                              widget.controller.text,
                                              replyToMsgId:
                                                  widget.replyingTo?.msgId ?? 0,
                                              topicRootId: topicRootId,
                                              effectId: eff.effectId,
                                            );
                                            widget.controller.clear();
                                            store.saveDraft(
                                              peerId,
                                              '',
                                              topicRootId: topicRootId,
                                            );
                                            _setState(
                                                () => _selectedEffect = null);
                                            final sm = widget
                                                    .peerInfo?.slowmodeSeconds ??
                                                0;
                                            if (sm > 0) {
                                              _setState(
                                                  () => _slowmodeRemaining = sm);
                                              _startSlowmodeTimer();
                                            }
                                            Navigator.of(dialogCtx).pop();
                                          } else {
                                            _setState(
                                                () => _selectedEffect = eff);
                                            Navigator.of(dialogCtx).pop();
                                          }
                                        },
                                        onSecondaryTap: () {
                                          if (eff.premiumRequired &&
                                              !isSelfPremium) {
                                            widget.onToast?.call(
                                              'Telegram Premium required for this effect',
                                            );
                                            return;
                                          }
                                          _setState(() => _selectedEffect = eff);
                                          Navigator.of(dialogCtx).pop();
                                        },
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openAttachMenu(BuildContext anchorCtx) async {
    final anchorBox = anchorCtx.findRenderObject() as RenderBox?;
    final overlayBox = Overlay.of(anchorCtx, rootOverlay: true)
        .context
        .findRenderObject() as RenderBox?;
    if (anchorBox == null || overlayBox == null) {
      widget.onPickFile?.call();
      return;
    }
    final anchorTopLeft =
        anchorBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final p = widget.palette;
    final config = widget.config;
    final store = widget.store;
    final peerId = widget.peerInfo?.peerId ?? store?.activePeerId ?? 0;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    const popupWidth = 224.0;
    final left = anchorTopLeft.dx.clamp(
      12.0,
      (overlayBox.size.width - popupWidth - 12.0).clamp(12.0, double.infinity),
    );
    final maxBottom = (overlayBox.size.height - 120.0) < 12.0
        ? 12.0
        : (overlayBox.size.height - 120.0);
    final bottom =
        (overlayBox.size.height - anchorTopLeft.dy + 8.0).clamp(12.0, maxBottom);
    final enabledMotion = ExteraMotion.animationsEnabled(context);

    final items = <({String icon, String label, VoidCallback onTap})>[
      (
        icon: 'photo',
        label: 'Photo or Video',
        onTap: () {
          if (store != null) {
            store.pickFileAndSend(mediaOnly: true);
          } else {
            widget.onPickFile?.call();
          }
        },
      ),
      (
        icon: 'file',
        label: 'File',
        onTap: () {
          if (store != null) {
            store.pickFileAndSend(mediaOnly: false);
          } else {
            widget.onPickFile?.call();
          }
        },
      ),
      if (widget.onCreatePoll != null)
        (
          icon: 'filter_note',
          label: 'Poll',
          onTap: () => widget.onCreatePoll?.call(),
        ),
      if (store != null && peerId != 0) ...<({
        String icon,
        String label,
        VoidCallback onTap,
      })>[
        (
          icon: 'check_circle',
          label: 'Checklist',
          onTap: () => _showCreateTodoDialog(
            context,
            store,
            peerId: peerId,
            topicRootId: store.activeTopicRootId,
            palette: p,
            config: config,
            fontFamily: fontFamily,
          ),
        ),
        (
          icon: 'filter_travel',
          label: 'Location',
          onTap: () => showSendLocationDialog(
            context,
            store,
            peerId: peerId,
            topicRootId: store.activeTopicRootId,
          ),
        ),
        (
          icon: 'contacts',
          label: 'Contact',
          onTap: () => _showShareContactDialog(
            context,
            store,
            peerId: peerId,
            topicRootId: store.activeTopicRootId,
            palette: p,
            config: config,
            fontFamily: fontFamily,
          ),
        ),
      ],
      if (store != null && peerId != 0)
        (
          icon: 'gift',
          label: 'Send a Gift',
          onTap: () => showSendStarGiftModal(
            context,
            store,
            peerId: peerId,
            peerTitle: widget.peerInfo?.title,
          ),
        ),
    ];

    _setState(() => _attachMenuOpen = true);
    try {
      await showExteraDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close attach menu',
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
                  child: GlassSurface(
                    palette: p,
                    baseColor: p.elevatedBg,
                    surfaceStyle: surfaceStyle,
                    outlineStyle: outlineStyle,
                    borderRadius: BorderRadius.circular(18),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (final item in items)
                          _AttachMenuRow(
                            icon: item.icon,
                            label: item.label,
                            palette: p,
                            fontFamily: fontFamily,
                            onTap: () {
                              Navigator.of(dialogCtx).pop();
                              item.onTap();
                            },
                          ),
                      ],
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
        _setState(() => _attachMenuOpen = false);
      }
    }
  }

  Future<void> _openBotCommandsMenu(
    BuildContext anchorContext,
    List<BotCommandItem> commands,
  ) async {
    final p = widget.palette;
    final config = widget.config;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final surfaceStyle = config.glassSurfaceStyle == GlassSurfaceStyle.solid
        ? GlassSurfaceStyle.frosted
        : config.glassSurfaceStyle;
    final outlineStyle = config.glassOutlineStyle == GlassOutlineStyle.hidden
        ? GlassOutlineStyle.glare
        : config.glassOutlineStyle;

    final box = anchorContext.findRenderObject() as RenderBox?;
    final overlayBox = Overlay.of(anchorContext, rootOverlay: true)
        .context
        .findRenderObject() as RenderBox?;
    if (box == null || overlayBox == null) {
      return;
    }

    const menuWidth = 310.0;
    const menuMaxHeight = 280.0;
    final anchorTopLeft = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    final maxLeft =
        (overlayBox.size.width - menuWidth - 12.0).clamp(12.0, double.infinity);
    final left = anchorTopLeft.dx.clamp(12.0, maxLeft);
    final maxBottom =
        (overlayBox.size.height - 80.0) < 12.0 ? 12.0 : (overlayBox.size.height - 80.0);
    final bottom = (overlayBox.size.height - anchorTopLeft.dy + 8.0)
        .clamp(12.0, maxBottom);
    final enabledMotion = ExteraMotion.animationsEnabled(anchorContext);

    final picked = await showExteraDialog<BotCommandItem>(
      context: anchorContext,
      barrierDismissible: true,
      barrierLabel: 'Close bot commands',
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
              scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
              alignment: Alignment.bottomLeft,
              child: child,
            ),
          ),
        );
      },
      builder: (dialogCtx) {
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Positioned(
              left: left,
              bottom: bottom,
              width: menuWidth,
              child: Material(
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: menuMaxHeight),
                  child: GlassSurface(
                    palette: p,
                    baseColor: p.elevatedBg,
                    surfaceStyle: surfaceStyle,
                    outlineStyle: outlineStyle,
                    borderRadius: BorderRadius.circular(18),
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                    shadows: <BoxShadow>[
                      BoxShadow(
                        color: p.isDark
                            ? const Color(0x48000000)
                            : const Color(0x20000000),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
                          child: Row(
                            children: <Widget>[
                              SolarIcon('bot', size: 15, color: p.accent),
                              const SizedBox(width: 6),
                              Text(
                                'Bot Commands',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Flexible(
                          child: ListView.builder(
                            shrinkWrap: true,
                            padding: EdgeInsets.zero,
                            itemCount: commands.length,
                            itemBuilder: (context, idx) {
                              final cmd = commands[idx];
                              return _BotCommandMenuRow(
                                palette: p,
                                fontFamily: fontFamily,
                                command: cmd,
                                onTap: () => Navigator.of(dialogCtx).pop(cmd),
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
    if (!mounted || picked == null) {
      return;
    }
    final cmdText = '/${picked.command}';
    final store = widget.store;
    if (widget.controller.text.trim().isEmpty && store != null) {
      store.sendText(cmdText);
    } else {
      final insert = '$cmdText ';
      widget.controller.value = TextEditingValue(
        text: insert,
        selection: TextSelection.collapsed(offset: insert.length),
      );
      widget.focusNode.requestFocus();
    }
  }
}
