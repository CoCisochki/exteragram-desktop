part of '../profile_modal.dart';

Color _resolveGiftColor(int raw) {
  if ((raw & 0xFF000000) == 0) {
    return Color(0xFF000000 | raw);
  }
  return Color(raw);
}

BoxDecoration _giftDecoration(
  StarGiftItem gift,
  ExteraPalette p, {
  double radius = 16.0,
}) {
  if (gift.isUnique && (gift.backdropCenter != 0 || gift.backdropEdge != 0)) {
    final center = _resolveGiftColor(
      gift.backdropCenter != 0 ? gift.backdropCenter : gift.backdropEdge,
    );
    final edge = _resolveGiftColor(
      gift.backdropEdge != 0 ? gift.backdropEdge : gift.backdropCenter,
    );
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: RadialGradient(
        center: Alignment.center,
        radius: 0.9,
        colors: <Color>[center, edge],
      ),
    );
  }
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    color: p.isDark
        ? Color.lerp(p.settingsCard, Colors.white, 0.06)
        : Color.lerp(p.settingsCard, p.accent, 0.05),
  );
}

class _GiftStickerPreview extends StatefulWidget {
  const _GiftStickerPreview({
    required this.store,
    required this.gift,
    required this.size,
    required this.animate,
    required this.palette,
    required this.streamKey,
  });

  final ChatStore store;
  final StarGiftItem gift;
  final double size;
  final bool animate;
  final ExteraPalette palette;
  final String streamKey;

  @override
  State<_GiftStickerPreview> createState() => _GiftStickerPreviewState();
}

class _GiftStickerPreviewState extends State<_GiftStickerPreview> {
  @override
  void initState() {
    super.initState();
    if (widget.gift.docId != 0) {
      widget.store.ensureDocThumbById(widget.gift.docId);
    }
  }

  @override
  void didUpdateWidget(covariant _GiftStickerPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.gift.docId != 0 &&
        (oldWidget.store != widget.store ||
            oldWidget.gift.docId != widget.gift.docId)) {
      widget.store.ensureDocThumbById(widget.gift.docId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.gift.docId == 0) {
      return SolarIcon(
        'gift',
        size: widget.size * 0.48,
        color: widget.gift.isUnique ? Colors.white : const Color(0xFFF5A623),
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: widget.store.docThumbByIdNotifier(widget.gift.docId),
      builder: (context, _, __) {
        final thumb = widget.store.docThumbById(widget.gift.docId);
        final fallback = thumb != null
            ? Image.memory(
                thumb,
                width: widget.size,
                height: widget.size,
                cacheWidth: (widget.size * 2).round(),
                cacheHeight: (widget.size * 2).round(),
                fit: BoxFit.contain,
                gaplessPlayback: true,
              )
            : SolarIcon(
                'gift',
                size: widget.size * 0.46,
                color: widget.gift.isUnique
                    ? Colors.white
                    : const Color(0xFFF5A623),
              );
        if (!widget.animate) {
          return fallback;
        }
        return AnimatedMediaFrame(
          store: widget.store,
          streamKey: widget.streamKey,
          docId: widget.gift.docId,
          targetSize: (widget.size * 2).round(),
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          fallbackBytes: thumb,
          placeholder: fallback,
        );
      },
    );
  }
}

class _GiftGridTile extends StatefulWidget {
  const _GiftGridTile({
    required this.store,
    required this.palette,
    required this.gift,
    required this.animate,
    required this.fontFamily,
    required this.streamKey,
    required this.onTap,
    this.autoAnimate = false,
    this.disableNumberRounding = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftItem gift;
  final bool animate;
  final String fontFamily;
  final String streamKey;
  final VoidCallback onTap;
  final bool autoAnimate;
  final bool disableNumberRounding;

  @override
  State<_GiftGridTile> createState() => _GiftGridTileState();
}

class _GiftGridTileState extends State<_GiftGridTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final gift = widget.gift;
    final numVal = gift.num > 0 ? gift.num : gift.number;
    final isResale = gift.resaleStars > 0 || gift.resaleNanoTon > 0;
    final edgeColor = gift.isUnique &&
            (gift.backdropEdgeColor != 0 || gift.backdropEdge != 0)
        ? _resolveGiftColor(
            gift.backdropEdgeColor != 0
                ? gift.backdropEdgeColor
                : gift.backdropEdge,
          )
        : p.accent;
    final patternTint = gift.backdropPattern != 0
        ? _resolveGiftColor(gift.backdropPattern)
        : Colors.white;

    final String? ribbonLabel;
    final List<Color> ribbonColors;
    if (gift.isUnique && numVal > 0) {
      ribbonLabel = '#$numVal';
      ribbonColors = <Color>[
        edgeColor,
        Color.lerp(edgeColor, patternTint, 0.35) ?? patternTint,
      ];
    } else if (gift.isUnique && isResale) {
      ribbonLabel = 'resale';
      ribbonColors = const <Color>[Color(0xFF2ECC71), Color(0xFF1F9D55)];
    } else {
      ribbonLabel = null;
      ribbonColors = const <Color>[];
    }

    final showSenderAvatar =
        !gift.isUnique && !gift.anonymous && gift.fromPeerId != 0;
    final showPinBadge = gift.pinned && !gift.hidden;
    final showHiddenBadge = gift.hidden;
    final showWornBadge = gift.worn && !showHiddenBadge;

    final bgDecoration = gift.isUnique &&
            (gift.backdropCenter != 0 ||
                gift.backdropEdge != 0 ||
                gift.backdropCenterColor != 0 ||
                gift.backdropEdgeColor != 0)
        ? _giftDecoration(gift, p, radius: 12)
        : BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: p.isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.04),
          );

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _hovered ? 1.03 : 1.0,
            duration: const Duration(milliseconds: 120),
            child: SizedBox(
              height: 112,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  decoration: bgDecoration,
                  child: Stack(
                    children: <Widget>[
                      if (gift.isUnique && gift.patternDocId != 0)
                        Positioned.fill(
                          child: TelegramGiftPatternOverlay(
                            store: widget.store,
                            patternDocId: gift.patternDocId,
                            patternColor: patternTint,
                            small: true,
                            opacityScale: 0.95,
                          ),
                        ),
                      if (gift.isUnique && _hovered && widget.animate)
                        const Positioned.fill(
                          child: GiftSheenOverlay(
                            enabled: true,
                            opacity: 0.16,
                          ),
                        ),
                      Center(
                        child: TelegramGiftStickerThumb(
                          store: widget.store,
                          docId: gift.docId,
                          size: 86,
                          animate: widget.animate &&
                              (_hovered || widget.autoAnimate),
                          streamKey: widget.streamKey,
                          fallbackColor:
                              gift.isUnique ? Colors.white : const Color(0xFFF5A623),
                        ),
                      ),
                      if (ribbonLabel != null)
                        TelegramDiagonalRibbon(
                          label: ribbonLabel,
                          gradientColors: ribbonColors,
                          topOffset: 10,
                          fontSize: 9.2,
                          fontFamily: widget.fontFamily,
                        ),
                      if (showSenderAvatar)
                        Positioned(
                          left: 5,
                          top: 5,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.black.withValues(alpha: 0.28),
                                width: 1.0,
                              ),
                            ),
                            child: PeerAvatar(
                              size: 22,
                              colorIndex: gift.fromPeerId % 7,
                              initials: gift.fromName.isNotEmpty
                                  ? gift.fromName.characters.first.toUpperCase()
                                  : '?',
                              store: widget.store,
                              peerId: gift.fromPeerId,
                              avatarCorners: 11,
                            ),
                          ),
                        ),
                      if (showHiddenBadge || showPinBadge || showWornBadge)
                        Positioned(
                          left: showSenderAvatar ? 31 : 5,
                          top: 5,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (showHiddenBadge)
                                Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFD9383A)
                                        .withValues(alpha: 0.88),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: const SolarIcon(
                                    'eye_off',
                                    size: 11,
                                    color: Colors.white,
                                  ),
                                ),
                              if (showPinBadge)
                                Transform.rotate(
                                  angle: -0.15,
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: <Widget>[
                                        Transform.translate(
                                          offset: const Offset(0.6, 1.0),
                                          child: SolarIcon(
                                            'pin',
                                            size: 14,
                                            color: Colors.black
                                                .withValues(alpha: 0.45),
                                          ),
                                        ),
                                        const SolarIcon(
                                          'pin',
                                          size: 14,
                                          color: Colors.white,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              if (showWornBadge) ...<Widget>[
                                if (showPinBadge) const SizedBox(width: 4),
                                Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: p.accent.withValues(alpha: 0.92),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: const SolarIcon(
                                    'filter_crown',
                                    size: 11,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reusable NFT gift tile for profile side panels (e.g. PeerInfoPanel).
class ProfileGiftGridTile extends StatelessWidget {
  const ProfileGiftGridTile({
    super.key,
    required this.store,
    required this.palette,
    required this.gift,
    required this.animate,
    required this.fontFamily,
    required this.streamKey,
    required this.onTap,
    this.autoAnimate = false,
    this.disableNumberRounding = false,
  });

  final ChatStore store;
  final ExteraPalette palette;
  final StarGiftItem gift;
  final bool animate;
  final String fontFamily;
  final String streamKey;
  final VoidCallback onTap;
  final bool autoAnimate;
  final bool disableNumberRounding;

  @override
  Widget build(BuildContext context) {
    return _GiftGridTile(
      store: store,
      palette: palette,
      gift: gift,
      animate: animate,
      fontFamily: fontFamily,
      streamKey: streamKey,
      onTap: onTap,
      autoAnimate: autoAnimate,
      disableNumberRounding: disableNumberRounding,
    );
  }
}

/// Helper to build a synthetic StarGiftItem from PeerInfo.wornCollectible* fields.
StarGiftItem? wornCollectibleGiftFor(PeerInfo? info) {
  if (info == null || info.wornCollectibleId == 0) {
    return null;
  }
  return StarGiftItem(
    id: info.wornCollectibleId,
    uniqueId: info.wornCollectibleId,
    docId: info.wornCollectibleDocId,
    patternDocId: info.wornCollectiblePatternDocId,
    stars: 0,
    message: '',
    date: 0,
    anonymous: false,
    pinned: false,
    upgradable: false,
    limitedCount: 0,
    limitedLeft: 0,
    title: info.wornCollectibleTitle.isNotEmpty
        ? info.wornCollectibleTitle
        : 'Collectible',
    number: 0,
    slug: info.wornCollectibleSlug,
    fromName: '',
    isUnique: true,
    worn: true,
    backdropCenter: info.wornCollectibleCenterColor,
    backdropCenterColor: info.wornCollectibleCenterColor,
    backdropEdge: info.wornCollectibleEdgeColor,
    backdropEdgeColor: info.wornCollectibleEdgeColor,
    backdropPattern: info.wornCollectiblePatternColor,
    backdropText: info.wornCollectibleTextColor,
    ownerPeerId: info.peerId,
  );
}
