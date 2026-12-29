part of '../star_gift_detail_modal.dart';

class _GiftArtPreview extends StatefulWidget {
  const _GiftArtPreview({
    required this.store,
    required this.streamKey,
    required this.docId,
    required this.size,
    required this.animate,
    required this.fallbackColor,
  });

  final ChatStore store;
  final String streamKey;
  final int docId;
  final double size;
  final bool animate;
  final Color fallbackColor;

  @override
  State<_GiftArtPreview> createState() => _GiftArtPreviewState();
}

class _GiftArtPreviewState extends State<_GiftArtPreview> {
  @override
  void initState() {
    super.initState();
    if (widget.docId != 0) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  void didUpdateWidget(covariant _GiftArtPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.docId != 0 &&
        (oldWidget.store != widget.store || oldWidget.docId != widget.docId)) {
      widget.store.ensureDocThumbById(widget.docId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.docId == 0) {
      return SolarIcon(
        'gift',
        size: widget.size * 0.5,
        color: widget.fallbackColor,
      );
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
            : SolarIcon(
                'gift',
                size: widget.size * 0.5,
                color: widget.fallbackColor,
              );
        if (!widget.animate) {
          return fallback;
        }
        return AnimatedMediaFrame(
          store: widget.store,
          streamKey: widget.streamKey,
          docId: widget.docId,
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

class _TraitRow extends StatelessWidget {
  const _TraitRow({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.value,
    this.subtitle = '',
    this.rarityText = '',
    this.rarityColor,
    this.swatchColor,
    this.ownerPeerId = 0,
    this.avatarSize = 20.0,
    this.leadingWidget,
    this.isTonWallet = false,
    this.valueAccent = false,
    this.actionPillLabel = '',
    this.onActionPillTap,
    this.trailingHelpTap,
    this.maxLines = 2,
    this.store,
    this.onTap,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String label;
  final String value;
  final String subtitle;
  final String rarityText;
  final Color? rarityColor;
  final Color? swatchColor;
  final int ownerPeerId;
  final double avatarSize;
  final Widget? leadingWidget;
  final bool isTonWallet;
  final bool valueAccent;
  final String actionPillLabel;
  final VoidCallback? onActionPillTap;
  final VoidCallback? trailingHelpTap;
  final int maxLines;
  final ChatStore? store;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final pillColor = rarityColor ?? _kTonBlue;
    final labelBg = p.isDark
        ? Colors.white.withValues(alpha: 0.04)
        : Colors.black.withValues(alpha: 0.03);
    final valueColor = valueAccent
        ? p.accent
        : (p.isDark ? Colors.white : p.textPrimary);

    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            width: 108,
            color: labelBg,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12.8,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
          Container(
            width: 1.0,
            color: p.divider.withValues(alpha: 0.65),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9.5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      if (leadingWidget != null) leadingWidget!,
                      if (ownerPeerId != 0 && store != null) ...<Widget>[
                        PeerAvatar(
                          size: avatarSize,
                          colorIndex: ownerPeerId % 7,
                          initials: value.isNotEmpty
                              ? value.characters.first.toUpperCase()
                              : '?',
                          store: store,
                          peerId: ownerPeerId,
                          avatarCorners: avatarSize / 2,
                        ),
                        const SizedBox(width: 7),
                      ] else if (isTonWallet) ...<Widget>[
                        const TonDiamondIcon(size: 16, color: _kTonBlue),
                        const SizedBox(width: 6),
                      ],
                      if (swatchColor != null) ...<Widget>[
                        Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: swatchColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                              width: 0.7,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text.rich(
                          TextSpan(
                            children: buildAppleEmojiSpans(
                              value,
                              style: TextStyle(
                                color: valueColor,
                                fontSize: 13.0,
                                fontWeight: FontWeight.w500,
                                height: 1.28,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ),
                          maxLines: maxLines,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.left,
                        ),
                      ),
                      if (rarityText.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.8,
                          ),
                          decoration: BoxDecoration(
                            color: pillColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            rarityText,
                            style: TextStyle(
                              color: pillColor,
                              fontSize: 10.6,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ),
                      ],
                      if (actionPillLabel.isNotEmpty &&
                          onActionPillTap != null) ...<Widget>[
                        const SizedBox(width: 8),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onActionPillTap,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: p.accentSoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                actionPillLabel,
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: fontFamily,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (trailingHelpTap != null) ...<Widget>[
                        const SizedBox(width: 6),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: trailingHelpTap,
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: SolarIcon(
                                'help',
                                size: 15,
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (subtitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.2,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ],
                ],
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

class _HeroGlassPillButton extends StatefulWidget {
  const _HeroGlassPillButton({
    required this.icon,
    required this.label,
    required this.fgColor,
    required this.bgColor,
    required this.fontFamily,
    required this.onTap,
    this.locked = false,
  });

  final String icon;
  final String label;
  final Color fgColor;
  final Color bgColor;
  final String fontFamily;
  final VoidCallback onTap;
  final bool locked;

  @override
  State<_HeroGlassPillButton> createState() => _HeroGlassPillButtonState();
}

class _HeroGlassPillButtonState extends State<_HeroGlassPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final effectiveFg = widget.locked
        ? widget.fgColor.withValues(alpha: 0.68)
        : widget.fgColor;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: _hovered
                ? Color.lerp(widget.bgColor, widget.fgColor, 0.14)!
                : widget.bgColor,
            borderRadius: BorderRadius.circular(18.6),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SolarIcon(widget.icon, size: 20, color: effectiveFg),
              const SizedBox(height: 3.5),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (widget.locked) ...<Widget>[
                    SolarIcon('privacy', size: 11, color: effectiveFg),
                    const SizedBox(width: 3),
                  ],
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: effectiveFg,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        fontFamily: widget.fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleFloatingBtn extends StatefulWidget {
  const _CircleFloatingBtn({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final String icon;
  final String tooltip;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  State<_CircleFloatingBtn> createState() => _CircleFloatingBtnState();
}

class _CircleFloatingBtnState extends State<_CircleFloatingBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _hovered
                  ? Color.lerp(widget.bg, widget.fg, 0.14)!
                  : widget.bg,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: SolarIcon(widget.icon, size: 17, color: widget.fg),
          ),
        ),
      ),
    );
  }
}

String giftRarityLabelText(String label, int permille) {
  final clean = label.trim();
  if (clean.isNotEmpty) {
    if (permille > 0 && !clean.contains('%')) {
      final pct = permille / 10.0;
      final pctStr = pct == pct.roundToDouble()
          ? '${pct.toInt()}%'
          : '${pct.toStringAsFixed(1)}%';
      return '$clean · $pctStr';
    }
    return clean;
  }
  if (permille > 0) {
    final pct = permille / 10.0;
    return pct == pct.roundToDouble()
        ? '${pct.toInt()}%'
        : '${pct.toStringAsFixed(1)}%';
  }
  return '';
}

Color giftRarityColor(String label, int permille) {
  final lower = label.trim().toLowerCase();
  if (lower.startsWith('legendary')) {
    return const Color(0xFFE09B1F);
  }
  if (lower.startsWith('epic')) {
    return const Color(0xFF8E5CD9);
  }
  if (lower.startsWith('rare')) {
    return const Color(0xFF3390EC);
  }
  if (lower.startsWith('uncommon')) {
    return const Color(0xFF2EA44F);
  }
  if (permille > 0) {
    if (permille <= 5) return const Color(0xFFE09B1F);
    if (permille <= 20) return const Color(0xFF8E5CD9);
    if (permille <= 50) return const Color(0xFF3390EC);
    if (permille <= 150) return const Color(0xFF2EA44F);
  }
  return _kTonBlue;
}

String formatGiftCurrencyValue(int amount, String currency) {
  if (amount <= 0) {
    return '';
  }
  final cur = currency.trim().toUpperCase();
  if (cur.isEmpty || cur == 'XTR' || cur == 'STARS') {
    return '${_StarGiftDetailDialogState._formatCount(amount)} Stars';
  }
  if (cur == 'TON') {
    return '${_StarGiftDetailDialogState._formatTon(amount)} TON';
  }
  final major = amount / 100.0;
  final formatted = major.truncateToDouble() == major
      ? _StarGiftDetailDialogState._formatCount(major.toInt())
      : major.toStringAsFixed(2);
  return switch (cur) {
    'USD' => '\$$formatted',
    'EUR' => '€$formatted',
    'GBP' => '£$formatted',
    'RUB' => '$formatted ₽',
    _ => '$formatted $cur',
  };
}

class GiftBackdropPatternOverlay extends StatelessWidget {
  const GiftBackdropPatternOverlay({
    super.key,
    required this.store,
    required this.patternDocId,
    required this.color,
    this.opacity = 0.24,
    this.scatter = true,
    this.fallbackSparkles = true,
  });

  final ChatStore store;
  final int patternDocId;
  final Color color;
  final double opacity;
  final bool scatter;
  final bool fallbackSparkles;

  @override
  Widget build(BuildContext context) {
    return TelegramGiftPatternOverlay(
      store: store,
      patternDocId: patternDocId,
      patternColor: color,
      small: !scatter,
      opacityScale: (opacity / 0.25).clamp(0.2, 2.0),
      showFallbackWhenEmpty: fallbackSparkles,
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.palette,
    required this.fontFamily,
    required this.text,
  });

  final ExteraPalette palette;
  final String fontFamily;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: palette.danger.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          SolarIcon('info', size: 16, color: palette.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: palette.danger,
                fontSize: 12.2,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

