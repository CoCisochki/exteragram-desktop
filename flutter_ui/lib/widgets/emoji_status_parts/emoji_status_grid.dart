part of '../emoji_status_picker.dart';

extension _EmojiStatusGrid on _EmojiStatusPickerOverlayState {
  List<EmojiStatusEntryItem> _buildCollectiblesList(
    EmojiStatusesData statuses,
  ) {
    final merged = <EmojiStatusEntryItem>[];
    final seenCols = <int>{};
    final seenDocs = <int>{};
    for (final c in statuses.collectibles) {
      if (c.docId == 0 && c.collectibleId == 0) {
        continue;
      }
      if (c.collectibleId != 0 && !seenCols.add(c.collectibleId)) {
        continue;
      }
      if (c.docId != 0) {
        seenDocs.add(c.docId);
      }
      merged.add(c);
    }
    for (final g in widget.store.starGiftsFor(widget.peerId)) {
      if (!g.isUnique || g.refunded || g.docId == 0) {
        continue;
      }
      final cid = g.uniqueId != 0 ? g.uniqueId : g.id;
      if (cid != 0 && seenCols.contains(cid)) {
        continue;
      }
      if (seenDocs.contains(g.docId)) {
        continue;
      }
      if (cid != 0) {
        seenCols.add(cid);
      }
      seenDocs.add(g.docId);
      merged.add(
        EmojiStatusEntryItem(
          docId: g.docId,
          collectibleId: cid,
          title: g.num > 0 ? '${g.title} #${g.num}' : g.title,
          slug: g.slug,
          patternDocId: g.patternDocId,
          centerColor:
              g.backdropCenter != 0 ? g.backdropCenter : g.backdropCenterColor,
          edgeColor:
              g.backdropEdge != 0 ? g.backdropEdge : g.backdropEdgeColor,
          patternColor: g.backdropPattern,
          textColor: g.backdropText,
        ),
      );
    }
    return merged;
  }

  List<EmojiStatusEntryItem> _buildRecentSection(
    EmojiStatusesData statuses,
    List<CustomEmojiSetItem> sets,
  ) {
    final result = <EmojiStatusEntryItem>[];
    final seenDoc = <int>{};
    final seenCol = <int>{};

    void addItem(EmojiStatusEntryItem item) {
      if (item.docId == 0 && item.collectibleId == 0) {
        return;
      }
      if (item.collectibleId != 0) {
        if (!seenCol.add(item.collectibleId)) {
          return;
        }
      } else if (!seenDoc.add(item.docId)) {
        return;
      }
      result.add(item);
    }

    for (final c in statuses.colored) {
      addItem(
        EmojiStatusEntryItem(
          docId: c.docId,
          emoji: c.emoji,
          isColored: true,
        ),
      );
    }
    for (final r in statuses.recent) {
      addItem(r);
    }
    for (final d in statuses.defaultList) {
      addItem(d);
    }
    if (result.length <= statuses.colored.length) {
      for (final id in widget.store.config.recentCustomEmojis) {
        if (id != 0) {
          addItem(EmojiStatusEntryItem(docId: id));
        }
      }
      for (final s in sets.take(3)) {
        for (final it in s.items.take(16)) {
          addItem(
            EmojiStatusEntryItem(
              docId: it.docId,
              emoji: it.emoji,
              isColored: it.isColored,
            ),
          );
        }
      }
    }
    return result;
  }

  List<EmojiStatusEntryItem> _buildLocalAndCloudSearch(
    EmojiStatusesData statuses,
    List<EmojiStatusEntryItem> collectibles,
    List<CustomEmojiSetItem> sets,
  ) {
    final q = _query.trim().toLowerCase();
    final activeGroups = statuses.groups;
    final grp = (_selectedGroupIdx != null &&
            _selectedGroupIdx! >= 0 &&
            _selectedGroupIdx! < activeGroups.length)
        ? activeGroups[_selectedGroupIdx!]
        : null;
    final emoticonSet = grp != null ? grp.emoticons.toSet() : const <String>{};

    bool matchesEmoji(String emoji) {
      if (emoticonSet.isNotEmpty && !emoticonSet.contains(emoji)) {
        return false;
      }
      if (q.isNotEmpty && !emoji.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }

    final merged = <EmojiStatusEntryItem>[];
    final seenDoc = <int>{};
    final seenCol = <int>{};

    void push(EmojiStatusEntryItem item) {
      if (item.docId == 0 && item.collectibleId == 0) {
        return;
      }
      if (item.collectibleId != 0) {
        if (!seenCol.add(item.collectibleId)) {
          return;
        }
      } else if (!seenDoc.add(item.docId)) {
        return;
      }
      merged.add(item);
    }

    for (final c in collectibles) {
      final hitText = q.isEmpty ||
          c.title.toLowerCase().contains(q) ||
          c.slug.toLowerCase().contains(q);
      if (emoticonSet.isEmpty && hitText) {
        push(c);
      }
    }
    for (final e in widget.store.emojiStatusSearchResults) {
      push(e);
    }
    for (final e in statuses.colored) {
      if (matchesEmoji(e.emoji)) {
        push(
          EmojiStatusEntryItem(
            docId: e.docId,
            emoji: e.emoji,
            isColored: true,
          ),
        );
      }
    }
    for (final e in <EmojiStatusEntryItem>[
      ...statuses.recent,
      ...statuses.defaultList,
    ]) {
      if (matchesEmoji(e.emoji)) {
        push(e);
      }
    }
    for (final s in sets) {
      final setHit = q.isNotEmpty &&
          emoticonSet.isEmpty &&
          (s.title.toLowerCase().contains(q) ||
              s.shortName.toLowerCase().contains(q));
      for (final it in s.items) {
        if (setHit || matchesEmoji(it.emoji)) {
          push(
            EmojiStatusEntryItem(
              docId: it.docId,
              emoji: it.emoji,
              isColored: it.isColored,
            ),
          );
        }
      }
    }
    return merged;
  }

  Widget _buildSearchGrid(
    BuildContext context, {
    required ExteraPalette p,
    required String? ff,
    required EmojiStatusesData statuses,
    required List<EmojiStatusEntryItem> collectibles,
    required List<CustomEmojiSetItem> sets,
    required bool animateEmojis,
  }) {
    final results = _buildLocalAndCloudSearch(statuses, collectibles, sets);
    if (results.isEmpty && widget.store.emojiStatusSearchLoading) {
      return Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.0,
            valueColor: AlwaysStoppedAnimation<Color>(p.accent),
          ),
        ),
      );
    }
    if (results.isEmpty) {
      return Center(
        child: Text(
          'No emoji statuses found',
          style: TextStyle(
            color: p.textMuted,
            fontSize: 12.6,
            fontFamily: ff,
          ),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 8,
        crossAxisSpacing: 3,
        mainAxisSpacing: 3,
      ),
      itemCount: results.length,
      itemBuilder: (_, idx) => _buildEmojiCell(
        results[idx],
        p: p,
        animateEmojis: animateEmojis,
      ),
    );
  }

  Widget _buildBrowseSlivers(
    BuildContext context, {
    required ExteraPalette p,
    required String? ff,
    required List<EmojiStatusEntryItem> recentItems,
    required List<EmojiStatusEntryItem> collectibles,
    required List<CustomEmojiSetItem> sets,
    required bool animateEmojis,
  }) {
    // Total recent cells = 1 (clear/star slot) + recentItems
    final totalRecentSlots = 1 + recentItems.length;
    final hasMoreRecent =
        !_recentExpanded && totalRecentSlots > _EmojiStatusPickerOverlayState._recentCollapsedMax;
    final shownRecentCount = hasMoreRecent ? _EmojiStatusPickerOverlayState._recentCollapsedMax : totalRecentSlots;

    return CustomScrollView(
      controller: _gridCtrl,
      physics: const BouncingScrollPhysics(),
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 8,
              crossAxisSpacing: 3,
              mainAxisSpacing: 3,
            ),
            delegate: SliverChildBuilderDelegate(
              (_, idx) {
                if (idx == 0) {
                  return _buildResetCell(p: p);
                }
                if (hasMoreRecent && idx == _EmojiStatusPickerOverlayState._recentCollapsedMax - 1) {
                  final extra = totalRecentSlots - (_EmojiStatusPickerOverlayState._recentCollapsedMax - 1);
                  return _ExpandCountCell(
                    count: extra,
                    palette: p,
                    fontFamily: ff,
                    onTap: () => _setState(() => _recentExpanded = true),
                  );
                }
                final item = recentItems[idx - 1];
                return _buildEmojiCell(
                  item,
                  p: p,
                  animateEmojis: animateEmojis,
                );
              },
              childCount: shownRecentCount,
            ),
          ),
        ),
        if (collectibles.isNotEmpty) ...<Widget>[
          SliverToBoxAdapter(
            child: Container(
              key: _keyForSection(_EmojiStatusPickerOverlayState._tabCollectibles),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              alignment: Alignment.center,
              child: Text(
                'Collectibles',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.6,
                  fontWeight: FontWeight.w600,
                  fontFamily: ff,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 8,
                crossAxisSpacing: 3,
                mainAxisSpacing: 3,
              ),
              delegate: SliverChildBuilderDelegate(
                (_, idx) => _buildEmojiCell(
                  collectibles[idx],
                  p: p,
                  animateEmojis: animateEmojis,
                ),
                childCount: collectibles.length,
              ),
            ),
          ),
        ],
        for (final set in sets) ...<Widget>[
          SliverToBoxAdapter(
            child: _PackSectionHeader(
              key: _keyForSection('set:${set.id}'),
              set: set,
              palette: p,
              fontFamily: ff,
              onToggleInstall: () => widget.store.toggleCustomEmojiSet(
                set.id,
                install: !set.isInstalled,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            sliver: _buildPackGridSliver(
              set,
              p: p,
              ff: ff,
              animateEmojis: animateEmojis,
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 6)),
      ],
    );
  }

  Widget _buildPackGridSliver(
    CustomEmojiSetItem set, {
    required ExteraPalette p,
    required String? ff,
    required bool animateEmojis,
  }) {
    final expanded = _expandedPackIds.contains(set.id);
    final hasMore = !expanded && set.items.length > _EmojiStatusPickerOverlayState._packCollapsedMax;
    final count = hasMore ? _EmojiStatusPickerOverlayState._packCollapsedMax : set.items.length;
    return SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 8,
        crossAxisSpacing: 3,
        mainAxisSpacing: 3,
      ),
      delegate: SliverChildBuilderDelegate(
        (_, idx) {
          if (hasMore && idx == _EmojiStatusPickerOverlayState._packCollapsedMax - 1) {
            final extra = set.items.length - (_EmojiStatusPickerOverlayState._packCollapsedMax - 1);
            return _ExpandCountCell(
              count: extra,
              palette: p,
              fontFamily: ff,
              onTap: () => _setState(() => _expandedPackIds.add(set.id)),
            );
          }
          final it = set.items[idx];
          return _buildEmojiCell(
            EmojiStatusEntryItem(
              docId: it.docId,
              emoji: it.emoji,
              isColored: it.isColored,
            ),
            p: p,
            animateEmojis: animateEmojis,
          );
        },
        childCount: count,
      ),
    );
  }

  Widget _buildResetCell({required ExteraPalette p}) {
    final isClearActive =
        widget.currentDocId == 0 && widget.currentCollectibleId == 0;
    return Tooltip(
      message: 'Remove Status',
      child: _StatusGridTile(
        selected: isClearActive,
        palette: p,
        onTap: _clearStatus,
        child: SolarIcon(
          widget.isChannel ? 'block' : 'premium',
          size: 23,
          color: p.accent,
        ),
      ),
    );
  }

  Widget _buildEmojiCell(
    EmojiStatusEntryItem entry, {
    required ExteraPalette p,
    required bool animateEmojis,
  }) {
    final selected = _isSameAsCurrent(entry);
    final tip = entry.title.isNotEmpty
        ? entry.title
        : (entry.emoji.isNotEmpty ? entry.emoji : null);
    final cell = _StatusGridTile(
      selected: selected,
      palette: p,
      onTap: () => _applyStatus(entry),
      onSecondaryOrLongPress: () => _openDurationOverlay(entry),
      child: AnimatedCustomEmoji(
        store: widget.store,
        docId: entry.docId,
        size: 28,
        animate: animateEmojis,
        color: entry.isColored ? p.accent : null,
        fallbackEmoji: entry.emoji,
      ),
    );
    if (tip == null || tip.isEmpty) {
      return cell;
    }
    return Tooltip(message: tip, child: cell);
  }
}

class _StatusGridTile extends StatefulWidget {
  const _StatusGridTile({
    required this.selected,
    required this.palette,
    required this.onTap,
    this.onSecondaryOrLongPress,
    required this.child,
  });

  final bool selected;
  final ExteraPalette palette;
  final VoidCallback onTap;
  final VoidCallback? onSecondaryOrLongPress;
  final Widget child;

  @override
  State<_StatusGridTile> createState() => _StatusGridTileState();
}

class _StatusGridTileState extends State<_StatusGridTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.selected
        ? (p.isDark
            ? Colors.white.withValues(alpha: 0.14)
            : p.accent.withValues(alpha: 0.15))
        : (_hovered
            ? (p.isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06))
            : Colors.transparent);
    final border = widget.selected
        ? Border.all(color: p.accent.withValues(alpha: 0.65), width: 1.0)
        : null;
    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          onSecondaryTap: widget.onSecondaryOrLongPress,
          onLongPress: widget.onSecondaryOrLongPress,
          child: AnimatedScale(
            scale: _pressed ? 0.88 : (_hovered ? 1.06 : 1.0),
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: Container(
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(9),
                border: border,
              ),
              alignment: Alignment.center,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpandCountCell extends StatelessWidget {
  const _ExpandCountCell({
    required this.count,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final int count;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: p.isDark
                  ? Colors.white.withValues(alpha: 0.14)
                  : Colors.black.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.center,
            child: Text(
              '+$count',
              maxLines: 1,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PackSectionHeader extends StatelessWidget {
  const _PackSectionHeader({
    super.key,
    required this.set,
    required this.palette,
    required this.fontFamily,
    required this.onToggleInstall,
  });

  final CustomEmojiSetItem set;
  final ExteraPalette palette;
  final String? fontFamily;
  final VoidCallback onToggleInstall;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final showAction = !set.isInstalled;
    if (!showAction) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        child: Text(
          set.title,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12.6,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
            fontFamilyFallback: ExteraTypography.fallbackChain,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              set.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.6,
                fontWeight: FontWeight.w600,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          const SizedBox(width: 8),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggleInstall,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                decoration: BoxDecoration(
                  color: set.isInstalled
                      ? (p.isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : Colors.black.withValues(alpha: 0.06))
                      : p.accent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  set.isInstalled ? 'Added' : 'Add',
                  style: TextStyle(
                    color: set.isInstalled ? p.textSecondary : Colors.white,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
