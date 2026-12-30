part of '../profile_modal.dart';

({bool hasCollectible, int patternDocId, Color patternColor})
    resolvePeerCollectiblePattern(PeerInfo? info, List<StarGiftItem> gifts) {
  if (info == null) {
    return (
      hasCollectible: false,
      patternDocId: 0,
      patternColor: Colors.white,
    );
  }
  final giftPriority = prioritizeProfileGifts(gifts);
  final backdropGift = giftPriority.backdropGift;
  final hasWornBackdrop = info.wornCollectibleId != 0 &&
      (info.wornCollectibleCenterColor != 0 ||
          info.wornCollectibleEdgeColor != 0);
  final hasCollectible = hasWornBackdrop || backdropGift != null;
  final patternDocId = info.wornCollectiblePatternDocId != 0
      ? info.wornCollectiblePatternDocId
      : (backdropGift?.patternDocId ?? 0);
  final rawColor = info.wornCollectiblePatternColor != 0
      ? info.wornCollectiblePatternColor
      : (backdropGift?.backdropPattern ?? 0);
  final patternColor = rawColor != 0 ? _resolveGiftColor(rawColor) : Colors.white;
  return (
    hasCollectible: hasCollectible,
    patternDocId: patternDocId,
    patternColor: patternColor,
  );
}

class ProfileGiftCollectionChip extends StatelessWidget {
  const ProfileGiftCollectionChip({
    super.key,
    required this.store,
    required this.label,
    required this.selected,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
    this.iconDocId = 0,
    this.animate = false,
  });

  final ChatStore store;
  final String label;
  final bool selected;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;
  final int iconDocId;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final bg = selected
        ? (p.isDark ? Colors.white.withValues(alpha: 0.12) : p.accent)
        : Colors.transparent;
    final textColor = selected
        ? (p.isDark ? Colors.white : p.onAccent)
        : p.textSecondary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (iconDocId != 0) ...<Widget>[
                TelegramGiftStickerThumb(
                  store: store,
                  docId: iconDocId,
                  size: 16,
                  animate: animate,
                  streamKey: 'gift_col_chip:$iconDocId',
                  fallbackColor: textColor,
                ),
                const SizedBox(width: 5),
              ],
              Text.rich(
                TextSpan(
                  children: buildAppleEmojiSpans(
                    label,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 12.2,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileAddCollectionButton extends StatefulWidget {
  const ProfileAddCollectionButton({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<ProfileAddCollectionButton> createState() =>
      _ProfileAddCollectionButtonState();
}

class _ProfileAddCollectionButtonState extends State<ProfileAddCollectionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final fg = _hovered ? p.textPrimary : p.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('add', size: 13, color: fg),
              const SizedBox(width: 4),
              Text(
                'Add Collection',
                style: TextStyle(
                  color: fg,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w500,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileSendGiftsCtaPill extends StatefulWidget {
  const ProfileSendGiftsCtaPill({
    super.key,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onTap;

  @override
  State<ProfileSendGiftsCtaPill> createState() =>
      _ProfileSendGiftsCtaPillState();
}

class _ProfileSendGiftsCtaPillState extends State<ProfileSendGiftsCtaPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = _hovered
        ? (Color.lerp(p.accent, Colors.white, 0.08) ?? p.accent)
        : p.accent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon('gift', size: 17, color: p.onAccent),
              const SizedBox(width: 8),
              Text(
                'Send Gifts to Friends',
                style: TextStyle(
                  color: p.onAccent,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  fontFamily: widget.fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showStarGiftCollectionsDialog(
  BuildContext context,
  ChatStore store, {
  required int peerId,
  required String fontFamily,
  int selectedCollectionId = 0,
  VoidCallback? onCollectionDeleted,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _StarGiftCollectionsDialog(
      store: store,
      peerId: peerId,
      fontFamily: fontFamily,
      selectedCollectionId: selectedCollectionId,
      onCollectionDeleted: onCollectionDeleted,
    ),
  );
}

class _StarGiftCollectionsDialog extends StatefulWidget {
  const _StarGiftCollectionsDialog({
    required this.store,
    required this.peerId,
    required this.fontFamily,
    required this.selectedCollectionId,
    this.onCollectionDeleted,
  });

  final ChatStore store;
  final int peerId;
  final String fontFamily;
  final int selectedCollectionId;
  final VoidCallback? onCollectionDeleted;

  @override
  State<_StarGiftCollectionsDialog> createState() =>
      _StarGiftCollectionsDialogState();
}

class _StarGiftCollectionsDialogState
    extends State<_StarGiftCollectionsDialog> {
  final TextEditingController titleCtrl = TextEditingController();
  final Set<String> selectedSavedIds = <String>{};
  int? editingCollectionId;

  @override
  void dispose() {
    titleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final peerId = widget.peerId;
    final fontFamily = widget.fontFamily;
    final selectedCollectionId = widget.selectedCollectionId;
    final onCollectionDeleted = widget.onCollectionDeleted;
    final p = store.palette;
    final config = store.config;
    final setDialogState = setState;
        return ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final collections = store.starGiftCollectionsFor(peerId);
            final gifts = store
                .starGiftsFor(peerId)
                .where((g) => g.savedId.isNotEmpty && !g.refunded)
                .toList(growable: false);

            return ExteraDialogShell(
              palette: p,
              config: config,
              title: editingCollectionId != null
                  ? 'Edit Collection'
                  : 'Manage Collections',
              width: 410,
              maxHeight: 580,
              fontFamily: fontFamily,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    ExteraTextField(
                      controller: titleCtrl,
                      palette: p,
                      fontFamily: fontFamily,
                      labelText: editingCollectionId != null
                          ? 'Collection Name'
                          : 'New Collection Name',
                      hintText: 'e.g. Favorites',
                      prefixIcon: 'folder',
                    ),
                    const SizedBox(height: 10),
                    if (gifts.isNotEmpty &&
                        editingCollectionId == null) ...<Widget>[
                      ExteraSectionHeader(
                        title: 'Include Gifts (${selectedSavedIds.length})',
                        palette: p,
                        fontFamily: fontFamily,
                      ),
                      SizedBox(
                        height: 42,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: gifts.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (_, idx) {
                            final g = gifts[idx];
                            final picked =
                                selectedSavedIds.contains(g.savedId);
                            final numVal = g.num > 0 ? g.num : g.number;
                            return GestureDetector(
                              onTap: () => setDialogState(() {
                                if (picked) {
                                  selectedSavedIds.remove(g.savedId);
                                } else {
                                  selectedSavedIds.add(g.savedId);
                                }
                              }),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: picked
                                      ? p.accent.withValues(alpha: 0.18)
                                      : (p.isDark
                                          ? Colors.white.withValues(alpha: 0.06)
                                          : Colors.black
                                              .withValues(alpha: 0.05)),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: picked
                                        ? p.accent
                                        : Colors.transparent,
                                  ),
                                ),
                                child: Text(
                                  numVal > 0
                                      ? '${g.title} #$numVal'
                                      : g.title,
                                  style: TextStyle(
                                    color: picked ? p.accent : p.textPrimary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: fontFamily,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: <Widget>[
                        if (editingCollectionId != null) ...<Widget>[
                          Expanded(
                            child: ExteraTonalButton(
                              palette: p,
                              fontFamily: fontFamily,
                              label: 'Cancel',
                              onTap: () => setDialogState(() {
                                editingCollectionId = null;
                                titleCtrl.clear();
                              }),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: ExteraPrimaryButton(
                            palette: p,
                            fontFamily: fontFamily,
                            icon: editingCollectionId != null ? 'check' : 'add',
                            label: editingCollectionId != null
                                ? 'Rename Collection'
                                : 'Create Collection',
                            onTap: () {
                              final title = titleCtrl.text.trim();
                              if (title.isEmpty) {
                                return;
                              }
                              if (editingCollectionId != null) {
                                store.starGiftCollectionsAction(
                                  <String, dynamic>{
                                    'action': 'update',
                                    'peerId': peerId.toString(),
                                    'collectionId': editingCollectionId,
                                    'title': title,
                                  },
                                );
                                setDialogState(() {
                                  editingCollectionId = null;
                                  titleCtrl.clear();
                                });
                              } else {
                                store.starGiftCollectionsAction(
                                  <String, dynamic>{
                                    'action': 'create',
                                    'peerId': peerId.toString(),
                                    'title': title,
                                    'savedIds': selectedSavedIds.toList(),
                                  },
                                );
                                setDialogState(() {
                                  titleCtrl.clear();
                                  selectedSavedIds.clear();
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    if (collections.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 14),
                      ExteraSectionHeader(
                        title: 'Existing Collections',
                        palette: p,
                        fontFamily: fontFamily,
                      ),
                      ExteraSectionCard(
                        palette: p,
                        margin: EdgeInsets.zero,
                        radius: config.sectionRadius,
                        showDividers: config.dividerStyle == DividerStyle.line,
                        children: List<Widget>.generate(collections.length, (i) {
                          final col = collections[i];
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              children: <Widget>[
                                SolarIcon('folder', size: 17, color: p.accent),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        col.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 13.2,
                                          fontWeight: FontWeight.w500,
                                          fontFamily: fontFamily,
                                        ),
                                      ),
                                      Text(
                                        '${formatGroupedInt(col.giftsCount)} gifts',
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 11.2,
                                          fontFamily: fontFamily,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (i > 0)
                                  _IconActionBtn(
                                    tooltip: 'Move up',
                                    palette: p,
                                    icon: 'back',
                                    onTap: () {
                                      final order = collections
                                          .map((c) => c.collectionId)
                                          .toList();
                                      final tmp = order[i - 1];
                                      order[i - 1] = order[i];
                                      order[i] = tmp;
                                      store.starGiftCollectionsAction(
                                        <String, dynamic>{
                                          'action': 'reorder',
                                          'peerId': peerId.toString(),
                                          'order': order,
                                        },
                                      );
                                    },
                                  ),
                                _IconActionBtn(
                                  tooltip: 'Rename',
                                  palette: p,
                                  icon: 'edit',
                                  onTap: () => setDialogState(() {
                                    editingCollectionId = col.collectionId;
                                    titleCtrl.text = col.title;
                                  }),
                                ),
                                _IconActionBtn(
                                  tooltip: 'Delete',
                                  palette: p,
                                  icon: 'delete',
                                  iconColor: p.danger,
                                  onTap: () {
                                    if (selectedCollectionId ==
                                        col.collectionId) {
                                      onCollectionDeleted?.call();
                                    }
                                    store.starGiftCollectionsAction(
                                      <String, dynamic>{
                                        'action': 'delete',
                                        'peerId': peerId.toString(),
                                        'collectionId': col.collectionId,
                                      },
                                    );
                                  },
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
  }
}
