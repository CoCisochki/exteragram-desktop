part of '../bubble_rich_cards.dart';

class BubblePaidMediaCard extends StatelessWidget {
  const BubblePaidMediaCard({
    super.key,
    required this.message,
    required this.paidMedia,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    this.forPreview = false,
  });

  final ChatMessage message;
  final PaidMediaData paidMedia;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fontFamily = ExteraTypography.fontFamily(config.fontMode);
    final ratio = (paidMedia.previewWidth > 0 && paidMedia.previewHeight > 0)
        ? (paidMedia.previewWidth / paidMedia.previewHeight).clamp(0.7, 1.8)
        : 1.33;
    const width = 264.0;
    final height = (width / ratio).clamp(150.0, 260.0);

    if (paidMedia.unlocked) {
      final firstPath =
          paidMedia.localPaths.isNotEmpty ? paidMedia.localPaths.first : '';
      final firstDocId =
          paidMedia.docIds.isNotEmpty ? paidMedia.docIds.first : 0;
      return MouseRegion(
        cursor: forPreview ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: forPreview
              ? null
              : () => showMediaViewerDialog(
                    context,
                    store,
                    initialMessage: message,
                  ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: width,
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (firstPath.isNotEmpty)
                    Image.file(
                      File(firstPath),
                      cacheWidth: 528,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => firstDocId != 0
                          ? ValueListenableBuilder<int>(
                              valueListenable:
                                  store.docThumbByIdNotifier(firstDocId),
                              builder: (context, _, __) {
                                final bytes = store.docThumbById(firstDocId);
                                if (bytes != null) {
                                  return Image.memory(
                                    bytes,
                                    cacheWidth: 528,
                                    fit: BoxFit.cover,
                                  );
                                }
                                return ColoredBox(
                                  color: p.accentSoft,
                                  child: Center(
                                    child: SolarIcon(
                                      'photo',
                                      size: 28,
                                      color: p.accent,
                                    ),
                                  ),
                                );
                              },
                            )
                          : ColoredBox(
                              color: p.accentSoft,
                              child: Center(
                                child: SolarIcon(
                                  'photo',
                                  size: 28,
                                  color: p.accent,
                                ),
                              ),
                            ),
                    )
                  else if (firstDocId != 0)
                    ValueListenableBuilder<int>(
                      valueListenable: store.docThumbByIdNotifier(firstDocId),
                      builder: (context, _, __) {
                        final bytes = store.docThumbById(firstDocId);
                        if (bytes != null) {
                          return Image.memory(
                            bytes,
                            cacheWidth: 528,
                            fit: BoxFit.cover,
                          );
                        }
                        return ColoredBox(
                          color: p.accentSoft,
                          child: Center(
                            child: SolarIcon('photo', size: 28, color: p.accent),
                          ),
                        );
                      },
                    )
                  else
                    ColoredBox(
                      color: p.accentSoft,
                      child: Center(
                        child: SolarIcon('photo', size: 28, color: p.accent),
                      ),
                    ),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.56),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const SolarIcon(
                            'star',
                            size: 12,
                            color: Color(0xFFFFC107),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            paidMedia.mediaCount > 1
                                ? '${paidMedia.mediaCount} unlocked'
                                : 'Unlocked',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFamily: fontFamily,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final firstThumbDocId =
        paidMedia.docIds.isNotEmpty ? paidMedia.docIds.first : 0;
    final allowChromeBlur =
        PerformanceController.instance.policy.allowChromeBlur;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (allowChromeBlur && firstThumbDocId != 0)
              ValueListenableBuilder<int>(
                valueListenable: store.docThumbByIdNotifier(firstThumbDocId),
                builder: (context, _, __) {
                  final bytes = store.docThumbById(firstThumbDocId);
                  if (bytes != null) {
                    return Image.memory(
                      bytes,
                      cacheWidth: 264,
                      fit: BoxFit.cover,
                    );
                  }
                  return ColoredBox(color: p.accent.withValues(alpha: 0.25));
                },
              )
            else
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      p.accent.withValues(alpha: 0.35),
                      p.elevatedBg,
                    ],
                  ),
                ),
              ),
            exteraOptionalBlur(
              enabled: allowChromeBlur,
              sigmaX: 20,
              sigmaY: 20,
              child: Container(
                color: allowChromeBlur
                    ? Colors.black.withValues(alpha: 0.36)
                    : Color.lerp(p.accent, const Color(0xFF11151C), 0.78)!,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        paidMedia.mediaCount > 1
                            ? '${paidMedia.mediaCount} Paid Media'
                            : 'Paid Media',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    MouseRegion(
                      cursor: forPreview
                          ? MouseCursor.defer
                          : SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: forPreview
                            ? null
                            : () => store.unlockPaidMedia(
                                  message.peerId,
                                  message.msgId,
                                ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const SolarIcon(
                                'star',
                                size: 15,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Unlock for ${paidMedia.starsAmount} Stars',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: fontFamily,
                                  fontFamilyFallback:
                                      ExteraTypography.fallbackChain,
                                ),
                              ),
                            ],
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
      ),
    );
  }
}

class BubbleLocationCard extends StatefulWidget {
  const BubbleLocationCard({
    super.key,
    required this.message,
    required this.palette,
    required this.config,
    required this.store,
    required this.textColor,
    required this.isOut,
    required this.forPreview,
  });

  final ChatMessage message;
  final ExteraPalette palette;
  final ExteraConfig config;
  final ChatStore store;
  final Color textColor;
  final bool isOut;
  final bool forPreview;

  @override
  State<BubbleLocationCard> createState() => _BubbleLocationCardState();
}

class _BubbleLocationCardState extends State<BubbleLocationCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          !widget.forPreview &&
          ExteraMotion.animationsEnabled(context)) {
        _pulseCtrl.repeat();
      }
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  ({double? lat, double? lon}) _resolveCoords() {
    final msg = widget.message;
    if (msg.locationLat != null && msg.locationLon != null) {
      return (lat: msg.locationLat, lon: msg.locationLon);
    }
    final coordMatch = RegExp(
      r'(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)',
    ).firstMatch('${msg.venueAddress}\n${msg.venueTitle}');
    if (coordMatch != null) {
      return (
        lat: double.tryParse(coordMatch.group(1)!),
        lon: double.tryParse(coordMatch.group(2)!),
      );
    }
    return (lat: null, lon: null);
  }

  void _openInMaps(({double? lat, double? lon}) coords) {
    final msg = widget.message;
    final target = msg.venueAddress.isNotEmpty
        ? msg.venueAddress
        : (msg.venueTitle.isNotEmpty ? msg.venueTitle : msg.mediaLabel);
    if (target.startsWith('http://') || target.startsWith('https://')) {
      unawaited(openExternalUrl(target));
    } else if (coords.lat != null && coords.lon != null) {
      unawaited(
        openExternalUrl(
          'https://maps.google.com/?q=${coords.lat},${coords.lon}',
        ),
      );
    } else if (target.isNotEmpty) {
      unawaited(
        openExternalUrl(
          'https://maps.google.com/?q=${Uri.encodeComponent(target)}',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final p = widget.palette;
    final fontFamily = ExteraTypography.fontFamily(widget.config.fontMode);
    final coords = _resolveCoords();
    final hasCoords = coords.lat != null && coords.lon != null;
    final formattedCoords = hasCoords
        ? '${coords.lat!.toStringAsFixed(5)}, ${coords.lon!.toStringAsFixed(5)}'
        : '';
    final title = msg.venueTitle.isNotEmpty
        ? msg.venueTitle
        : (msg.mediaLabel.isNotEmpty ? msg.mediaLabel : 'Location');
    final subtitle = msg.venueAddress.isNotEmpty && msg.venueAddress != title
        ? msg.venueAddress
        : formattedCoords;
    final subColor = widget.isOut
        ? widget.textColor.withValues(alpha: 0.78)
        : p.textSecondary;
    final accentColor = widget.isOut ? Colors.white : p.accent;
    final pillBg = widget.isOut
        ? Colors.white.withValues(alpha: 0.18)
        : p.accentSoft;

    return SelectionContainer.disabled(
      child: SizedBox(
        width: 244,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ExteraSpringTap(
              enabled: !widget.forPreview,
              pressScale: 0.98,
              onTap: widget.forPreview ? null : () => _openInMaps(coords),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 112,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      CustomPaint(
                        painter: _VectorMapGridPainter(
                          isDark: p.isDark,
                          accent: p.accent,
                          seed: msg.msgId ^
                              (coords.lat?.hashCode ?? 17) ^
                              (coords.lon?.hashCode ?? 31),
                        ),
                      ),
                      Center(
                        child: AnimatedBuilder(
                          animation: _pulseCtrl,
                          builder: (context, _) {
                            final t = _pulseCtrl.value;
                            return Stack(
                              alignment: Alignment.center,
                              children: <Widget>[
                                Container(
                                  width: 24 + t * 24,
                                  height: 24 + t * 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: p.accent.withValues(
                                      alpha: (1.0 - t) * 0.35,
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.2,
                                    ),
                                    boxShadow: const <BoxShadow>[
                                      BoxShadow(
                                        color: Color(0x44000000),
                                        blurRadius: 8,
                                        offset: Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: const SolarIcon(
                                    'pin',
                                    size: 15,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      if (formattedCoords.isNotEmpty)
                        Positioned(
                          left: 8,
                          bottom: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.54),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              formattedCoords,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                                fontFamily: fontFamily,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.textColor,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: fontFamily,
                          fontFamilyFallback: ExteraTypography.fallbackChain,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 1.5),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: subColor,
                            fontSize: 12,
                            height: 1.25,
                            fontFamily: fontFamily,
                            fontFamilyFallback: ExteraTypography.fallbackChain,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!widget.forPreview && formattedCoords.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 6),
                  Tooltip(
                    message: 'Copy coordinates',
                    child: ExteraSpringTap(
                      pressScale: 0.92,
                      onTap: () {
                        Clipboard.setData(
                          ClipboardData(text: formattedCoords),
                        );
                        widget.store.showToast('Coordinates copied');
                      },
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: SolarIcon(
                          'copy',
                          size: 13.5,
                          color: accentColor,
                        ),
                      ),
                    ),
                  ),
                ],
                if (!widget.forPreview) ...<Widget>[
                  const SizedBox(width: 5),
                  Tooltip(
                    message: 'Open in Maps',
                    child: ExteraSpringTap(
                      pressScale: 0.92,
                      onTap: () => _openInMaps(coords),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: SolarIcon(
                          'external',
                          size: 13.5,
                          color: accentColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VectorMapGridPainter extends CustomPainter {
  const _VectorMapGridPainter({
    required this.isDark,
    required this.accent,
    required this.seed,
  });

  final bool isDark;
  final Color accent;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = isDark ? const Color(0xFF1A222C) : const Color(0xFFE7EEF4);
    final blockFill =
        isDark ? const Color(0xFF212B38) : const Color(0xFFD9E3EC);
    final parkFill =
        isDark ? const Color(0xFF1D332B) : const Color(0xFFCDE5D6);
    final minorRoad =
        isDark ? const Color(0xFF2E3A4A) : const Color(0xFFFFFFFF);
    final majorRoad =
        isDark ? const Color(0xFF3E4E63) : const Color(0xFFFDF8E6);

    canvas.drawRect(Offset.zero & size, Paint()..color = bg);

    final rng = math.Random(seed);
    // City blocks & green park blocks
    final blockPaint = Paint()..style = PaintingStyle.fill;
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 6; col++) {
        final bx = col * (size.width / 5.5) + (rng.nextDouble() * 4 - 2);
        final by = row * (size.height / 3.5) + (rng.nextDouble() * 4 - 2);
        final bw = size.width / 6.8;
        final bh = size.height / 4.6;
        blockPaint.color = (row + col + seed) % 5 == 0 ? parkFill : blockFill;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(bx, by, bw, bh),
            const Radius.circular(3),
          ),
          blockPaint,
        );
      }
    }

    // Secondary street grid
    final streetPaint = Paint()
      ..color = minorRoad
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < 6; i++) {
      final x = size.width * (i / 6.0);
      canvas.drawLine(Offset(x, 0), Offset(x + 8, size.height), streetPaint);
    }
    for (var j = 1; j < 4; j++) {
      final y = size.height * (j / 4.0);
      canvas.drawLine(Offset(0, y), Offset(size.width, y - 6), streetPaint);
    }

    // Diagonal arterial avenue
    final avenuePaint = Paint()
      ..color = majorRoad
      ..strokeWidth = 4.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(-8, size.height * 0.78),
      Offset(size.width + 8, size.height * 0.22),
      avenuePaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.25, -8),
      Offset(size.width * 0.68, size.height + 8),
      avenuePaint..strokeWidth = 3.2,
    );

    // Subtle accent radial glow near center pin
    final glowPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(size.width * 0.5, size.height * 0.5),
        size.width * 0.3,
        <Color>[
          accent.withValues(alpha: isDark ? 0.16 : 0.14),
          accent.withValues(alpha: 0.0),
        ],
      );
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.5),
      size.width * 0.3,
      glowPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _VectorMapGridPainter oldDelegate) =>
      oldDelegate.isDark != isDark ||
      oldDelegate.accent != accent ||
      oldDelegate.seed != seed;
}
