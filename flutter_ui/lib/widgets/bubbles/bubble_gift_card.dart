import 'package:flutter/material.dart';

import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_theme.dart';
import '../glass_surface.dart';
import '../gift_visual_helpers.dart';
import '../solar_icon.dart';
import '../star_gift_detail_modal.dart';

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

  void _openDetails(BuildContext context, {String? initialPanel}) {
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
      initialPanel: initialPanel,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final isUnique = gift.isUnique;
    final centerColor = resolveGiftBackdropRgb(gift.backdropCenter, p.accent);
    final edgeColor = resolveGiftBackdropRgb(
      gift.backdropEdge,
      Color.lerp(p.accent, Colors.black, 0.42) ?? p.accent,
    );
    final patternColor = resolveGiftBackdropRgb(
      gift.backdropPattern,
      gift.backdropText != 0
          ? resolveGiftBackdropRgb(gift.backdropText, Colors.white)
          : Colors.white,
    );
    final textOnUnique = resolveGiftBackdropRgb(gift.backdropText, Colors.white);
    final titleColor = isUnique ? textOnUnique : p.textPrimary;
    final subColor = isUnique
        ? textOnUnique.withValues(alpha: 0.84)
        : p.textSecondary;

    final ribbonText = _resolveRibbonText();
    final title = _resolveTitle();
    final valueLabel = _resolveValueLabel();
    final canUpgrade =
        !isUnique && (message.giftCanUpgrade || gift.canUpgrade);
    final traitParts = <String>[
      if (gift.modelName.isNotEmpty) gift.modelName,
      if (gift.backdropName.isNotEmpty) gift.backdropName,
    ];
    final traitSummary = traitParts.join(' / ');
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
          ? TelegramGiftStickerThumb(
              store: store,
              streamKey:
                  'gift:${message.peerId}:${message.msgId}:${gift.stickerDocId}',
              docId: gift.stickerDocId,
              size: 112,
              animate: true,
              fallbackColor: isUnique ? textOnUnique : p.accent,
            )
          : Center(
              child: SolarIcon(
                'gift',
                size: 46,
                color: isUnique ? textOnUnique : p.accent,
              ),
            ),
    );

    final ribbonColors = isUnique
        ? <Color>[
            edgeColor,
            Color.lerp(edgeColor, patternColor, 0.35) ?? patternColor,
          ]
        : <Color>[
            p.accent,
            Color.lerp(p.accent, Colors.black, 0.16) ?? p.accent,
          ];

    final cardBody = Stack(
      clipBehavior: Clip.hardEdge,
      children: <Widget>[
        if (isUnique && message.giftPatternDocId != 0)
          Positioned.fill(
            child: TelegramGiftPatternOverlay(
              store: store,
              patternDocId: message.giftPatternDocId,
              patternColor: patternColor,
              small: true,
              opacityScale: 1.0,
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
                  fontWeight: FontWeight.w600,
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
              if (isUnique && traitSummary.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  traitSummary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: subColor,
                    fontSize: 11.4,
                    fontWeight: FontWeight.w500,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ] else if (valueLabel.isNotEmpty) ...<Widget>[
                const SizedBox(height: 9),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const SolarIcon(
                        'star',
                        size: 12.5,
                        color: Color(0xFFFFB300),
                      ),
                      const SizedBox(width: 4.5),
                      Text(
                        valueLabel,
                        style: TextStyle(
                          color: p.textPrimary,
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
              if (canUpgrade) ...<Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _GiftViewButton(
                        label: 'View',
                        isUnique: isUnique,
                        isPrimary: false,
                        palette: p,
                        fontFamily: fontFamily,
                        onTap: forPreview ? null : () => _openDetails(context),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _GiftViewButton(
                        label: 'Upgrade',
                        isUnique: isUnique,
                        isPrimary: true,
                        palette: p,
                        fontFamily: fontFamily,
                        onTap: forPreview
                            ? null
                            : () => _openDetails(
                                  context,
                                  initialPanel: 'upgrade',
                                ),
                      ),
                    ),
                  ],
                ),
              ] else
                _GiftViewButton(
                  label: 'View',
                  isUnique: isUnique,
                  isPrimary: false,
                  palette: p,
                  fontFamily: fontFamily,
                  onTap: forPreview ? null : () => _openDetails(context),
                ),
            ],
          ),
        ),
        if (ribbonText.isNotEmpty)
          TelegramDiagonalRibbon(
            label: ribbonText,
            gradientColors: ribbonColors,
            topOffset: 12,
            fontSize: 9.8,
            fontFamily: fontFamily,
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
    required this.isPrimary,
    required this.palette,
    required this.fontFamily,
    required this.onTap,
  });

  final String label;
  final bool isUnique;
  final bool isPrimary;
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
    final Color bg;
    final Color fg;
    if (widget.isPrimary) {
      bg = _hovered
          ? (Color.lerp(p.accent, Colors.white, 0.12) ?? p.accent)
          : p.accent;
      fg = Colors.white;
    } else if (widget.isUnique) {
      bg = Colors.white.withValues(alpha: _hovered ? 0.26 : 0.18);
      fg = Colors.white;
    } else {
      bg = p.accent.withValues(alpha: _hovered ? 0.22 : 0.14);
      fg = p.accent;
    }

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
              fontWeight: FontWeight.w600,
              fontFamily: widget.fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
        ),
      ),
    );
  }
}
