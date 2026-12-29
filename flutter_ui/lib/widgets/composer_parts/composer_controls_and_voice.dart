part of '../composer_bar.dart';

extension _ComposerBarControlsAndVoice on _ComposerBarState {
  Border? _floatingBorder(ExteraPalette p) {
    switch (widget.config.glassOutlineStyle) {
      case GlassOutlineStyle.hidden:
        return null;
      case GlassOutlineStyle.solid:
        return Border.all(color: p.divider, width: 1.0);
      case GlassOutlineStyle.glare:
        return Border.all(color: p.hairlineGlare, width: 1.0);
    }
  }

  Widget _buildTextField(ExteraPalette p, {required double verticalPadding}) {
    return _ComposerTextField(
      palette: p,
      config: widget.config,
      controller: widget.controller,
      focusNode: widget.focusNode,
      replyingTo: widget.replyingTo,
      editingMessage: widget.editingMessage,
      onCancelReply: widget.onCancelReply,
      onCancelEdit: widget.onCancelEdit,
      onSend: _handleSend,
      onPasteImage: widget.store != null
          ? widget.store!.pasteClipboardRich
          : widget.onPasteImage,
      onTyping: widget.onTyping,
      onFormatWrap: _applyWrapFormat,
      onFormatCodeBlock: _applyCodeBlockFormat,
      onFormatQuote: _applyQuoteFormat,
      onFormatCollapsedQuote: _applyCollapsedQuoteFormat,
      onFormatLink: _applyLinkFormat,
      onClearFormat: _clearFormatting,
      onEditLastMessage: widget.onEditLastMessage,
      onAutocompleteKeyEvent: _handleAutocompleteKey,
      sendWithCtrlEnter: widget.sendWithCtrlEnter,
      verticalPadding: verticalPadding,
      hintPlaceholder: (widget.store?.replyKeyboardRich.placeholder ?? '')
              .isNotEmpty
          ? widget.store!.replyKeyboardRich.placeholder
          : ((widget.peerInfo?.starsPerMessage ?? 0) > 0
              ? 'Message for ${widget.peerInfo!.starsPerMessage} Stars...'
              : ''),
    );
  }

  Widget? _buildReplyKeyboardToggle(ExteraPalette p, {required double height}) {
    final store = widget.store;
    final hasKb = (store?.replyKeyboardRich.isNotEmpty ?? false) ||
        (store?.replyKeyboard.isNotEmpty ?? false);
    if (!hasKb) {
      return null;
    }
    return _ComposerIconButton(
      icon: 'menu',
      tooltip: _replyKeyboardExpanded ? 'Hide bot keyboard' : 'Show bot keyboard',
      palette: p,
      height: height,
      active: _replyKeyboardExpanded,
      iconSize: 18,
      onTap: _toggleReplyKeyboard,
    );
  }

  Widget _buildFormattingBar(
    ExteraPalette p, {
    required bool floating,
    bool skipBackdropBlur = false,
  }) {
    if (!_formattingBarOpen) {
      return const SizedBox(width: double.infinity, height: 0);
    }
    return _FormattingToolbar(
      palette: p,
      config: widget.config,
      floating: floating,
      skipBackdropBlur: skipBackdropBlur,
      onBold: () => _applyWrapFormat('**', '**'),
      onItalic: () => _applyWrapFormat('__', '__'),
      onUnderline: () => _applyWrapFormat('<u>', '</u>'),
      onStrike: () => _applyWrapFormat('~~', '~~'),
      onMono: () => _applyWrapFormat('`', '`'),
      onCodeBlock: _applyCodeBlockFormat,
      onSpoiler: () => _applyWrapFormat('||', '||'),
      onQuote: _applyQuoteFormat,
      onCollapsedQuote: _applyCollapsedQuoteFormat,
      onLink: _applyLinkFormat,
      onClearFormat: _clearFormatting,
      onClose: () => _setState(() => _formattingBarOpen = false),
    );
  }

  Widget _buildStagedCustomEmojiStrip(
    ExteraPalette p, {
    required bool floating,
  }) {
    final store = widget.store;
    if (store == null || widget.stagedCustomEmojis.isEmpty) {
      return const SizedBox.shrink();
    }
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final animateCe =
        store.coreSettings.isAnimationEnabled(PowerSavingBits.emojiChat);
    return Padding(
      padding: floating
          ? const EdgeInsets.fromLTRB(14, 6, 14, 0)
          : const EdgeInsets.fromLTRB(14, 6, 14, 4),
      child: Row(
        children: <Widget>[
          for (final item in widget.stagedCustomEmojis.take(8)) ...<Widget>[
            AnimatedCustomEmoji(
              store: store,
              docId: item.docId,
              fallbackEmoji: item.fallback,
              size: 18,
              animate: animateCe,
            ),
            const SizedBox(width: 4),
          ],
          if (widget.stagedCustomEmojis.length > 8)
            Text(
              '+${widget.stagedCustomEmojis.length - 8}',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPendingStrip(
    ExteraPalette p, {
    required bool floating,
    bool hasTopDivider = false,
    bool skipBackdropBlur = false,
  }) {
    if (widget.pendingAttachments.isEmpty) {
      return const SizedBox(width: double.infinity, height: 0);
    }
    return _PendingAttachmentsStrip(
      palette: p,
      config: widget.config,
      paths: widget.pendingAttachments,
      floating: floating,
      hasTopDivider: hasTopDivider,
      skipBackdropBlur: skipBackdropBlur,
      onRemoveAt: widget.onRemoveAttachment,
      onClearAll: widget.onClearAttachments,
    );
  }

  Widget _buildAttachButton(ExteraPalette p, {required double height}) {
    return Builder(
      builder: (anchorCtx) => _ComposerIconButton(
        icon: 'attach',
        tooltip: 'Attach (right-click for file picker)',
        palette: p,
        height: height,
        active: _attachMenuOpen,
        onTap: () => _openAttachMenu(anchorCtx),
        onSecondaryTapUp: (_) => widget.onPickFile?.call(),
      ),
    );
  }

  Widget _buildFormattingToggleSlot(ExteraPalette p, {required double height}) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (_, value, __) {
        final hasContent = value.text.isNotEmpty ||
            (value.selection.isValid && !value.selection.isCollapsed);
        if (!_formattingBarOpen && !hasContent) {
          return const SizedBox.shrink();
        }
        return _ComposerIconButton(
          icon: 'code',
          tooltip: 'Text formatting',
          palette: p,
          height: height,
          active: _formattingBarOpen,
          iconSize: 19,
          onTap: _toggleFormattingBar,
        );
      },
    );
  }

  Widget _buildModeIconMorph(
    BuildContext context, {
    required String keyPrefix,
    required Widget child,
  }) {
    final enabled = ExteraMotion.animationsEnabled(context);
    return AnimatedSwitcher(
      duration: enabled ? ExteraSprings.snappyDuration : Duration.zero,
      reverseDuration:
          enabled ? const Duration(milliseconds: 120) : Duration.zero,
      switchInCurve: Curves.linear,
      switchOutCurve: Curves.linear,
      transitionBuilder: (c, anim) {
        final spring = CurvedAnimation(
          parent: anim,
          curve: enabled ? ExteraSprings.snappy : Curves.linear,
          reverseCurve: Curves.easeIn,
        );
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeIn,
          ),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.72, end: 1.0).animate(spring),
            child: c,
          ),
        );
      },
      child: KeyedSubtree(
        key: ValueKey<String>('${keyPrefix}_${_videoNoteMode ? 'vnote' : 'mic'}'),
        child: child,
      ),
    );
  }

  void _handleMicHoldStart() {
    if (_videoNoteMode) {
      _micHoldTimer?.cancel();
      _micPointerId = null;
      _micHoldStarted = false;
      _voiceLocked = false;
      widget.onToast
          ?.call('Video note recording is not yet supported on desktop');
      return;
    }
    _setState(() {
      _micHoldStarted = true;
      _voiceLocked = false;
    });
    widget.onStartVoiceRecord?.call();
  }

  Widget? _buildBotCommandsButton(
    ExteraPalette p, {
    required double rowHeight,
  }) {
    final store = widget.store;
    if (store == null || widget.editingMessage != null) {
      return null;
    }
    final peerId = widget.peerInfo?.peerId ?? store.activePeerId;
    final storeCmds =
        peerId != 0 ? store.botCommandsFor(peerId) : const <BotCommandItem>[];
    final cmds = storeCmds.isNotEmpty
        ? storeCmds
        : (widget.peerInfo?.botCommands ?? const <BotCommandItem>[]);
    if (cmds.isEmpty) {
      return null;
    }
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    return SizedBox(
      height: rowHeight,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(left: 4, right: 2),
          child: Builder(
            builder: (btnCtx) => Tooltip(
              message: 'Bot commands (/)',
              child: ExteraSpringTap(
                pressScale: 0.92,
                onTap: () => _openBotCommandsMenu(btnCtx, cmds),
                child: SizedBox(
                  width: 34,
                  height: rowHeight < 36 ? rowHeight : 36,
                  child: Center(
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '/',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _wrapMicGesture(Widget child) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            (event.buttons & kPrimaryMouseButton) == 0) {
          return;
        }
        if (widget.voiceRecord.recording) {
          return;
        }
        _micHoldTimer?.cancel();
        _micPointerId = event.pointer;
        _micOrigin = event.position;
        _micHoldStarted = false;
        _voiceLocked = false;
        _voiceDragOffset = Offset.zero;
        _micHoldTimer = Timer(const Duration(milliseconds: 220), () {
          if (!mounted || _micPointerId != event.pointer) {
            return;
          }
          _handleMicHoldStart();
        });
      },
      child: child,
    );
  }

  void _onGlobalVoicePointerMove(PointerMoveEvent event) {
    if (_micPointerId != event.pointer) {
      return;
    }
    final dx = event.position.dx - _micOrigin.dx;
    final dy = event.position.dy - _micOrigin.dy;
    if (!_micHoldStarted && (dx < -14.0 || dy < -14.0)) {
      _micHoldTimer?.cancel();
      _handleMicHoldStart();
      if (_videoNoteMode) {
        return;
      }
    }
    if (_micHoldStarted && !_voiceLocked) {
      if (-dy > 44.0) {
        _setState(() {
          _voiceLocked = true;
          _micHoldStarted = false;
          _micPointerId = null;
          _voiceDragOffset = Offset.zero;
        });
        return;
      }
      if (-dx > 70.0) {
        _micHoldTimer?.cancel();
        _setState(() {
          _micHoldStarted = false;
          _micPointerId = null;
          _voiceDragOffset = Offset.zero;
          _voiceLocked = false;
        });
        widget.onStopVoiceRecord?.call(false);
        return;
      }
      _setState(() {
        _voiceDragOffset = Offset(
          dx.clamp(-110.0, 0.0),
          dy.clamp(-76.0, 0.0),
        );
      });
    }
  }

  void _onGlobalVoicePointerUp(PointerUpEvent event) {
    if (_micPointerId != event.pointer) {
      return;
    }
    _micHoldTimer?.cancel();
    _micPointerId = null;
    if (_micHoldStarted && !_voiceLocked) {
      _setState(() {
        _micHoldStarted = false;
        _voiceDragOffset = Offset.zero;
      });
      widget.onStopVoiceRecord?.call(true);
    } else if (!_micHoldStarted && !widget.voiceRecord.recording) {
      _setState(() {
        _videoNoteMode = !_videoNoteMode;
        _voiceDragOffset = Offset.zero;
      });
    }
  }

  void _onGlobalVoicePointerCancel(PointerCancelEvent event) {
    if (_micPointerId != event.pointer) {
      return;
    }
    _micHoldTimer?.cancel();
    _micPointerId = null;
    if (_micHoldStarted && !_voiceLocked) {
      _setState(() {
        _micHoldStarted = false;
        _voiceDragOffset = Offset.zero;
      });
      widget.onStopVoiceRecord?.call(false);
    }
  }

  Widget? _buildBotMenuPill(ExteraPalette p, {required double rowHeight}) {
    final store = widget.store;
    final info = widget.peerInfo ?? store?.peerInfo;
    if (store == null || info == null || info.peerKind != 'bot') {
      return null;
    }
    if (info.botMenuButtonUrl.isEmpty && !info.hasMainApp) {
      return null;
    }
    final label = info.botMenuButtonText.isNotEmpty
        ? info.botMenuButtonText
        : 'Open App';
    return SizedBox(
      height: rowHeight,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(left: 4, right: 2),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 148),
            child: BotMenuAppPill(
              label: label,
              palette: p,
              fontFamily: ExteraTypography.fontFamily(widget.config.fontMode),
              onTap: () {
                if (info.botMenuButtonUrl.isNotEmpty) {
                  launchInlineWebApp(
                    store,
                    botPeerId: info.peerId,
                    chatPeerId: info.peerId,
                    url: info.botMenuButtonUrl,
                  );
                } else {
                  launchBotMainWebApp(
                    store,
                    botPeerId: info.peerId,
                    chatPeerId: info.peerId,
                  );
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSendMicMorphTransition(Widget child, Animation<double> animation) {
    final spring = CurvedAnimation(
      parent: animation,
      curve: ExteraSprings.bouncy,
      reverseCurve: Curves.easeIn,
    );
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeIn,
      ),
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.72, end: 1.0).animate(spring),
        child: RotationTransition(
          turns: Tween<double>(begin: -0.25, end: 0.0).animate(spring),
          child: child,
        ),
      ),
    );
  }
}
