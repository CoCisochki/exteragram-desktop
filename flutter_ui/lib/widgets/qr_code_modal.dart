import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../state/chat_store.dart';
import '../theme/extera_motion.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
import 'apple_emoji_atlas.dart';
import 'extera_m3_controls.dart';
import 'peer_avatar.dart';
import 'qr_matrix_painter.dart';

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
    barrierColor: Colors.black.withValues(alpha: 0.54),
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
    required this.colors,
  });

  final String id;
  final List<Color> colors;

  Gradient? get gradient => colors.length > 1
      ? LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        )
      : null;

  Color get solid => colors.first;
}

const List<_QrThemePreset> _kQrPresets = <_QrThemePreset>[
  _QrThemePreset(
    id: 'ink',
    colors: <Color>[Color(0xFF11161F)],
  ),
  _QrThemePreset(
    id: 'telegram',
    colors: <Color>[Color(0xFF1E9BF0), Color(0xFF0B62D6)],
  ),
  _QrThemePreset(
    id: 'emerald',
    colors: <Color>[Color(0xFF16B881), Color(0xFF0B7E68)],
  ),
  _QrThemePreset(
    id: 'violet',
    colors: <Color>[Color(0xFF7B61FF), Color(0xFF4C35C9)],
  ),
  _QrThemePreset(
    id: 'amber',
    colors: <Color>[Color(0xFFF5A623), Color(0xFFD96414)],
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

  static bool _isOpenableUrl(String raw) {
    final lower = raw.trim().toLowerCase();
    return lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('tg://');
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

  static String _initials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return '?';
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first.characters.first.toUpperCase();
    }
    return '${parts.first.characters.first}${parts.last.characters.first}'
        .toUpperCase();
  }

  static String? _deriveUsernameCaption(String url, String? subtitle) {
    if (subtitle != null && subtitle.trim().isNotEmpty) {
      return subtitle.trim();
    }
    final match = RegExp(r'^https?://t\.me/([A-Za-z0-9_]+)').firstMatch(url);
    if (match != null) {
      return '@${match.group(1)}';
    }
    return null;
  }

  void _copyLink(bool isTon) {
    Clipboard.setData(ClipboardData(text: widget.url));
    widget.store.showToast(isTon ? 'TON address copied' : 'Link copied');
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
      final home = Platform.environment['HOME'] ?? '';
      final dir = home.isNotEmpty
          ? Directory('$home/Downloads')
          : Directory.systemTemp;
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      final outFile = File('${dir.path}/qr_${safeName}_$ts.png');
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

  Widget _buildCenterEmblem(
    String displayTitle,
    int resolvedPeerId,
    bool isTon,
    _QrThemePreset preset,
  ) {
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
          size: const Size(24, 24),
          painter: _QrTonGemPainter(),
        ),
      );
    }
    if (resolvedPeerId != 0) {
      return PeerAvatar(
        size: 46,
        colorIndex: widget.colorIndex,
        initials: _initials(displayTitle),
        store: widget.store,
        peerId: resolvedPeerId,
        hasAvatar: true,
        avatarCorners: 23.0,
      );
    }
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: preset.solid,
        gradient: preset.gradient,
      ),
      alignment: Alignment.center,
      child: Text(
        _initials(displayTitle),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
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
        final resolvedPeerId = widget.peerId ?? 0;
        final isTon = _looksLikeTonAddress(widget.url, widget.isTonAddress);
        final canOpenUrl = _isOpenableUrl(widget.url);
        final preset = _kQrPresets[_presetIndex];

        return ExteraDialogShell(
          palette: p,
          config: config,
          title: 'QR Code',
          width: 376,
          maxHeight: 560,
          fontFamily: fontFamily,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: preset.solid.withValues(alpha: 0.18),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: RepaintBoundary(
                    key: _qrCaptureKey,
                    child: Container(
                      width: 248,
                      height: 248,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: hasQr
                          ? QrMatrixView(
                              qrSize: qr.size,
                              qrBits: qr.bits,
                              dimension: 220,
                              moduleColor: preset.solid,
                              foregroundGradient: preset.gradient,
                              backgroundColor: Colors.white,
                              quietZone: 2,
                              borderRadius: 16,
                              showShadow: false,
                              centerEmblemSize: 44,
                              centerEmblem: _buildCenterEmblem(
                                displayTitle,
                                resolvedPeerId,
                                isTon,
                                preset,
                              ),
                            )
                          : Center(
                              child: ExteraM3Loader(
                                color: p.accent,
                                size: 28,
                                enabled: config.newLoadingStyle,
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    for (var i = 0; i < _kQrPresets.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: _QrPresetSwatch(
                          preset: _kQrPresets[i],
                          selected: i == _presetIndex,
                          ringColor: p.textPrimary,
                          onTap: () => setState(() => _presetIndex = i),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                RichText(
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    children: buildAppleEmojiSpans(
                      displayTitle,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 16.0,
                        fontWeight: FontWeight.w600,
                        fontFamily: fontFamily,
                        fontFamilyFallback: ExteraTypography.fallbackChain,
                      ),
                    ),
                  ),
                ),
                if (caption != null && caption.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      fontFamily: fontFamily,
                      fontFamilyFallback: ExteraTypography.fallbackChain,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  widget.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.2,
                    fontFamily: isTon ? 'RobotoMono' : fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 16),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ExteraPrimaryButton(
                      palette: p,
                      label: _copied
                          ? 'Copied'
                          : (isTon ? 'Copy Address' : 'Copy Link'),
                      icon: _copied ? 'check' : 'copy',
                      fontFamily: fontFamily,
                      onTap: () => _copyLink(isTon),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: ExteraTonalButton(
                            palette: p,
                            label: _saving ? 'Saving...' : 'Save PNG',
                            icon: 'download',
                            fontFamily: fontFamily,
                            onTap: (hasQr && !_saving)
                                ? () => unawaited(_savePng(displayTitle))
                                : null,
                          ),
                        ),
                        if (canOpenUrl) ...<Widget>[
                          const SizedBox(width: 8),
                          Expanded(
                            child: ExteraTonalButton(
                              palette: p,
                              label: 'Open',
                              icon: 'external',
                              fontFamily: fontFamily,
                              onTap: () {
                                Navigator.of(context).pop();
                                unawaited(openExternalUrl(widget.url));
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QrPresetSwatch extends StatefulWidget {
  const _QrPresetSwatch({
    required this.preset,
    required this.selected,
    required this.ringColor,
    required this.onTap,
  });

  final _QrThemePreset preset;
  final bool selected;
  final Color ringColor;
  final VoidCallback onTap;

  @override
  State<_QrPresetSwatch> createState() => _QrPresetSwatchState();
}

class _QrPresetSwatchState extends State<_QrPresetSwatch> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 26,
          height: 26,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: widget.selected
                  ? widget.ringColor
                  : (_hovered
                      ? widget.ringColor.withValues(alpha: 0.35)
                      : Colors.transparent),
              width: 1.8,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.preset.solid,
              gradient: widget.preset.gradient,
            ),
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
