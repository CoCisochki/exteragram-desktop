import 'package:flutter/material.dart';

import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../animated_media_frame.dart';
import '../glass_surface.dart';
import '../solar_icon.dart';
import '../star_gift_detail_modal.dart';

Color _giftRgbColor(int rgb, Color fallback) {
  if (rgb == 0) {
    return fallback;
  }
  return Color(0xFF000000 | (rgb & 0xFFFFFF));
}

String _formatCompactGiftCount(int count, bool disableRounding) {
  if (count <= 0) {
    return '0';
  }
  if (disableRounding || count < 1000) {
    return '$count';
  }
  if (count < 1000000) {
    final k = count / 1000.0;
    final formatted = k >= 100 ? '${k.round()}' : k.toStringAsFixed(1);
    return '${formatted.endsWith('.0') ? formatted.substring(0, formatted.length - 2) : formatted}K';
  }
  final m = count / 1000000.0;
  final formatted = m.toStringAsFixed(1);
  return '${formatted.endsWith('.0') ? formatted.substring(0, formatted.length - 2) : formatted}M';
}

class _GiftStickerFrame extends StatefulWidget {
  const _GiftStickerFrame({
    required this.store,
    required this.streamKey,
    required this.docId,
    required this.size,
    required this.placeholder,
  });

  final ChatStore store;
  final String streamKey;
  final int docId;
  final double size;
  final Widget placeholder;

  @override
  State<_GiftStickerFrame> createState() => _GiftStickerFrameState();
}

class _GiftStickerFrameState extends State<_GiftStickerFrame> {
  @override
  void initState() {
    super.initState();
    if (widget.docId != 0) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  void didUpdateWidget(covariant _GiftStickerFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.docId != 0 &&
        (oldWidget.store != widget.store || oldWidget.docId != widget.docId)) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.docId == 0) {
      return widget.placeholder;
    }
    return ValueListenableBuilder<int>(
      valueListenable: widget.store.docThumbByIdNotifier(widget.docId),
      builder: (context, _, __) {
        final thumb = widget.store.docThumbById(widget.docId);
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
            : widget.placeholder;
        return AnimatedMediaFrame(
          store: widget.store,
          streamKey: widget.streamKey,
          docId: widget.docId,
          targetSize: (widget.size * 2).round(),
          loop: true,
          enabled: true,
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

class BubbleGiftCard extends StatelessWidget {
  const BubbleGiftCard({
    super.key,
    required this.message,
    required this.gift,
    required this.palette,
    required this.config,
    required this.store,
    required this.forPreview,
  });

  final ChatMessage message;
  final MessageGiftData gift;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final bool forPreview;

  String _resolveTitle() {
    if (gift.giftType == 'premium') {
      return 'Telegram Premium';
    }
    if (gift.isUnique && gift.title.isNotEmpty) {
      return gift.title;
    }
    if (gift.anonymous) {
      return 'Anonymous Gift';
    }
    if (gift.fromName.isNotEmpty) {
      return 'Gift from ${gift.fromName}';
    }
    if (gift.title.isNotEmpty) {
      return gift.title;
    }
    return 'Gift';
  }

  String _resolveRibbonText() {
    if (gift.isUnique && gift.number > 0) {
      return '#${gift.number}';
    }
    if (gift.limitedCount > 0) {
      return '1 of ${_formatCompactGiftCount(gift.limitedCount, config.disableNumberRounding)}';
    }
    return '';
  }

  String _resolveValueLabel() {
    if (gift.giftType == 'premium' && gift.count > 0) {
      return '${gift.count} ${gift.count == 1 ? 'month' : 'months'}';
    }
    if (gift.stars > 0) {
      return '${gift.stars} Stars';
    }
    if (gift.starsConverted > 0) {
      return '${gift.starsConverted} Stars';
    }
    if (gift.count > 0) {
      return '${gift.count}';
    }
    return '';
  }

  StarGiftItem _toStarGiftItem() {
    final savedId =
        message.giftSavedId.isNotEmpty ? message.giftSavedId : gift.savedId;
    final issued = gift.limitedCount > 0
        ? (gift.limitedCount - gift.limitedLeft).clamp(0, gift.limitedCount)
        : 0;
    return StarGiftItem(
      id: gift.giftId != 0 ? gift.giftId : message.giftUniqueId,
      uniqueId: message.giftUniqueId,
      docId: gift.stickerDocId,
      patternDocId: message.giftPatternDocId,
      stars: gift.stars,
      convertStars: gift.starsConverted,
      upgradeStars: gift.starsToUpgrade,
      message: gift.message,
      date: message.date,
      anonymous: gift.anonymous,
      pinned: false,
      upgradable: gift.upgradable,
      limitedCount: gift.limitedCount,
      limitedLeft: gift.limitedLeft,
      availabilityIssued: issued,
      availabilityTotal: gift.limitedCount,
      title: gift.title.isNotEmpty
          ? gift.title
          : (gift.giftType == 'premium' ? 'Telegram Premium' : 'Star Gift'),
      number: gift.number,
      num: gift.number,
      slug: gift.slug,
      fromName: gift.fromName,
      fromPeerId: gift.fromPeerId,
      isUnique: gift.isUnique,
      backdropCenter: gift.backdropCenter,
      backdropCenterColor: gift.backdropCenter,
      backdropEdge: gift.backdropEdge,
      backdropEdgeColor: gift.backdropEdge,
      backdropPattern: gift.backdropPattern,
      backdropText: gift.backdropText,
      refunded: gift.refunded,
      converted: gift.converted,
      saved: gift.saved,
      savedId: savedId,
      canConvert: message.giftCanConvert || gift.canConvert,
      canSave: message.giftCanSave || gift.canSave,
      canUpgrade: message.giftCanUpgrade || gift.canUpgrade,
      modelName: gift.modelName,
      modelRarityLabel: message.giftModelRarityLabel,
      patternName: gift.patternName,
      patternRarityLabel: message.giftPatternRarityLabel,
      backdropName: gift.backdropName,
      backdropRarityLabel: message.giftBackdropRarityLabel,
      ownerName: gift.ownerName,
      ownerPeerId: message.giftOwnerPeerId,
      ownerAddress: message.giftOwnerAddress,
    );
  }

  void _openDetails(BuildContext context) {
    final item = _toStarGiftItem();
    final selfId = store.session.selfId;
    final ownerId = message.giftOwnerPeerId != 0
        ? message.giftOwnerPeerId
        : (message.isOut ? message.peerId : selfId);
    final isOwner = message.giftOwnerPeerId != 0
        ? message.giftOwnerPeerId == selfId
        : (!message.isOut && item.savedId.startsWith('u:'));
    StarGiftDetailModal.show(
      context,
      store,
      item,
      peerId: ownerId,
      isOwner: isOwner,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final isUnique = gift.isUnique;
    final centerColor = _giftRgbColor(
      gift.backdropCenter,
      p.accent,
    );
    final edgeColor = _giftRgbColor(
      gift.backdropEdge,
      Color.lerp(p.accent, Colors.black, 0.42) ?? p.accent,
    );
    final textOnUnique = gift.backdropText != 0
        ? _giftRgbColor(gift.backdropText, Colors.white)
        : Colors.white;
    final titleColor = isUnique ? textOnUnique : p.textPrimary;
    final subColor = isUnique
        ? textOnUnique.withValues(alpha: 0.84)
        : p.textSecondary;

    final ribbonText = _resolveRibbonText();
    final title = _resolveTitle();
    final valueLabel = _resolveValueLabel();
    final noteText = gift.message.isNotEmpty
        ? gift.message
        : (gift.giftType == 'premium' && gift.count > 0
            ? 'Telegram Premium subscription for ${gift.count} ${gift.count == 1 ? 'month' : 'months'}'
            : '');

    final cardRadius = BorderRadius.circular(20);
    final stickerWidget = SizedBox(
      width: 112,
      height: 112,
      child: !forPreview && gift.stickerDocId != 0
          ? _GiftStickerFrame(
              store: store,
              streamKey:
                  'gift:${message.peerId}:${message.msgId}:${gift.stickerDocId}',
              docId: gift.stickerDocId,
              size: 112,
              placeholder: Center(
                child: SolarIcon(
                  'gift',
                  size: 46,
                  color: isUnique ? textOnUnique : p.accent,
                ),
              ),
            )
          : Center(
              child: SolarIcon(
                'gift',
                size: 46,
                color: isUnique ? textOnUnique : p.accent,
              ),
            ),
    );

    final cardBody = Stack(
      clipBehavior: Clip.hardEdge,
      children: <Widget>[
        if (isUnique && message.giftPatternDocId != 0)
          Positioned.fill(
            child: GiftBackdropPatternOverlay(
              store: store,
              patternDocId: message.giftPatternDocId,
              color: gift.backdropPattern != 0
                  ? _giftRgbColor(gift.backdropPattern, textOnUnique)
                  : textOnUnique,
              opacity: 0.24,
              scatter: true,
              fallbackSparkles: false,
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              stickerWidget,
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: titleColor,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                  fontFamily: fontFamily,
                  fontFamilyFallback: ExteraTypography.fallbackChain,
                ),
              ),
              if (noteText.isNotEmpty) ...<Widget>[
                const SizedBox(height: 5),
                Text(
                  noteText,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: subColor,
                    fontSize: 12.5,
                    height: 1.3,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ],
              if (valueLabel.isNotEmpty) ...<Widget>[
                const SizedBox(height: 9),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isUnique
                        ? Colors.black.withValues(alpha: 0.24)
                        : p.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SolarIcon(
                        'star',
                        size: 12.5,
                        color: isUnique
                            ? const Color(0xFFFFD54F)
                            : const Color(0xFFFFB300),
                      ),
                      const SizedBox(width: 4.5),
                      Text(
                        valueLabel,
                        style: TextStyle(
                          color: isUnique ? Colors.white : p.textPrimary,
                          fontSize: 11.8,
                          fontWeight: FontWeight.w500,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _GiftViewButton(
                label: 'View',
                isUnique: isUnique,
                palette: p,
                fontFamily: fontFamily,
                onTap: forPreview ? null : () => _openDetails(context),
              ),
            ],
          ),
        ),
        if (ribbonText.isNotEmpty)
          Positioned(
            top: 14,
            right: -28,
            child: Transform.rotate(
              angle: 0.785398,
              child: Container(
                width: 106,
                padding: const EdgeInsets.symmetric(vertical: 3.5),
                color: isUnique
                    ? Colors.black.withValues(alpha: 0.34)
                    : p.accent.withValues(alpha: 0.88),
                alignment: Alignment.center,
                child: Text(
                  ribbonText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10.2,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    return SelectionContainer.disabled(
      child: SizedBox(
        width: 236,
        child: isUnique
            ? ClipRRect(
                borderRadius: cardRadius,
                child: CustomPaint(
                  foregroundPainter: GlassRimPainter(
                    borderRadius: cardRadius,
                    outlineStyle: config.glassOutlineStyle,
                    isDark: p.isDark,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.25),
                        radius: 0.95,
                        colors: <Color>[centerColor, edgeColor],
                      ),
                    ),
                    child: cardBody,
                  ),
                ),
              )
            : GlassSurface(
                palette: p,
                baseColor: p.inBubble,
                surfaceStyle: config.glassSurfaceStyle,
                outlineStyle: config.glassOutlineStyle,
                borderRadius: cardRadius,
                child: cardBody,
              ),
      ),
    );
  }
}

class _GiftViewButton extends StatefulWidget {
  const _GiftViewButton({
    required this.label,
    required this.isUnique,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final bool isUnique;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback? onTap;

  @override
  State<_GiftViewButton> createState() => _GiftViewButtonState();
}

class _GiftViewButtonState extends State<_GiftViewButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = widget.isUnique
        ? Colors.white.withValues(alpha: _hovered ? 0.26 : 0.18)
        : p.accent.withValues(alpha: _hovered ? 0.22 : 0.14);
    final fg = widget.isUnique ? Colors.white : p.accent;

    return MouseRegion(
      cursor:
          widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: double.infinity,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: fg,
              fontSize: 13.0,
              fontWeight: FontWeight.w500,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}

