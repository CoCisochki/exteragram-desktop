import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit/extera_kit.dart';
import '../state/chat_store.dart';
import '../theme/extera_theme.dart';
import '../utils/url_launcher.dart';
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
}) {
  final config = store.config;
  final duration = Material3Tokens.durationFor(
    config.transitionMode,
    springMs: 220,
    standardMs: 150,
  );
  final curve = Material3Tokens.curveFor(config.transitionMode);

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close QR modal',
    barrierColor: Colors.black.withValues(alpha: 0.54),
    transitionDuration: duration,
    pageBuilder: (dialogCtx, _, __) {
      return _ProfileQrDialog(
        store: store,
        title: title,
        url: url,
        subtitle: subtitle,
        peerId: peerId,
        colorIndex: colorIndex,
      );
    },
    transitionBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(parent: animation, curve: curve);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _ProfileQrDialog extends StatefulWidget {
  const _ProfileQrDialog({
    required this.store,
    required this.title,
    required this.url,
    this.subtitle,
    this.peerId,
    this.colorIndex = 0,
  });

  final ChatStore store;
  final String title;
  final String url;
  final String? subtitle;
  final int? peerId;
  final int colorIndex;

  @override
  State<_ProfileQrDialog> createState() => _ProfileQrDialogState();
}

class _ProfileQrDialogState extends State<_ProfileQrDialog> {
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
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

  void _copyLink() {
    Clipboard.setData(ClipboardData(text: widget.url));
    widget.store.showToast('Link copied');
    _copiedTimer?.cancel();
    setState(() => _copied = true);
    _copiedTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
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

        return ExteraDialogShell(
          palette: p,
          config: config,
          title: 'QR Code',
          width: 364,
          maxHeight: 500,
          fontFamily: fontFamily,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 248,
                  height: 266,
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: <Widget>[
                      Positioned(
                        top: 26,
                        child: Container(
                          width: 236,
                          height: 236,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: const <BoxShadow>[
                              BoxShadow(
                                color: Color(0x28000000),
                                blurRadius: 20,
                                offset: Offset(0, 8),
                              ),
                            ],
                          ),
                          child: hasQr
                              ? QrMatrixView(
                                  qrSize: qr.size,
                                  qrBits: qr.bits,
                                  dimension: 208,
                                  moduleColor: const Color(0xFF11161F),
                                  backgroundColor: Colors.white,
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
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: p.settingsCanvas,
                          shape: BoxShape.circle,
                        ),
                        child: PeerAvatar(
                          size: 50,
                          colorIndex: widget.colorIndex,
                          initials: _initials(displayTitle),
                          store: resolvedPeerId != 0 ? store : null,
                          peerId: resolvedPeerId,
                          hasAvatar: resolvedPeerId != 0,
                          avatarCorners: 28.0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 16.0,
                    fontWeight: FontWeight.w600,
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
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
                    fontFamily: fontFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ExteraPrimaryButton(
                        palette: p,
                        label: _copied ? 'Copied' : 'Copy Link',
                        icon: _copied ? 'check' : 'copy',
                        fontFamily: fontFamily,
                        onTap: _copyLink,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ExteraTonalButton(
                      palette: p,
                      label: 'Open',
                      icon: 'external',
                      fontFamily: fontFamily,
                      expanded: false,
                      onTap: () {
                        Navigator.of(context).pop();
                        unawaited(openExternalUrl(widget.url));
                      },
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
