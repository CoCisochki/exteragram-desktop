part of '../wallet_modal.dart';

// =============================================================================
// Physical Bank Card & Header Chrome
// =============================================================================

class _PhysicalBankCard extends StatefulWidget {
  const _PhysicalBankCard({
    required this.balanceText,
    required this.fiatText,
    required this.holderName,
    required this.friendlyAddress,
    required this.palette,
    required this.fontFamily,
    required this.onChipTap,
    required this.onAddressTap,
    this.customTint,
    this.ownCard,
    this.collectibles = const <WalletCollectibleItem>[],
    this.store,
    this.animate = true,
    this.animateEffects = true,
    this.pulseTick = 0,
  });

  final String balanceText;
  final String fiatText;
  final String holderName;
  final String friendlyAddress;
  final ExteraPalette palette;
  final String fontFamily;
  final VoidCallback onChipTap;
  final VoidCallback onAddressTap;
  final Color? customTint;
  final WalletOwnCardState? ownCard;
  final List<WalletCollectibleItem> collectibles;
  final ChatStore? store;
  final bool animate;
  final bool animateEffects;
  final int pulseTick;

  @override
  State<_PhysicalBankCard> createState() => _PhysicalBankCardState();
}

class _PhysicalBankCardState extends State<_PhysicalBankCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sheenCtrl;
  Offset _tiltTarget = Offset.zero;
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _sheenCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
    if (widget.animateEffects) {
      _sheenCtrl.forward(from: 0.0);
    }
  }

  @override
  void didUpdateWidget(covariant _PhysicalBankCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animateEffects &&
        (widget.pulseTick != oldWidget.pulseTick ||
            widget.balanceText != oldWidget.balanceText)) {
      _sheenCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _sheenCtrl.dispose();
    super.dispose();
  }

  void _updatePointerTilt(Offset localPosition) {
    if (!widget.animateEffects) {
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.width <= 0 || box.size.height <= 0) {
      return;
    }
    final nx = ((localPosition.dx / box.size.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final ny = ((localPosition.dy / box.size.height) * 2.0 - 1.0).clamp(-1.0, 1.0);
    if ((nx - _tiltTarget.dx).abs() > 0.015 ||
        (ny - _tiltTarget.dy).abs() > 0.015) {
      setState(() => _tiltTarget = Offset(nx, ny));
    }
  }

  WalletCollectibleItem? _findBackgroundCollectible() {
    final bgAddr = widget.ownCard?.backgroundAddress.trim() ?? '';
    if (bgAddr.isEmpty) {
      return null;
    }
    for (final item in widget.collectibles) {
      if (item.address.trim() == bgAddr) {
        return item;
      }
    }
    return null;
  }

  Widget? _buildBackgroundMedia(WalletCollectibleItem item) {
    final s = widget.store;
    if (s != null && item.docId != 0) {
      return ValueListenableBuilder<int>(
        valueListenable: s.docThumbByIdNotifier(item.docId),
        builder: (_, __, ___) {
          final thumb = s.docThumbById(item.docId);
          final fallback = (thumb != null && thumb.isNotEmpty)
              ? Image.memory(
                  thumb,
                  cacheWidth: 256,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                )
              : const SizedBox.shrink();
          if (!widget.animate) {
            return fallback;
          }
          return AnimatedMediaFrame(
            store: s,
            streamKey: 'wallet_card_bg:${item.docId}',
            docId: item.docId,
            targetSize: 512,
            fit: BoxFit.cover,
            fallbackBytes: thumb,
            placeholder: fallback,
          );
        },
      );
    }
    if (item.imageUrl.trim().isNotEmpty) {
      return Image.network(
        item.imageUrl.trim(),
        cacheWidth: 256,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }
    return null;
  }

  Widget _buildCardSticker(
    Map<String, dynamic> sticker,
    double cardW,
    double cardH,
  ) {
    final s = widget.store;
    if (s == null) {
      return const SizedBox.shrink();
    }
    final rawDoc = sticker['docId'];
    final docId = rawDoc is int
        ? rawDoc
        : (rawDoc is num ? rawDoc.toInt() : (int.tryParse('$rawDoc') ?? 0));
    if (docId == 0) {
      return const SizedBox.shrink();
    }
    final x = (sticker['x'] as num?)?.toDouble() ?? 0.0;
    final y = (sticker['y'] as num?)?.toDouble() ?? 0.0;
    final w = (sticker['width'] as num?)?.toDouble() ?? 0.0;
    final h = (sticker['height'] as num?)?.toDouble() ?? 0.0;
    final rotDeg = (sticker['rotation'] as num?)?.toDouble() ?? 0.0;
    if (!x.isFinite || !y.isFinite || !w.isFinite || !h.isFinite || w <= 0 || h <= 0) {
      return const SizedBox.shrink();
    }
    final side = math.min(w * cardW, h * cardH).clamp(20.0, 96.0);
    final cx = (x + w * 0.5) * cardW;
    final cy = (y + h * 0.5) * cardH;
    final angleRad = rotDeg.isFinite ? (rotDeg * math.pi / 180.0) : 0.0;

    return Positioned(
      left: cx - side * 0.5,
      top: cy - side * 0.5,
      width: side,
      height: side,
      child: IgnorePointer(
        child: Transform.rotate(
          angle: angleRad,
          child: ValueListenableBuilder<int>(
            valueListenable: s.docThumbByIdNotifier(docId),
            builder: (_, __, ___) {
              final thumb = s.docThumbById(docId);
              final fallback = (thumb != null && thumb.isNotEmpty)
                  ? Image.memory(
                      thumb,
                      width: side,
                      height: side,
                      cacheWidth: (side * 2).round(),
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    )
                  : const SizedBox.shrink();
              if (!widget.animate) {
                return fallback;
              }
              return AnimatedMediaFrame(
                store: s,
                streamKey: 'wallet_card_st:$docId',
                docId: docId,
                targetSize: (side * 2).round(),
                width: side,
                height: side,
                fit: BoxFit.contain,
                fallbackBytes: thumb,
                placeholder: fallback,
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final lines = _splitAddressLines(widget.friendlyAddress);
    final bgItem = _findBackgroundCollectible();
    final bgMedia = bgItem != null ? _buildBackgroundMedia(bgItem) : null;
    final stickers = widget.ownCard?.stickers ?? const <Map<String, dynamic>>[];
    final effectsOn = widget.animateEffects;
    final effectiveTilt = effectsOn ? _tiltTarget : Offset.zero;
    final targetScale = !effectsOn
        ? 1.0
        : (_isPressed ? 0.992 : (_isHovered ? 1.012 : 1.0));
    final targetFloatY = !effectsOn
        ? 0.0
        : (_isPressed ? 1.0 : (_isHovered ? -2.0 : 0.0));
    final tiltCurve = ExteraMotion.curve(context);
    final tiltDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 220),
    );
    final fiatDuration = ExteraMotion.duration(
      context,
      const Duration(milliseconds: 220),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
        _tiltTarget = Offset.zero;
      }),
      child: Listener(
        onPointerHover: (e) => _updatePointerTilt(e.localPosition),
        onPointerMove: (e) => _updatePointerTilt(e.localPosition),
        onPointerDown: (e) {
          if (effectsOn) {
            setState(() => _isPressed = true);
            _updatePointerTilt(e.localPosition);
          }
        },
        onPointerUp: (_) {
          if (_isPressed) {
            setState(() {
              _isPressed = false;
              if (!_isHovered) {
                _tiltTarget = Offset.zero;
              }
            });
          }
        },
        onPointerCancel: (_) => setState(() {
          _isPressed = false;
          _tiltTarget = Offset.zero;
        }),
        child: TweenAnimationBuilder<Offset>(
          tween: Tween<Offset>(end: effectiveTilt),
          duration: tiltDuration,
          curve: tiltCurve,
          builder: (context, tilt, cardBody) {
            final rotX = -tilt.dy * 0.075;
            final rotY = tilt.dx * 0.095;
            final transform = Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateX(rotX)
              ..rotateY(rotY)
              ..multiply(
                Matrix4.diagonal3Values(targetScale, targetScale, 1.0),
              );

            final showFoil = effectsOn &&
                (_isHovered ||
                    _sheenCtrl.isAnimating ||
                    tilt.dx.abs() > 0.002 ||
                    tilt.dy.abs() > 0.002);

            return Transform.translate(
              offset: Offset(0.0, targetFloatY),
              child: Transform(
                alignment: Alignment.center,
                transform: transform,
                child: AnimatedContainer(
                duration: tiltDuration,
                curve: tiltCurve,
                height: 206,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: (widget.customTint ?? const Color(0xFF0A6AE8))
                          .withValues(
                        alpha: (p.isDark ? 0.34 : 0.24) +
                            (_isHovered ? 0.08 : 0.0),
                      ),
                      blurRadius: _isHovered ? 28 : 24,
                      offset: Offset(-tilt.dx * 10.0, 10.0 - tilt.dy * 7.0),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final cardW = constraints.maxWidth;
                      final cardH = constraints.maxHeight;
                      return Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          CustomPaint(
                            painter: _BankCardSunburstPainter(
                              customTint: widget.customTint,
                            ),
                          ),
                          if (bgMedia != null) ...<Widget>[
                            Opacity(opacity: 0.72, child: bgMedia),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    const Color(0xFF041D42)
                                        .withValues(alpha: 0.56),
                                    const Color(0xFF082D64)
                                        .withValues(alpha: 0.32),
                                    const Color(0xFF03142E)
                                        .withValues(alpha: 0.62),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          // Pointer-driven iridescent foil highlight on hover + pulse sweep (no-op when static)
                          if (showFoil)
                            IgnorePointer(
                              child: TweenAnimationBuilder<double>(
                                tween: Tween<double>(
                                  end: _isHovered ? 1.0 : 0.0,
                                ),
                                duration: tiltDuration,
                                curve: ExteraMotion.curve(
                                  context,
                                  smooth: true,
                                ),
                                builder: (context, hoverAmount, _) {
                                  return AnimatedBuilder(
                                    animation: _sheenCtrl,
                                    builder: (context, _) {
                                      final pulseProgress = _sheenCtrl.isAnimating
                                          ? Curves.easeInOutCubic
                                              .transform(_sheenCtrl.value)
                                          : 0.0;
                                      return CustomPaint(
                                        painter: _BankCardFoilPainter(
                                          tilt: tilt,
                                          hoverAmount: hoverAmount,
                                          pulseProgress: pulseProgress,
                                          isPulsing: _sheenCtrl.isAnimating,
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                            ),
                          for (final st in stickers)
                            _buildCardSticker(st, cardW, cardH),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 20, 11, 18),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      const SizedBox(height: 24),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: <Widget>[
                                          _AnimatedTonDiamond(
                                            size: 32,
                                            pulseTick: widget.pulseTick,
                                            animate: effectsOn,
                                          ),
                                          const SizedBox(width: 9),
                                          Flexible(
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.baseline,
                                              textBaseline:
                                                  TextBaseline.alphabetic,
                                              children: <Widget>[
                                                Flexible(
                                                  child: _RollingTonBalanceText(
                                                    value: widget.balanceText,
                                                    animate: effectsOn,
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 30.0,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      letterSpacing: -0.6,
                                                      height: 1.05,
                                                      fontFamily:
                                                          widget.fontFamily,
                                                      fontFeatures: const <ui
                                                          .FontFeature>[
                                                        ui.FontFeature
                                                            .tabularFigures(),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 7),
                                                Text(
                                                  'GRAM',
                                                  style: TextStyle(
                                                    color: Colors.white
                                                        .withValues(
                                                            alpha: 0.62),
                                                    fontSize: 22.0,
                                                    fontWeight: FontWeight.w500,
                                                    letterSpacing: 0.2,
                                                    height: 1.05,
                                                    fontFamily:
                                                        widget.fontFamily,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      ClipRect(
                                        child: AnimatedSwitcher(
                                          duration: fiatDuration,
                                          switchInCurve: Curves.easeOutCubic,
                                          switchOutCurve: Curves.easeOutCubic,
                                          layoutBuilder: (currentChild,
                                              previousChildren) {
                                            return Stack(
                                              alignment: Alignment.centerLeft,
                                              children: <Widget>[
                                                ...previousChildren,
                                                if (currentChild != null)
                                                  currentChild,
                                              ],
                                            );
                                          },
                                          transitionBuilder:
                                              (child, animation) {
                                            return FadeTransition(
                                              opacity: animation,
                                              child: SlideTransition(
                                                position: Tween<Offset>(
                                                  begin:
                                                      const Offset(0.0, 0.22),
                                                  end: Offset.zero,
                                                ).animate(animation),
                                                child: child,
                                              ),
                                            );
                                          },
                                          child: widget.fiatText.isNotEmpty
                                              ? Padding(
                                                  key: ValueKey<String>(
                                                    widget.fiatText,
                                                  ),
                                                  padding:
                                                      const EdgeInsets.only(
                                                    left: 2,
                                                  ),
                                                  child: Text(
                                                    widget.fiatText,
                                                    style: TextStyle(
                                                      color: Colors.white
                                                          .withValues(
                                                              alpha: 0.72),
                                                      fontSize: 14.0,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      fontFamily:
                                                          widget.fontFamily,
                                                      fontFeatures: const <ui
                                                          .FontFeature>[
                                                        ui.FontFeature
                                                            .tabularFigures(),
                                                      ],
                                                    ),
                                                  ),
                                                )
                                              : const SizedBox.shrink(
                                                  key: ValueKey<String>(''),
                                                ),
                                        ),
                                      ),
                                      const Spacer(),
                                      RichText(
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        text: TextSpan(
                                          children: buildAppleEmojiSpans(
                                            widget.holderName,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              letterSpacing: 0.45,
                                              fontFamily: widget.fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Center(
                                  child: _SilverEmvChipButton(
                                    onTap: widget.onChipTap,
                                  ),
                                ),
                                if (lines != null) ...<Widget>[
                                  const SizedBox(width: 10),
                                  Center(
                                    child: MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      child: Tooltip(
                                        message: 'Copy TON address',
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: widget.onAddressTap,
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.center,
                                            child: RotatedBox(
                                              quarterTurns: 1,
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.center,
                                                children: <Widget>[
                                                  for (final line in <String>[
                                                    lines.$1,
                                                    lines.$2,
                                                  ])
                                                    Text(
                                                      line,
                                                      softWrap: false,
                                                      maxLines: 1,
                                                      style: TextStyle(
                                                        color: bgMedia != null
                                                            ? Colors.white
                                                                .withValues(
                                                                    alpha: 0.50)
                                                            : const Color(
                                                                0xFF043D99,
                                                              ).withValues(
                                                                  alpha: 0.68),
                                                        shadows: bgMedia != null
                                                            ? null
                                                            : <Shadow>[
                                                                Shadow(
                                                                  color: const Color(
                                                                    0xFF6BC0FF,
                                                                  ).withValues(
                                                                    alpha: 0.34,
                                                                  ),
                                                                  offset:
                                                                      const Offset(
                                                                    0.6,
                                                                    0.4,
                                                                  ),
                                                                  blurRadius:
                                                                      0.4,
                                                                ),
                                                              ],
                                                        fontSize: 9.2,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        letterSpacing: 0.35,
                                                        height: 1.25,
                                                        fontFamily:
                                                            'RobotoMono',
                                                        fontFamilyFallback:
                                                            ExteraTypography
                                                                .fallbackChain,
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
                                ],
                              ],
                            ),
                          ),
                          // Crisp top specular rim & subtle inner bevel
                          IgnorePointer(
                            child: CustomPaint(
                              painter: const _CardSpecularRimPainter(
                                radius: 22.0,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              ),
            );
          },
        ),
      ),
    );
  }

  static (String, String)? _splitAddressLines(String addr) {
    final compact = addr.replaceAll(RegExp(r'\s+'), '');
    if (compact.isEmpty) {
      return null;
    }
    final blocks = <String>[];
    for (var i = 0; i < compact.length; i += 4) {
      blocks.add(compact.substring(i, math.min(i + 4, compact.length)));
    }
    final half = blocks.length == 12 ? 6 : (blocks.length / 2).ceil();
    return (blocks.sublist(0, half).join(' '), blocks.sublist(half).join(' '));
  }
}

class _BankCardFoilPainter extends CustomPainter {
  const _BankCardFoilPainter({
    required this.tilt,
    required this.hoverAmount,
    required this.pulseProgress,
    required this.isPulsing,
  });

  final Offset tilt;
  final double hoverAmount;
  final double pulseProgress;
  final bool isPulsing;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final rect = Offset.zero & size;

    if (hoverAmount > 0.004) {
      final shift = tilt.dx * 0.45 + tilt.dy * 0.28;
      final foilGrad = LinearGradient(
        begin: Alignment(-1.15 + shift, -1.05 + tilt.dy * 0.35),
        end: Alignment(1.15 + shift, 1.05 + tilt.dy * 0.35),
        stops: const <double>[0.0, 0.32, 0.45, 0.54, 0.65, 1.0],
        colors: <Color>[
          Colors.transparent,
          Colors.transparent,
          const Color(0xFF9DE8FF).withValues(alpha: 0.09 * hoverAmount),
          Colors.white.withValues(alpha: 0.14 * hoverAmount),
          const Color(0xFFFFF1CE).withValues(alpha: 0.08 * hoverAmount),
          Colors.transparent,
        ],
      );
      canvas.drawRect(rect, Paint()..shader = foilGrad.createShader(rect));

      final spotCenter = Offset(
        size.width * (0.5 + tilt.dx * 0.34),
        size.height * (0.5 + tilt.dy * 0.34),
      );
      final spotRadius = size.longestSide * 0.58;
      final spotGrad = RadialGradient(
        colors: <Color>[
          Colors.white.withValues(alpha: 0.11 * hoverAmount),
          const Color(0xFFD6EEFF).withValues(alpha: 0.04 * hoverAmount),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.45, 1.0],
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = spotGrad.createShader(
            Rect.fromCircle(center: spotCenter, radius: spotRadius),
          ),
      );
    }

    if (isPulsing) {
      final sweepShift = -1.6 + pulseProgress * 3.2;
      final pulseAlpha =
          (0.22 * math.sin(math.pi * pulseProgress)).clamp(0.0, 0.24);
      if (pulseAlpha > 0.002) {
        final pulseGrad = LinearGradient(
          begin: Alignment(-1.1 + sweepShift * 0.55, -1.1),
          end: Alignment(1.1 + sweepShift * 0.55, 1.1),
          stops: const <double>[0.0, 0.38, 0.50, 0.62, 1.0],
          colors: <Color>[
            Colors.transparent,
            Colors.transparent,
            Colors.white.withValues(alpha: pulseAlpha),
            Colors.transparent,
            Colors.transparent,
          ],
        );
        canvas.drawRect(rect, Paint()..shader = pulseGrad.createShader(rect));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BankCardFoilPainter oldDelegate) {
    return oldDelegate.tilt != tilt ||
        oldDelegate.hoverAmount != hoverAmount ||
        oldDelegate.pulseProgress != pulseProgress ||
        oldDelegate.isPulsing != isPulsing;
  }
}
