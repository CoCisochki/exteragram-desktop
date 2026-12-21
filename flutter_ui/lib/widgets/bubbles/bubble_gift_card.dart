import 'package:flutter/material.dart';

import '../../kit/extera_kit.dart';
import '../../models/chat_models.dart';
import '../../state/chat_store.dart';
import '../../state/extera_config.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../animated_media_frame.dart';
import '../glass_surface.dart';
import '../profile_modal.dart';
import '../settings/settings_routes.dart';
import '../solar_icon.dart';
import '../star_gift_shop_modal.dart';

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

  void _openDetails(BuildContext context) {
    showExteraDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _GiftDetailsDialog(
        message: message,
        gift: gift,
        palette: palette,
        config: config,
        store: store,
      ),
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

class _GiftDetailsDialog extends StatefulWidget {
  const _GiftDetailsDialog({
    required this.message,
    required this.gift,
    required this.palette,
    required this.config,
    required this.store,
  });

  final ChatMessage message;
  final MessageGiftData gift;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;

  @override
  State<_GiftDetailsDialog> createState() => _GiftDetailsDialogState();
}

class _GiftDetailsDialogState extends State<_GiftDetailsDialog> {
  late bool _saved;
  bool _pinned = false;
  late bool _converted;

  @override
  void initState() {
    super.initState();
    _saved = widget.gift.saved;
    _converted = widget.gift.converted;
  }

  String _statusText() {
    final gift = widget.gift;
    final statuses = <String>[
      if (_saved) 'Saved to Profile',
      if (_converted) 'Converted to Stars',
      if (gift.upgraded) 'Upgraded to Collectible',
      if (gift.refunded) 'Refunded',
    ];
    return statuses.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final gift = widget.gift;
    final p = widget.palette;
    final config = widget.config;
    final store = widget.store;
    final ff = ExteraTypography.fontFamily(config.fontMode);
    final isUnique = gift.isUnique;
    final centerColor = _giftRgbColor(gift.backdropCenter, p.accent);
    final edgeColor = _giftRgbColor(
      gift.backdropEdge,
      Color.lerp(p.accent, Colors.black, 0.42) ?? p.accent,
    );
    final title = gift.giftType == 'premium'
        ? 'Telegram Premium'
        : (gift.title.isNotEmpty
            ? gift.title
            : (gift.anonymous ? 'Anonymous Gift' : 'Gift'));
    final subtitle = isUnique && gift.number > 0
        ? 'Collectible #${gift.number}'
        : (gift.limitedCount > 0
            ? '${gift.limitedLeft} of ${gift.limitedCount} remaining'
            : (gift.giftType == 'premium' && gift.count > 0
                ? '${gift.count} months subscription'
                : 'Star Gift'));
    final status = _statusText();
    final managePeerId =
        message.peerId != 0 ? message.peerId : store.session.selfId;
    final canManage =
        gift.savedId.isNotEmpty && managePeerId != 0 && !_converted && !gift.refunded;
    final convertStars =
        gift.starsConverted > 0 ? gift.starsConverted : gift.stars;
    final sendBackPeerId =
        gift.fromPeerId != 0 ? gift.fromPeerId : message.peerId;
    final sendBackTitle = gift.fromName.isNotEmpty
        ? gift.fromName
        : (store.peerInfo?.peerId == sendBackPeerId
            ? store.peerInfo!.title
            : null);

    return ExteraDialogShell(
      palette: p,
      config: config,
      title: 'Gift Details',
      fontFamily: ff,
      width: 400,
      maxHeight: 620,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                decoration: BoxDecoration(
                  gradient: isUnique
                      ? RadialGradient(
                          center: const Alignment(0, -0.25),
                          radius: 0.95,
                          colors: <Color>[centerColor, edgeColor],
                        )
                      : LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: <Color>[
                            p.accent.withValues(alpha: 0.18),
                            p.accent.withValues(alpha: 0.06),
                          ],
                        ),
                ),
                child: Column(
                  children: <Widget>[
                    SizedBox(
                      width: 120,
                      height: 120,
                      child: gift.stickerDocId != 0
                          ? _GiftStickerFrame(
                              store: store,
                              streamKey:
                                  'gift_dlg:${message.peerId}:${message.msgId}:${gift.stickerDocId}',
                              docId: gift.stickerDocId,
                              size: 120,
                              placeholder: Center(
                                child: SolarIcon(
                                  'gift',
                                  size: 52,
                                  color: isUnique ? Colors.white : p.accent,
                                ),
                              ),
                            )
                          : Center(
                              child: SolarIcon(
                                'gift',
                                size: 52,
                                color: isUnique ? Colors.white : p.accent,
                              ),
                            ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isUnique ? Colors.white : p.textPrimary,
                        fontSize: 17.0,
                        fontWeight: FontWeight.w500,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isUnique
                            ? Colors.white.withValues(alpha: 0.82)
                            : p.textSecondary,
                        fontSize: 12.5,
                        fontFamily: ff,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            ExteraSectionCard(
              palette: p,
              radius: config.sectionRadius,
              dividerIndent: 16.0,
              children: <Widget>[
                _GiftDetailRow(
                  label: 'From',
                  value: gift.anonymous
                      ? 'Anonymous'
                      : (gift.fromName.isNotEmpty ? gift.fromName : 'Unknown'),
                  accentValue: !gift.anonymous && gift.fromPeerId != 0,
                  palette: p,
                  fontFamily: ff,
                  onTap: !gift.anonymous && gift.fromPeerId != 0
                      ? () {
                          Navigator.of(context).pop();
                          showPeerProfileModal(
                            context,
                            store,
                            peerId: gift.fromPeerId,
                          );
                        }
                      : null,
                ),
                if (gift.stars > 0)
                  _GiftDetailRow(
                    label: 'Value',
                    value: '${gift.stars} Stars',
                    palette: p,
                    fontFamily: ff,
                  ),
                if (gift.starsConverted > 0)
                  _GiftDetailRow(
                    label: 'Converted Value',
                    value: '${gift.starsConverted} Stars',
                    palette: p,
                    fontFamily: ff,
                  ),
                if (status.isNotEmpty)
                  _GiftDetailRow(
                    label: 'Status',
                    value: status,
                    palette: p,
                    fontFamily: ff,
                  ),
                if (gift.ownerName.isNotEmpty)
                  _GiftDetailRow(
                    label: 'Owner',
                    value: gift.ownerName,
                    palette: p,
                    fontFamily: ff,
                  ),
                if (gift.modelName.isNotEmpty)
                  _GiftDetailRow(
                    label: 'Model',
                    value: gift.modelName,
                    palette: p,
                    fontFamily: ff,
                  ),
                if (gift.patternName.isNotEmpty)
                  _GiftDetailRow(
                    label: 'Pattern',
                    value: gift.patternName,
                    palette: p,
                    fontFamily: ff,
                  ),
                if (gift.backdropName.isNotEmpty)
                  _GiftDetailRow(
                    label: 'Backdrop',
                    value: gift.backdropName,
                    palette: p,
                    fontFamily: ff,
                  ),
              ],
            ),
            if (gift.message.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.settingsCard,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  gift.message,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.0,
                    height: 1.35,
                    fontFamily: ff,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
              ),
            ],
            if (canManage && gift.canSave) ...<Widget>[
              const SizedBox(height: 12),
              ExteraTonalButton(
                palette: p,
                fontFamily: ff,
                label: _saved ? 'Hide from Profile' : 'Display on Profile',
                onTap: () {
                  final next = !_saved;
                  store.manageStarGift(
                    managePeerId,
                    gift.savedId,
                    next ? 'save' : 'unsave',
                  );
                  setState(() => _saved = next);
                  store.showToast(
                    next
                        ? 'Displayed gift on profile'
                        : 'Hidden gift from profile',
                  );
                },
              ),
            ],
            if (canManage && isUnique && _saved) ...<Widget>[
              const SizedBox(height: 8),
              ExteraTonalButton(
                palette: p,
                fontFamily: ff,
                label: _pinned ? 'Unpin' : 'Pin',
                onTap: () {
                  final next = !_pinned;
                  store.manageStarGift(
                    managePeerId,
                    gift.savedId,
                    next ? 'pin' : 'unpin',
                  );
                  setState(() => _pinned = next);
                  store.showToast(next ? 'Gift pinned' : 'Gift unpinned');
                },
              ),
            ],
            if (canManage && gift.canConvert && convertStars > 0) ...<Widget>[
              const SizedBox(height: 8),
              ExteraTonalButton(
                palette: p,
                fontFamily: ff,
                label: 'Convert to $convertStars Stars',
                onTap: () async {
                  final confirmed = await showExteraConfirmDialog(
                    context,
                    palette: p,
                    config: config,
                    fontFamily: ff,
                    title: 'Convert Gift',
                    message:
                        'Convert this gift into $convertStars Stars? This action cannot be undone.',
                    confirmLabel: 'Convert',
                    destructive: true,
                  );
                  if (!confirmed || !context.mounted) {
                    return;
                  }
                  store.manageStarGift(managePeerId, gift.savedId, 'convert');
                  setState(() => _converted = true);
                  store.showToast('Converted to $convertStars Stars');
                  Navigator.of(context).pop();
                },
              ),
            ],
            if (sendBackPeerId != 0 &&
                sendBackPeerId != store.session.selfId) ...<Widget>[
              const SizedBox(height: 8),
              ExteraPrimaryButton(
                palette: p,
                fontFamily: ff,
                label: 'Send Gift Back',
                onTap: () {
                  final nav = Navigator.of(context);
                  nav.pop();
                  showSendStarGiftModal(
                    context,
                    store,
                    peerId: sendBackPeerId,
                    peerTitle: sendBackTitle,
                  );
                },
              ),
            ],
            const SizedBox(height: 10),
            ExteraTonalButton(
              palette: p,
              fontFamily: ff,
              label: 'Close',
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class _GiftDetailRow extends StatelessWidget {
  const _GiftDetailRow({
    required this.label,
    required this.value,
    required this.palette,
    required this.fontFamily,
    this.accentValue = false,
    this.onTap,
  });

  final String label;
  final String value;
  final ExteraPalette palette;
  final String fontFamily;
  final bool accentValue;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13.0,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: accentValue ? palette.accent : palette.textPrimary,
                fontSize: 13.0,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) {
      return row;
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: row,
      ),
    );
  }
}
