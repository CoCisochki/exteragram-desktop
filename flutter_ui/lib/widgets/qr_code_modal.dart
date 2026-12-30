import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import 'extera_m3_controls.dart';
import 'glass_surface.dart';
import 'qr_matrix_painter.dart';
import 'solar_icon.dart';

Future<void> showProfileQrModal(
  BuildContext context,
  ChatStore store, {
  required String title,
  required String url,
  String? subtitle,
  int? peerId,
  int colorIndex = 0,
  bool isTonAddress = false,
  Widget? centerEmblem,
}) {
  return showExteraDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close QR modal',
    barrierColor: Colors.black.withValues(alpha: 0.62),
    builder: (dialogCtx) => _ProfileQrDialog(
      store: store,
      title: title,
      url: url,
      subtitle: subtitle,
      peerId: peerId,
      colorIndex: colorIndex,
      isTonAddress: isTonAddress,
      centerEmblem: centerEmblem,
    ),
  );
}

class _QrThemePreset {
  const _QrThemePreset({
    required this.id,
    required this.lightModules,
    required this.darkModules,
    required this.lightInk,
    required this.darkInk,
    required this.emblemColor,
    required this.backdropTop,
    required this.backdropBottom,
    required this.patternColors,
  });

  final String id;
  final List<Color> lightModules;
  final List<Color> darkModules;
  final Color lightInk;
  final Color darkInk;
  final Color emblemColor;
  final Color backdropTop;
  final Color backdropBottom;
  final List<Color> patternColors;

  Gradient? moduleGradient(bool darkCard) {
    final colors = darkCard ? darkModules : lightModules;
    if (colors.length < 2) {
      return null;
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    );
  }

  Color moduleSolid(bool darkCard) =>
      darkCard ? darkModules.first : lightModules.first;

  Color labelInk(bool darkCard) => darkCard ? darkInk : lightInk;
}

const List<_QrThemePreset> _kQrPresets = <_QrThemePreset>[
  _QrThemePreset(
    id: 'classic',
    lightModules: <Color>[Color(0xFF000000)],
    darkModules: <Color>[Color(0xFFFFFFFF)],
    lightInk: Color(0xFF000000),
    darkInk: Color(0xFFFFFFFF),
    emblemColor: Color(0xFF229ED9),
    backdropTop: Color(0xFF1D1D20),
    backdropBottom: Color(0xFF141416),
    patternColors: <Color>[Color(0xFF4BA8FF), Color(0xFF2D6CB5)],
  ),
  _QrThemePreset(
    id: 'telegram',
    lightModules: <Color>[Color(0xFF2AABEE), Color(0xFF1677D4)],
    darkModules: <Color>[Color(0xFF4FC3FF), Color(0xFF258FF2)],
    lightInk: Color(0xFF1882DC),
    darkInk: Color(0xFF56C3FF),
    emblemColor: Color(0xFF229ED9),
    backdropTop: Color(0xFF172534),
    backdropBottom: Color(0xFF101822),
    patternColors: <Color>[Color(0xFF3CB5FF), Color(0xFF1A73CF)],
  ),
  _QrThemePreset(
    id: 'emerald',
    lightModules: <Color>[Color(0xFF16B881), Color(0xFF0A7E64)],
    darkModules: <Color>[Color(0xFF3AD99F), Color(0xFF16A67B)],
    lightInk: Color(0xFF0E8F6D),
    darkInk: Color(0xFF42DDA4),
    emblemColor: Color(0xFF129E73),
    backdropTop: Color(0xFF132620),
    backdropBottom: Color(0xFF0E1A16),
    patternColors: <Color>[Color(0xFF2CE0A1), Color(0xFF118B68)],
  ),
  _QrThemePreset(
    id: 'violet',
    lightModules: <Color>[Color(0xFF7B61FF), Color(0xFF4C35C9)],
    darkModules: <Color>[Color(0xFFA08BFF), Color(0xFF745BFF)],
    lightInk: Color(0xFF5D43DE),
    darkInk: Color(0xFFA794FF),
    emblemColor: Color(0xFF6B52EC),
    backdropTop: Color(0xFF1F1930),
    backdropBottom: Color(0xFF14111F),
    patternColors: <Color>[Color(0xFF9F8CFF), Color(0xFF5B43D6)],
  ),
  _QrThemePreset(
    id: 'coral',
    lightModules: <Color>[Color(0xFFFF6B57), Color(0xFFD93B6A)],
    darkModules: <Color>[Color(0xFFFF8676), Color(0xFFFF5482)],
    lightInk: Color(0xFFDF4662),
    darkInk: Color(0xFFFF857E),
    emblemColor: Color(0xFFE74E64),
    backdropTop: Color(0xFF2A181D),
    backdropBottom: Color(0xFF1A1115),
    patternColors: <Color>[Color(0xFFFF7B72), Color(0xFFCF3C6B)],
  ),
  _QrThemePreset(
    id: 'amber',
    lightModules: <Color>[Color(0xFFF5A21D), Color(0xFFD96414)],
    darkModules: <Color>[Color(0xFFFFB948), Color(0xFFF07B29)],
    lightInk: Color(0xFFD87016),
    darkInk: Color(0xFFFFBA49),
    emblemColor: Color(0xFFE88219),
    backdropTop: Color(0xFF261D13),
    backdropBottom: Color(0xFF17130E),
    patternColors: <Color>[Color(0xFFFFB33C), Color(0xFFCF6418)],
  ),
];

class _ProfileQrDialog extends StatefulWidget {
  const _ProfileQrDialog({
    required this.store,
    required this.title,
    required this.url,
    this.subtitle,
    this.peerId,
    this.colorIndex = 0,
    this.isTonAddress = false,
    this.centerEmblem,
  });

  final ChatStore store;
  final String title;
  final String url;
  final String? subtitle;
  final int? peerId;
  final int colorIndex;
  final bool isTonAddress;
  final Widget? centerEmblem;

  @override
  State<_ProfileQrDialog> createState() => _ProfileQrDialogState();
}

class _ProfileQrDialogState extends State<_ProfileQrDialog> {
  final GlobalKey _qrCaptureKey = GlobalKey();
  bool _copied = false;
  bool _saving = false;
  bool _darkCard = false;
  bool _showPattern = true;
  int _presetIndex = 0;
  Timer? _copiedTimer;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    if (_looksLikeTonAddress(widget.url, widget.isTonAddress)) {
      _presetIndex = 1;
    }
    widget.store.encodeQr(widget.url);
  }

  @override
  void didUpdateWidget(covariant _ProfileQrDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      widget.store.encodeQr(widget.url);
    }
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) {
      return false;
    }
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return false;
    }
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) {
      return false;
    }
    Navigator.of(context).pop();
    return true;
  }

  static bool _looksLikeTonAddress(String raw, bool explicitFlag) {
    if (explicitFlag) {
      return true;
    }
    final t = raw.trim();
    return t.length == 48 &&
        (t.startsWith('UQ') ||
            t.startsWith('EQ') ||
            t.startsWith('kQ') ||
            t.startsWith('0Q'));
  }

  static String? _deriveUsernameCaption(String url, String? subtitle) {
    if (subtitle != null && subtitle.trim().isNotEmpty) {
      return subtitle.trim();
    }
    final match = RegExp(r'^https?://t\.me/([A-Za-z0-9_]+)').firstMatch(url);
    if (match != null) {
      final handle = match.group(1)!;
      if (handle.toLowerCase() != 'joinchat') {
        return '@$handle';
      }
    }
    return null;
  }

  void _copyLink(bool isTon, {bool shareToast = false}) {
    Clipboard.setData(ClipboardData(text: widget.url));
    widget.store.showToast(
      shareToast
          ? (isTon ? 'TON address copied to share' : 'Link copied to share')
          : (isTon ? 'TON address copied' : 'Link copied'),
    );
    _copiedTimer?.cancel();
    setState(() => _copied = true);
    _copiedTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
  }

  Future<void> _savePng(String displayTitle) async {
    if (_saving) {
      return;
    }
    final boundary = _qrCaptureKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) {
      widget.store.showToast('QR code not ready yet');
      return;
    }
    setState(() => _saving = true);
    try {
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) {
        throw StateError('PNG encode returned empty data');
      }
      final bytes = byteData.buffer.asUint8List();
      final slug = displayTitle
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final safeName = slug.isNotEmpty ? slug : 'code';
      final ts = DateTime.now().millisecondsSinceEpoch;
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          '';
      final sep = Platform.pathSeparator;
      final dir = home.isNotEmpty
          ? Directory('$home${sep}Downloads')
          : Directory.systemTemp;
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      final outFile = File('${dir.path}${sep}qr_${safeName}_$ts.png');
      await outFile.writeAsBytes(bytes, flush: true);
      if (mounted) {
        widget.store.showToast('Saved QR to ${outFile.path}');
      }
    } on Object catch (_) {
      if (mounted) {
        widget.store.showToast('Failed to save QR PNG');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _buildCenterEmblem(bool isTon, _QrThemePreset preset) {
    if (widget.centerEmblem != null) {
      return widget.centerEmblem!;
    }
    if (isTon) {
      return Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[Color(0xFF21A4FF), Color(0xFF0B6AD8)],
          ),
        ),
        alignment: Alignment.center,
        child: CustomPaint(
          size: const Size(26, 26),
          painter: _QrTonGemPainter(),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: preset.emblemColor,
      ),
      alignment: Alignment.center,
      child: const SolarIcon(
        'extera_filled',
        size: 28,
        color: Colors.white,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final p = store.palette;
        final config = store.config;
        final fontFamily = ExteraTypography.fontFamily(config.fontMode);
        final qr = store.encodedQrFor(widget.url);
        final hasQr = qr != null && qr.size > 0 && qr.bits.isNotEmpty;
        final displayTitle =
            widget.title.trim().isNotEmpty ? widget.title.trim() : 'QR Code';
        final caption = _deriveUsernameCaption(widget.url, widget.subtitle);
        final cardLabel =
            ((caption != null && caption.isNotEmpty) ? caption : displayTitle)
                .toUpperCase();
        final isTon = _looksLikeTonAddress(widget.url, widget.isTonAddress);
        final preset = _kQrPresets[_presetIndex];

        final screen = MediaQuery.sizeOf(context);
        final sheetWidth =
            math.min(420.0, math.max(180.0, screen.width - 32.0));
        final availableHeight = math.max(120.0, screen.height - 32.0);
        final qrDimension =
            math.min(sheetWidth - 110.0, availableHeight - 210.0)
                .clamp(120.0, 248.0);
        final cardBg = _darkCard ? const Color(0xFF1E2026) : Colors.white;
        final sheetRadius = BorderRadius.circular(26);
        final animDuration = ExteraMotion.duration(
          context,
          const Duration(milliseconds: 200),
        );

        return Material(
          type: MaterialType.transparency,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: sheetRadius,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.48),
                      blurRadius: 34,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: sheetRadius,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: sheetWidth,
                      maxWidth: sheetWidth,
                      maxHeight: availableHeight,
                    ),
                    child: Stack(
                      children: <Widget>[
                        Positioned.fill(
                          child: AnimatedContainer(
                            duration: animDuration,
                            curve: Curves.easeOutCubic,
                            decoration: BoxDecoration(
                              color: const Color(0xFF18181A),
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: <Color>[
                                  preset.backdropTop,
                                  const Color(0xFF18181A),
                                  preset.backdropBottom,
                                ],
                                stops: const <double>[0.0, 0.52, 1.0],
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: AnimatedOpacity(
                              opacity: _showPattern ? 1.0 : 0.0,
                              duration: animDuration,
                              curve: Curves.easeOutCubic,
                              child: ShaderMask(
                                blendMode: BlendMode.srcIn,
                                shaderCallback: (Rect bounds) {
                                  return LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: <Color>[
                                      preset.patternColors.first
                                          .withValues(alpha: 0.22),
                                      preset.patternColors.last
                                          .withValues(alpha: 0.14),
                                    ],
                                  ).createShader(bounds);
                                },
                                child: Image.asset(
                                  'assets/wallpapers/default_pattern.png',
                                  repeat: ImageRepeat.repeat,
                                  scale: 1.55,
                                  filterQuality: FilterQuality.medium,
                                  errorBuilder: (_, __, ___) =>
                                      const SizedBox.shrink(),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: GlassRimPainter(
                                borderRadius: sheetRadius,
                                outlineStyle: config.glassOutlineStyle,
                                isDark: true,
                                topWidth: 0.75,
                                bottomWidth: 0.55,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: sheetWidth,
                          child: SingleChildScrollView(
                            child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(18, 18, 18, 0),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: <Widget>[
                                    _QrGlassCircleButton(
                                      size: 40,
                                      tooltip: 'Close',
                                      onTap: () => Navigator.of(context).pop(),
                                      child: const SolarIcon(
                                        'close',
                                        size: 18,
                                        color: Colors.white,
                                      ),
                                    ),
                                    _QrGlassPillButton(
                                      tooltip: isTon
                                          ? 'Copy TON address'
                                          : 'Copy link',
                                      onTap: () => _copyLink(isTon),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          SolarIcon(
                                            _copied ? 'check' : 'copy',
                                            size: 16,
                                            color: Colors.white,
                                          ),
                                          const SizedBox(width: 7),
                                          Text(
                                            _copied
                                                ? 'Copied'
                                                : (isTon
                                                    ? 'Copy Address'
                                                    : 'Copy Link'),
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              fontFamily: fontFamily,
                                              fontFamilyFallback:
                                                  ExteraTypography
                                                      .fallbackChain,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 20,
                                ),
                                child: Center(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(28),
                                      boxShadow: <BoxShadow>[
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.36),
                                          blurRadius: 28,
                                          offset: const Offset(0, 12),
                                        ),
                                      ],
                                    ),
                                    child: RepaintBoundary(
                                      key: _qrCaptureKey,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(28),
                                        child: AnimatedContainer(
                                          duration: animDuration,
                                          curve: Curves.easeOutCubic,
                                          padding: const EdgeInsets.all(24),
                                          decoration: BoxDecoration(
                                            color: cardBg,
                                            borderRadius:
                                                BorderRadius.circular(28),
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              SizedBox.square(
                                                dimension: qrDimension,
                                                child: hasQr
                                                    ? QrMatrixView(
                                                        qrSize: qr.size,
                                                        qrBits: qr.bits,
                                                        dimension: qrDimension,
                                                        moduleColor: preset
                                                            .moduleSolid(
                                                                _darkCard),
                                                        foregroundGradient:
                                                            preset
                                                                .moduleGradient(
                                                                    _darkCard),
                                                        backgroundColor: cardBg,
                                                        quietZone: 2,
                                                        borderRadius: 12,
                                                        showShadow: false,
                                                        centerEmblemSize: 52,
                                                        centerEmblem:
                                                            _buildCenterEmblem(
                                                          isTon,
                                                          preset,
                                                        ),
                                                      )
                                                    : Center(
                                                        child: ExteraM3Loader(
                                                          color: p.accent,
                                                          size: 28,
                                                          enabled: config
                                                              .newLoadingStyle,
                                                        ),
                                                      ),
                                              ),
                                              const SizedBox(height: 18),
                                              ConstrainedBox(
                                                constraints: BoxConstraints(
                                                  maxWidth: qrDimension,
                                                ),
                                                child: Text(
                                                  cardLabel,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    color: preset
                                                        .labelInk(_darkCard),
                                                    fontSize: 19.0,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: 0.6,
                                                    height: 1.15,
                                                    fontFamily: isTon
                                                        ? 'RobotoMono'
                                                        : fontFamily,
                                                    fontFamilyFallback:
                                                        ExteraTypography
                                                            .fallbackChain,
                                                  ),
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
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(20, 0, 20, 20),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: <Widget>[
                                    _QrGlassCircleButton(
                                      size: 46,
                                      tooltip: 'Share',
                                      onTap: () =>
                                          _copyLink(isTon, shareToast: true),
                                      child: const SolarIcon(
                                        'share',
                                        size: 20,
                                        color: Colors.white,
                                      ),
                                    ),
                                    _QrModeCapsule(
                                      presetColor: preset.emblemColor,
                                      darkCard: _darkCard,
                                      showPattern: _showPattern,
                                      onCyclePreset: () => setState(() {
                                        _presetIndex = (_presetIndex + 1) %
                                            _kQrPresets.length;
                                      }),
                                      onToggleDarkCard: () => setState(
                                        () => _darkCard = !_darkCard,
                                      ),
                                      onTogglePattern: () => setState(
                                        () => _showPattern = !_showPattern,
                                      ),
                                    ),
                                    _QrGlassCircleButton(
                                      size: 46,
                                      tooltip:
                                          _saving ? 'Saving...' : 'Save PNG',
                                      enabled: hasQr && !_saving,
                                      onTap: (hasQr && !_saving)
                                          ? () =>
                                              unawaited(_savePng(displayTitle))
                                          : null,
                                      child: _saving
                                          ? ExteraM3Loader(
                                              color: Colors.white,
                                              size: 18,
                                              enabled: config.newLoadingStyle,
                                            )
                                          : const SolarIcon(
                                              'download',
                                              size: 20,
                                              color: Colors.white,
                                            ),
                                    ),
                                  ],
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
            ),
          ),
        );
      },
    );
  }
}

class _QrGlassCircleButton extends StatefulWidget {
  const _QrGlassCircleButton({
    required this.size,
    required this.child,
    this.tooltip,
    this.enabled = true,
    this.onTap,
  });

  final double size;
  final Widget child;
  final String? tooltip;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  State<_QrGlassCircleButton> createState() => _QrGlassCircleButtonState();
}

class _QrGlassCircleButtonState extends State<_QrGlassCircleButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bgAlpha = !widget.enabled
        ? 0.07
        : (_hovered ? 0.22 : 0.14);
    final btn = ExteraSpringTap(
      enabled: widget.enabled && widget.onTap != null,
      pressScale: 0.92,
      onTap: widget.onTap,
      onHoverChanged: (h) {
        if (_hovered != h) {
          setState(() => _hovered = h);
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: bgAlpha),
          border: Border.all(
            color: Colors.white.withValues(alpha: _hovered ? 0.24 : 0.14),
            width: 1.0,
          ),
        ),
        alignment: Alignment.center,
        child: Opacity(
          opacity: widget.enabled ? 1.0 : 0.45,
          child: widget.child,
        ),
      ),
    );
    return widget.tooltip != null
        ? Tooltip(message: widget.tooltip!, child: btn)
        : btn;
  }
}

class _QrGlassPillButton extends StatefulWidget {
  const _QrGlassPillButton({
    required this.child,
    this.tooltip,
    this.onTap,
  });

  final Widget child;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  State<_QrGlassPillButton> createState() => _QrGlassPillButtonState();
}

class _QrGlassPillButtonState extends State<_QrGlassPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final btn = ExteraSpringTap(
      pressScale: 0.95,
      onTap: widget.onTap,
      onHoverChanged: (h) {
        if (_hovered != h) {
          setState(() => _hovered = h);
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: Colors.white.withValues(alpha: _hovered ? 0.22 : 0.14),
          border: Border.all(
            color: Colors.white.withValues(alpha: _hovered ? 0.24 : 0.14),
            width: 1.0,
          ),
        ),
        alignment: Alignment.center,
        child: widget.child,
      ),
    );
    return widget.tooltip != null
        ? Tooltip(message: widget.tooltip!, child: btn)
        : btn;
  }
}

class _QrModeCapsule extends StatelessWidget {
  const _QrModeCapsule({
    required this.presetColor,
    required this.darkCard,
    required this.showPattern,
    required this.onCyclePreset,
    required this.onToggleDarkCard,
    required this.onTogglePattern,
  });

  final Color presetColor;
  final bool darkCard;
  final bool showPattern;
  final VoidCallback onCyclePreset;
  final VoidCallback onToggleDarkCard;
  final VoidCallback onTogglePattern;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Colors.black.withValues(alpha: 0.36),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _QrCapsuleTab(
            tooltip: 'Change QR color',
            active: false,
            accentDot: presetColor,
            onTap: onCyclePreset,
            icon: 'palette',
          ),
          const SizedBox(width: 2),
          _QrCapsuleTab(
            tooltip: darkCard ? 'Light QR card' : 'Dark QR card',
            active: darkCard,
            onTap: onToggleDarkCard,
            icon: darkCard ? 'sun' : 'moon',
          ),
          const SizedBox(width: 2),
          _QrCapsuleTab(
            tooltip: showPattern ? 'Hide pattern' : 'Show pattern',
            active: showPattern,
            onTap: onTogglePattern,
            icon: 'gift',
          ),
        ],
      ),
    );
  }
}

class _QrCapsuleTab extends StatefulWidget {
  const _QrCapsuleTab({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
    this.accentDot,
  });

  final String icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;
  final Color? accentDot;

  @override
  State<_QrCapsuleTab> createState() => _QrCapsuleTabState();
}

class _QrCapsuleTabState extends State<_QrCapsuleTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fillAlpha = widget.active ? 0.20 : (_hovered ? 0.12 : 0.0);
    return Tooltip(
      message: widget.tooltip,
      child: ExteraSpringTap(
        pressScale: 0.90,
        onTap: widget.onTap,
        onHoverChanged: (h) {
          if (_hovered != h) {
            setState(() => _hovered = h);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          width: 44,
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: Colors.white.withValues(alpha: fillAlpha),
          ),
          alignment: Alignment.center,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: <Widget>[
              SolarIcon(
                widget.icon,
                size: 20,
                color: Colors.white
                    .withValues(alpha: widget.active || _hovered ? 1.0 : 0.84),
              ),
              if (widget.accentDot != null)
                Positioned(
                  right: -3,
                  bottom: -2,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.accentDot,
                      border: Border.all(
                        color: const Color(0xFF18181A),
                        width: 1.2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QrTonGemPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..moveTo(w * 0.22, h * 0.24)
      ..lineTo(w * 0.78, h * 0.24)
      ..quadraticBezierTo(w * 0.87, h * 0.24, w * 0.82, h * 0.34)
      ..lineTo(w * 0.54, h * 0.82)
      ..quadraticBezierTo(w * 0.50, h * 0.88, w * 0.46, h * 0.82)
      ..lineTo(w * 0.18, h * 0.34)
      ..quadraticBezierTo(w * 0.13, h * 0.24, w * 0.22, h * 0.24)
      ..close();
    canvas.drawPath(path, stroke);
    canvas.drawLine(
      Offset(w * 0.50, h * 0.24),
      Offset(w * 0.50, h * 0.82),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
