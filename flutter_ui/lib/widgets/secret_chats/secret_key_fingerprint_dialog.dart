import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../kit/extera_kit.dart';
import '../../state/chat_store.dart';
import '../../theme/extera_motion.dart';
import '../../theme/extera_theme.dart';
import '../solar_icon.dart';

Future<void> showSecretKeyFingerprintDialog(
  BuildContext context,
  ChatStore store, {
  required String peerTitle,
  required String keyFingerprintHex,
}) {
  return showExteraDialog<void>(
    context: context,
    builder: (_) => _SecretKeyFingerprintDialog(
      store: store,
      peerTitle: peerTitle,
      keyFingerprintHex: keyFingerprintHex,
    ),
  );
}

Uint8List _decodeFingerprintBytes(String rawHex) {
  final clean = rawHex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
  if (clean.isEmpty) return Uint8List(0);
  final count = (clean.length ~/ 2).clamp(0, 32);
  final out = Uint8List(32);
  for (var i = 0; i < count; i++) {
    out[i] = int.tryParse(clean.substring(i * 2, i * 2 + 2), radix: 16) ?? 0;
  }
  return out;
}

String _formatHexGrid(String rawHex) {
  final clean = rawHex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toUpperCase();
  if (clean.isEmpty) return '';
  final buf = StringBuffer();
  for (var i = 0; i < clean.length; i += 4) {
    final end = (i + 4 < clean.length) ? i + 4 : clean.length;
    buf.write(clean.substring(i, end));
    if (end < clean.length) buf.write(((i ~/ 4) + 1) % 4 == 0 ? '\n' : '  ');
  }
  return buf.toString();
}

/// 16x16 horizontally mirrored 4-color Identicon: 16 * 8 = 128 cells * 2 bits = 256 bits (32 bytes).
class SecretIdenticonPainter extends CustomPainter {
  const SecretIdenticonPainter({required this.bytes});

  static const List<Color> _palette = <Color>[
    Color(0xFFFFFFFF),
    Color(0xFFD5E6F3),
    Color(0xFF2D5775),
    Color(0xFF2F282F),
  ];

  final Uint8List bytes;

  int _twoBitsAt(int bitOffset) {
    final byteIndex = bitOffset >> 3;
    if (byteIndex >= bytes.length) return 0;
    return (bytes[byteIndex] >> (6 - (bitOffset & 7))) & 0x03;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const grid = 16;
    const half = 8;
    final cellW = size.width / grid;
    final cellH = size.height / grid;
    final paint = Paint()..isAntiAlias = false;
    for (var y = 0; y < grid; y++) {
      for (var x = 0; x < half; x++) {
        paint.color = _palette[_twoBitsAt((y * half + x) * 2)];
        final top = y * cellH;
        canvas.drawRect(Rect.fromLTWH(x * cellW, top, cellW + 0.25, cellH + 0.25), paint);
        canvas.drawRect(Rect.fromLTWH((grid - 1 - x) * cellW, top, cellW + 0.25, cellH + 0.25), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant SecretIdenticonPainter oldDelegate) {
    if (oldDelegate.bytes.length != bytes.length) return true;
    for (var i = 0; i < bytes.length; i++) {
      if (oldDelegate.bytes[i] != bytes[i]) return true;
    }
    return false;
  }
}

class _SecretKeyFingerprintDialog extends StatelessWidget {
  const _SecretKeyFingerprintDialog({
    required this.store,
    required this.peerTitle,
    required this.keyFingerprintHex,
  });

  final ChatStore store;
  final String peerTitle;
  final String keyFingerprintHex;

  @override
  Widget build(BuildContext context) {
    final p = store.palette;
    final cfg = store.config;
    final ff = ExteraTypography.fontFamily(cfg.fontMode);
    final bytes = _decodeFingerprintBytes(keyFingerprintHex);
    final cleanHex = keyFingerprintHex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toUpperCase();
    final formattedHex = _formatHexGrid(keyFingerprintHex);

    return ExteraDialogShell(
      palette: p,
      config: cfg,
      title: 'Encryption Key',
      fontFamily: ff,
      width: 400,
      maxHeight: 560,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Container(
              width: 224,
              height: 224,
              decoration: BoxDecoration(
                color: p.settingsCard,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: p.divider, width: 1),
              ),
              clipBehavior: Clip.antiAlias,
              child: bytes.isEmpty
                  ? Center(child: SolarIcon('two_step', size: 52, color: p.textMuted))
                  : CustomPaint(size: const Size.square(224), painter: SecretIdenticonPainter(bytes: bytes)),
            ),
            const SizedBox(height: 16),
            Text(
              peerTitle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary, fontSize: 15.5, fontWeight: FontWeight.w600,
                fontFamily: ff, fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "If this image matches your contact's device, the chat is end-to-end encrypted.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textSecondary, fontSize: 13.0, height: 1.38,
                fontFamily: ff, fontFamilyFallback: ExteraTypography.fallbackChain,
              ),
            ),
            if (formattedHex.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: p.settingsCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.divider, width: 0.75),
                ),
                child: SelectableText(
                  formattedHex,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textPrimary, fontSize: 12.6, height: 1.55, letterSpacing: 0.4,
                    fontFamily: ExteraTypography.monoFamily,
                    fontFamilyFallback: ExteraTypography.fallbackChain,
                    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              ExteraTonalButton(
                palette: p,
                fontFamily: ff,
                icon: 'copy',
                label: 'Copy Key Fingerprint',
                onTap: () {
                  Clipboard.setData(ClipboardData(text: cleanHex));
                  store.showToast('Key fingerprint copied');
                },
              ),
            ] else ...<Widget>[
              const SizedBox(height: 12),
              Text('Key exchange is not complete yet.', style: TextStyle(color: p.textMuted, fontSize: 12.5, fontFamily: ff)),
            ],
          ],
        ),
      ),
    );
  }
}
