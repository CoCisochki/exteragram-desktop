part of '../emoji_status_picker.dart';

extension _EmojiStatusTabs on _EmojiStatusPickerOverlayState {
  Widget _buildTopTabStrip(
    BuildContext context, {
    required ExteraPalette p,
    required String? ff,
    required List<EmojiStatusEntryItem> collectibles,
    required List<CustomEmojiSetItem> sets,
    required bool animateEmojis,
  }) {
    final pillFill = p.isDark
        ? Colors.white.withValues(alpha: 0.13)
        : Colors.black.withValues(alpha: 0.08);
    return Container(
      height: 44,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: p.divider.withValues(alpha: 0.35),
            width: 0.7,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          _TabStripButton(
            selected: _activeTab == _EmojiStatusPickerOverlayState._tabRecent,
            pillColor: pillFill,
            tooltip: 'Recent & Default',
            onTap: () => _jumpToSection(_EmojiStatusPickerOverlayState._tabRecent),
            child: SolarIcon(
              'emoji_recent',
              size: 18,
              color: _activeTab == _EmojiStatusPickerOverlayState._tabRecent ? p.textPrimary : p.iconSecondary,
            ),
          ),
          if (collectibles.isNotEmpty) ...<Widget>[
            const SizedBox(width: 2),
            _TabStripButton(
              selected: _activeTab == _EmojiStatusPickerOverlayState._tabCollectibles,
              pillColor: pillFill,
              tooltip: 'Collectibles',
              onTap: () => _jumpToSection(_EmojiStatusPickerOverlayState._tabCollectibles),
              child: SvgPicture.string(
                _kGemDiamondSvg,
                width: 18,
                height: 18,
                colorFilter: ColorFilter.mode(
                  _activeTab == _EmojiStatusPickerOverlayState._tabCollectibles
                      ? p.textPrimary
                      : p.iconSecondary,
                  BlendMode.srcIn,
                ),
              ),
            ),
          ],
          Container(
            width: 1,
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: p.divider.withValues(alpha: 0.45),
          ),
          Expanded(
            child: ListView.separated(
              controller: _tabsCtrl,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: sets.length,
              separatorBuilder: (_, __) => const SizedBox(width: 2),
              itemBuilder: (_, idx) {
                final s = sets[idx];
                final sectionId = 'set:${s.id}';
                final thumbDocId = s.thumbDocId != 0
                    ? s.thumbDocId
                    : (s.items.isNotEmpty ? s.items.first.docId : 0);
                final firstColored = s.items.isNotEmpty && s.items.first.isColored;
                return _TabStripButton(
                  selected: _activeTab == sectionId,
                  pillColor: pillFill,
                  tooltip: s.title,
                  onTap: () => _jumpToSection(sectionId),
                  child: Opacity(
                    opacity: s.isInstalled ? 1.0 : 0.62,
                    child: AnimatedCustomEmoji(
                      store: widget.store,
                      docId: thumbDocId,
                      size: 21,
                      animate: animateEmojis,
                      color: firstColored ? p.accent : null,
                      fallbackEmoji:
                          s.items.isNotEmpty ? s.items.first.emoji : '',
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 4),
          _TabStripButton(
            selected: false,
            pillColor: pillFill,
            tooltip: 'Emoji Packs Settings',
            onTap: () {
              final nav = Navigator.of(context);
              final hostCtx = nav.context;
              nav.pop();
              showExteraSettingsModal(
                hostCtx,
                widget.store,
                initialPage: 'stickers',
              );
            },
            child: SolarIcon(
              'settings',
              size: 18,
              color: p.accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchPill(
    BuildContext context, {
    required ExteraPalette p,
    required String? ff,
    required List<EmojiStatusGroupItem> groups,
  }) {
    final pillBg = p.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
    final showGroupStrip = _query.trim().isEmpty && groups.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: pillBg,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: <Widget>[
            SolarIcon('search', size: 16, color: p.iconSecondary),
            const SizedBox(width: 7),
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                onChanged: _onQueryChanged,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.0,
                  fontFamily: ff,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  hintText: 'Search',
                  hintStyle: TextStyle(
                    color: p.textMuted,
                    fontSize: 13.0,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ),
            if (showGroupStrip)
              SizedBox(
                width: math.min(160.0, groups.length * 30.0),
                height: 28,
                child: Builder(
                  builder: (_) {
                    final strip = ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: groups.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 2),
                      itemBuilder: (_, idx) {
                        final g = groups[idx];
                        final active = _selectedGroupIdx == idx;
                        final chipColor = active ? p.accent : p.iconSecondary;
                        return Tooltip(
                          message:
                              g.emoticons.isNotEmpty ? g.emoticons.first : '',
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _toggleGroup(idx, groups),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: active
                                      ? p.accentSoft
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: AnimatedCustomEmoji(
                                  store: widget.store,
                                  docId: g.iconDocId,
                                  size: 18,
                                  animate: true,
                                  color: chipColor,
                                  fallbackEmoji: g.emoticons.isNotEmpty
                                      ? g.emoticons.first
                                      : '',
                                  fallbackStyle: TextStyle(
                                    color: chipColor,
                                    fontFamilyFallback:
                                        ExteraTypography.fallbackChain,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                    if (groups.length * 30.0 <= 160.0) {
                      return strip;
                    }
                    return ShaderMask(
                      shaderCallback: (b) => const LinearGradient(
                        colors: <Color>[
                          Colors.white,
                          Colors.white,
                          Colors.transparent,
                        ],
                        stops: <double>[0.0, 0.82, 1.0],
                      ).createShader(b),
                      blendMode: BlendMode.dstIn,
                      child: strip,
                    );
                  },
                ),
              ),
            if (_isSearching) ...<Widget>[
              const SizedBox(width: 4),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _clearSearch,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: p.isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : Colors.black.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: SolarIcon('close', size: 12, color: p.textSecondary),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTimerHintRow(
    BuildContext context, {
    required ExteraPalette p,
    required String? ff,
    required bool hasExpiry,
    required int activeUntil,
  }) {
    return SizedBox(
      height: 22,
      child: Center(
        child: hasExpiry
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'Expires ${_formatExpiry(activeUntil)}',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 11.8,
                      fontFamily: ff,
                    ),
                  ),
                  const SizedBox(width: 6),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _clearStatus,
                      child: Text(
                        'Clear',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11.8,
                          fontWeight: FontWeight.w600,
                          fontFamily: ff,
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : Text(
                'Right-click or hold an emoji to set a timer',
                style: TextStyle(
                  color: p.textMuted,
                  fontSize: 11.8,
                  fontFamily: ff,
                ),
              ),
      ),
    );
  }
}

class _TabStripButton extends StatefulWidget {
  const _TabStripButton({
    required this.selected,
    required this.pillColor,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final Color pillColor;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_TabStripButton> createState() => _TabStripButtonState();
}

class _TabStripButtonState extends State<_TabStripButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: widget.selected
                  ? widget.pillColor
                  : (_hovered
                      ? widget.pillColor.withValues(alpha: 0.48)
                      : Colors.transparent),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
