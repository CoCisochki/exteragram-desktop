part of '../extera_prefs_pages.dart';

class _StickerLiveWallpaperPreview extends StatelessWidget {
  const _StickerLiveWallpaperPreview({
    required this.palette,
    required this.config,
    required this.fontFamily,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final sizeNorm = ((config.stickerSize - 4.0) / 16.0).clamp(0.0, 1.0);
    final stickerDim = 68.0 + sizeNorm * 58.0;
    final stickerRadius = switch (config.stickerShape) {
      StickerShape.sharp => 4.0,
      StickerShape.rounded => 16.0,
      StickerShape.bubble => (config.bubbleRadius - 2.0).clamp(6.0, 16.0),
    };
    final inBubble = config.stickerShape == StickerShape.bubble;
    final replyAccent = config.replyColors ? p.inReplyLine : p.textSecondary;
    final replyBg = config.replyBackground
        ? replyAccent.withValues(alpha: 0.14)
        : Colors.transparent;
    final duration = Material3Tokens.durationFor(
      config.transitionMode,
      springMs: 200,
      standardMs: 130,
    );
    final curve = Material3Tokens.curveFor(config.transitionMode);

    final timePill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: p.serviceBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '11:13 PM',
            style: TextStyle(
              color: p.serviceText,
              fontSize: 10.0,
              fontWeight: FontWeight.w500,
              fontFamily: fontFamily,
              fontFamilyFallback: ExteraTypography.fallbackChain,
            ),
          ),
          const SizedBox(width: 3),
          SolarIcon('check_double', size: 11, color: p.serviceText),
        ],
      ),
    );

    final stickerArt = AnimatedContainer(
      duration: duration,
      curve: curve,
      width: stickerDim,
      height: stickerDim,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(stickerRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color.lerp(p.accent, const Color(0xFF4F6D7A), 0.45)!,
            Color.lerp(p.outBubble, const Color(0xFF1F2A36), 0.45)!,
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Center(
            child: SolarIcon(
              'sticker',
              size: (stickerDim * 0.48).clamp(28.0, 56.0),
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
          if (config.stickerTimeMode == StickerTimeMode.standard)
            Positioned(
              right: 6,
              bottom: 6,
              child: timePill,
            ),
        ],
      ),
    );

    return SizedBox(
      width: double.infinity,
      height: 224,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ChatWallpaper(
            palette: p,
            showPattern: config.showWallpaperPattern,
            patternIntensity: config.wallpaperPatternIntensity,
            presetId: config.wallpaperPresetId,
            customWallpaperPath: config.customWallpaperPath,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
                      decoration: BoxDecoration(
                        color: p.inBubble,
                        borderRadius: BorderRadius.circular(
                          config.bubbleRadius.clamp(6.0, 16.0),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            'immat0x1',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 12.0,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'wow',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 12.5,
                              fontFamily: fontFamily,
                              fontFamilyFallback:
                                  ExteraTypography.fallbackChain,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        if (config.stickerTimeMode ==
                            StickerTimeMode.side) ...<Widget>[
                          timePill,
                          const SizedBox(width: 6),
                        ],
                        AnimatedContainer(
                          duration: duration,
                          curve: curve,
                          padding: EdgeInsets.all(inBubble ? 6.0 : 0.0),
                          decoration: BoxDecoration(
                            color: inBubble ? p.outBubble : Colors.transparent,
                            borderRadius: BorderRadius.circular(
                              inBubble
                                  ? config.bubbleRadius.clamp(6.0, 18.0)
                                  : stickerRadius,
                            ),
                          ),
                          child: stickerArt,
                        ),
                      ],
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 230),
                    padding: const EdgeInsets.fromLTRB(9, 7, 10, 6),
                    decoration: BoxDecoration(
                      color: p.inBubble,
                      borderRadius: BorderRadius.circular(
                        config.bubbleRadius.clamp(6.0, 17.0),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.fromLTRB(0, 3, 8, 3),
                          decoration: BoxDecoration(
                            color: replyBg,
                            borderRadius: BorderRadius.circular(
                              ExteraTokens.replyRadius,
                            ),
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  width: 2.5,
                                  decoration: BoxDecoration(
                                    color: replyAccent,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: p.accentSoft,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Center(
                                    child: SolarIcon(
                                      'sticker',
                                      size: 14,
                                      color: p.accent,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Text(
                                      '8055',
                                      style: TextStyle(
                                        color: replyAccent,
                                        fontSize: 11.0,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                    Text(
                                      'Sticker',
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 11.0,
                                        fontFamily: fontFamily,
                                        fontFamilyFallback:
                                            ExteraTypography.fallbackChain,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Text(
                              'woah, so cute!',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13.0,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Text(
                              '11:15 PM',
                              style: TextStyle(
                                color: p.inTime,
                                fontSize: 10.0,
                                fontFamily: fontFamily,
                                fontFamilyFallback:
                                    ExteraTypography.fallbackChain,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StickerShapeSelector extends StatelessWidget {
  const _StickerShapeSelector({
    required this.palette,
    required this.config,
    required this.fontFamily,
    required this.selected,
    required this.onSelect,
  });

  final ExteraPalette palette;
  final ExteraConfig config;
  final String? fontFamily;
  final StickerShape selected;
  final ValueChanged<StickerShape> onSelect;

  @override
  Widget build(BuildContext context) {
    final items = <(StickerShape, String, BorderRadius)>[
      (StickerShape.sharp, 'Default', BorderRadius.circular(3)),
      (StickerShape.rounded, 'Rounded', BorderRadius.circular(11)),
      (
        StickerShape.bubble,
        'Message',
        const BorderRadius.only(
          topLeft: Radius.circular(14),
          topRight: Radius.circular(14),
          bottomRight: Radius.circular(14),
          bottomLeft: Radius.circular(4),
        ),
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: _StickerShapeTile(
                palette: palette,
                fontFamily: fontFamily,
                label: items[i].$2,
                shapeRadius: items[i].$3,
                selected: selected == items[i].$1,
                onTap: () => onSelect(items[i].$1),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StickerShapeTile extends StatelessWidget {
  const _StickerShapeTile({
    required this.palette,
    required this.fontFamily,
    required this.label,
    required this.shapeRadius,
    required this.selected,
    required this.onTap,
  });

  final ExteraPalette palette;
  final String? fontFamily;
  final String label;
  final BorderRadius shapeRadius;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final boxBg = p.isDark
        ? Colors.white.withValues(alpha: 0.045)
        : Colors.black.withValues(alpha: 0.035);
    final fill = p.textMuted.withValues(alpha: p.isDark ? 0.28 : 0.22);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: <Widget>[
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 66,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: boxBg,
                borderRadius: BorderRadius.circular(14),
                border: selected
                    ? Border.all(color: p.accent, width: 2.0)
                    : null,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: shapeRadius,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? p.accent : p.textSecondary,
                fontSize: 12.8,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                fontFamily: fontFamily,
                fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
