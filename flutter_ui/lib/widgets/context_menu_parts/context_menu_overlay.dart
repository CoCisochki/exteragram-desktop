part of '../message_context_menu.dart';

class _MessageContextMenuOverlay extends StatefulWidget {
  const _MessageContextMenuOverlay({
    required this.dialogContext,
    required this.parentContext,
    required this.globalPosition,
    required this.bubbleRect,
    required this.bubblePreview,
    required this.message,
    required this.store,
    required this.palette,
    required this.hasText,
    this.hasSelection = false,
    required this.isPinned,
    required this.isElevated,
    required this.menuStyle,
    required this.glassSurfaceStyle,
    required this.glassOutlineStyle,
    required this.transitionMode,
    required this.groupMenu,
    required this.fontFamily,
    required this.onReply,
    this.onQuote,
    required this.onCopy,
    this.onCopyImage,
    this.onCopyLink,
    required this.onEdit,
    required this.onForward,
    required this.onPin,
    required this.onReact,
    required this.onTranslate,
    required this.onEditHistory,
    required this.onSaveToDownloads,
    required this.onSelect,
    required this.onDetails,
    this.onReport,
    required this.onDelete,
  });

  final BuildContext dialogContext;
  final BuildContext parentContext;
  final Offset globalPosition;
  final Rect? bubbleRect;
  final Widget bubblePreview;
  final ChatMessage message;
  final ChatStore store;
  final ExteraPalette palette;
  final bool hasText;
  final bool hasSelection;
  final bool isPinned;
  final bool isElevated;
  final MessageMenuStyle menuStyle;
  final GlassSurfaceStyle glassSurfaceStyle;
  final GlassOutlineStyle glassOutlineStyle;
  final TransitionMode transitionMode;
  final bool groupMenu;
  final String fontFamily;
  final VoidCallback onReply;
  final VoidCallback? onQuote;
  final VoidCallback onCopy;
  final VoidCallback? onCopyImage;
  final VoidCallback? onCopyLink;
  final VoidCallback? onEdit;
  final VoidCallback? onForward;
  final VoidCallback? onPin;
  final ValueChanged<String>? onReact;
  final VoidCallback? onTranslate;
  final VoidCallback? onEditHistory;
  final VoidCallback? onSaveToDownloads;
  final VoidCallback? onSelect;
  final VoidCallback onDetails;
  final VoidCallback? onReport;
  final VoidCallback onDelete;

  @override
  State<_MessageContextMenuOverlay> createState() =>
      _MessageContextMenuOverlayState();
}

class _MessageContextMenuOverlayState extends State<_MessageContextMenuOverlay>
    with SingleTickerProviderStateMixin {
  static const double _menuWidth = 268.0;
  static const double _capsuleHeight = 44.0;
  static const double _expandedGridHeight = 216.0;
  static const double _capsuleGap = 8.0;
  static const double _rowHeight = 38.0;
  static const double _margin = 14.0;

  late final AnimationController _entryController;
  final FocusNode _focusNode = FocusNode();
  bool _reactionsExpanded = false;

  void _setState(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    if (widget.message.peerId != 0 &&
        !widget.store.availableReactionsFor(widget.message.peerId).loaded) {
      widget.store.loadAvailableReactions(widget.message.peerId);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (ExteraMotion.animationsEnabled(context)) {
        _entryController.forward();
      } else {
        _entryController.value = 1.0;
      }
    });
  }

  @override
  void dispose() {
    _entryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _closeAndRun(VoidCallback? action) {
    if (widget.dialogContext.mounted) {
      Navigator.of(widget.dialogContext).pop();
    }
    action?.call();
  }

  GlassSurfaceStyle get _effectiveSurfaceStyle {
    return switch (widget.menuStyle) {
      MessageMenuStyle.defaultSolid => GlassSurfaceStyle.solid,
      MessageMenuStyle.frosted => GlassSurfaceStyle.frosted,
      MessageMenuStyle.glass =>
        widget.glassSurfaceStyle == GlassSurfaceStyle.solid
            ? GlassSurfaceStyle.frosted
            : widget.glassSurfaceStyle,
    };
  }

  GlassOutlineStyle get _effectiveOutlineStyle {
    if (widget.menuStyle != MessageMenuStyle.glass) {
      return GlassOutlineStyle.hidden;
    }
    return widget.glassOutlineStyle == GlassOutlineStyle.solid
        ? GlassOutlineStyle.glare
        : widget.glassOutlineStyle;
  }

  int _resolveStickerDocId() {
    final msg = widget.message;
    if (!msg.isSticker) {
      return 0;
    }
    if (msg.docId != 0) {
      return msg.docId;
    }
    if (msg.stickerSetId == 0) {
      return 0;
    }
    final emojiHint = msg.mediaLabel.startsWith('Sticker ')
        ? msg.mediaLabel.substring(8).trim()
        : (msg.mediaLabel == 'Sticker' ? '' : msg.mediaLabel.trim());
    for (final s in widget.store.favedStickers) {
      if (s.setId == msg.stickerSetId &&
          (emojiHint.isEmpty || s.emoji == emojiHint)) {
        return s.docId;
      }
    }
    for (final set in widget.store.stickerSets) {
      if (set.id == msg.stickerSetId) {
        if (set.stickers.length == 1) {
          return set.stickers.first.docId;
        }
        if (emojiHint.isNotEmpty) {
          final matches = set.stickers
              .where((s) => s.emoji == emojiHint)
              .toList(growable: false);
          if (matches.length == 1) {
            return matches.first.docId;
          }
        }
      }
    }
    final preview = widget.store.stickerSetPreview;
    if (preview != null && preview.setId == msg.stickerSetId) {
      if (preview.stickers.length == 1) {
        return preview.stickers.first.docId;
      }
      if (emojiHint.isNotEmpty) {
        final matches = preview.stickers
            .where((s) => s.emoji == emojiHint)
            .toList(growable: false);
        if (matches.length == 1) {
          return matches.first.docId;
        }
      }
    }
    return 0;
  }

  List<_MenuActionSpec> _buildPrimarySpecs() {
    final p = widget.palette;
    final grouped = widget.groupMenu;
    final msg = widget.message;
    final hasPackInfo = msg.isSticker &&
        (msg.stickerSetId != 0 || msg.stickerSetShortName.isNotEmpty);
    final stickerDocId = _resolveStickerDocId();
    final isStickerFaved = stickerDocId != 0 &&
        widget.store.favedStickers.any((s) => s.docId == stickerDocId);
    final peerKind = widget.store.profileFor(msg.peerId)?.peerKind ??
        (widget.store.peerInfo?.peerId == msg.peerId
            ? widget.store.peerInfo?.peerKind
            : null);
    final showSeenBy = msg.msgId > 0 &&
        !msg.isDeletedLocally &&
        !msg.isService &&
        msg.isOut &&
        peerKind == 'group';
    final isGif = msg.mediaType == 'gif' && msg.docId != 0;
    final isGifSaved =
        isGif && widget.store.savedGifs.any((g) => g.docId == msg.docId);
    final canSaveAs =
        !msg.isDeletedLocally && _kSaveAsMediaTypes.contains(msg.mediaType);

    return <_MenuActionSpec>[
      if (showSeenBy)
        _MenuActionSpec(
          icon: 'eye',
          label: 'Seen By',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(() {
            if (widget.parentContext.mounted) {
              _showSeenByDialog(widget.parentContext, widget.store, msg);
            }
          }),
        ),
      if (!msg.isOut && msg.msgId > 0 && msg.peerId != 0 && !msg.isDeletedLocally)
        _MenuActionSpec(
          icon: 'check_double',
          label: 'Read Message',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(
            () => widget.store.markReadUpTo(msg.peerId, msg.msgId),
          ),
        ),
      if (hasPackInfo)
        _MenuActionSpec(
          icon: 'sticker',
          label: 'View Sticker Pack',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(() {
            if (widget.parentContext.mounted) {
              showStickerPackPreviewModal(
                widget.parentContext,
                widget.store,
                setId: msg.stickerSetId,
                accessHash: msg.stickerSetAccessHash,
                shortName: msg.stickerSetShortName,
              );
            }
          }),
        ),
      if (stickerDocId != 0)
        _MenuActionSpec(
          icon: 'star',
          label: isStickerFaved ? 'Remove from Favorites' : 'Add to Favorites',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(
            () => widget.store.toggleFavedSticker(stickerDocId, !isStickerFaved),
          ),
        ),
      if (!grouped)
        _MenuActionSpec(
          icon: 'reply',
          label: 'Reply',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onReply),
        ),
      if (widget.onQuote != null)
        _MenuActionSpec(
          icon: 'mini_quote',
          label: 'Quote',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onQuote),
        ),
      if (!grouped && (widget.hasText || widget.hasSelection))
        _MenuActionSpec(
          icon: 'copy',
          label: widget.hasSelection ? 'Copy Selected' : 'Copy Text',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onCopy),
        ),
      if (widget.onCopyImage != null)
        _MenuActionSpec(
          icon: 'photo',
          label: 'Copy Image',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onCopyImage),
        ),
      if (!grouped && widget.onCopyLink != null)
        _MenuActionSpec(
          icon: 'link',
          label: 'Copy Message Link',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onCopyLink),
        ),
      if (!grouped && widget.onForward != null)
        _MenuActionSpec(
          icon: 'forward',
          label: 'Forward',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onForward),
        ),
      if (widget.onPin != null)
        _MenuActionSpec(
          icon: widget.isPinned ? 'unpin' : 'pin',
          label: widget.isPinned ? 'Unpin' : 'Pin',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onPin),
        ),
      if (widget.onEdit != null)
        _MenuActionSpec(
          icon: 'edit',
          label: 'Edit',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onEdit),
        ),
      if (widget.onEditHistory != null)
        _MenuActionSpec(
          icon: 'history',
          label: 'Edit History',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onEditHistory),
        ),
      if (widget.onTranslate != null)
        _MenuActionSpec(
          icon: 'translate',
          label: 'Translate',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onTranslate),
        ),
      if (isGif)
        _MenuActionSpec(
          icon: 'gif',
          label: isGifSaved ? 'Remove GIF' : 'Save GIF',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(
            () => widget.store.saveGif(msg.docId, !isGifSaved),
          ),
        ),
      if (widget.onSaveToDownloads != null)
        _MenuActionSpec(
          icon: 'download',
          label: 'Save to Downloads',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onSaveToDownloads),
        ),
      if (canSaveAs)
        _MenuActionSpec(
          icon: 'save',
          label: 'Save As...',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(
            () => _saveMediaAsWithPicker(widget.store, msg),
          ),
        ),
      if (widget.onSelect != null)
        _MenuActionSpec(
          icon: 'check',
          label: 'Select',
          color: p.textPrimary,
          hoverColor: p.hoverRow,
          onTap: () => _closeAndRun(widget.onSelect),
        ),
      _MenuActionSpec(
        icon: 'info',
        label: 'Message Details',
        color: p.textPrimary,
        hoverColor: p.hoverRow,
        onTap: () => _closeAndRun(widget.onDetails),
      ),
      if (widget.onReport != null)
        _MenuActionSpec(
          icon: 'stop_hand',
          label: 'Report',
          color: p.danger,
          hoverColor: p.danger.withValues(alpha: 0.12),
          onTap: () => _closeAndRun(widget.onReport),
        ),
    ];
  }

  List<_MenuActionSpec> _buildDestructiveSpecs() {
    final p = widget.palette;
    return <_MenuActionSpec>[
      _MenuActionSpec(
        icon: 'delete',
        label: 'Delete',
        color: p.danger,
        hoverColor: p.danger.withValues(alpha: 0.12),
        onTap: () => _closeAndRun(widget.onDelete),
      ),
    ];
  }

  _CustomEmojiSetSummary _resolveCustomEmojiSets() {
    final uniqueDocIds = <int>{};
    for (final e in widget.message.entities) {
      if (e.type != 'custom_emoji') continue;
      final docId = parseUint64Id(e.data);
      if (docId != 0) uniqueDocIds.add(docId);
    }
    if (uniqueDocIds.isEmpty) {
      return const _CustomEmojiSetSummary(
        docIds: <int>[],
        matchedSets: <_EmojiSetRef>[],
      );
    }
    final bySetKey = <String, _EmojiSetRef>{};
    for (final s in widget.store.customEmojiSets) {
      for (final item in s.items) {
        if (!uniqueDocIds.contains(item.docId)) continue;
        final key = s.id != 0 ? 'id:${s.id}' : 'sn:${s.shortName}';
        bySetKey.putIfAbsent(
          key,
          () => _EmojiSetRef(
            id: s.id,
            accessHash: s.accessHash,
            shortName: s.shortName,
            title: s.title,
          ),
        );
        break;
      }
    }
    for (final s in widget.store.stickerSets) {
      if (!s.isEmoji) continue;
      for (final st in s.stickers) {
        if (!uniqueDocIds.contains(st.docId)) continue;
        final key = s.id != 0 ? 'id:${s.id}' : 'sn:${s.shortName}';
        bySetKey.putIfAbsent(
          key,
          () => _EmojiSetRef(
            id: s.id,
            accessHash: s.accessHash,
            shortName: s.shortName,
            title: s.title,
          ),
        );
        break;
      }
    }
    return _CustomEmojiSetSummary(
      docIds: uniqueDocIds.toList(growable: false),
      matchedSets: bySetKey.values.toList(growable: false),
    );
  }

  void _openCustomEmojiSets(_CustomEmojiSetSummary info) {
    if (info.matchedSets.isEmpty) {
      if (widget.store.customEmojiSets.isEmpty) {
        widget.store.loadStickers();
        widget.store.showToast('Loading emoji sets…');
      } else {
        widget.store.showToast('Emoji set preview unavailable');
      }
      return;
    }
    if (info.matchedSets.length == 1) {
      if (!widget.parentContext.mounted) {
        return;
      }
      final s = info.matchedSets.first;
      showStickerPackPreviewModal(
        widget.parentContext,
        widget.store,
        setId: s.id,
        accessHash: s.accessHash,
        shortName: s.shortName,
      );
      return;
    }
    if (!widget.parentContext.mounted) {
      return;
    }
    final p = widget.palette;
    final cfg = widget.store.config;
    showExteraDialog<void>(
      context: widget.parentContext,
      barrierColor: Colors.black54,
      builder: (dlgCtx) => ExteraDialogShell(
        palette: p,
        config: cfg,
        title: 'Emoji Sets (${info.matchedSets.length})',
        width: 340,
        maxHeight: 380,
        fontFamily: widget.fontFamily,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
          child: ExteraSectionCard(
            palette: p,
            margin: EdgeInsets.zero,
            radius: cfg.sectionRadius,
            dividerIndent: 48,
            children: <Widget>[
              for (final s in info.matchedSets)
                ExteraSettingsRow(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  icon: 'emoji_custom',
                  iconColor: p.accent,
                  title: s.title.isNotEmpty ? s.title : s.shortName,
                  onTap: () {
                    if (dlgCtx.mounted) {
                      Navigator.of(dlgCtx).pop();
                    }
                    if (widget.parentContext.mounted) {
                      showStickerPackPreviewModal(
                        widget.parentContext,
                        widget.store,
                        setId: s.id,
                        accessHash: s.accessHash,
                        shortName: s.shortName,
                      );
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  CurrencyMatch? _resolvePrimaryCurrencyMatch() {
    if (!widget.store.config.inlineCurrencyEnabled ||
        widget.message.text.isEmpty) {
      return null;
    }
    final tonUsd = widget.store.walletState.tonUsdRate;
    CurrencyConverterService.instance.ensureFresh(
      tonUsd: tonUsd > 0 ? tonUsd : null,
    );
    final targetCurr = CurrencyConverterService.instance.resolveTargetCurrency(
      widget.store.config,
      selfPhone: widget.store.session.selfPhone,
    );
    final matches = CurrencyConverterService.instance.findMatchesInText(
      widget.message.text,
      targetCurrency: targetCurr,
    );
    return matches.isNotEmpty ? matches.first : null;
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final primarySpecs = _buildPrimarySpecs();
    final destructiveSpecs = _buildDestructiveSpecs();
    final totalItems = primarySpecs.length + destructiveSpecs.length;
    final hasReactionsSummary = widget.message.reactions.isNotEmpty &&
        widget.message.msgId > 0 &&
        widget.message.canViewReactions;
    final currencyMatch = _resolvePrimaryCurrencyMatch();
    final customEmojiInfo = _resolveCustomEmojiSets();
    final rawMenuHeight = (totalItems * _rowHeight) +
        21.0 +
        (widget.groupMenu ? 53.0 : 0.0) +
        (hasReactionsSummary ? 44.0 : 0.0) +
        (currencyMatch != null ? 44.0 : 0.0) +
        (customEmojiInfo.docIds.isNotEmpty ? 50.0 : 0.0);
    final maxPopupHeight = math.max(180.0, screen.height - (_margin * 2));
    final animationsEnabled = ExteraMotion.animationsEnabled(context);
    final curve = ExteraMotion.curve(context, smooth: true);
    final reactionOpacityAnim = CurvedAnimation(
      parent: _entryController,
      curve: Interval(
        0.0,
        0.55,
        curve: animationsEnabled ? Curves.easeOutCubic : Curves.linear,
      ),
    );
    final reactionAnim = CurvedAnimation(
      parent: _entryController,
      curve: Interval(
        0.0,
        0.78,
        curve: animationsEnabled ? ExteraSprings.bouncy : Curves.linear,
      ),
    );
    final menuOpacityAnim = CurvedAnimation(
      parent: _entryController,
      curve: Interval(
        0.0,
        0.55,
        curve: animationsEnabled ? Curves.easeOutCubic : Curves.linear,
      ),
    );
    final menuAnim = CurvedAnimation(
      parent: _entryController,
      curve: Interval(
        0.0,
        0.80,
        curve: animationsEnabled ? ExteraSprings.snappy : Curves.linear,
      ),
    );
    final fitsRight =
        widget.globalPosition.dx + _menuWidth + _margin <= screen.width;
    final popupLeft = (fitsRight
        ? widget.globalPosition.dx.clamp(
            _margin,
            math.max(_margin, screen.width - _menuWidth - _margin),
          )
        : (widget.globalPosition.dx - _menuWidth).clamp(
            _margin,
            math.max(_margin, screen.width - _menuWidth - _margin),
          )).toDouble();

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(widget.dialogContext).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(widget.dialogContext).pop(),
                onSecondaryTap: () => Navigator.of(widget.dialogContext).pop(),
                child: widget.isElevated
                    ? const ColoredBox(color: Color(0x33000000))
                    : const SizedBox.expand(),
              ),
            ),
            ListenableBuilder(
              listenable: widget.store,
              builder: (_, __) {
                final avail =
                    widget.store.availableReactionsFor(widget.message.peerId);
                final canPaid = _canShowPaidReaction(avail);
                final allItems = _resolveOrderedReactions(avail);
                final showCapsule = widget.message.msgId > 0 &&
                    !widget.message.isService &&
                    widget.onReact != null &&
                    (allItems.isNotEmpty || canPaid);
                final quickLimit = canPaid ? 5 : 6;
                final canExpand = allItems.length > quickLimit;
                final reactionAreaHeight = showCapsule
                    ? (_reactionsExpanded && canExpand
                        ? _expandedHeightForCount(allItems.length)
                        : _capsuleHeight)
                    : 0.0;
                final gap = showCapsule ? _capsuleGap : 0.0;
                final maxMenuHeight = math.max(
                  120.0,
                  maxPopupHeight - reactionAreaHeight - gap,
                );
                final menuHeight = math.min(rawMenuHeight, maxMenuHeight);
                final popupHeight = reactionAreaHeight + gap + menuHeight;
                final fitsBelow = widget.globalPosition.dy +
                        popupHeight +
                        _margin <=
                    screen.height;
                final popupTop = (fitsBelow
                    ? widget.globalPosition.dy.clamp(
                        _margin,
                        math.max(_margin, screen.height - popupHeight - _margin),
                      )
                    : (widget.globalPosition.dy - popupHeight).clamp(
                        _margin,
                        math.max(_margin, screen.height - popupHeight - _margin),
                      )).toDouble();
                final relX =
                    ((widget.globalPosition.dx - popupLeft) / _menuWidth * 2.0 -
                            1.0)
                        .clamp(-1.0, 1.0);
                final menuTop = popupTop + reactionAreaHeight + gap;
                final relY = ((widget.globalPosition.dy - menuTop) /
                            math.max(1.0, menuHeight) *
                            2.0 -
                        1.0)
                    .clamp(-1.0, 1.0);
                final Alignment menuOriginAlignment = Alignment(relX, relY);

                final reactionCapsule = FadeTransition(
                  opacity: reactionOpacityAnim,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.84, end: 1.0)
                        .animate(reactionAnim),
                    alignment: widget.message.isOut
                        ? Alignment.bottomRight
                        : Alignment.bottomLeft,
                    child: _buildReactionCapsule(
                      allItems: allItems,
                      canPaid: canPaid,
                    ),
                  ),
                );
                final menuCard = FadeTransition(
                  opacity: menuOpacityAnim,
                  child: ScaleTransition(
                    scale:
                        Tween<double>(begin: 0.88, end: 1.0).animate(menuAnim),
                    alignment: menuOriginAlignment,
                    child: _buildMenuCard(
                      primarySpecs,
                      destructiveSpecs,
                      curve,
                      maxMenuHeight,
                    ),
                  ),
                );

                return Positioned(
                  left: popupLeft,
                  top: popupTop,
                  width: _menuWidth,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (showCapsule) ...<Widget>[
                        reactionCapsule,
                        const SizedBox(height: _capsuleGap),
                      ],
                      menuCard,
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
