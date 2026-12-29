part of '../message_context_menu.dart';

extension _MessageContextMenuOverlaySections on _MessageContextMenuOverlayState {
  String _reactionKey(ReactionOptionItem r) {
    return r.customId != 0
        ? 'c:${r.customId}'
        : normalizeAppleEmojiKey(r.emoji);
  }

  List<ReactionOptionItem> _resolveOrderedReactions(
    AvailableReactionsState avail,
  ) {
    if (avail.loaded && avail.allowedType == 'none') {
      return const <ReactionOptionItem>[];
    }
    final merged = <ReactionOptionItem>[];
    final seen = <String>{};
    void addItem(ReactionOptionItem item) {
      if (item.customId == 0 && item.emoji.isEmpty) {
        return;
      }
      if (seen.add(_reactionKey(item))) {
        merged.add(item);
      }
    }

    if (avail.defaultReactionCustomId != 0 ||
        avail.defaultReaction.isNotEmpty) {
      addItem(
        ReactionOptionItem(
          emoji: avail.defaultReaction,
          customId: avail.defaultReactionCustomId,
        ),
      );
    }
    for (final item in <ReactionOptionItem>[
      ...avail.top,
      ...avail.recent,
      ...avail.all,
    ]) {
      addItem(item);
    }
    if (!avail.loaded && merged.isEmpty) {
      for (final e in _kQuickReactions) {
        addItem(ReactionOptionItem(emoji: e));
      }
    }
    return merged;
  }

  bool _canShowPaidReaction(AvailableReactionsState avail) {
    if (widget.message.msgId <= 0 ||
        widget.message.isService ||
        !avail.loaded ||
        !avail.paidEnabled) {
      return false;
    }
    final info = widget.store.peerInfo;
    if (info != null &&
        info.peerId == widget.message.peerId &&
        info.peerKind != 'channel') {
      return false;
    }
    return true;
  }

  double _expandedHeightForCount(int itemCount) {
    final rows = math.max(1, (itemCount / 6).ceil());
    return (rows * 44.0 + 44.0)
        .clamp(96.0, _MessageContextMenuOverlayState._expandedGridHeight)
        .toDouble();
  }

  Widget _buildReactionCapsule({
    required List<ReactionOptionItem> allItems,
    required bool canPaid,
  }) {
    final p = widget.palette;
    final curve = Material3Tokens.curveFor(widget.transitionMode);
    final duration = Material3Tokens.durationFor(
      widget.transitionMode,
      springMs: 180,
      standardMs: 120,
    );
    final chosenEmojis = widget.message.reactions
        .where((r) => r.chosen && r.customId == 0 && r.emoji.isNotEmpty)
        .map((r) => normalizeAppleEmojiKey(r.emoji))
        .toSet();
    final chosenCustomIds = widget.message.reactions
        .where((r) => r.chosen && r.customId != 0)
        .map((r) => r.customId)
        .toSet();

    bool isChosen(ReactionOptionItem item) {
      if (item.customId != 0) {
        return chosenCustomIds.contains(item.customId);
      }
      return chosenEmojis.contains(normalizeAppleEmojiKey(item.emoji));
    }

    void sendReaction(ReactionOptionItem item) {
      final token =
          item.customId != 0 ? 'custom:${item.customId}' : item.emoji;
      _closeAndRun(() => widget.onReact?.call(token));
    }

    final quickLimit = canPaid ? 5 : 6;
    final quickItems = allItems.take(quickLimit).toList(growable: false);
    final canExpand = allItems.length > quickItems.length;

    if (_reactionsExpanded && canExpand) {
      final gridHeight = _expandedHeightForCount(allItems.length);
      return GlassSurface(
        palette: p,
        baseColor: p.elevatedBg,
        surfaceStyle: _effectiveSurfaceStyle,
        outlineStyle: _effectiveOutlineStyle,
        borderRadius: BorderRadius.circular(20),
        height: gridHeight,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        shadows: <BoxShadow>[
          BoxShadow(
            color:
                p.isDark ? const Color(0x46000000) : const Color(0x26000000),
            blurRadius: 22,
            offset: const Offset(0, 6),
          ),
        ],
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Reactions',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.0,
                      fontWeight: FontWeight.w600,
                      fontFamily: widget.fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _setState(() => _reactionsExpanded = false),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: p.hoverRow,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: SolarIcon(
                        'close',
                        size: 13,
                        color: p.iconSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Expanded(
              child: GridView.builder(
                padding: EdgeInsets.zero,
                itemCount: allItems.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 6,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                ),
                itemBuilder: (context, idx) {
                  final item = allItems[idx];
                  return _QuickReactionButton(
                    store: widget.store,
                    item: item,
                    selected: isChosen(item),
                    accentSoft: p.accentSoft,
                    hoverColor: p.hoverRow,
                    duration: duration,
                    curve: curve,
                    onTap: () => sendReaction(item),
                  );
                },
              ),
            ),
          ],
        ),
      );
    }

    return GlassSurface(
      palette: p,
      baseColor: p.elevatedBg,
      surfaceStyle: _effectiveSurfaceStyle,
      outlineStyle: _effectiveOutlineStyle,
      borderRadius: BorderRadius.circular(_MessageContextMenuOverlayState._capsuleHeight / 2),
      height: _MessageContextMenuOverlayState._capsuleHeight,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      shadows: <BoxShadow>[
        BoxShadow(
          color: p.isDark ? const Color(0x42000000) : const Color(0x24000000),
          blurRadius: 20,
          offset: const Offset(0, 6),
        ),
      ],
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          for (final item in quickItems)
            _QuickReactionButton(
              store: widget.store,
              item: item,
              selected: isChosen(item),
              accentSoft: p.accentSoft,
              hoverColor: p.hoverRow,
              duration: duration,
              curve: curve,
              onTap: () => sendReaction(item),
            ),
          if (canPaid)
            _StarReactionButton(
              palette: p,
              active: widget.message.myPaidReactions > 0,
              onTap: () => _closeAndRun(
                () => PaidReactionSheet.show(
                  widget.parentContext,
                  widget.store,
                  widget.message,
                ),
              ),
            ),
          if (canExpand)
            _ExpandReactionsButton(
              palette: p,
              onTap: () => _setState(() => _reactionsExpanded = true),
            ),
        ],
      ),
    );
  }

  Widget _buildMenuCard(
    List<_MenuActionSpec> primarySpecs,
    List<_MenuActionSpec> destructiveSpecs,
    Curve curve,
    double maxHeight,
  ) {
    final p = widget.palette;
    final radius = widget.menuStyle == MessageMenuStyle.glass ? 22.0 : 16.0;
    final totalCount = primarySpecs.length + destructiveSpecs.length;
    final currencyMatch = _resolvePrimaryCurrencyMatch();
    final customEmojiInfo = _resolveCustomEmojiSets();

    return GlassSurface(
      palette: p,
      baseColor: p.elevatedBg,
      surfaceStyle: _effectiveSurfaceStyle,
      outlineStyle: _effectiveOutlineStyle,
      borderRadius: BorderRadius.circular(radius),
      padding: const EdgeInsets.symmetric(vertical: 6),
      shadows: <BoxShadow>[
        BoxShadow(
          color: p.isDark ? const Color(0x46000000) : const Color(0x26000000),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (currencyMatch != null) ...<Widget>[
                _MenuCurrencyConversionRow(
                  palette: p,
                  match: currencyMatch,
                  fontFamily: widget.fontFamily,
                  onTap: () => _closeAndRun(() {
                    final copyVal = currencyMatch.formattedResult
                        .replaceFirst(RegExp(r'^≈\s*'), '')
                        .trim();
                    Clipboard.setData(ClipboardData(text: copyVal));
                    widget.store.showToast('Copied $copyVal');
                  }),
                ),
                Container(
                  height: 0.75,
                  margin: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                  color: p.divider.withValues(alpha: p.isDark ? 0.30 : 0.52),
                ),
              ],
              if (widget.message.reactions.isNotEmpty &&
                  widget.message.msgId > 0 &&
                  widget.message.canViewReactions) ...<Widget>[
                _MenuReactionsSummaryRow(
                  palette: p,
                  store: widget.store,
                  message: widget.message,
                  fontFamily: widget.fontFamily,
                  onTap: () => _closeAndRun(
                    () => showMessageReactionsModal(
                      widget.parentContext,
                      widget.store,
                      widget.message,
                    ),
                  ),
                ),
                Container(
                  height: 0.75,
                  margin: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                  color: p.divider.withValues(alpha: p.isDark ? 0.30 : 0.52),
                ),
              ],
              for (var i = 0; i < primarySpecs.length; i++)
                _CascadeMenuItem(
                  controller: _entryController,
                  index: i,
                  totalCount: totalCount,
                  curve: curve,
                  child: _MenuActionRow(
                    icon: primarySpecs[i].icon,
                    label: primarySpecs[i].label,
                    color: primarySpecs[i].color,
                    hoverColor: primarySpecs[i].hoverColor,
                    fontFamily: widget.fontFamily,
                    onTap: primarySpecs[i].onTap,
                  ),
                ),
              if (primarySpecs.isNotEmpty &&
                  destructiveSpecs.isNotEmpty)
                Container(
                  height: 0.75,
                  margin: const EdgeInsets.fromLTRB(44, 4, 12, 4),
                  color: p.divider.withValues(alpha: p.isDark ? 0.30 : 0.52),
                ),
              for (var j = 0; j < destructiveSpecs.length; j++)
                _CascadeMenuItem(
                  controller: _entryController,
                  index: primarySpecs.length + j,
                  totalCount: totalCount,
                  curve: curve,
                  child: _MenuActionRow(
                    icon: destructiveSpecs[j].icon,
                    label: destructiveSpecs[j].label,
                    color: destructiveSpecs[j].color,
                    hoverColor: destructiveSpecs[j].hoverColor,
                    fontFamily: widget.fontFamily,
                    onTap: destructiveSpecs[j].onTap,
                  ),
                ),
              if (widget.groupMenu) ...<Widget>[
                Container(
                  height: 0.75,
                  margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  color: p.divider.withValues(alpha: p.isDark ? 0.30 : 0.52),
                ),
                Container(
                  margin: const EdgeInsets.fromLTRB(8, 2, 8, 2),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: p.hoverRow.withValues(alpha: p.isDark ? 0.45 : 0.60),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: <Widget>[
                      _QuickIconButton(
                        icon: 'reply',
                        tooltip: 'Reply',
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onReply),
                      ),
                      _QuickIconButton(
                        icon: 'copy',
                        tooltip: widget.hasSelection ? 'Copy Selected' : 'Copy',
                        enabled: widget.hasText || widget.hasSelection,
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onCopy),
                      ),
                      _QuickIconButton(
                        icon: 'link',
                        tooltip: 'Copy Link',
                        enabled: widget.onCopyLink != null,
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onCopyLink),
                      ),
                      _QuickIconButton(
                        icon: 'forward',
                        tooltip: 'Forward',
                        enabled: widget.onForward != null,
                        color: p.textPrimary,
                        hoverColor: p.hoverRow,
                        onTap: () => _closeAndRun(widget.onForward),
                      ),
                    ],
                  ),
                ),
              ],
              if (customEmojiInfo.docIds.isNotEmpty) ...<Widget>[
                Container(
                  height: 0.75,
                  margin: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                  color: p.divider.withValues(alpha: p.isDark ? 0.30 : 0.52),
                ),
                _CustomEmojiSetsFooter(
                  palette: p,
                  fontFamily: widget.fontFamily,
                  setCount: customEmojiInfo.matchedSets.isNotEmpty
                      ? customEmojiInfo.matchedSets.length
                      : 1,
                  onTap: () => _closeAndRun(
                    () => _openCustomEmojiSets(customEmojiInfo),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
