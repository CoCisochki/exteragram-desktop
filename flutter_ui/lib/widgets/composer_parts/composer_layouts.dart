part of '../composer_bar.dart';

extension _ComposerBarLayouts on _ComposerBarState {
  Widget _buildClassic(
    BuildContext context,
    ExteraPalette p,
    Duration animDuration,
    Curve animCurve,
  ) {
    final config = widget.config;
    final hasTopDivider = config.dividerStyle == DividerStyle.line;
    final hasTopStrip =
        widget.editingMessage != null || widget.replyingTo != null;
    final isEditing = widget.editingMessage != null;
    final dockDuration = ExteraMotion.duration(
      context,
      ExteraSprings.smoothDuration,
    );

    Widget topStripChild = const SizedBox(
      key: ValueKey<String>('classic_dock_empty'),
      width: double.infinity,
      height: 0,
    );
    if (widget.editingMessage != null) {
      topStripChild = _EditDockStrip(
        key: ValueKey<String>('classic_edit_${widget.editingMessage!.msgId}'),
        palette: p,
        config: config,
        message: widget.editingMessage!,
        hasTopDivider: hasTopDivider,
        onCancel: widget.onCancelEdit,
      );
    } else if (widget.replyingTo != null) {
      topStripChild = _ReplyDockStrip(
        key: ValueKey<String>('classic_reply_${widget.replyingTo!.msgId}'),
        palette: p,
        config: config,
        store: widget.store,
        message: widget.replyingTo!,
        replyThumb: widget.replyThumb,
        replyQuote: widget.replyQuote,
        onClearQuote: widget.onClearReplyQuote,
        floating: false,
        hasTopDivider: hasTopDivider,
        onCancel: widget.onCancelReply,
      );
    }

    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AnimatedSize(
            duration: animDuration,
            curve: animCurve,
            alignment: Alignment.bottomCenter,
            child: _buildFormattingBar(p, floating: false),
          ),
          AnimatedSize(
            duration: animDuration,
            curve: animCurve,
            alignment: Alignment.bottomCenter,
            child: widget.pendingAttachments.isEmpty
                ? const SizedBox(width: double.infinity, height: 0)
                : _buildPendingStrip(
                    p,
                    floating: false,
                    hasTopDivider: hasTopDivider,
                  ),
          ),
          AnimatedSize(
            duration: dockDuration,
            curve: ExteraSprings.smooth,
            alignment: Alignment.bottomCenter,
            child: AnimatedSwitcher(
              duration: dockDuration,
              reverseDuration: ExteraMotion.duration(
                context,
                ExteraSprings.dismissDuration,
              ),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeOutCubic,
              child: topStripChild,
            ),
          ),
          _buildStagedCustomEmojiStrip(p, floating: false),
          Container(
            constraints: const BoxConstraints(
              minHeight: ExteraTokens.classicComposerHeight,
              maxHeight: 164,
            ),
            decoration: BoxDecoration(
              color: p.composerBg,
              border: hasTopDivider && !hasTopStrip && !_formattingBarOpen
                  ? Border(top: BorderSide(color: p.divider, width: 1.0))
                  : null,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                _buildSendAsSlot(p, height: ExteraTokens.classicComposerHeight),
                if (_buildBotMenuPill(
                  p,
                  rowHeight: ExteraTokens.classicComposerHeight,
                )
                    case final botPill?)
                  botPill,
                if (_buildBotCommandsButton(
                  p,
                  rowHeight: ExteraTokens.classicComposerHeight,
                )
                    case final cmdBtn?)
                  cmdBtn,
                _buildAttachButton(p, height: ExteraTokens.classicComposerHeight),
                const SizedBox(width: 4),
                Expanded(
                  child: _buildTextField(p, verticalPadding: 14),
                ),
                const SizedBox(width: 2),
                if (_buildReplyKeyboardToggle(
                  p,
                  height: ExteraTokens.classicComposerHeight,
                )
                    case final rkBtn?)
                  rkBtn,
                _buildFormattingToggleSlot(
                  p,
                  height: ExteraTokens.classicComposerHeight,
                ),
                _ComposerIconButton(
                  icon: 'emoji',
                  tooltip: 'Emoji & stickers',
                  palette: p,
                  height: ExteraTokens.classicComposerHeight,
                  active: widget.emojiPickerOpen,
                  onTap: widget.onToggleEmojiPicker,
                ),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: widget.controller,
                  builder: (ctx, value, _) {
                    final hasText = value.text.trim().isNotEmpty;
                    final showSend = hasText ||
                        isEditing ||
                        widget.pendingAttachments.isNotEmpty;
                    return SizedBox(
                      width: 42,
                      height: ExteraTokens.classicComposerHeight,
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 240),
                          ),
                          reverseDuration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 180),
                          ),
                          switchInCurve: Curves.linear,
                          switchOutCurve: Curves.linear,
                          transitionBuilder: _buildSendMicMorphTransition,
                          child: showSend
                              ? _ClassicSendButton(
                                  key: ValueKey<String>(
                                    'classic_send_$isEditing',
                                  ),
                                  palette: p,
                                  icon: isEditing ? 'check' : 'send',
                                  tooltip: (_slowmodeRemaining > 0 && !isEditing)
                                      ? 'Slowmode ${_ComposerBarState._formatSlowmode(_slowmodeRemaining)}'
                                      : (isEditing
                                          ? 'Save changes'
                                          : 'Send (right-click for options)'),
                                  onTap: (_slowmodeRemaining > 0 && !isEditing)
                                      ? null
                                      : _handleSend,
                                  onLongPress: hasText && !isEditing
                                      ? () => _openEffectsForAnchor(ctx)
                                      : null,
                                  onSecondaryTapUp: hasText && !isEditing
                                      ? (d) => _openSendOptionsMenu(
                                            ctx,
                                            d.globalPosition,
                                          )
                                      : null,
                                )
                              : _wrapMicGesture(
                                  _buildModeIconMorph(
                                    context,
                                    keyPrefix: 'classic',
                                    child: _ComposerIconButton(
                                      key: const ValueKey<String>('classic_mic'),
                                      icon: _videoNoteMode ? 'video' : 'mic',
                                      tooltip: _videoNoteMode
                                          ? 'Hold to record video note (tap for voice)'
                                          : 'Hold to record voice message (tap for video note)',
                                      palette: p,
                                      height: ExteraTokens.classicComposerHeight,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFloating(
    BuildContext context,
    ExteraPalette p,
    Duration animDuration,
    Curve animCurve,
  ) {
    final config = widget.config;
    final pillBg = p.composerBg.withValues(alpha: 0.88);
    final pillBorder = _floatingBorder(p);
    final isEditing = widget.editingMessage != null;

    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AnimatedSize(
              duration: animDuration,
              curve: animCurve,
              alignment: Alignment.bottomCenter,
              child: _buildFormattingBar(p, floating: true),
            ),
            AnimatedSize(
              duration: animDuration,
              curve: animCurve,
              alignment: Alignment.bottomCenter,
              child: widget.pendingAttachments.isEmpty
                  ? const SizedBox(width: double.infinity, height: 0)
                  : _buildPendingStrip(p, floating: true),
            ),
            AnimatedSize(
              duration: ExteraMotion.duration(
                context,
                ExteraSprings.smoothDuration,
              ),
              curve: ExteraSprings.smooth,
              alignment: Alignment.bottomCenter,
              child: AnimatedSwitcher(
                duration: ExteraMotion.duration(
                  context,
                  ExteraSprings.smoothDuration,
                ),
                reverseDuration: ExteraMotion.duration(
                  context,
                  ExteraSprings.dismissDuration,
                ),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeOutCubic,
                child: widget.replyingTo == null || isEditing
                    ? const SizedBox(
                        key: ValueKey<String>('float_reply_empty'),
                        width: double.infinity,
                        height: 0,
                      )
                    : _ReplyDockStrip(
                        key: ValueKey<String>(
                          'float_reply_${widget.replyingTo!.msgId}',
                        ),
                        palette: p,
                        config: config,
                        store: widget.store,
                        message: widget.replyingTo!,
                        replyThumb: widget.replyThumb,
                        replyQuote: widget.replyQuote,
                        onClearQuote: widget.onClearReplyQuote,
                        floating: true,
                        onCancel: widget.onCancelReply,
                      ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: GlassSurface(
                    palette: p,
                    baseColor: p.composerBg,
                    surfaceStyle: config.glassSurfaceStyle,
                    outlineStyle: config.glassOutlineStyle,
                    borderRadius: BorderRadius.circular(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: ExteraTokens.floatingComposerHeight,
                        maxHeight: 210,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          AnimatedSize(
                            duration: ExteraMotion.duration(
                              context,
                              ExteraSprings.smoothDuration,
                            ),
                            curve: ExteraSprings.smooth,
                            alignment: Alignment.bottomCenter,
                            child: AnimatedSwitcher(
                              duration: ExteraMotion.duration(
                                context,
                                ExteraSprings.smoothDuration,
                              ),
                              reverseDuration: ExteraMotion.duration(
                                context,
                                ExteraSprings.dismissDuration,
                              ),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeOutCubic,
                              child: widget.editingMessage == null
                                  ? const SizedBox(
                                      key: ValueKey<String>('float_edit_empty'),
                                      width: double.infinity,
                                      height: 0,
                                    )
                                  : _IntegratedEditBanner(
                                      key: ValueKey<String>(
                                        'float_edit_${widget.editingMessage!.msgId}',
                                      ),
                                      palette: p,
                                      config: config,
                                      message: widget.editingMessage!,
                                      onCancel: widget.onCancelEdit,
                                    ),
                            ),
                          ),
                          _buildStagedCustomEmojiStrip(p, floating: true),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                _buildSendAsSlot(
                                  p,
                                  height: ExteraTokens.floatingComposerHeight,
                                ),
                                if (_buildBotMenuPill(
                                  p,
                                  rowHeight:
                                      ExteraTokens.floatingComposerHeight,
                                )
                                    case final botPill?)
                                  botPill,
                                if (_buildBotCommandsButton(
                                  p,
                                  rowHeight:
                                      ExteraTokens.floatingComposerHeight,
                                )
                                    case final cmdBtn?)
                                  cmdBtn,
                                _buildAttachButton(
                                  p,
                                  height: ExteraTokens.floatingComposerHeight,
                                ),
                                Expanded(
                                  child: _buildTextField(
                                    p,
                                    verticalPadding: 13.0,
                                  ),
                                ),
                                if (_buildReplyKeyboardToggle(
                                  p,
                                  height: ExteraTokens.floatingComposerHeight,
                                )
                                    case final rkBtn?)
                                  rkBtn,
                                _buildFormattingToggleSlot(
                                  p,
                                  height: ExteraTokens.floatingComposerHeight,
                                ),
                                _ComposerIconButton(
                                  icon: 'emoji',
                                  tooltip: 'Emoji & stickers',
                                  palette: p,
                                  height: ExteraTokens.floatingComposerHeight,
                                  active: widget.emojiPickerOpen,
                                  onTap: widget.onToggleEmojiPicker,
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
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: widget.controller,
                    builder: (ctx, value, _) {
                      final hasText = value.text.trim().isNotEmpty;
                      final showSend = hasText ||
                          isEditing ||
                          widget.pendingAttachments.isNotEmpty;
                      return SizedBox(
                        width: 44,
                        height: 44,
                        child: AnimatedSwitcher(
                          duration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 240),
                          ),
                          reverseDuration: ExteraMotion.duration(
                            context,
                            const Duration(milliseconds: 180),
                          ),
                          switchInCurve: Curves.linear,
                          switchOutCurve: Curves.linear,
                          transitionBuilder: _buildSendMicMorphTransition,
                          child: showSend
                              ? _FloatingSendCircle(
                                  key: ValueKey<String>(
                                    'float_send_$isEditing',
                                  ),
                                  accentColor: p.accent,
                                  icon: isEditing ? 'check' : 'send',
                                  tooltip: (_slowmodeRemaining > 0 && !isEditing)
                                      ? 'Slowmode ${_ComposerBarState._formatSlowmode(_slowmodeRemaining)}'
                                      : (isEditing
                                          ? 'Save changes'
                                          : 'Send (right-click for options)'),
                                  onTap: (_slowmodeRemaining > 0 && !isEditing)
                                      ? null
                                      : _handleSend,
                                  onLongPress: hasText && !isEditing
                                      ? () => _openEffectsForAnchor(ctx)
                                      : null,
                                  onSecondaryTapUp: hasText && !isEditing
                                      ? (d) => _openSendOptionsMenu(
                                            ctx,
                                            d.globalPosition,
                                          )
                                      : null,
                                )
                              : _wrapMicGesture(
                                  _buildModeIconMorph(
                                    context,
                                    keyPrefix: 'float',
                                    child: _FloatingMicCircle(
                                      key: const ValueKey<String>('float_mic'),
                                      palette: p,
                                      bgColor: pillBg,
                                      border: pillBorder,
                                      icon: _videoNoteMode ? 'video' : 'mic',
                                      tooltip: _videoNoteMode
                                          ? 'Hold to record video note (tap for voice)'
                                          : 'Hold to record voice message (tap for video note)',
                                    ),
                                  ),
                                ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingOverBlur(
    BuildContext context,
    ExteraPalette p,
    Duration animDuration,
    Curve animCurve,
  ) {
    final config = widget.config;
    final pillSurfaceStyle =
        config.glassSurfaceStyle == GlassSurfaceStyle.solid
            ? GlassSurfaceStyle.frosted
            : config.glassSurfaceStyle;
    final pillOutlineStyle =
        config.glassOutlineStyle == GlassOutlineStyle.hidden
            ? GlassOutlineStyle.glare
            : config.glassOutlineStyle;
    final isEditing = widget.editingMessage != null;
    final hasTopStrip = widget.replyingTo != null || isEditing;
    final fadeHeight = (hasTopStrip ? 120.0 : 76.0) +
        (widget.pendingAttachments.isNotEmpty ? 68.0 : 0.0) +
        (_formattingBarOpen ? 44.0 : 0.0) +
        ((((widget.store?.replyKeyboardRich.isNotEmpty ?? false) ||
                    (widget.store?.replyKeyboard.isNotEmpty ?? false)) &&
                _replyKeyboardExpanded)
            ? 148.0
            : 0.0);

    Widget bannerChild = const SizedBox(
      key: ValueKey<String>('blur_dock_empty'),
      width: double.infinity,
      height: 0,
    );
    if (widget.editingMessage != null) {
      bannerChild = _IntegratedEditBanner(
        key: ValueKey<String>('blur_edit_${widget.editingMessage!.msgId}'),
        palette: p,
        config: config,
        message: widget.editingMessage!,
        onCancel: widget.onCancelEdit,
      );
    } else if (widget.replyingTo != null) {
      bannerChild = _IntegratedReplyBanner(
        key: ValueKey<String>('blur_reply_${widget.replyingTo!.msgId}'),
        palette: p,
        config: config,
        store: widget.store,
        message: widget.replyingTo!,
        replyThumb: widget.replyThumb,
        replyQuote: widget.replyQuote,
        onClearQuote: widget.onClearReplyQuote,
        onCancel: widget.onCancelReply,
      );
    }

    return SelectionContainer.disabled(
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: <Widget>[
          GlassProgressiveFade(
            palette: p,
            height: fadeHeight,
            isBottom: true,
            surfaceStyle: config.glassSurfaceStyle,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AnimatedSize(
                  duration: animDuration,
                  curve: animCurve,
                  alignment: Alignment.bottomCenter,
                  child: _buildFormattingBar(
                    p,
                    floating: true,
                    skipBackdropBlur: false,
                  ),
                ),
                AnimatedSize(
                  duration: animDuration,
                  curve: animCurve,
                  alignment: Alignment.bottomCenter,
                  child: widget.pendingAttachments.isEmpty
                      ? const SizedBox(width: double.infinity, height: 0)
                      : _buildPendingStrip(
                          p,
                          floating: true,
                          skipBackdropBlur: false,
                        ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(
                      child: GlassSurface(
                        palette: p,
                        baseColor: p.composerBg,
                        surfaceStyle: pillSurfaceStyle,
                        outlineStyle: pillOutlineStyle,
                        borderRadius: BorderRadius.circular(24),
                        skipBackdropBlur: false,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: ExteraTokens.floatingComposerHeight,
                            maxHeight: 210,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              AnimatedSize(
                                duration: ExteraMotion.duration(
                                  context,
                                  ExteraSprings.smoothDuration,
                                ),
                                curve: ExteraSprings.smooth,
                                alignment: Alignment.bottomCenter,
                                child: AnimatedSwitcher(
                                  duration: ExteraMotion.duration(
                                    context,
                                    ExteraSprings.smoothDuration,
                                  ),
                                  reverseDuration: ExteraMotion.duration(
                                    context,
                                    ExteraSprings.dismissDuration,
                                  ),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeOutCubic,
                                  child: bannerChild,
                                ),
                              ),
                              _buildStagedCustomEmojiStrip(p, floating: true),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: <Widget>[
                                    _buildSendAsSlot(
                                      p,
                                      height: ExteraTokens.floatingComposerHeight,
                                    ),
                                    if (_buildBotMenuPill(
                                      p,
                                      rowHeight:
                                          ExteraTokens.floatingComposerHeight,
                                    )
                                        case final botPill?)
                                      botPill,
                                    if (_buildBotCommandsButton(
                                      p,
                                      rowHeight:
                                          ExteraTokens.floatingComposerHeight,
                                    )
                                        case final cmdBtn?)
                                      cmdBtn,
                                    _buildAttachButton(
                                      p,
                                      height:
                                          ExteraTokens.floatingComposerHeight,
                                    ),
                                    Expanded(
                                      child: _buildTextField(
                                        p,
                                        verticalPadding: 13.0,
                                      ),
                                    ),
                                    if (_buildReplyKeyboardToggle(
                                      p,
                                      height:
                                          ExteraTokens.floatingComposerHeight,
                                    )
                                        case final rkBtn?)
                                      rkBtn,
                                    _buildFormattingToggleSlot(
                                      p,
                                      height:
                                          ExteraTokens.floatingComposerHeight,
                                    ),
                                    _ComposerIconButton(
                                      icon: 'emoji',
                                      tooltip: 'Emoji & stickers',
                                      palette: p,
                                      height:
                                          ExteraTokens.floatingComposerHeight,
                                      active: widget.emojiPickerOpen,
                                      onTap: widget.onToggleEmojiPicker,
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
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: widget.controller,
                        builder: (ctx, value, _) {
                          final hasText = value.text.trim().isNotEmpty;
                          final showSend = hasText ||
                              isEditing ||
                              widget.pendingAttachments.isNotEmpty;
                          return SizedBox(
                            width: 44,
                            height: 44,
                            child: AnimatedSwitcher(
                              duration: ExteraMotion.duration(
                                context,
                                const Duration(milliseconds: 240),
                              ),
                              reverseDuration: ExteraMotion.duration(
                                context,
                                const Duration(milliseconds: 180),
                              ),
                              switchInCurve: Curves.linear,
                              switchOutCurve: Curves.linear,
                              transitionBuilder: _buildSendMicMorphTransition,
                              child: showSend
                                  ? _GlassActionCircle(
                                      key: ValueKey<String>(
                                        'glass_send_$isEditing',
                                      ),
                                      palette: p,
                                      config: config,
                                      icon: isEditing ? 'check' : 'send',
                                      tooltip: (_slowmodeRemaining > 0 &&
                                              !isEditing)
                                          ? 'Slowmode ${_ComposerBarState._formatSlowmode(_slowmodeRemaining)}'
                                          : (isEditing
                                              ? 'Save changes'
                                              : 'Send (right-click for options)'),
                                      accentTinted:
                                          !(_slowmodeRemaining > 0 && !isEditing),
                                      surfaceStyleOverride: pillSurfaceStyle,
                                      outlineStyleOverride: pillOutlineStyle,
                                      skipBackdropBlur: false,
                                      onTap: (_slowmodeRemaining > 0 &&
                                              !isEditing)
                                          ? null
                                          : _handleSend,
                                      onLongPress: hasText && !isEditing
                                          ? () => _openEffectsForAnchor(ctx)
                                          : null,
                                      onSecondaryTapUp: hasText && !isEditing
                                          ? (d) => _openSendOptionsMenu(
                                                ctx,
                                                d.globalPosition,
                                              )
                                          : null,
                                    )
                                  : _wrapMicGesture(
                                      _buildModeIconMorph(
                                        context,
                                        keyPrefix: 'glass',
                                        child: _GlassActionCircle(
                                          key: const ValueKey<String>('glass_mic'),
                                          palette: p,
                                          config: config,
                                          icon: _videoNoteMode ? 'video' : 'mic',
                                          tooltip: _videoNoteMode
                                              ? 'Hold to record video note (tap for voice)'
                                              : 'Hold to record voice message (tap for video note)',
                                          accentTinted: false,
                                          surfaceStyleOverride: pillSurfaceStyle,
                                          outlineStyleOverride: pillOutlineStyle,
                                          skipBackdropBlur: false,
                                          onTap: null,
                                        ),
                                      ),
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
