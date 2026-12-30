part of '../emoji_sticker_picker.dart';

extension _EmojiStickerPickerEmojiTab on _EmojiStickerPickerState {
  Widget _buildSkinToneOverlay(ExteraPalette p) {
    final base = _toneMenuBaseEmoji!;
    final anchor = _toneMenuLocalPos!;
    final variants = _skinToneOptions(base);
    if (variants.length <= 1) {
      return const SizedBox.shrink();
    }
    final width = variants.length * 36.0 + 12.0;
    final left = (anchor.dx - width * 0.5)
        .clamp(4.0, math.max(4.0, 352.0 - width))
        .toDouble();
    final top = (anchor.dy - 54.0).clamp(44.0, 380.0);

    return Positioned.fill(
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => _setState(() => _toneMenuBaseEmoji = null),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            child: GlassSurface(
              palette: p,
              baseColor: p.cardBg,
              surfaceStyle: GlassSurfaceStyle.frosted,
              outlineStyle: GlassOutlineStyle.glare,
              borderRadius: BorderRadius.circular(14),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final variant in variants)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          widget.store.updateConfig(
                            (c) => c.withEmojiSkinTone(base, variant),
                          );
                          _setState(() => _toneMenuBaseEmoji = null);
                          _pickStandardEmoji(variant);
                        },
                        child: SizedBox(
                          width: 34,
                          height: 34,
                          child: Center(
                            child: AppleEmojiGlyph(emoji: variant, size: 24),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmojiTab(
    ExteraPalette p,
    ExteraConfig config,
    String fontFamily,
  ) {
    final normalized = _query.trim().toLowerCase();
    final groupedCustom = _collectCustomEmojiPacks();
    final customByDocId = <int, CustomEmojiEntryItem>{};
    for (final pack in <_CustomEmojiPackSection>[
      ...groupedCustom.installed,
      ...groupedCustom.featured,
    ]) {
      for (final item in pack.items) {
        if (item.docId != 0) {
          customByDocId.putIfAbsent(item.docId, () => item);
        }
      }
    }
    final customSets = groupedCustom.installed.isNotEmpty
        ? groupedCustom.installed
        : widget.store.customEmojiSets
            .where((set) => _EmojiStickerPickerState._hasVisiblePackTitle(set.title) && set.items.isNotEmpty)
            .map(
              (set) => _CustomEmojiPackSection(
                id: set.id,
                accessHash: 0,
                title: set.title,
                shortName: set.shortName,
                thumbDocId: set.thumbDocId,
                items: set.items,
                isInstalled: set.isInstalled,
                isFeatured: set.isFeatured,
              ),
            )
            .toList(growable: false);
    final candidateCustomSets = normalized.isEmpty
        ? customSets
        : <_CustomEmojiPackSection>[
            ...customSets,
            ...groupedCustom.featured.where(
              (f) => !customSets.any((c) => c.id == f.id),
            ),
          ];
    final animatePanel = widget.store.coreSettings
        .isAnimationEnabled(PowerSavingBits.stickersPanel);

    final matchingCustomSets = <_CustomEmojiPackSection>[];
    for (final set in candidateCustomSets) {
      if (normalized.isEmpty ||
          set.title.toLowerCase().contains(normalized) ||
          set.shortName.toLowerCase().contains(normalized)) {
        matchingCustomSets.add(set);
      } else {
        final matchedItems = set.items.where((it) {
          if (it.emoji.contains(normalized)) {
            return true;
          }
          final kw = _EmojiStickerPickerState
              ._kEmojiKeywords[normalizeAppleEmojiKey(it.emoji)];
          return kw != null && kw.contains(normalized);
        }).toList(growable: false);
        if (matchedItems.isNotEmpty) {
          matchingCustomSets.add(
            _CustomEmojiPackSection(
              id: set.id,
              accessHash: set.accessHash,
              title: set.title,
              shortName: set.shortName,
              thumbDocId: set.thumbDocId,
              items: matchedItems,
              isInstalled: set.isInstalled,
              isFeatured: set.isFeatured,
            ),
          );
        }
      }
    }

    final categories = <AppleEmojiCategory>[];
    for (final cat in kAppleEmojiCategories) {
      if (normalized.isEmpty) {
        categories.add(cat);
      } else {
        final catMatch = cat.label.toLowerCase().contains(normalized);
        final matched = catMatch
            ? cat.emojis
            : cat.emojis.where((e) {
                if (e.contains(normalized)) {
                  return true;
                }
                final kw = _EmojiStickerPickerState._kEmojiKeywords[normalizeAppleEmojiKey(e)];
                return kw != null && kw.contains(normalized);
              }).toList(growable: false);
        if (matched.isNotEmpty) {
          categories.add(
            AppleEmojiCategory(
              id: cat.id,
              label: cat.label,
              icon: cat.icon,
              emojis: matched,
            ),
          );
        }
      }
    }

    const double kCellExtent = 42.25;
    const double kRowGap = 2.0;
    const double kHeaderHeight = 22.0;
    const double kBottomSpacer = 10.0;
    double sectionHeight(int count) {
      if (count <= 0) return 0.0;
      final rows = (count + 7) ~/ 8;
      final gridH = rows * kCellExtent + math.max(0, rows - 1) * kRowGap;
      return kHeaderHeight + gridH + kBottomSpacer;
    }

    final recentCustom = normalized.isEmpty
        ? config.recentCustomEmojis
            .take(8)
            .map(
              (docId) =>
                  customByDocId[docId] ??
                  CustomEmojiEntryItem(docId: docId, emoji: ''),
            )
            .toList(growable: false)
        : const <CustomEmojiEntryItem>[];
    final recentEmojis = _recentEmojis;
    final recentCombinedCount = recentCustom.length + recentEmojis.length;
    var runningOffset = 0.0;
    final recentOffset = runningOffset;
    final stops = <({int navIdx, double offset})>[];
    if (normalized.isEmpty && recentCombinedCount > 0) {
      stops.add((navIdx: -2, offset: recentOffset));
      runningOffset += sectionHeight(recentCombinedCount);
    }
    final categoryOffsets = <double>[];
    for (var i = 0; i < categories.length; i++) {
      final cat = categories[i];
      categoryOffsets.add(runningOffset);
      if (normalized.isEmpty) {
        stops.add((navIdx: i, offset: runningOffset));
      }
      runningOffset += sectionHeight(cat.emojis.length);
    }
    final customPackOffsets = <double>[];
    for (var i = 0; i < matchingCustomSets.length; i++) {
      final s = matchingCustomSets[i];
      customPackOffsets.add(runningOffset);
      if (normalized.isEmpty) {
        stops.add((navIdx: 100 + i, offset: runningOffset));
      }
      runningOffset += sectionHeight(s.items.length);
    }
    _emojiSectionStops = stops;

    return Column(
      children: <Widget>[
        _buildSearchField(p, fontFamily, hintText: 'Search emoji'),
        const SizedBox(height: 6),
        if (normalized.isEmpty) ...<Widget>[
          SizedBox(
            height: 30,
            child: Row(
              children: <Widget>[
                _CategoryJumpIcon(
                  palette: p,
                  icon: 'emoji_recent',
                  tooltip: 'Recent',
                  size: 25,
                  selected: _activeCategoryNavIndex == -2,
                  onTap: () => _jumpToSection(
                    -2,
                    recentOffset,
                    targetKey: _recentSectionKey,
                  ),
                ),
                for (var i = 0; i < kAppleEmojiCategories.length; i++) ...<Widget>[
                  const SizedBox(width: 2),
                  _CategoryJumpIcon(
                    palette: p,
                    icon: kAppleEmojiCategories[i].icon,
                    tooltip: kAppleEmojiCategories[i].label,
                    size: 25,
                    selected: _activeCategoryNavIndex == i,
                    onTap: () => _jumpToSection(
                      i,
                      categoryOffsets[i],
                      targetKey: _categorySectionKeys[i],
                    ),
                  ),
                ],
                if (customSets.isNotEmpty) ...<Widget>[
                  Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    color: p.divider.withValues(alpha: p.isDark ? 0.34 : 0.55),
                  ),
                  Expanded(
                    child: ShaderMask(
                      shaderCallback: (bounds) => const LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: <Color>[
                          Colors.white,
                          Colors.white,
                          Colors.transparent,
                        ],
                        stops: <double>[0.0, 0.84, 1.0],
                      ).createShader(bounds),
                      blendMode: BlendMode.dstIn,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: customSets.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 2),
                        itemBuilder: (context, idx) {
                          final set = customSets[idx];
                          final thumbDocId = set.thumbDocId != 0
                              ? set.thumbDocId
                              : (set.items.isNotEmpty
                                  ? set.items.first.docId
                                  : 0);
                          final fallbackEmoji =
                              set.items.isNotEmpty ? set.items.first.emoji : '';
                          final navIdx = 100 + idx;
                          return _CustomPackJumpThumb(
                            palette: p,
                            store: widget.store,
                            docId: thumbDocId,
                            fallbackEmoji: fallbackEmoji,
                            tooltip: set.title,
                            selected: _activeCategoryNavIndex == navIdx,
                            onTap: () => _jumpToSection(
                              navIdx,
                              customPackOffsets[idx],
                              targetKey: _keyForCustomPack(set.id),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
        Expanded(
          child: (categories.isEmpty && matchingCustomSets.isEmpty)
              ? Center(
                  child: Text(
                    'No matching emoji',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                )
              : NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    _handleEmojiScroll(n);
                    return false;
                  },
                  child: CustomScrollView(
                    controller: _emojiScrollController,
                    slivers: <Widget>[
                      if (normalized.isEmpty &&
                          recentCombinedCount > 0) ...<Widget>[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: SizedBox(
                              height: 18,
                              child: KeyedSubtree(
                                key: _recentSectionKey,
                                child: _SectionLabel(
                                  title: 'Recent',
                                  palette: p,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ),
                          ),
                        ),
                        SliverGrid(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 8,
                            mainAxisSpacing: 2,
                            crossAxisSpacing: 2,
                            mainAxisExtent: kCellExtent,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, idx) {
                              if (idx < recentCustom.length) {
                                final item = recentCustom[idx];
                                return _CustomEmojiCell(
                                  store: widget.store,
                                  item: item,
                                  palette: p,
                                  animate: animatePanel,
                                  onTap: () => _pickCustomEmoji(item),
                                );
                              }
                              final emoji =
                                  recentEmojis[idx - recentCustom.length];
                              return _AppleEmojiCell(
                                emoji: emoji,
                                palette: p,
                                onTap: () => _pickStandardEmoji(emoji),
                              );
                            },
                            childCount: recentCombinedCount,
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 10)),
                      ],
                      for (var c = 0; c < categories.length; c++) ...<Widget>[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: SizedBox(
                              height: 18,
                              child: KeyedSubtree(
                                key: normalized.isEmpty &&
                                        c < _categorySectionKeys.length
                                    ? _categorySectionKeys[c]
                                    : null,
                                child: _SectionLabel(
                                  title: categories[c].label,
                                  palette: p,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ),
                          ),
                        ),
                        SliverGrid(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 8,
                            mainAxisSpacing: 2,
                            crossAxisSpacing: 2,
                            mainAxisExtent: kCellExtent,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, idx) {
                              final rawEmoji = categories[c].emojis[idx];
                              final norm = normalizeAppleEmojiKey(rawEmoji);
                              final hasTones =
                                  kSkinToneCapableEmojis.contains(norm);
                              final effective = _skinTonePrefs[norm] ?? rawEmoji;
                              return Builder(
                                builder: (tileCtx) => _AppleEmojiCell(
                                  emoji: effective,
                                  palette: p,
                                  hasSkinTones: hasTones,
                                  onTap: () => _pickStandardEmoji(effective),
                                  onSecondaryOrLongPress: hasTones
                                      ? () =>
                                          _openSkinToneMenu(rawEmoji, tileCtx)
                                      : null,
                                ),
                              );
                            },
                            childCount: categories[c].emojis.length,
                          ),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 10)),
                      ],
                      if (matchingCustomSets.isNotEmpty) ...<Widget>[
                        for (final set in matchingCustomSets) ...<Widget>[
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: SizedBox(
                                height: 18,
                                child: KeyedSubtree(
                                  key: _keyForCustomPack(set.id),
                                  child: Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: _SectionLabel(
                                          title: set.title,
                                          palette: p,
                                          fontFamily: fontFamily,
                                        ),
                                      ),
                                      if (!set.isInstalled &&
                                          set.accessHash != 0)
                                        MouseRegion(
                                          cursor: SystemMouseCursors.click,
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () => widget.store
                                                .toggleStickerSetInstalled(
                                              set.id,
                                              set.accessHash,
                                              true,
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: p.accentSoft,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                'Add',
                                                style: TextStyle(
                                                  color: p.accent,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                  fontFamily: fontFamily,
                                                  fontFamilyFallback:
                                                      ExteraTypography
                                                          .fallbackChain,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SliverGrid(
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 8,
                              mainAxisSpacing: 2,
                              crossAxisSpacing: 2,
                              mainAxisExtent: kCellExtent,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, idx) {
                                final item = set.items[idx];
                                return _CustomEmojiCell(
                                  store: widget.store,
                                  item: item,
                                  palette: p,
                                  animate: animatePanel,
                                  onTap: () => _pickCustomEmoji(item),
                                );
                              },
                              childCount: set.items.length,
                            ),
                          ),
                          const SliverToBoxAdapter(child: SizedBox(height: 10)),
                        ],
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  ({
    List<_CustomEmojiPackSection> installed,
    List<_CustomEmojiPackSection> featured,
  }) _collectCustomEmojiPacks() {
    final byId = <int, _CustomEmojiPackSection>{};
    final order = <int>[];

    // Seed from stickerSets(isEmoji) first to capture isInstalled/isFeatured metadata.
    for (final s in widget.store.stickerSets) {
      if (!s.isEmoji || s.stickers.isEmpty || !_EmojiStickerPickerState._hasVisiblePackTitle(s.title)) {
        continue;
      }
      final items = s.stickers
          .where((st) => st.docId != 0)
          .map(
            (st) => CustomEmojiEntryItem(
              docId: st.docId,
              emoji: st.emoji,
            ),
          )
          .toList(growable: false);
      if (items.isEmpty) {
        continue;
      }
      if (!byId.containsKey(s.id)) {
        order.add(s.id);
      }
      byId[s.id] = _CustomEmojiPackSection(
        id: s.id,
        accessHash: s.accessHash,
        title: s.title,
        shortName: s.shortName,
        thumbDocId: s.thumbDocId != 0 ? s.thumbDocId : items.first.docId,
        items: items,
        isInstalled: s.isInstalled,
        isFeatured: s.isFeatured,
      );
    }

    for (final c in widget.store.customEmojiSets) {
      final validItems = c.items
          .where((it) => it.docId != 0)
          .toList(growable: false);
      if (validItems.isEmpty) {
        continue;
      }
      final existing = byId[c.id];
      if (existing != null) {
        final mergedItems = validItems.length >= existing.items.length
            ? validItems
            : existing.items;
        byId[c.id] = _CustomEmojiPackSection(
          id: existing.id,
          accessHash: existing.accessHash,
          title: _EmojiStickerPickerState._hasVisiblePackTitle(c.title) ? c.title : existing.title,
          shortName: c.shortName.isNotEmpty ? c.shortName : existing.shortName,
          thumbDocId: c.thumbDocId != 0 ? c.thumbDocId : existing.thumbDocId,
          items: mergedItems,
          isInstalled: existing.isInstalled,
          isFeatured: existing.isFeatured,
        );
      } else {
        if (!_EmojiStickerPickerState._hasVisiblePackTitle(c.title)) {
          continue;
        }
        order.add(c.id);
        byId[c.id] = _CustomEmojiPackSection(
          id: c.id,
          accessHash: 0,
          title: c.title,
          shortName: c.shortName,
          thumbDocId:
              c.thumbDocId != 0 ? c.thumbDocId : validItems.first.docId,
          items: validItems,
          isInstalled: c.isInstalled,
          isFeatured: c.isFeatured,
        );
      }
    }

    final installed = <_CustomEmojiPackSection>[];
    final featured = <_CustomEmojiPackSection>[];
    for (final id in order) {
      final pack = byId[id]!;
      if (!_EmojiStickerPickerState._hasVisiblePackTitle(pack.title) || pack.items.isEmpty) {
        continue;
      }
      if (pack.isInstalled) {
        installed.add(pack);
      } else if (pack.isFeatured) {
        featured.add(pack);
      } else {
        installed.add(pack);
      }
    }
    return (installed: installed, featured: featured);
  }
}
